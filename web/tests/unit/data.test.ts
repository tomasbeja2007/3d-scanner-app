import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { escapeForScript, parseTourData, TourDataError, panoURL } from '../../src/data';
import { area, centroid, contains, segments, signedArea, triangulate } from '../../src/scene/geometry';
import type { V2, Wall } from '../../src/data';

const fixture = JSON.parse(readFileSync(resolve(import.meta.dirname, '../../../shared/fixtures/demo-t2/tour-data.json'), 'utf8'));

describe('tour data parsing', () => {
  it('accepts the demo fixture', () => {
    const d = parseTourData(fixture);
    expect(d.rooms.length).toBe(7);
    expect(d.spots.length).toBe(4);
    expect(d.project.tipologia).toBe('T2');
  });
  it('rejects other schema versions with a readable error', () => {
    expect(() => parseTourData({ ...fixture, schemaVersion: 2 })).toThrow(TourDataError);
    expect(() => parseTourData(null)).toThrow(/not an object/);
  });
  it('rejects broken rooms and dangling spots', () => {
    const bad = structuredClone(fixture);
    bad.rooms[0].floor = [[0, 0], [1]];
    expect(() => parseTourData(bad)).toThrow(/rooms\[0\]\.floor/);
    const dangling = structuredClone(fixture);
    dangling.spots[0].roomId = 'nope';
    expect(() => parseTourData(dangling)).toThrow(/not found/);
  });
  it('accepts a house with no spots and no contact', () => {
    const d = parseTourData({ ...fixture, spots: [], contact: undefined });
    expect(d.spots).toEqual([]);
  });
  it('resolves pano URLs', () => {
    const s = { ...fixture.spots[0] };
    expect(panoURL(s, 'fixture/')).toBe('fixture/panos/spot-sala.jpg');
    expect(panoURL({ ...s, pano: 'data:image/jpeg;base64,AAAA' }, 'x/')).toBe('data:image/jpeg;base64,AAAA');
  });
});

describe('script-safe JSON (same rules as Core TourData.scriptSafeJSON)', () => {
  it('cannot close the script element or open a comment', () => {
    const json = JSON.stringify({ title: '</script><script>alert(1)</script> <!-- x \u2028 \u2029' });
    const out = escapeForScript(json);
    expect(out).not.toMatch(/<\/script/i);
    expect(out).not.toContain('<!--');
    expect(out).not.toMatch(/[\u2028\u2029]/);
    expect(JSON.parse(out)).toEqual(JSON.parse(json));
  });
});

describe('polygon helpers', () => {
  const L: V2[] = [[0, 0], [4, 0], [4, 2], [2, 2], [2, 4], [0, 4]];
  it('computes area and orientation', () => {
    expect(area(L)).toBeCloseTo(12);
    expect(signedArea([...L].reverse())).toBeCloseTo(-12);
  });
  it('triangulates concave rooms in either winding', () => {
    for (const poly of [L, [...L].reverse()]) {
      const tris = triangulate(poly);
      expect(tris.length).toBe(poly.length - 2);
      const sum = tris.reduce((a, [i, j, k]) => a + area([poly[i]!, poly[j]!, poly[k]!]), 0);
      expect(sum).toBeCloseTo(12);
    }
  });
  it('handles degenerate input', () => {
    expect(triangulate([[0, 0], [1, 1]])).toEqual([]);
    expect(area([])).toBe(0);
    expect(centroid([[1, 1]])).toEqual([1, 1]);
  });
  it('point in polygon', () => {
    expect(contains(L, [1, 3])).toBe(true);
    expect(contains(L, [3, 3])).toBe(false);
  });
});

describe('wall segmentation edge cases', () => {
  const wall: Wall = { id: 'w', start: [0, 0], end: [4, 0], baseY: 0, height: 2.6, thickness: 0.12 };
  it('returns the whole wall without openings', () => {
    expect(segments(wall, [])).toEqual([{ wallId: 'w', u0: 0, u1: 4, y0: 0, y1: 2.6 }]);
  });
  it('clamps an opening that sticks out of the wall', () => {
    const s = segments(wall, [{ id: 'o', wallId: 'w', kind: 'door', offset: 3.9, width: 0.9, sill: 0, height: 2.1 }]);
    expect(s.find((x) => x.y0 === 0)!.u1).toBeCloseTo(3.1);
  });
  it('merges overlapping openings', () => {
    const s = segments(wall, [
      { id: 'a', wallId: 'w', kind: 'window', offset: 1.5, width: 1, sill: 0.9, height: 1.2 },
      { id: 'b', wallId: 'w', kind: 'window', offset: 2.2, width: 1, sill: 0.9, height: 1.2 },
    ]);
    const below = s.filter((x) => x.y0 === 0 && x.y1 === 0.9);
    expect(below.length).toBe(1);
    expect(below[0]!.u0).toBeCloseTo(1);
    expect(below[0]!.u1).toBeCloseTo(2.7);
  });
  it('ignores zero-length walls', () => {
    expect(segments({ ...wall, end: [0, 0] }, [])).toEqual([]);
  });
});
