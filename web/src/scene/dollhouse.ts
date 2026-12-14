// Dollhouse: extruded walls (cut for openings), textured floors with a slab edge, soft object boxes,
// baked contact shadows and pulsing 360° spot discs. No ceilings. World units = metres, +Y up.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import type { Room, SpotRef, TourData, V2 } from '../data';
import { centroid, contains, effectiveThickness, perp, pointAt, segments, triangulate, wallDir, wallLength } from './geometry';
import { floorTexture, shadowTexture, TILE_M } from './textures';
import { COLORS, MOTION } from '../ui/tokens';

export const SLAB = 0.08;
export const FADED_OPACITY = 0.15;

export interface WallHandle {
  id: string; roomId: string; floorIndex: number;
  mesh: THREE.Mesh; material: THREE.MeshLambertMaterial;
  mid: THREE.Vector3; outward: THREE.Vector3; facade: boolean; target: number;
}
export interface SpotHandle { spot: SpotRef; group: THREE.Group; pulse: THREE.Mesh; hit: THREE.Mesh; floorIndex: number }
export interface RoomHandle { room: Room; group: THREE.Group; floorMesh: THREE.Mesh; center: THREE.Vector3 }

export class Dollhouse {
  readonly group = new THREE.Group();
  readonly walls: WallHandle[] = [];
  readonly spots: SpotHandle[] = [];
  readonly rooms = new Map<string, RoomHandle>();
  private shadow!: THREE.Mesh;
  private visibleFloor: number | null = null;
  private single: string | null = null;
  private lastCam = new THREE.Vector3(Infinity, 0, 0);

  constructor(readonly data: TourData) {
    this.group.name = 'dollhouse';
    for (const room of data.rooms) this.addRoom(room);
    for (const spot of data.spots) this.addSpot(spot);
    this.addContactShadow();
  }

  // ---------------------------------------------------------------- build
  private addRoom(room: Room) {
    const g = new THREE.Group();
    g.name = `room:${room.id}`;
    this.group.add(g);

    // Floor surface: CCW triangles in (x, z) face −Y, so emit them reversed to face +Y.
    const tris = triangulate(room.floor);
    const pos: number[] = [], uv: number[] = [];
    for (const [a, b, c] of tris) for (const i of [a, c, b]) {
      const p = room.floor[i]!;
      pos.push(p[0], room.floorY, p[1]);
      uv.push(p[0] / TILE_M, -p[1] / TILE_M);
    }
    const fg = new THREE.BufferGeometry();
    fg.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    fg.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    fg.computeVertexNormals();
    const floorMesh = new THREE.Mesh(fg, new THREE.MeshLambertMaterial({ map: floorTexture(room.material) }));
    floorMesh.name = `floor:${room.id}`;
    floorMesh.userData.roomId = room.id;
    g.add(floorMesh);

    // Slab edge so the model reads as a solid object.
    const sp: number[] = [];
    const n = room.floor.length, ccw = signed(room.floor) > 0;
    for (let i = 0; i < n; i++) {
      const a = room.floor[i]!, b = room.floor[(i + 1) % n]!;
      const [p, q] = ccw ? [b, a] : [a, b];
      const y0 = room.floorY - SLAB, y1 = room.floorY;
      sp.push(p[0], y0, p[1], q[0], y0, q[1], q[0], y1, q[1], p[0], y0, p[1], q[0], y1, q[1], p[0], y1, p[1]);
    }
    const sg = new THREE.BufferGeometry();
    sg.setAttribute('position', new THREE.Float32BufferAttribute(sp, 3));
    sg.computeVertexNormals();
    g.add(new THREE.Mesh(sg, new THREE.MeshLambertMaterial({ color: COLORS['line.strong'] })));

    // Walls: one mesh per wall so each can fade on its own.
    const c = centroid(room.floor);
    const wallColor = new THREE.Color(COLORS.wall), topColor = new THREE.Color(COLORS['wall.top']);
    for (const w of room.walls) {
      const len = wallLength(w);
      if (len < 1e-6) continue;
      const th = effectiveThickness(w), d = wallDir(w), nrm = perp(d);
      const ops = room.openings.filter((o) => o.wallId === w.id);
      const parts: THREE.BufferGeometry[] = [];
      for (const s of segments(w, ops)) {
        const u0 = s.u0 <= 1e-6 ? -th / 2 : s.u0, u1 = s.u1 >= len - 1e-6 ? len + th / 2 : s.u1;
        const box = new THREE.BoxGeometry(u1 - u0, s.y1 - s.y0, th);
        box.rotateY(Math.atan2(-d[1], d[0]));
        const m = pointAt(w, (u0 + u1) / 2);
        box.translate(m[0], (s.y0 + s.y1) / 2, m[1]);
        parts.push(box);
      }
      if (!parts.length) continue;
      const geo = mergeGeometries(parts.map((p) => p.toNonIndexed()));
      parts.forEach((p) => p.dispose());
      const normals = geo.getAttribute('normal');
      const colors = new Float32Array(normals.count * 3);
      for (let i = 0; i < normals.count; i++) (normals.getY(i) > 0.5 ? topColor : wallColor).toArray(colors, i * 3);
      geo.setAttribute('color', new THREE.BufferAttribute(colors, 3));
      const material = new THREE.MeshLambertMaterial({ vertexColors: true, transparent: true, opacity: 1 });
      const mesh = new THREE.Mesh(geo, material);
      mesh.name = `wall:${w.id}`;
      g.add(mesh);
      const side = (c[0] - w.start[0]) * nrm[0] + (c[1] - w.start[1]) * nrm[1] >= 0 ? 1 : -1;
      const out: V2 = [-nrm[0] * side, -nrm[1] * side];
      const mid2 = pointAt(w, len / 2);
      const probe: V2 = [mid2[0] + out[0] * (th / 2 + 0.2), mid2[1] + out[1] * (th / 2 + 0.2)];
      const facade = !this.data.rooms.some((r) => r.floorIndex === room.floorIndex && !r.exterior && contains(r.floor, probe));
      this.walls.push({
        id: w.id, roomId: room.id, floorIndex: room.floorIndex, mesh, material,
        mid: new THREE.Vector3(mid2[0], w.baseY + w.height / 2, mid2[1]), outward: new THREE.Vector3(out[0], 0, out[1]), facade, target: 1,
      });
    }

    // Objects: soft boxes with a baked contact shadow.
    const objMat = new THREE.MeshLambertMaterial({ color: COLORS.object });
    for (const o of room.objects) {
      const [sx, sy, sz] = o.size.map((v) => Math.max(Math.abs(v), 0.02)) as [number, number, number];
      const geo = new RoundedBoxGeometry(sx, sy, sz, 2, Math.min(0.05, sx / 2, sy / 2, sz / 2));
      const mesh = new THREE.Mesh(geo, objMat);
      mesh.position.set(o.center[0], o.center[1], o.center[2]);
      mesh.rotation.y = o.yaw;
      mesh.name = `object:${o.category}`;
      g.add(mesh);
      const sh = new THREE.Mesh(new THREE.PlaneGeometry(sx + 0.35, sz + 0.35),
        new THREE.MeshBasicMaterial({ map: shadowTexture(), transparent: true, depthWrite: false, opacity: 0.7 }));
      sh.rotation.set(-Math.PI / 2, 0, o.yaw);
      sh.position.set(o.center[0], room.floorY + 0.003, o.center[2]);
      g.add(sh);
    }
    const ctr = centroid(room.floor);
    this.rooms.set(room.id, { room, group: g, floorMesh, center: new THREE.Vector3(ctr[0], room.floorY, ctr[1]) });
  }

  private addSpot(spot: SpotRef) {
    const room = this.data.rooms.find((r) => r.id === spot.roomId)!;
    const g = new THREE.Group();
    g.name = `spot:${spot.id}`;
    g.position.set(spot.position[0], room.floorY + 0.012, spot.position[2]);
    const accent = new THREE.Color(COLORS.accent);
    const flat = (geo: THREE.BufferGeometry, opacity: number) => {
      const m = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: accent, transparent: true, opacity, depthWrite: false, toneMapped: false }));
      m.rotation.x = -Math.PI / 2;
      m.renderOrder = 2;
      return m;
    };
    g.add(flat(new THREE.CircleGeometry(0.3, 40), 0.18));
    g.add(flat(new THREE.RingGeometry(0.22, 0.3, 48), 0.95));
    g.add(flat(new THREE.CircleGeometry(0.1, 32), 1));
    const pulse = flat(new THREE.RingGeometry(0.28, 0.32, 48), 0.8);
    g.add(pulse);
    const hit = new THREE.Mesh(new THREE.CylinderGeometry(0.5, 0.5, 0.3, 16), new THREE.MeshBasicMaterial({ visible: false }));
    hit.position.y = 0.15;
    hit.userData.spotId = spot.id;
    g.add(hit);
    this.group.add(g);
    this.spots.push({ spot, group: g, pulse, hit, floorIndex: room.floorIndex });
  }

  private addContactShadow() {
    const { min, max } = this.data.bounds;
    const w = max[0] - min[0] + 4, d = max[2] - min[2] + 4;
    const minY = Math.min(...this.data.rooms.map((r) => r.floorY), 0);
    this.shadow = new THREE.Mesh(new THREE.PlaneGeometry(w, d),
      new THREE.MeshBasicMaterial({ map: shadowTexture(), transparent: true, depthWrite: false, opacity: 0.9 }));
    this.shadow.rotation.x = -Math.PI / 2;
    this.shadow.position.set((min[0] + max[0]) / 2, minY - SLAB - 0.01, (min[2] + max[2]) / 2);
    this.shadow.renderOrder = -1;
    this.group.add(this.shadow);
  }

  // ---------------------------------------------------------------- state
  /** Show floors up to `index` (null = all). */
  setVisibleFloor(index: number | null) { this.visibleFloor = index; this.applyVisibility(); }
  /** Show only one room (in-app room review); null restores the house. */
  setSingleRoom(id: string | null) { this.single = id; this.applyVisibility(); }

  private applyVisibility() {
    for (const [id, h] of this.rooms) {
      const floorOk = this.visibleFloor === null || h.room.floorIndex <= this.visibleFloor;
      h.group.visible = floorOk && (this.single === null || this.single === id);
    }
    for (const s of this.spots) s.group.visible = (this.visibleFloor === null || s.floorIndex <= this.visibleFloor) && (this.single === null || this.single === s.spot.roomId);
    this.shadow.visible = this.single === null;
  }

  /** Per frame: wall fade toward camera-facing facades (200 ms), spot pulse. */
  update(dtMs: number, camera: THREE.Camera, timeMs: number, fadeEnabled = true) {
    const cam = camera.position;
    if (cam.distanceToSquared(this.lastCam) > 1e-6) {
      this.lastCam.copy(cam);
      const v = new THREE.Vector3();
      for (const w of this.walls) {
        v.set(cam.x - w.mid.x, 0, cam.z - w.mid.z).normalize();
        const faces = w.facade && v.dot(w.outward) > 0.12 && cam.y > w.mid.y - 3;
        w.target = fadeEnabled && faces && this.single === null ? FADED_OPACITY : 1;
      }
    }
    const step = dtMs / MOTION.wallFadeMs * (1 - FADED_OPACITY);
    for (const w of this.walls) {
      const o = w.material.opacity;
      if (o === w.target) continue;
      const next = o < w.target ? Math.min(w.target, o + step) : Math.max(w.target, o - step);
      w.material.opacity = next;
      w.material.depthWrite = next > 0.99;
      w.mesh.renderOrder = next > 0.99 ? 0 : 1;
    }
    const phase = (timeMs % 1600) / 1600;
    for (const s of this.spots) {
      const k = 1 + phase * 0.9;
      s.pulse.scale.set(k, k, k);
      (s.pulse.material as THREE.MeshBasicMaterial).opacity = 0.8 * (1 - phase);
    }
  }

  /** Forces wall fades to their targets (tests, reduced motion). */
  settle(camera: THREE.Camera) {
    this.lastCam.set(Infinity, 0, 0);
    this.update(0, camera, 0);
    for (const w of this.walls) { w.material.opacity = w.target; w.material.depthWrite = w.target > 0.99; }
  }
}

function signed(p: V2[]) {
  let s = 0;
  for (let i = 0; i < p.length; i++) { const a = p[i]!, b = p[(i + 1) % p.length]!; s += a[0] * b[1] - b[0] * a[1]; }
  return s / 2;
}
