// Cross-checks the viewer's geometry against HomeScanCore outputs in the fixture
// (core-segments.json and core-plan.svg are written by `homescan-core-cli all`).
import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { parseTourData } from '../../src/data';
import { clampedOpenings, segments } from '../../src/scene/geometry';
import { pagePoint, planLayout } from '../../src/modes/planLayout';

const fx = resolve(import.meta.dirname, '../../../shared/fixtures/demo-t2');
const data = parseTourData(JSON.parse(readFileSync(resolve(fx, 'tour-data.json'), 'utf8')));
const core = JSON.parse(readFileSync(resolve(fx, 'core-segments.json'), 'utf8')) as {
  wallId: string; roomId: string;
  segments: { u0: number; u1: number; y0: number; y1: number }[];
  openings: { openingId: string; kind: string; u0: number; u1: number; y0: number; y1: number }[];
}[];
const svg = readFileSync(resolve(fx, 'core-plan.svg'), 'utf8');

const r2 = (v: number) => Math.round(v * 1e6) / 1e6;
const fmt = (v: number) => { const r = Math.round(v * 100) / 100; return Number.isInteger(r) ? String(r) : String(r); };
const svgPath = (pts: [number, number][]) => 'M' + pts.map((p) => `${fmt(p[0])} ${fmt(p[1])}`).join(' L') + ' Z';
const group = (id: string) => svg.split(`<g id="${id}"`)[1]!.split('</g>')[0]!;

describe('wall segmentation matches HomeScanCore WallSegmenter', () => {
  it('has the same walls', () => {
    const ids = data.rooms.flatMap((r) => r.walls.map((w) => w.id));
    expect(ids.sort()).toEqual(core.map((c) => c.wallId).sort());
  });
  for (const c of core) {
    it(`segments of ${c.wallId}`, () => {
      const room = data.rooms.find((r) => r.id === c.roomId)!;
      const wall = room.walls.find((w) => w.id === c.wallId)!;
      const ops = room.openings.filter((o) => o.wallId === wall.id);
      const mine = segments(wall, ops).map((s) => [s.u0, s.u1, s.y0, s.y1].map(r2));
      expect(mine).toEqual(c.segments.map((s) => [s.u0, s.u1, s.y0, s.y1].map(r2)));
      const myOps = clampedOpenings(wall, ops).map((o) => [o.openingId, o.kind, ...[o.u0, o.u1, o.y0, o.y1].map(r2)]);
      expect(myOps).toEqual(c.openings.map((o) => [o.openingId, o.kind, ...[o.u0, o.u1, o.y0, o.y1].map(r2)]));
    });
  }
});

describe('floor plan layout matches HomeScanCore FloorPlanLayout (via plan.svg)', () => {
  const L = planLayout(data, 0, 'pt');
  it('uses the same page and scale', () => {
    expect(svg).toContain(`viewBox="0 0 ${L.pageW} ${L.pageH}"`);
    expect(svg).toContain(`1:${L.scaleDenominator} (A4)`);
  });
  it('draws the same room fills', () => {
    for (const r of L.rooms) expect(group('rooms')).toContain(svgPath(r.polygon.map((p) => pagePoint(L, p))));
  });
  it('draws the same wall pieces', () => {
    const count = (group('walls').match(/<path /g) ?? []).length;
    expect(L.walls.length).toBe(count);
    for (const w of L.walls) expect(group('walls')).toContain(svgPath(w.polygon.map((p) => pagePoint(L, p))));
  });
  it('draws the same windows and doors', () => {
    expect(L.windows.length).toBe((group('windows').match(/<path /g) ?? []).length);
    expect(L.doors.length).toBe((group('doors').match(/<path /g) ?? []).length);
    for (const w of L.windows) expect(group('windows')).toContain(svgPath(w.outline.map((p) => pagePoint(L, p))));
    for (const d of L.doors) { const h = pagePoint(L, d.hinge), a = pagePoint(L, d.leafEnd); expect(group('doors')).toContain(`<line x1="${fmt(h[0])}" y1="${fmt(h[1])}" x2="${fmt(a[0])}" y2="${fmt(a[1])}"/>`); }
  });
  it('places labels at the same points', () => {
    const k = 1000 / L.scaleDenominator;
    for (const l of L.labels) {
      const p = pagePoint(L, l.position);
      const ns = 0.24 * k * l.scale;
      expect(group('labels')).toContain(`<text x="${fmt(p[0])}" y="${fmt(p[1] - 0.18 * k * l.scale * 0.15)}" font-size="${fmt(ns)}" font-weight="600" fill="#16181A">${l.name}</text>`);
      expect(group('labels')).toContain(`>${l.area}</text>`);
    }
  });
});
