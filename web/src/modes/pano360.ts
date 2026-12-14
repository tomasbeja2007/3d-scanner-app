// 360° overlay: floor hotspots to other spots, a minimap with the view cone, and "Use motion".
import * as THREE from 'three';
import type { Lang, TourData } from '../data';
import type { Viewer } from '../viewer';
import { planLayout } from './planLayout';
import { planSVG } from './planta';
import { roomName, t } from '../i18n/strings';

const DEG = Math.PI / 180;
const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');

export class PanoOverlay {
  readonly el = document.createElement('div');
  private hotspots = document.createElement('div');
  private minimap = document.createElement('div');
  private cone!: SVGPathElement | null;
  private motionBtn = document.createElement('button');
  private hint = document.createElement('div');
  private buttons = new Map<string, HTMLButtonElement>();
  private mapFloor: number | null = null;
  private motion: MotionControl | null = null;
  private hintShown = false;

  constructor(private viewer: Viewer, private data: TourData, private lang: Lang) {
    this.el.className = 'pano-overlay';
    this.hotspots.className = 'hotspots';
    this.minimap.className = 'minimap glass';
    this.motionBtn.className = 'pill glass motion';
    this.motionBtn.type = 'button';
    this.hint.className = 'hint glass';
    this.hint.setAttribute('aria-hidden', 'true');
    this.el.append(this.hotspots, this.minimap, this.motionBtn, this.hint);
    for (const s of data.spots) {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'hotspot';
      b.dataset.spot = s.id;
      b.innerHTML = '<span class="ring"></span><span class="name"></span>';
      b.addEventListener('click', () => void viewer.hopTo(s.id));
      this.hotspots.append(b);
      this.buttons.set(s.id, b);
    }
    this.minimap.addEventListener('click', (e) => {
      const g = (e.target as Element).closest('[data-spot]');
      if (g) void viewer.hopTo(g.getAttribute('data-spot')!);
    });
    const hasMotion = typeof window.DeviceOrientationEvent !== 'undefined' && ('ontouchstart' in window || navigator.maxTouchPoints > 0);
    this.motionBtn.hidden = !hasMotion;
    this.motionBtn.addEventListener('click', () => void this.toggleMotion());
    this.setLang(lang);
  }

  setLang(lang: Lang) {
    this.lang = lang;
    for (const [id, b] of this.buttons) {
      const s = this.data.spots.find((x) => x.id === id)!;
      const room = this.data.rooms.find((r) => r.id === s.roomId)!;
      const name = roomName(room.name, this.data.lang, lang);
      b.querySelector('.name')!.textContent = name;
      b.setAttribute('aria-label', t(lang, 'goTo', { room: name }));
    }
    this.motionBtn.textContent = this.motion?.active ? t(lang, 'motionOn') : t(lang, 'useMotion');
    this.hint.textContent = t(lang, 'dragHint');
    this.minimap.setAttribute('aria-label', t(lang, 'minimap'));
    this.mapFloor = null;
  }

  show(on: boolean) {
    this.el.classList.toggle('on', on);
    if (on && !this.hintShown) {
      this.hintShown = true;
      this.hint.classList.add('on');
      setTimeout(() => this.hint.classList.remove('on'), 2600);
    }
    if (!on && this.motion?.active) this.motion.stop();
  }

  private renderMinimap(floor: number) {
    this.mapFloor = floor;
    const L = planLayout(this.data, floor, this.lang);
    const { svg, viewBox } = planSVG(this.data, L, this.lang, { labels: false, pad: 0.4 });
    this.minimap.innerHTML = `<svg viewBox="${viewBox.join(' ')}" role="img" aria-label="${esc(t(this.lang, 'minimap'))}">${svg}<path class="cone"/></svg>`;
    this.cone = this.minimap.querySelector('.cone');
  }

  /** Per frame while in (or entering) 360°. */
  update() {
    const v = this.viewer;
    const cur = v.spot;
    if (!cur || v.mode !== 'pano') { this.hotspots.classList.remove('on'); return; }
    this.hotspots.classList.toggle('on', !v.animKind || v.animKind === 'fade');
    if (this.motion?.active) { [v.yaw, v.pitch] = this.motion.read(v.yaw, v.pitch); }
    const eye = v.camera.position;
    for (const s of v.house.spots) {
      const b = this.buttons.get(s.spot.id)!;
      if (s === cur || s.floorIndex !== cur.floorIndex) { b.hidden = true; continue; }
      const p = new THREE.Vector3(s.spot.position[0], s.group.position.y, s.spot.position[2]);
      const d = Math.hypot(p.x - eye.x, p.z - eye.z);
      const scr = d < 14 ? v.project(p) : null;
      const inFront = p.clone().sub(eye).dot(v.camera.getWorldDirection(new THREE.Vector3())) > 0.2;
      if (!scr || !inFront) { b.hidden = true; continue; }
      b.hidden = false;
      const size = Math.max(28, Math.min(72, 130 / Math.max(d, 0.5)));
      b.style.transform = `translate(${scr.x.toFixed(1)}px, ${scr.y.toFixed(1)}px)`;
      b.style.setProperty('--size', `${size.toFixed(0)}px`);
    }
    if (this.mapFloor !== cur.floorIndex) this.renderMinimap(cur.floorIndex);
    this.minimap.querySelectorAll('[data-spot]').forEach((g) => g.classList.toggle('current', g.getAttribute('data-spot') === cur.spot.id));
    if (this.cone) {
      const hf = 2 * Math.atan(Math.tan((v.fov * DEG) / 2) * v.camera.aspect);
      const r = 1.6, x = cur.spot.position[0], z = cur.spot.position[2];
      const a0 = v.yaw - hf / 2, a1 = v.yaw + hf / 2;
      const pt = (a: number) => `${(x + Math.sin(a) * r).toFixed(3)} ${(z - Math.cos(a) * r).toFixed(3)}`;
      this.cone.setAttribute('d', `M${x.toFixed(3)} ${z.toFixed(3)} L${pt(a0)} A${r} ${r} 0 0 1 ${pt(a1)} Z`);
    }
  }

  private async toggleMotion() {
    if (this.motion?.active) { this.motion.stop(); this.setLang(this.lang); return; }
    this.motion ??= new MotionControl();
    const ok = await this.motion.start(this.viewer.yaw);
    this.motionBtn.classList.toggle('active', ok);
    this.setLang(this.lang);
    if (!ok) { this.hint.textContent = t(this.lang, 'motionDenied'); this.hint.classList.add('on'); setTimeout(() => this.hint.classList.remove('on'), 3200); }
  }
}

/** Device orientation → yaw/pitch (the standard alpha/beta/gamma → quaternion mapping). */
class MotionControl {
  active = false;
  private q = new THREE.Quaternion();
  private have = false;
  private yawOffset: number | null = null;
  private startYaw = 0;
  private handler = (e: DeviceOrientationEvent) => {
    if (e.alpha === null || e.beta === null || e.gamma === null) return;
    const euler = new THREE.Euler(e.beta * DEG, e.alpha * DEG, -e.gamma * DEG, 'YXZ');
    this.q.setFromEuler(euler);
    this.q.multiply(new THREE.Quaternion(-Math.sqrt(0.5), 0, 0, Math.sqrt(0.5)));
    const orient = (screen.orientation?.angle ?? 0) * DEG;
    this.q.multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 0, 1), -orient));
    this.have = true;
  };

  async start(currentYaw: number): Promise<boolean> {
    const DOE = window.DeviceOrientationEvent as unknown as { requestPermission?: () => Promise<string> };
    try {
      if (typeof DOE.requestPermission === 'function' && (await DOE.requestPermission()) !== 'granted') return false;
    } catch { return false; }
    window.addEventListener('deviceorientation', this.handler);
    this.active = true;
    this.yawOffset = null;
    this.startYaw = currentYaw;
    return true;
  }
  stop() { window.removeEventListener('deviceorientation', this.handler); this.active = false; this.have = false; }

  read(yaw: number, pitch: number): [number, number] {
    if (!this.have) return [yaw, pitch];
    const d = new THREE.Vector3(0, 0, -1).applyQuaternion(this.q);
    const y = Math.atan2(d.x, -d.z), p = Math.asin(THREE.MathUtils.clamp(d.y, -1, 1));
    if (this.yawOffset === null) this.yawOffset = this.startYaw - y;
    return [y + this.yawOffset, p];
  }
}
