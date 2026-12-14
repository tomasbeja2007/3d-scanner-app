// Port of HomeScanCore FloorPlanLayout.make (plan metres, world x/z). Kept rule-for-rule identical so
// tests/unit/crosscheck.test.ts can compare it against the Core-generated plan.svg in the fixture.
import type { Lang, Room, TourData, V2 } from '../data';
import { clampedOpenings, centroid, contains, effectiveThickness, floorGaps, perp, pointAt, wallDir, wallLength } from '../scene/geometry';
import { formatArea, roomName } from '../i18n/strings';

export interface WallPiece { wallId: string; polygon: V2[] }
export interface WindowSymbol { outline: V2[]; line1: [V2, V2]; line2: [V2, V2] }
export interface DoorSymbol { hinge: V2; leafEnd: V2; closedEnd: V2; radius: number }
export interface PlanLabel { roomId: string; position: V2; name: string; area: string; scale: number; exterior: boolean }
export interface PlanLayout {
  floorIndex: number;
  rooms: { roomId: string; polygon: V2[]; exterior: boolean }[];
  walls: WallPiece[]; windows: WindowSymbol[]; doors: DoorSymbol[]; labels: PlanLabel[];
  min: V2; max: V2;
  // Core page placement (A4 mm) — only used by the cross-check.
  pageW: number; pageH: number; scaleDenominator: number; origin: V2;
}

export const NAME_SIZE_M = 0.24;
export const AREA_SIZE_M = 0.18;
const MARGIN_MM = 14, TITLE_MM = 30;

const add = (a: V2, b: V2): V2 => [a[0] + b[0], a[1] + b[1]];
const sub = (a: V2, b: V2): V2 => [a[0] - b[0], a[1] - b[1]];
const mul = (a: V2, k: number): V2 => [a[0] * k, a[1] * k];
const dot = (a: V2, b: V2) => a[0] * b[0] + a[1] * b[1];
const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), hi);
function bounds(p: V2[]): [V2, V2] {
  let lo: V2 = [Infinity, Infinity], hi: V2 = [-Infinity, -Infinity];
  for (const q of p) { lo = [Math.min(lo[0], q[0]), Math.min(lo[1], q[1])]; hi = [Math.max(hi[0], q[0]), Math.max(hi[1], q[1])]; }
  return [lo, hi];
}

/** Rooms on a floor in Core order (TourData keeps Core's room order). */
export const roomsOnFloor = (d: TourData, floor: number): Room[] => d.rooms.filter((r) => r.floorIndex === floor);

export function planLayout(d: TourData, floorIndex: number, lang: Lang): PlanLayout {
  const rooms = roomsOnFloor(d, floorIndex);
  const L: PlanLayout = { floorIndex, rooms: [], walls: [], windows: [], doors: [], labels: [], min: [0, 0], max: [0, 0], pageW: 297, pageH: 210, scaleDenominator: 100, origin: [0, 0] };
  const pts: V2[] = [];
  for (const r of rooms) {
    L.rooms.push({ roomId: r.id, polygon: r.floor, exterior: r.exterior });
    pts.push(...r.floor);
    const c = centroid(r.floor);
    for (const w of r.walls) {
      const len = wallLength(w);
      if (len <= 1e-6) continue;
      const n = perp(wallDir(w));
      const th = effectiveThickness(w);
      pts.push(add(w.start, mul(n, th / 2)), sub(w.end, mul(n, th / 2)));
      const ops = r.openings.filter((o) => o.wallId === w.id);
      const gaps = floorGaps(w, ops).sort((a, b) => a.u0 - b.u0);
      let u = -th / 2;
      for (const g of gaps) {
        if (g.u0 - u > 1e-4) L.walls.push({ wallId: w.id, polygon: rect(w, u, g.u0, th) });
        u = Math.max(u, g.u1);
      }
      if (len + th / 2 - u > 1e-4) L.walls.push({ wallId: w.id, polygon: rect(w, u, len + th / 2, th) });
      const side = dot(sub(c, w.start), n) >= 0 ? 1 : -1;
      for (const o of clampedOpenings(w, ops)) {
        if (o.kind === 'window') {
          const a = pointAt(w, o.u0), b = pointAt(w, o.u1);
          const k = th / 6;
          L.windows.push({
            outline: [add(a, mul(n, th / 2)), add(b, mul(n, th / 2)), sub(b, mul(n, th / 2)), sub(a, mul(n, th / 2))],
            line1: [add(a, mul(n, k)), add(b, mul(n, k))], line2: [sub(a, mul(n, k)), sub(b, mul(n, k))],
          });
        }
        if (o.kind === 'door') {
          const width = o.u1 - o.u0;
          const hinge = add(pointAt(w, o.u0), mul(n, side * th / 2));
          const closed = add(pointAt(w, o.u1), mul(n, side * th / 2));
          L.doors.push({ hinge, leafEnd: add(hinge, mul(n, side * width)), closedEnd: closed, radius: width });
        }
      }
    }
  }
  const [lo, hi] = bounds(pts.length ? pts : [[0, 0]]);
  L.min = lo; L.max = hi;

  type Box = [V2, V2];
  const placed: Box[] = L.doors.map((dr) => bounds([dr.hinge, dr.leafEnd, dr.closedEnd, add(dr.hinge, add(sub(dr.leafEnd, dr.hinge), sub(dr.closedEnd, dr.hinge)))]));
  for (const r of rooms) {
    const name = roomName(r.name, d.lang, lang);
    const area = formatArea(r.area, lang).replace('\u00a0', ' ');
    const [rlo, rhi] = bounds(r.floor);
    const roomW = rhi[0] - rlo[0], roomH = rhi[1] - rlo[1];
    const textW = Math.max([...name].length * NAME_SIZE_M * 0.6, [...area].length * AREA_SIZE_M * 0.62) + 0.2;
    const textH = NAME_SIZE_M + AREA_SIZE_M * 1.3;
    const scale = clamp(Math.min((roomW * 0.9) / Math.max(textW, 1e-6), (roomH * 0.9) / textH, 1), 0.55, 1);
    const ideal = r.label;
    const box = (p: V2): Box => { const hw = (textW * scale) / 2, hh = (textH * scale) / 2; return [[p[0] - hw, p[1] - hh], [p[0] + hw, p[1] + hh]]; };
    const overlaps = (b: Box) => placed.some((q) => b[0][0] < q[1][0] && b[1][0] > q[0][0] && b[0][1] < q[1][1] && b[1][1] > q[0][1]);
    const fits = (p: V2) => { const b = box(p); return ([b[0], b[1], [b[0][0], b[1][1]], [b[1][0], b[0][1]]] as V2[]).every((q) => contains(r.floor, q)); };
    let pos = ideal;
    if (overlaps(box(ideal)) || !fits(ideal)) {
      let best: [V2, number] | null = null;
      for (let i = -25; i <= 25; i++) for (let j = -25; j <= 25; j++) {
        const cc: V2 = [ideal[0] + i * 0.1, ideal[1] + j * 0.1];
        const dd = Math.hypot(cc[0] - ideal[0], cc[1] - ideal[1]);
        if (best && dd >= best[1]) continue;
        if (fits(cc) && !overlaps(box(cc))) best = [cc, dd];
      }
      if (best) pos = best[0];
    }
    placed.push(box(pos));
    L.labels.push({ roomId: r.id, position: pos, name, area, scale, exterior: r.exterior });
  }

  // Page placement, identical to Core (A4, largest standard scale that fits).
  const wM = Math.max(hi[0] - lo[0], 0.5), hM = Math.max(hi[1] - lo[1], 0.5);
  L.pageW = wM >= hM ? 297 : 210; L.pageH = wM >= hM ? 210 : 297;
  const availW = L.pageW - 2 * MARGIN_MM, availH = L.pageH - 2 * MARGIN_MM - TITLE_MM;
  const scales = [20, 25, 50, 75, 100, 125, 150, 200, 250, 300, 400, 500];
  L.scaleDenominator = scales.find((s) => (wM * 1000) / s <= availW && (hM * 1000) / s <= availH) ?? 500;
  const k = 1000 / L.scaleDenominator;
  L.origin = [MARGIN_MM + (availW - wM * k) / 2, MARGIN_MM + (availH - hM * k) / 2];
  return L;
}

export function pagePoint(L: PlanLayout, p: V2): V2 {
  const k = 1000 / L.scaleDenominator;
  return [L.origin[0] + (p[0] - L.min[0]) * k, L.origin[1] + (p[1] - L.min[1]) * k];
}

function rect(w: Parameters<typeof wallLength>[0], u0: number, u1: number, th: number): V2[] {
  const n = perp(wallDir(w));
  const a = pointAt(w, u0), b = pointAt(w, u1);
  return [add(a, mul(n, th / 2)), add(b, mul(n, th / 2)), sub(b, mul(n, th / 2)), sub(a, mul(n, th / 2))];
}
