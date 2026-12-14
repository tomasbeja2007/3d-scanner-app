// Planta: an interactive light "paper" plan drawn from the same layout rules as Core's exports.
import type { Lang, TourData, V2 } from '../data';
import { floorsOf } from '../data';
import { AREA_SIZE_M, NAME_SIZE_M, planLayout, type PlanLayout } from './planLayout';
import { contains } from '../scene/geometry';
import { COLORS } from '../ui/tokens';
import { floorName, formatArea, roomName, t } from '../i18n/strings';

const NS = 'http://www.w3.org/2000/svg';
const f = (v: number) => (Math.round(v * 1000) / 1000).toString();
const path = (p: V2[]) => 'M' + p.map((q) => `${f(q[0])} ${f(q[1])}`).join(' L') + ' Z';
const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

function clearOfSpots(l: { position: V2; name: string; area: string; scale: number }, spots: V2[], room: V2[]): V2 {
  const w = Math.max([...l.name].length * NAME_SIZE_M * 0.6, [...l.area].length * AREA_SIZE_M * 0.62) * l.scale;
  const h = (NAME_SIZE_M + AREA_SIZE_M * 1.3) * l.scale;
  const hits = (p: V2) => spots.some((q) => Math.abs(q[0] - p[0]) < w / 2 + 0.25 && Math.abs(q[1] - p[1]) < h / 2 + 0.25);
  if (!hits(l.position)) return l.position;
  for (const q of spots) {
    if (!(Math.abs(q[0] - l.position[0]) < w / 2 + 0.25 && Math.abs(q[1] - l.position[1]) < h / 2 + 0.25)) continue;
    for (const dy of [-(h / 2 + 0.4), h / 2 + 0.4]) {
      const c: V2 = [l.position[0], q[1] + dy];
      const corners: V2[] = [[c[0] - w / 2, c[1] - h / 2], [c[0] + w / 2, c[1] + h / 2], [c[0] - w / 2, c[1] + h / 2], [c[0] + w / 2, c[1] - h / 2]];
      if (!hits(c) && corners.every((k) => contains(room, k))) return c;
    }
  }
  return l.position;
}

export interface PlanCallbacks { onSpot(id: string): void; onRoom(id: string): void }

/** Pure SVG markup for one floor (also used by the minimap and tests). */
export function planSVG(d: TourData, L: PlanLayout, lang: Lang, opts: { spots?: boolean; labels?: boolean; pad?: number } = {}): { svg: string; viewBox: [number, number, number, number] } {
  const pad = opts.pad ?? 0.9;
  const vb: [number, number, number, number] = [L.min[0] - pad, L.min[1] - pad, L.max[0] - L.min[0] + 2 * pad, L.max[1] - L.min[1] + 2 * pad + (opts.labels === false ? 0 : 0.6)];
  const ink = COLORS['plan.ink'], muted = COLORS['plan.muted'], fill = COLORS['plan.fill'], paper = COLORS['plan.paper'];
  let s = `<g class="p-rooms">`;
  for (const r of L.rooms) {
    s += `<path data-room="${esc(r.roomId)}" d="${path(r.polygon)}" fill="${r.exterior ? paper : fill}"${r.exterior ? ` stroke="${muted}" stroke-width="0.03" stroke-dasharray="0.15 0.12"` : ''}/>`;
  }
  s += `</g><g class="p-walls" fill="${ink}">`;
  for (const w of L.walls) s += `<path d="${path(w.polygon)}"/>`;
  s += `</g><g class="p-windows" stroke="${ink}" stroke-width="0.022">`;
  for (const w of L.windows) {
    s += `<path d="${path(w.outline)}" fill="${paper}"/>`;
    for (const [a, b] of [w.line1, w.line2]) s += `<line x1="${f(a[0])}" y1="${f(a[1])}" x2="${f(b[0])}" y2="${f(b[1])}"/>`;
  }
  s += `</g><g class="p-doors" stroke="${ink}" stroke-width="0.022" fill="none">`;
  for (const dr of L.doors) {
    const h = dr.hinge, a = dr.leafEnd, b = dr.closedEnd;
    const sweep = (a[0] - h[0]) * (b[1] - h[1]) - (a[1] - h[1]) * (b[0] - h[0]) > 0 ? 1 : 0;
    s += `<line x1="${f(h[0])}" y1="${f(h[1])}" x2="${f(a[0])}" y2="${f(a[1])}"/>`;
    s += `<path d="M${f(a[0])} ${f(a[1])} A${f(dr.radius)} ${f(dr.radius)} 0 0 ${sweep} ${f(b[0])} ${f(b[1])}" stroke-dasharray="0.08 0.06"/>`;
  }
  s += `</g>`;
  if (opts.labels !== false) {
    s += `<g class="p-labels" text-anchor="middle">`;
    const spotPts = opts.spots === false ? [] : d.spots.filter((sp) => d.rooms.find((r) => r.id === sp.roomId)?.floorIndex === L.floorIndex).map((sp) => [sp.position[0], sp.position[2]] as V2);
    for (const l0 of L.labels) {
      // Viewer only: the plan also shows 360° dots, so move a label clear of a dot it would cover
      // (Core's exported plans have no dots and keep the label where FloorPlanLayout put it).
      const l = { ...l0, position: clearOfSpots(l0, spotPts, d.rooms.find((r) => r.id === l0.roomId)?.floor ?? []) };
      const ns = NAME_SIZE_M * l.scale, as = AREA_SIZE_M * l.scale;
      // Text is drawn at 100× and scaled down: browsers drop sub-pixel font sizes in metre units.
      s += `<text transform="translate(${f(l.position[0])} ${f(l.position[1] - as * 0.15)}) scale(0.01)" font-size="${f(ns * 100)}" font-weight="600" fill="${ink}">${esc(l.name)}</text>`;
      s += `<text class="mono" transform="translate(${f(l.position[0])} ${f(l.position[1] + as * 1.15)}) scale(0.01)" font-size="${f(as * 100)}" fill="${muted}">${esc(l.area.replace(' m²', '\u00a0m²'))}</text>`;
    }
    s += `</g>`;
    // Scale bar: 1 m, under the drawing.
    const x0 = L.min[0], y0 = L.max[1] + 0.55;
    s += `<g class="p-scale" fill="${ink}"><rect x="${f(x0)}" y="${f(y0)}" width="0.5" height="0.06"/><rect x="${f(x0 + 0.5)}" y="${f(y0)}" width="0.5" height="0.06" fill="none" stroke="${ink}" stroke-width="0.012"/>`;
    s += `<text class="mono" transform="translate(${f(x0 + 1.12)} ${f(y0 + 0.07)}) scale(0.01)" font-size="15" fill="${muted}">1 m</text></g>`;
  }
  if (opts.spots !== false) {
    s += `<g class="p-spots">`;
    for (const sp of d.spots) {
      const room = d.rooms.find((r) => r.id === sp.roomId);
      if (!room || room.floorIndex !== L.floorIndex) continue;
      s += `<g class="spot" data-spot="${esc(sp.id)}" transform="translate(${f(sp.position[0])} ${f(sp.position[2])})" tabindex="0" role="button" aria-label="${esc(t(lang, 'spotIn', { room: roomName(room.name, d.lang, lang) }))}">`;
      s += `<circle r="0.42" fill="transparent"/><circle r="0.2" fill="${COLORS.accent}" stroke="${ink}" stroke-width="0.035"/><circle r="0.07" fill="${ink}"/></g>`;
    }
    s += `</g>`;
  }
  return { svg: s, viewBox: vb };
}

export class PlanView {
  readonly el = document.createElement('section');
  private sheet = document.createElement('div');
  private svg = document.createElementNS(NS, 'svg');
  private footer = document.createElement('div');
  private floors: number[];
  floor: number;
  private vb: [number, number, number, number] = [0, 0, 1, 1];
  private home: [number, number, number, number] = [0, 0, 1, 1];

  constructor(private data: TourData, private lang: Lang, private cb: PlanCallbacks) {
    this.el.className = 'plan';
    this.el.setAttribute('aria-label', t(lang, 'modePlan'));
    this.sheet.className = 'sheet';
    this.svg.setAttribute('role', 'img');
    this.svg.classList.add('plan-svg');
    this.footer.className = 'sheet-footer';
    this.sheet.append(this.svg, this.footer);
    this.el.append(this.sheet);
    this.floors = floorsOf(data);
    this.floor = this.floors[0] ?? 0;
    this.bind();
    this.render();
    new ResizeObserver(() => { this.sizeSheet(); this.applyViewBox(); }).observe(this.el);
  }

  setLang(lang: Lang) { this.lang = lang; this.el.setAttribute('aria-label', t(lang, 'modePlan')); this.render(); }
  setFloor(i: number) { this.floor = i; this.render(); }

  render() {
    const L = planLayout(this.data, this.floor, this.lang);
    const { svg, viewBox } = planSVG(this.data, L, this.lang);
    this.svg.innerHTML = svg;
    this.svg.setAttribute('aria-label', `${t(this.lang, 'modePlan')} · ${floorName(this.floor, this.lang)}`);
    this.home = viewBox;
    this.vb = [...viewBox];
    this.sizeSheet();
    this.applyViewBox();
    const fl = this.data.floors.find((x) => x.index === this.floor);
    const rooms = this.data.rooms.filter((r) => r.floorIndex === this.floor);
    const ext = rooms.filter((r) => r.exterior).reduce((a, r) => a + r.area, 0);
    const interior = fl?.area ?? rooms.filter((r) => !r.exterior).reduce((a, r) => a + r.area, 0);
    const chips = this.floors.length > 1
      ? `<div class="floor-chips" role="tablist">${this.floors.map((i) => `<button role="tab" class="chip${i === this.floor ? ' on' : ''}" data-floor="${i}" aria-selected="${i === this.floor}">${esc(floorName(i, this.lang))}</button>`).join('')}</div>`
      : '';
    this.footer.innerHTML = `${chips}<div class="totals"><span>${esc(t(this.lang, 'interiorArea'))} <b class="mono">${esc(formatArea(interior, this.lang, true))}</b></span>${ext > 0.05 ? `<span>${esc(t(this.lang, 'exteriorArea'))} <b class="mono">${esc(formatArea(ext, this.lang))}</b></span>` : ''}</div>`;
  }

  /** Sizes the paper sheet to the drawing's aspect so the plan fills it. */
  private sizeSheet() {
    const cs = getComputedStyle(this.el);
    const w = this.el.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight);
    const h = this.el.clientHeight - parseFloat(cs.paddingTop) - parseFloat(cs.paddingBottom);
    if (w < 10 || h < 10) return;
    const footer = this.footer.offsetHeight || 52;
    const aspect = this.home[2] / this.home[3];
    const sw = Math.min(w, Math.max((h - footer) * aspect, Math.min(w, 520)));
    this.sheet.style.width = `${Math.round(sw)}px`;
    this.sheet.style.height = `${Math.round(Math.min(h, sw / aspect + footer))}px`;
  }

  /** Fits the plan's viewBox to the sheet's aspect, keeping the current centre and zoom. */
  private applyViewBox() {
    const r = this.svg.getBoundingClientRect();
    if (r.width < 2 || r.height < 2) { this.svg.setAttribute('viewBox', this.vb.join(' ')); return; }
    const aspect = r.width / r.height;
    let [x, y, w, h] = this.vb;
    const cx = x + w / 2, cy = y + h / 2;
    if (w / h < aspect) w = h * aspect; else h = w / aspect;
    this.vb = [cx - w / 2, cy - h / 2, w, h];
    this.svg.setAttribute('viewBox', this.vb.map(f).join(' '));
  }

  reset() { this.vb = [...this.home]; this.applyViewBox(); }
  zoom(factor: number, cx?: number, cy?: number) {
    const [x, y, w, h] = this.vb;
    const maxW = this.home[2] * 2.5, minW = 2;
    const nw = Math.min(maxW, Math.max(minW, w * factor)), k = nw / w;
    const px = cx ?? x + w / 2, py = cy ?? y + h / 2;
    this.vb = [px - (px - x) * k, py - (py - y) * k, w * k, h * k];
    this.svg.setAttribute('viewBox', this.vb.map(f).join(' '));
  }
  private toPlan(clientX: number, clientY: number): [number, number] {
    const r = this.svg.getBoundingClientRect();
    const [x, y, w, h] = this.vb;
    return [x + ((clientX - r.left) / r.width) * w, y + ((clientY - r.top) / r.height) * h];
  }

  private bind() {
    const pts = new Map<number, { x: number; y: number }>();
    let pinch = 0, moved = 0;
    let downTarget: Element | null = null;
    this.svg.addEventListener('pointerdown', (e) => {
      pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
      moved = 0;
      // Remember what was pressed: with pointer capture, pointerup targets the svg itself.
      downTarget = e.target as Element;
      this.svg.setPointerCapture(e.pointerId);
    });
    this.svg.addEventListener('pointermove', (e) => {
      const p = pts.get(e.pointerId);
      if (!p) return;
      const r = this.svg.getBoundingClientRect();
      if (pts.size === 2) {
        pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
        const [a, b] = [...pts.values()];
        const d = Math.hypot(a!.x - b!.x, a!.y - b!.y);
        if (pinch) { const c = this.toPlan((a!.x + b!.x) / 2, (a!.y + b!.y) / 2); this.zoom(pinch / d, c[0], c[1]); }
        pinch = d;
        moved += 10;
        return;
      }
      const dx = e.clientX - p.x, dy = e.clientY - p.y;
      moved += Math.abs(dx) + Math.abs(dy);
      pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
      this.vb[0] -= (dx / r.width) * this.vb[2];
      this.vb[1] -= (dy / r.height) * this.vb[3];
      this.svg.setAttribute('viewBox', this.vb.map(f).join(' '));
    });
    const up = (e: PointerEvent) => {
      pts.delete(e.pointerId);
      if (pts.size < 2) pinch = 0;
      if (moved < 6 && downTarget) this.click(downTarget);
      downTarget = null;
    };
    this.svg.addEventListener('pointerup', up);
    this.svg.addEventListener('pointercancel', (e) => pts.delete(e.pointerId));
    this.svg.addEventListener('wheel', (e) => { e.preventDefault(); const c = this.toPlan(e.clientX, e.clientY); this.zoom(Math.exp(e.deltaY * 0.0015), c[0], c[1]); }, { passive: false });
    this.svg.addEventListener('dblclick', () => this.reset());
    this.svg.addEventListener('keydown', (e) => {
      const spot = (e.target as Element).closest?.('[data-spot]');
      if (spot && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); this.cb.onSpot(spot.getAttribute('data-spot')!); }
    });
    this.footer.addEventListener('click', (e) => {
      const b = (e.target as Element).closest('[data-floor]');
      if (b) this.setFloor(Number(b.getAttribute('data-floor')));
    });
  }

  private click(target: Element) {
    const spot = target.closest?.('[data-spot]');
    if (spot) { this.cb.onSpot(spot.getAttribute('data-spot')!); return; }
    const room = target.closest?.('[data-room]');
    if (room) this.cb.onRoom(room.getAttribute('data-room')!);
  }

  highlight(roomId: string | null) {
    this.svg.querySelectorAll('[data-room]').forEach((p) => p.classList.toggle('hl', p.getAttribute('data-room') === roomId));
  }
}
