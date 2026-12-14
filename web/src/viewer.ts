// The 3D viewer: dollhouse orbit, 360° panoramas and "The Dive" between them.
// Time is virtual (see `advance`) so tests can freeze any frame of an animation.
import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { panoURL, type SpotRef, type TourData } from './data';
import { Dollhouse, type SpotHandle } from './scene/dollhouse';
import { directionFromYawPitch, PanoSphere, yawPitchFromDirection } from './scene/pano';
import { MOTION } from './ui/tokens';

export type Mode = 'dollhouse' | 'plan' | 'pano';
export const EYE_HEIGHT = 1.55;
const DEG = Math.PI / 180;
const FOV_MODEL = 50, FOV_PANO = 75, FOV_MIN = 40, FOV_MAX = 90;

export interface ViewerListener {
  modeChanged?(mode: Mode): void;
  spotChanged?(spot: SpotRef | null): void;
  roomTapped?(roomId: string): void;
  spotTapped?(spotId: string): void;
  frame?(): void;
}

interface Anim { kind: 'dive' | 'rise' | 'hop' | 'focus' | 'fade'; start: number; duration: number; step(t: number): void; done(): void }

export const easeInOutCubic = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
const bezier = (a: THREE.Vector3, c: THREE.Vector3, b: THREE.Vector3, t: number, out = new THREE.Vector3()) =>
  out.copy(a).multiplyScalar((1 - t) * (1 - t)).addScaledVector(c, 2 * t * (1 - t)).addScaledVector(b, t * t);

export class Viewer {
  readonly renderer: THREE.WebGLRenderer;
  readonly scene = new THREE.Scene();
  readonly camera = new THREE.PerspectiveCamera(FOV_MODEL, 1, 0.05, 200);
  readonly controls: OrbitControls;
  readonly house: Dollhouse;
  readonly pano = new PanoSphere();
  mode: Mode = 'dollhouse';
  spot: SpotHandle | null = null;
  yaw = 0; pitch = 0; fov = FOV_PANO;
  reducedMotion = false;
  /** 0…1 while a dive/rise runs, else null — read by tests. */
  animProgress: number | null = null;
  animKind: Anim['kind'] | null = null;

  private listeners: ViewerListener[] = [];
  private anim: Anim | null = null;
  private time = 0;
  private last = 0;
  private paused = false;
  private raf = 0;
  private fitDistance = 10;
  private savedPose: { pos: THREE.Vector3; target: THREE.Vector3 } | null = null;
  private velocity = { yaw: 0, pitch: 0 };
  private dragging = false;
  private resizeObs: ResizeObserver;
  private cleanup: (() => void)[] = [];

  constructor(readonly container: HTMLElement, readonly data: TourData, readonly base: string) {
    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, powerPreference: 'high-performance' });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    this.renderer.setClearColor(0x000000, 0);
    this.renderer.domElement.className = 'gl';
    this.renderer.domElement.setAttribute('aria-hidden', 'true');
    container.appendChild(this.renderer.domElement);

    this.house = new Dollhouse(data);
    this.scene.add(this.house.group);
    this.scene.add(this.pano.mesh);
    this.scene.add(new THREE.HemisphereLight(0xffffff, 0x2a3038, 2.1));
    const sun = new THREE.DirectionalLight(0xffffff, 1.5);
    sun.position.set(-6, 12, 8);
    this.scene.add(sun);
    const fill = new THREE.DirectionalLight(0xdfe8ff, 0.45);
    fill.position.set(8, 6, -6);
    this.scene.add(fill);

    this.controls = new OrbitControls(this.camera, this.renderer.domElement);
    this.controls.enableDamping = true;
    this.controls.dampingFactor = 0.08;
    this.controls.minPolarAngle = 10 * DEG;
    this.controls.maxPolarAngle = 80 * DEG;
    this.controls.autoRotate = true;
    this.controls.autoRotateSpeed = 0.45;
    this.controls.screenSpacePanning = false;
    this.controls.zoomToCursor = true;
    this.controls.addEventListener('start', () => { this.controls.autoRotate = false; });
    this.controls.addEventListener('change', () => this.clampTarget());

    this.reducedMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    if (this.reducedMotion) this.controls.autoRotate = false;
    this.resizeObs = new ResizeObserver(() => this.resize());
    this.resizeObs.observe(container);
    this.resize();
    this.fit(false);
    this.bindPointer();
    this.loop = this.loop.bind(this);
    this.raf = requestAnimationFrame(this.loop);
  }

  on(l: ViewerListener) { this.listeners.push(l); }
  private emit<K extends keyof ViewerListener>(k: K, ...args: Parameters<NonNullable<ViewerListener[K]>>) {
    for (const l of this.listeners) (l[k] as ((...a: unknown[]) => void) | undefined)?.(...args);
  }

  // ---------------------------------------------------------------- camera framing
  private resize() {
    const w = this.container.clientWidth || 1, h = this.container.clientHeight || 1;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.fitDistance = this.computeFit();
    this.controls.maxDistance = this.fitDistance * 2.2;
    this.controls.minDistance = 1.5;
    if (this.paused) this.render();
  }

  private computeFit(): number {
    const { min, max } = this.data.bounds;
    const r = 0.5 * Math.hypot(max[0] - min[0], max[2] - min[2], (max[1] - min[1]) * 0.6);
    const vf = FOV_MODEL * DEG, hf = 2 * Math.atan(Math.tan(vf / 2) * this.camera.aspect);
    return (r / Math.sin(Math.min(vf, hf) / 2)) * 1.02;
  }

  center(): THREE.Vector3 {
    const { min, max } = this.data.bounds;
    return new THREE.Vector3((min[0] + max[0]) / 2, min[1], (min[2] + max[2]) / 2);
  }

  /** Default 3/4 view from the south-east. */
  homePose(): { pos: THREE.Vector3; target: THREE.Vector3 } {
    const target = this.center();
    const s = new THREE.Spherical(this.fitDistance, 52 * DEG, 28 * DEG);
    return { pos: new THREE.Vector3().setFromSpherical(s).add(target), target };
  }

  fit(animated = true) {
    const p = this.homePose();
    if (animated && this.mode === 'dollhouse') this.tweenTo(p.pos, p.target, 700);
    else { this.camera.position.copy(p.pos); this.controls.target.copy(p.target); this.camera.lookAt(p.target); this.controls.update(); }
  }

  private clampTarget() {
    const { min, max } = this.data.bounds, t = this.controls.target;
    t.x = THREE.MathUtils.clamp(t.x, min[0] - 1, max[0] + 1);
    t.z = THREE.MathUtils.clamp(t.z, min[2] - 1, max[2] + 1);
    t.y = THREE.MathUtils.clamp(t.y, min[1], max[1]);
  }

  private tweenTo(pos: THREE.Vector3, target: THREE.Vector3, ms: number) {
    const p0 = this.camera.position.clone(), t0 = this.controls.target.clone();
    this.start({
      kind: 'focus', duration: this.reducedMotion ? 1 : ms,
      step: (t) => {
        const e = easeInOutCubic(t);
        this.camera.position.lerpVectors(p0, pos, e);
        this.controls.target.lerpVectors(t0, target, e);
      },
      done: () => undefined,
    });
  }

  focusRoom(id: string) {
    const h = this.house.rooms.get(id);
    if (!h) return;
    if (this.mode !== 'dollhouse') this.setMode('dollhouse');
    this.controls.autoRotate = false;
    const xs = h.room.floor.map((p) => p[0]), zs = h.room.floor.map((p) => p[1]);
    const r = 0.5 * Math.hypot(Math.max(...xs) - Math.min(...xs), Math.max(...zs) - Math.min(...zs));
    const vf = FOV_MODEL * DEG, hf = 2 * Math.atan(Math.tan(vf / 2) * this.camera.aspect);
    const dist = Math.max(4, ((r + 0.8) / Math.sin(Math.min(vf, hf) / 2)) * 1.05);
    const dir = this.camera.position.clone().sub(this.controls.target).normalize();
    const target = h.center.clone().setY(h.room.floorY + 0.5);
    this.focused = id;
    this.tweenTo(target.clone().addScaledVector(dir, dist), target, 750);
  }
  focused: string | null = null;

  // ---------------------------------------------------------------- modes
  setMode(m: Mode) {
    if (m === this.mode && !this.anim) return;
    if (m === 'pano') {
      const s = this.spot?.spot ?? this.data.spots[0];
      if (s) void this.diveTo(s.id);
      return;
    }
    if (this.mode === 'pano' && m === 'dollhouse') { void this.rise(); return; }
    if (this.mode === 'pano') this.exitPanoInstant();
    this.mode = m;
    this.emit('modeChanged', m);
  }

  private exitPanoInstant() {
    this.pano.opacity = 0;
    this.house.group.visible = true;
    this.camera.fov = FOV_MODEL;
    this.camera.updateProjectionMatrix();
    const p = this.savedPose ?? this.homePose();
    this.camera.position.copy(p.pos);
    this.controls.target.copy(p.target);
    this.controls.enabled = true;
    this.spot = null;
    this.emit('spotChanged', null);
  }

  spotById(id: string) { return this.house.spots.find((s) => s.spot.id === id) ?? null; }
  eyeOf(s: SpotHandle) { return new THREE.Vector3(s.spot.position[0], s.group.position.y - 0.012 + EYE_HEIGHT, s.spot.position[2]); }

  /** The Dive: dollhouse → 360° along an arc, FOV 50→75, panorama fades in over the last 350 ms. */
  async diveTo(spotId: string): Promise<void> {
    const s = this.spotById(spotId);
    if (!s) return;
    if (this.mode === 'pano') return this.hopTo(spotId);
    if (this.mode === 'plan') { this.mode = 'dollhouse'; this.house.group.visible = true; }
    const tex = await this.pano.load(panoURL(s.spot, this.base));
    this.pano.setTextures(tex, null, 0);
    this.savedPose = { pos: this.camera.position.clone(), target: this.controls.target.clone() };
    this.controls.enabled = false;
    this.controls.autoRotate = false;
    const p0 = this.camera.position.clone(), t0 = this.controls.target.clone();
    const eye = this.eyeOf(s);
    const heading = eye.clone().sub(p0).setY(0);
    if (heading.lengthSq() < 1e-6) heading.set(0, 0, -1);
    heading.normalize();
    const endLook = eye.clone().add(heading).add(new THREE.Vector3(0, -0.08, 0));
    const ctrl = p0.clone().lerp(eye, 0.35).setY(eye.y + (p0.y - eye.y) * 0.35);
    const look = new THREE.Vector3();
    this.spot = s;
    this.emit('spotChanged', s.spot);
    const total = this.reducedMotion ? MOTION.diveReducedMs : MOTION.diveMs;
    const fadeFrom = this.reducedMotion ? 0 : (MOTION.diveMs - MOTION.diveFadeMs) / MOTION.diveMs;
    return new Promise((resolve) => this.start({
      kind: 'dive', duration: total,
      step: (t) => {
        if (this.reducedMotion) { this.pano.opacity = t; this.placePanoCamera(eye, endLook, FOV_PANO); return; }
        const e = easeInOutCubic(t);
        bezier(p0, ctrl, eye, e, this.camera.position);
        look.lerpVectors(t0, endLook, easeInOutCubic(Math.min(1, t * 1.15)));
        this.camera.lookAt(look);
        this.camera.fov = FOV_MODEL + (FOV_PANO - FOV_MODEL) * e;
        this.camera.updateProjectionMatrix();
        this.pano.mesh.position.copy(this.camera.position);
        this.pano.opacity = t <= fadeFrom ? 0 : (t - fadeFrom) / (1 - fadeFrom);
      },
      done: () => {
        [this.yaw, this.pitch] = yawPitchFromDirection(endLook.clone().sub(eye));
        this.fov = FOV_PANO;
        this.camera.position.copy(eye);
        this.pano.opacity = 1;
        this.house.group.visible = false;
        this.mode = 'pano';
        this.emit('modeChanged', 'pano');
        resolve();
      },
    }));
  }

  /** Rise: the dive in reverse, back to where the dollhouse camera was. */
  rise(): Promise<void> {
    if (this.mode !== 'pano' || !this.spot) return Promise.resolve();
    const eye = this.camera.position.clone();
    const startLook = eye.clone().add(directionFromYawPitch(this.yaw, this.pitch));
    const pose = this.savedPose ?? this.homePose();
    const ctrl = pose.pos.clone().lerp(eye, 0.35).setY(eye.y + (pose.pos.y - eye.y) * 0.35);
    const startFov = this.fov;
    this.house.group.visible = true;
    this.house.settle(this.camera);
    const look = new THREE.Vector3();
    const total = this.reducedMotion ? MOTION.diveReducedMs : MOTION.diveMs;
    const fadeTo = this.reducedMotion ? 1 : MOTION.diveFadeMs / MOTION.diveMs;
    return new Promise((resolve) => this.start({
      kind: 'rise', duration: total,
      step: (t) => {
        if (this.reducedMotion) { this.pano.opacity = 1 - t; return; }
        const e = easeInOutCubic(t);
        bezier(eye, ctrl, pose.pos, e, this.camera.position);
        look.lerpVectors(startLook, pose.target, easeInOutCubic(Math.max(0, t * 1.15 - 0.15)));
        this.camera.lookAt(look);
        this.camera.fov = startFov + (FOV_MODEL - startFov) * e;
        this.camera.updateProjectionMatrix();
        this.pano.mesh.position.copy(this.camera.position);
        this.pano.opacity = t >= fadeTo ? 0 : 1 - t / fadeTo;
      },
      done: () => {
        this.exitPanoInstant();
        this.mode = 'dollhouse';
        this.emit('modeChanged', 'dollhouse');
        resolve();
      },
    }));
  }

  /** In 360°: walk to another spot with a crossfade. */
  async hopTo(spotId: string): Promise<void> {
    const s = this.spotById(spotId);
    if (!s || !this.spot || s === this.spot) return;
    const from = this.spot;
    const [ta, tb] = await Promise.all([this.pano.load(panoURL(from.spot, this.base)), this.pano.load(panoURL(s.spot, this.base))]);
    const a = this.eyeOf(from), b = this.eyeOf(s);
    // Keep looking where we walk.
    const walkDir = b.clone().sub(a).setY(0);
    const startYaw = this.yaw;
    const endYaw = walkDir.lengthSq() > 1e-6 ? Math.atan2(walkDir.x, -walkDir.z) : this.yaw;
    const dy = Math.atan2(Math.sin(endYaw - startYaw), Math.cos(endYaw - startYaw));
    const fov0 = this.fov;
    this.spot = s;
    this.emit('spotChanged', s.spot);
    this.pano.setTextures(ta, tb, 0);
    return new Promise((resolve) => this.start({
      kind: 'hop', duration: this.reducedMotion ? MOTION.diveReducedMs : 650,
      step: (t) => {
        const e = easeInOutCubic(t);
        this.camera.position.lerpVectors(a, b, this.reducedMotion ? 1 : e);
        this.yaw = startYaw + dy * (this.reducedMotion ? 1 : Math.min(1, e * 1.4));
        this.fov = this.reducedMotion ? fov0 : fov0 - 10 * Math.sin(Math.PI * e);
        this.pano.mix = e;
      },
      done: () => { this.pano.setTextures(tb, null, 0); this.fov = fov0; resolve(); },
    }));
  }

  /** Jump straight into a panorama (in-app "pano" call, plan dots). */
  async openPano(spotId: string): Promise<void> {
    const s = this.spotById(spotId);
    if (!s) return;
    if (this.mode === 'pano') return this.hopTo(spotId);
    const tex = await this.pano.load(panoURL(s.spot, this.base));
    if (this.mode === 'dollhouse') this.savedPose = { pos: this.camera.position.clone(), target: this.controls.target.clone() };
    this.pano.setTextures(tex, null, 0);
    this.spot = s;
    this.controls.enabled = false;
    const eye = this.eyeOf(s);
    this.camera.position.copy(eye);
    const toCentre = this.center().sub(eye).setY(0);
    this.yaw = toCentre.lengthSq() > 1e-6 ? Math.atan2(toCentre.x, -toCentre.z) : 0;
    this.pitch = -4 * DEG;
    this.fov = FOV_PANO;
    this.house.group.visible = false;
    this.mode = 'pano';
    this.emit('spotChanged', s.spot);
    this.emit('modeChanged', 'pano');
    this.start({ kind: 'fade', duration: this.reducedMotion ? MOTION.diveReducedMs : 350, step: (t) => { this.pano.opacity = t; }, done: () => { this.pano.opacity = 1; } });
  }

  // ---------------------------------------------------------------- pano look
  pitchLimits(): [number, number] {
    const cov = this.spot?.spot.coverage ?? [-90, 90];
    const half = this.fov / 2;
    const top = cov[1] >= 89 ? 85 : Math.max(0, cov[1] - half);
    const bottom = cov[0] <= -89 ? -85 : Math.min(0, cov[0] + half);
    return [bottom * DEG, top * DEG];
  }
  look(dYaw: number, dPitch: number) {
    this.yaw += dYaw;
    const [lo, hi] = this.pitchLimits();
    this.pitch = THREE.MathUtils.clamp(this.pitch + dPitch, lo, hi);
  }
  zoom(factor: number) {
    if (this.mode === 'pano') this.fov = THREE.MathUtils.clamp(this.fov * factor, FOV_MIN, FOV_MAX);
    else if (this.mode === 'dollhouse') {
      this.controls.autoRotate = false;
      const t = this.controls.target, p = this.camera.position;
      const d = THREE.MathUtils.clamp(p.distanceTo(t) * factor, this.controls.minDistance, this.controls.maxDistance);
      p.sub(t).setLength(d).add(t);
    }
  }
  orbit(dAzimuth: number, dPolar: number) {
    this.controls.autoRotate = false;
    const off = this.camera.position.clone().sub(this.controls.target);
    const s = new THREE.Spherical().setFromVector3(off);
    s.theta += dAzimuth;
    s.phi = THREE.MathUtils.clamp(s.phi + dPolar, this.controls.minPolarAngle, this.controls.maxPolarAngle);
    this.camera.position.setFromSpherical(s).add(this.controls.target);
  }
  private placePanoCamera(eye: THREE.Vector3, look: THREE.Vector3, fov: number) {
    this.camera.position.copy(eye);
    this.camera.lookAt(look);
    this.camera.fov = fov;
    this.camera.updateProjectionMatrix();
    this.pano.mesh.position.copy(eye);
  }

  // ---------------------------------------------------------------- input
  private bindPointer() {
    const el = this.renderer.domElement;
    const pointers = new Map<number, { x: number; y: number }>();
    let downAt: { x: number; y: number; t: number } | null = null;
    let pinch0 = 0, fov0 = this.fov;
    const onDown = (e: PointerEvent) => {
      pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      downAt = { x: e.clientX, y: e.clientY, t: performance.now() };
      if (this.mode === 'pano') {
        el.setPointerCapture(e.pointerId);
        this.dragging = true;
        this.velocity = { yaw: 0, pitch: 0 };
        if (pointers.size === 2) { const [a, b] = [...pointers.values()]; pinch0 = Math.hypot(a!.x - b!.x, a!.y - b!.y); fov0 = this.fov; }
      }
    };
    const onMove = (e: PointerEvent) => {
      const prev = pointers.get(e.pointerId);
      if (!prev) return;
      const dx = e.clientX - prev.x, dy = e.clientY - prev.y;
      pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      if (this.mode !== 'pano' || this.anim) return;
      if (pointers.size === 2) {
        const [a, b] = [...pointers.values()];
        const d = Math.hypot(a!.x - b!.x, a!.y - b!.y);
        if (pinch0 > 0) this.fov = THREE.MathUtils.clamp(fov0 * (pinch0 / d), FOV_MIN, FOV_MAX);
        return;
      }
      const k = (this.fov * DEG) / (el.clientHeight || 1);
      this.look(-dx * k, dy * k);
      this.velocity = { yaw: -dx * k, pitch: dy * k };
    };
    const onUp = (e: PointerEvent) => {
      pointers.delete(e.pointerId);
      if (pointers.size < 2) pinch0 = 0;
      if (pointers.size === 0) this.dragging = false;
      if (downAt && Math.hypot(e.clientX - downAt.x, e.clientY - downAt.y) < 6 && performance.now() - downAt.t < 500) this.tap(e);
      downAt = null;
    };
    const onWheel = (e: WheelEvent) => {
      if (this.mode !== 'pano') return;
      e.preventDefault();
      this.zoom(Math.exp(e.deltaY * 0.001));
    };
    el.addEventListener('pointerdown', onDown);
    el.addEventListener('pointermove', onMove);
    el.addEventListener('pointerup', onUp);
    el.addEventListener('pointercancel', onUp);
    el.addEventListener('wheel', onWheel, { passive: false });
    this.cleanup.push(() => {
      el.removeEventListener('pointerdown', onDown); el.removeEventListener('pointermove', onMove);
      el.removeEventListener('pointerup', onUp); el.removeEventListener('pointercancel', onUp); el.removeEventListener('wheel', onWheel);
    });
  }

  private raycaster = new THREE.Raycaster();
  private tap(e: PointerEvent) {
    if (this.mode !== 'dollhouse' || this.anim) return;
    const r = this.renderer.domElement.getBoundingClientRect();
    const ndc = new THREE.Vector2(((e.clientX - r.left) / r.width) * 2 - 1, -((e.clientY - r.top) / r.height) * 2 + 1);
    this.raycaster.setFromCamera(ndc, this.camera);
    const spotHit = this.raycaster.intersectObjects(this.house.spots.filter((s) => s.group.visible).map((s) => s.hit), false)[0];
    if (spotHit) {
      const id = spotHit.object.userData.spotId as string;
      this.emit('spotTapped', id);
      void this.diveTo(id);
      return;
    }
    const floors = [...this.house.rooms.values()].filter((h) => h.group.visible).map((h) => h.floorMesh);
    const hit = this.raycaster.intersectObjects(floors, false)[0];
    if (hit) this.emit('roomTapped', hit.object.userData.roomId as string);
  }

  // ---------------------------------------------------------------- loop
  private start(a: Omit<Anim, 'start'>) {
    if (this.anim) { const prev = this.anim; this.anim = null; prev.step(1); prev.done(); }
    this.anim = { ...a, start: this.time };
    this.animKind = a.kind;
    this.animProgress = 0;
    a.step(0);
  }

  private loop(now: number) {
    this.raf = requestAnimationFrame(this.loop);
    if (this.paused) { this.last = now; return; }
    const dt = this.last ? Math.min(now - this.last, 50) : 16;
    this.last = now;
    this.tick(dt);
  }

  tick(dt: number) {
    this.time += dt;
    if (this.anim) {
      const a = this.anim;
      const t = Math.min(1, (this.time - a.start) / a.duration);
      a.step(t);
      this.animProgress = t;
      if (t >= 1) { this.anim = null; this.animProgress = null; this.animKind = null; a.done(); }
    }
    if (this.mode === 'pano' && !this.anim) {
      if (!this.dragging && (Math.abs(this.velocity.yaw) > 1e-5 || Math.abs(this.velocity.pitch) > 1e-5)) {
        this.look(this.velocity.yaw, this.velocity.pitch);
        const k = Math.pow(0.9, dt / 16.67);
        this.velocity.yaw *= k; this.velocity.pitch *= k;
      }
      const [lo, hi] = this.pitchLimits();
      this.pitch = THREE.MathUtils.clamp(this.pitch, lo, hi);
    }
    if (this.mode === 'pano' || this.animKind === 'hop' || this.animKind === 'fade') {
      if (this.mode === 'pano' && this.animKind !== 'rise') {
        this.camera.fov = this.fov;
        this.camera.updateProjectionMatrix();
        this.camera.lookAt(this.camera.position.clone().add(directionFromYawPitch(this.yaw, this.pitch)));
      }
      this.pano.mesh.position.copy(this.camera.position);
    } else if (this.mode === 'dollhouse' && !this.anim && this.controls.enabled) {
      this.controls.update(dt / 1000);
    } else if (this.mode === 'dollhouse' && this.animKind === 'focus') {
      this.camera.lookAt(this.controls.target);
    }
    if (this.house.group.visible) this.house.update(dt, this.camera, this.time, this.animKind !== 'dive' || (this.animProgress ?? 0) < 0.5);
    if (this.mode !== 'plan' || this.anim) this.render();
    this.emit('frame');
  }

  render() { this.renderer.render(this.scene, this.camera); }

  // ---------------------------------------------------------------- testing + capture
  pause() { this.paused = true; }
  resume() { this.paused = false; }
  /** Advances virtual time in 60 fps steps and renders (tests). */
  advance(ms: number) { let left = ms; while (left > 0) { const s = Math.min(16.67, left); this.tick(s); left -= s; } }
  /** Freezes the running dive/rise at fraction t (tests: 0, 0.5, 1). */
  seek(t: number) {
    const a = this.anim;
    if (!a) return;
    this.time = a.start + a.duration * Math.min(t, 0.9999);
    this.tick(0);
  }

  /** JPEG data URL of the dollhouse from the default angle (project cover). */
  async captureCover(width = 1200, height = 900): Promise<string> {
    const prev = { mode: this.mode, pos: this.camera.position.clone(), target: this.controls.target.clone(), fov: this.camera.fov, aspect: this.camera.aspect, vis: this.house.group.visible, pano: this.pano.opacity };
    const size = this.renderer.getSize(new THREE.Vector2()), ratio = this.renderer.getPixelRatio();
    this.renderer.setPixelRatio(1);
    this.renderer.setSize(width, height, false);
    this.camera.aspect = width / height;
    this.camera.fov = FOV_MODEL;
    this.fitDistance = this.computeFit();
    const home = this.homePose();
    this.camera.position.copy(home.pos);
    this.camera.lookAt(home.target);
    this.camera.updateProjectionMatrix();
    this.house.group.visible = true;
    this.pano.opacity = 0;
    this.house.settle(this.camera);
    this.renderer.setClearColor(0x0a0c0f, 1);
    this.render();
    const url = this.renderer.domElement.toDataURL('image/jpeg', 0.85);
    this.renderer.setClearColor(0x000000, 0);
    this.renderer.setPixelRatio(ratio);
    this.renderer.setSize(size.x, size.y, false);
    this.camera.aspect = prev.aspect; this.camera.fov = prev.fov; this.camera.updateProjectionMatrix();
    this.camera.position.copy(prev.pos); this.controls.target.copy(prev.target); this.camera.lookAt(prev.target);
    this.house.group.visible = prev.vis; this.pano.opacity = prev.pano;
    this.fitDistance = this.computeFit();
    this.render();
    return url;
  }

  /** Screen position of a world point, or null when behind the camera. */
  project(p: THREE.Vector3): { x: number; y: number; z: number } | null {
    const v = p.clone().project(this.camera);
    if (v.z > 1 || v.z < -1) return null;
    const el = this.renderer.domElement;
    return { x: ((v.x + 1) / 2) * el.clientWidth, y: ((1 - v.y) / 2) * el.clientHeight, z: v.z };
  }
  distanceToTarget() { return this.camera.position.distanceTo(this.controls.target); }
  get fitDist() { return this.fitDistance; }

  dispose() {
    cancelAnimationFrame(this.raf);
    this.resizeObs.disconnect();
    this.cleanup.forEach((f) => f());
    this.controls.dispose();
    this.renderer.dispose();
  }
}

export function webglAvailable(): boolean {
  try {
    const c = document.createElement('canvas');
    return !!(c.getContext('webgl2') ?? c.getContext('webgl'));
  } catch { return false; }
}
