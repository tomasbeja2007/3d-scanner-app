// Pure geometry shared by the dollhouse, the plan and the tests. Mirrors HomeScanCore exactly
// (WallSegmenter, PolygonMath) — the unit tests cross-check against the Core CLI output.
import type { Opening, OpeningKind, V2, Wall } from '../data';

export interface WallSegment { wallId: string; u0: number; u1: number; y0: number; y1: number }
export interface ClampedOpening { openingId: string; wallId: string; kind: OpeningKind; u0: number; u1: number; y0: number; y1: number }

const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), hi);
export const wallLength = (w: Wall) => Math.hypot(w.end[0] - w.start[0], w.end[1] - w.start[1]);
export function wallDir(w: Wall): V2 {
  const l = wallLength(w);
  return l > 1e-12 ? [(w.end[0] - w.start[0]) / l, (w.end[1] - w.start[1]) / l] : [0, 0];
}
/** Left-hand perpendicular, same as Core's Vec2.perp. */
export const perp = (v: V2): V2 => [-v[1], v[0]];
export const effectiveThickness = (w: Wall) => (w.thickness > 0.001 ? w.thickness : 0.12);
export function pointAt(w: Wall, u: number): V2 {
  const d = wallDir(w);
  return [w.start[0] + d[0] * u, w.start[1] + d[1] * u];
}

export function clampedOpenings(wall: Wall, openings: Opening[]): ClampedOpening[] {
  const len = wallLength(wall);
  if (len <= 1e-6) return [];
  const out: ClampedOpening[] = [];
  for (const o of openings) {
    const w = Math.min(Math.max(o.width, 0), len);
    if (w <= 1e-4) continue;
    const c = clamp(o.offset, w / 2, len - w / 2);
    const y0 = wall.baseY + clamp(o.sill, 0, wall.height);
    const y1 = Math.min(wall.baseY + wall.height, y0 + Math.max(o.height, 0));
    if (y1 - y0 <= 1e-4) continue;
    out.push({ openingId: o.id, wallId: wall.id, kind: o.kind, u0: c - w / 2, u1: c + w / 2, y0, y1 });
  }
  return out;
}

export function segments(wall: Wall, openings: Opening[]): WallSegment[] {
  const len = wallLength(wall);
  if (len <= 1e-6 || wall.height <= 1e-6) return [];
  const ops = clampedOpenings(wall, openings);
  const base = wall.baseY, top = wall.baseY + wall.height;
  if (!ops.length) return [{ wallId: wall.id, u0: 0, u1: len, y0: base, y1: top }];
  const xs = [...new Set([0, len, ...ops.flatMap((o) => [o.u0, o.u1])])].sort((a, b) => a - b);
  const out: WallSegment[] = [];
  for (let i = 0; i < xs.length - 1; i++) {
    const a = xs[i]!, b = xs[i + 1]!;
    if (b - a <= 1e-6) continue;
    const mid = (a + b) / 2;
    const holes = ops.filter((o) => o.u0 <= mid && o.u1 >= mid).map((o) => [o.y0, o.y1] as [number, number]).sort((p, q) => p[0] - q[0]);
    const merged: [number, number][] = [];
    for (const h of holes) {
      const last = merged[merged.length - 1];
      if (last && h[0] <= last[1] + 1e-6) last[1] = Math.max(last[1], h[1]);
      else merged.push([...h]);
    }
    let y = base;
    for (const [h0, h1] of merged) {
      if (h0 - y > 1e-6) out.push({ wallId: wall.id, u0: a, u1: b, y0: y, y1: h0 });
      y = Math.max(y, h1);
    }
    if (top - y > 1e-6) out.push({ wallId: wall.id, u0: a, u1: b, y0: y, y1: top });
  }
  return mergeAdjacent(out);
}

function mergeAdjacent(s: WallSegment[]): WallSegment[] {
  const out: WallSegment[] = [];
  const sorted = [...s].sort((p, q) => p.y0 - q.y0 || p.u0 - q.u0);
  for (const seg of sorted) {
    let idx = -1;
    for (let i = out.length - 1; i >= 0; i--) {
      const o = out[i]!;
      if (Math.abs(o.y0 - seg.y0) < 1e-6 && Math.abs(o.y1 - seg.y1) < 1e-6 && Math.abs(o.u1 - seg.u0) < 1e-6) { idx = i; break; }
    }
    if (idx >= 0) out[idx]!.u1 = seg.u1;
    else out.push({ ...seg });
  }
  return out.sort((p, q) => p.u0 - q.u0 || p.y0 - q.y0);
}

/** Doors and floor-level openings (gaps in 2D plans). */
export const floorGaps = (wall: Wall, openings: Opening[]) =>
  clampedOpenings(wall, openings).filter((o) => o.kind !== 'window' && o.y0 - wall.baseY < 0.3);

// ---- polygons ----
export function signedArea(p: V2[]): number {
  if (p.length < 3) return 0;
  let s = 0;
  for (let i = 0; i < p.length; i++) { const a = p[i]!, b = p[(i + 1) % p.length]!; s += a[0] * b[1] - b[0] * a[1]; }
  return s / 2;
}
export const area = (p: V2[]) => Math.abs(signedArea(p));

export function centroid(p: V2[]): V2 {
  const a = signedArea(p);
  if (Math.abs(a) < 1e-9) { const n = Math.max(p.length, 1); return [p.reduce((s, q) => s + q[0], 0) / n, p.reduce((s, q) => s + q[1], 0) / n]; }
  let cx = 0, cy = 0;
  for (let i = 0; i < p.length; i++) {
    const q = p[i]!, r = p[(i + 1) % p.length]!, f = q[0] * r[1] - r[0] * q[1];
    cx += (q[0] + r[0]) * f; cy += (q[1] + r[1]) * f;
  }
  return [cx / (6 * a), cy / (6 * a)];
}

export function contains(p: V2[], q: V2): boolean {
  let inside = false;
  for (let i = 0, j = p.length - 1; i < p.length; j = i++) {
    const a = p[i]!, b = p[j]!;
    if ((a[1] > q[1]) !== (b[1] > q[1]) && q[0] < ((b[0] - a[0]) * (q[1] - a[1])) / (b[1] - a[1]) + a[0]) inside = !inside;
  }
  return inside;
}

const cross = (a: V2, b: V2, c: V2) => (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0]);
function inTri(q: V2, a: V2, b: V2, c: V2) {
  const d1 = (b[0] - a[0]) * (q[1] - a[1]) - (b[1] - a[1]) * (q[0] - a[0]);
  const d2 = (c[0] - b[0]) * (q[1] - b[1]) - (c[1] - b[1]) * (q[0] - b[0]);
  const d3 = (a[0] - c[0]) * (q[1] - c[1]) - (a[1] - c[1]) * (q[0] - c[0]);
  const neg = d1 < -1e-12 || d2 < -1e-12 || d3 < -1e-12, pos = d1 > 1e-12 || d2 > 1e-12 || d3 > 1e-12;
  return !(neg && pos);
}

/** Ear clipping; triangles are counter-clockwise in (x, z). */
export function triangulate(p: V2[]): [number, number, number][] {
  const n = p.length;
  if (n < 3) return [];
  let idx = signedArea(p) >= 0 ? [...Array(n).keys()] : [...Array(n).keys()].reverse();
  const tris: [number, number, number][] = [];
  let guard = 0;
  while (idx.length > 3 && guard++ < n * n) {
    let clipped = false;
    for (let i = 0; i < idx.length; i++) {
      const i0 = idx[(i + idx.length - 1) % idx.length]!, i1 = idx[i]!, i2 = idx[(i + 1) % idx.length]!;
      const a = p[i0]!, b = p[i1]!, c = p[i2]!;
      if (cross(a, b, c) <= 1e-12) continue;
      if (idx.some((j) => j !== i0 && j !== i1 && j !== i2 && inTri(p[j]!, a, b, c))) continue;
      tris.push([i0, i1, i2]);
      idx = idx.filter((_, k) => k !== i);
      clipped = true;
      break;
    }
    if (!clipped) idx = idx.slice(1);
  }
  if (idx.length === 3) {
    const [a, b, c] = idx as [number, number, number];
    if (Math.abs(cross(p[a]!, p[b]!, p[c]!)) > 1e-12) tris.push([a, b, c]);
  }
  return tris;
}
