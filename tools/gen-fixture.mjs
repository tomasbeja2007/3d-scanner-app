#!/usr/bin/env node
// Generates shared/fixtures/demo-t2/: a believable Portuguese T2 (~74 m² área útil + varanda),
// geometry.json in Core's ProjectGeometry format, 4 raycast panoramas, the calibration pano,
// then (if a Swift toolchain is present) tour-data.json via homescan-core-cli and demo.usdz via usd-core.
//
// Authoring is in *plan* coordinates (x right, y up = north). World: x = plan.x, z = -plan.y (COORDINATES.md).
// Usage: node tools/gen-fixture.mjs [--size 4096] [--skip-panos]
import { writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';
import { copyFileSync } from 'node:fs';
import jpeg from 'jpeg-js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'shared/fixtures/demo-t2');
const argSize = process.argv.indexOf('--size');
const PANO_W = argSize > 0 ? Number(process.argv[argSize + 1]) : 4096;
const PANO_H = PANO_W / 2;
const skipPanos = process.argv.includes('--skip-panos');
mkdirSync(join(outDir, 'panos'), { recursive: true });

const r3 = (n) => Math.round(n * 1000) / 1000;
const P = ([x, y]) => [r3(x), r3(-y)]; // plan → world (x, z)
const H = 2.6;

// ------------------------------------------------------------------ rooms
const rooms = [
  { id: 'sala', name: 'Sala', kind: 'livingRoom', material: 'wood',
    floor: [[0, 0], [5.6, 0], [5.6, 3.38], [2.48, 3.38], [2.48, 4.6], [0, 4.6]] },
  { id: 'cozinha', name: 'Cozinha', kind: 'kitchen', material: 'tile',
    floor: [[5.72, 0], [9.4, 0], [9.4, 3.38], [5.72, 3.38]] },
  { id: 'hall', name: 'Hall', kind: 'hall', material: 'wood',
    floor: [[2.6, 3.5], [9.4, 3.5], [9.4, 5.78], [7.12, 5.78], [7.12, 4.6], [2.6, 4.6]] },
  { id: 'quarto', name: 'Quarto', kind: 'bedroom', material: 'laminate',
    floor: [[0, 4.72], [3.8, 4.72], [3.8, 8.2], [0, 8.2]] },
  { id: 'quarto-2', name: 'Quarto 2', kind: 'bedroom', material: 'laminate',
    floor: [[3.92, 4.72], [7.0, 4.72], [7.0, 8.2], [3.92, 8.2]] },
  { id: 'casa-de-banho', name: 'Casa de banho', kind: 'bathroom', material: 'tile',
    floor: [[7.12, 5.9], [9.4, 5.9], [9.4, 8.2], [7.12, 8.2]] },
  { id: 'varanda', name: 'Varanda', kind: 'balcony', material: 'microcement',
    floor: [[0.6, -1.65], [4.8, -1.65], [4.8, -0.2], [0.6, -0.2]] },
];

// ------------------------------------------------------------------ walls: [owner, id, start, end, thickness, height, openings]
// Opening: [kind, offsetFromStartToCentre, width, sill, height]
const EXT = 0.2, INT = 0.12;
const wallDefs = [
  ['sala', 'sala-s', [-0.1, -0.1], [5.66, -0.1], EXT, H, [['opening', 2.8, 2.4, 0, 2.2]]],
  ['sala', 'sala-w', [-0.1, 4.66], [-0.1, -0.1], EXT, H, [['window', 2.66, 1.4, 0.9, 1.3]]],
  ['sala', 'sala-e', [5.66, -0.1], [5.66, 3.44], INT, H, []],
  ['sala', 'sala-n', [5.66, 3.44], [2.54, 3.44], INT, H, [['opening', 1.56, 1.4, 0, 2.1]]],
  ['sala', 'sala-ne', [2.54, 3.44], [2.54, 4.66], INT, H, []],
  ['cozinha', 'cozinha-s', [5.66, -0.1], [9.5, -0.1], EXT, H, [['window', 1.94, 1.2, 1.0, 1.1]]],
  ['cozinha', 'cozinha-e', [9.5, -0.1], [9.5, 3.44], EXT, H, []],
  ['cozinha', 'cozinha-n', [9.5, 3.44], [5.66, 3.44], INT, H, [['door', 0.9, 0.8, 0, 2.05]]],
  ['hall', 'hall-e', [9.5, 3.44], [9.5, 5.84], EXT, H, [['door', 1.26, 0.9, 0, 2.1]]],
  ['quarto', 'quarto-s', [-0.1, 4.66], [3.86, 4.66], INT, H, [['door', 3.3, 0.8, 0, 2.05]]],
  ['quarto', 'quarto-w', [-0.1, 8.3], [-0.1, 4.66], EXT, H, []],
  ['quarto', 'quarto-n', [3.86, 8.3], [-0.1, 8.3], EXT, H, [['window', 1.96, 1.4, 0.9, 1.3]]],
  ['quarto', 'quarto-e', [3.86, 4.66], [3.86, 8.3], INT, H, []],
  ['quarto-2', 'quarto-2-s', [3.86, 4.66], [7.06, 4.66], INT, H, [['door', 0.64, 0.8, 0, 2.05]]],
  ['quarto-2', 'quarto-2-n', [7.06, 8.3], [3.86, 8.3], EXT, H, [['window', 1.6, 1.2, 0.9, 1.3]]],
  ['quarto-2', 'quarto-2-e', [7.06, 4.66], [7.06, 8.3], INT, H, []],
  ['casa-de-banho', 'wc-n', [9.5, 8.3], [7.06, 8.3], EXT, H, [['window', 1.2, 0.6, 1.5, 0.6]]],
  ['casa-de-banho', 'wc-e', [9.5, 5.84], [9.5, 8.3], EXT, H, []],
  ['casa-de-banho', 'wc-s', [7.06, 5.84], [9.5, 5.84], INT, H, [['door', 0.64, 0.7, 0, 2.05]]],
  ['varanda', 'varanda-s', [0.55, -1.7], [4.85, -1.7], 0.1, 1.0, []],
  ['varanda', 'varanda-w', [0.55, -0.2], [0.55, -1.7], 0.1, 1.0, []],
  ['varanda', 'varanda-e', [4.85, -1.7], [4.85, -0.2], 0.1, 1.0, []],
];

// ------------------------------------------------------------------ objects: [owner, category, planCentre, [w,h,d], yaw, baseY]
const HALF_PI = Math.PI / 2;
const objectDefs = [
  ['sala', 'sofa', [3.0, 2.55], [2.2, 0.85, 0.9], 0],
  ['sala', 'table', [1.24, 3.95], [1.4, 0.75, 0.8], 0],
  ['sala', 'chair', [0.55, 3.95], [0.45, 0.9, 0.45], 0],
  ['sala', 'storage', [5.33, 1.7], [1.8, 0.5, 0.4], HALF_PI],
  ['sala', 'television', [5.36, 1.7], [1.2, 0.7, 0.08], HALF_PI, 0.55],
  ['cozinha', 'storage', [7.1, 0.3], [2.6, 0.9, 0.6], 0],
  ['cozinha', 'sink', [7.6, 0.3], [0.6, 0.92, 0.58], 0],
  ['cozinha', 'stove', [6.4, 0.3], [0.6, 0.92, 0.58], 0],
  ['cozinha', 'refrigerator', [9.0, 0.4], [0.7, 1.85, 0.7], 0],
  ['cozinha', 'table', [7.0, 2.3], [1.0, 0.75, 0.8], 0],
  ['hall', 'storage', [5.8, 3.72], [1.0, 0.9, 0.35], 0],
  ['quarto', 'bed', [1.1, 6.4], [1.6, 0.55, 2.0], HALF_PI],
  ['quarto', 'storage', [3.45, 6.4], [1.8, 2.2, 0.6], HALF_PI],
  ['quarto-2', 'bed', [4.4, 6.9], [0.9, 0.5, 2.0], 0],
  ['quarto-2', 'table', [6.6, 6.2], [1.2, 0.75, 0.6], HALF_PI],
  ['quarto-2', 'chair', [6.1, 6.2], [0.45, 0.9, 0.45], 0],
  ['casa-de-banho', 'bathtub', [8.26, 7.82], [1.7, 0.55, 0.7], 0],
  ['casa-de-banho', 'toilet', [9.1, 6.5], [0.4, 0.75, 0.65], HALF_PI],
  ['casa-de-banho', 'sink', [7.45, 6.6], [0.5, 0.85, 0.45], HALF_PI],
  ['varanda', 'chair', [1.4, -0.9], [0.5, 0.85, 0.5], 0],
  ['varanda', 'table', [2.2, -0.9], [0.7, 0.72, 0.7], 0],
];

// ------------------------------------------------------------------ spots: [room, plan position]
const spotDefs = [
  ['sala', [2.0, 1.6]],
  ['cozinha', [7.6, 1.9]],
  ['quarto', [2.65, 6.0]],
  ['hall', [8.3, 4.1]],
];

// ------------------------------------------------------------------ build geometry.json
const geometry = {
  version: 1,
  title: 'T2 Almada · Rua Capitão Leitão',
  reference: 'HS-DEMO-T2',
  address: 'Rua Capitão Leitão 12, 2800-133 Almada',
  rooms: rooms.map((r, order) => ({
    id: r.id, name: r.name, kind: r.kind, floorIndex: 0, material: r.material, floorY: 0, order,
    floor: r.floor.map(P),
    walls: wallDefs.filter((w) => w[0] === r.id).map(([, id, s, e, t, h]) => ({ id, start: P(s), end: P(e), baseY: 0, height: h, thickness: t })),
    openings: wallDefs.filter((w) => w[0] === r.id).flatMap(([, id, , , , , ops]) =>
      ops.map(([kind, offset, width, sill, height], i) => ({ id: `${id}-o${i + 1}`, wallId: id, kind, offset, width, sill, height }))),
    objects: objectDefs.filter((o) => o[0] === r.id).map(([, category, c, size, yaw = 0, baseY = 0]) =>
      ({ category, center: [r3(c[0]), r3(baseY + size[1] / 2), r3(-c[1])], size, yaw: r3(yaw) })),
    spots: spotDefs.filter((s) => s[0] === r.id).map(([room, p]) =>
      ({ id: `spot-${room}`, position: [r3(p[0]), 0, r3(-p[1])], pano: `panos/spot-${room}.jpg`, coverageMinLat: -90, coverageMaxLat: 90 })),
  })),
};
writeFileSync(join(outDir, 'geometry.json'), JSON.stringify(geometry, null, 2) + '\n');
console.log('wrote geometry.json');

// ------------------------------------------------------------------ raycaster
const hex = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16) / 255);
const MAT = { wood: hex('#B98A5E'), laminate: hex('#C9A57B'), tile: hex('#CFCFC9'), microcement: hex('#9EA3A6'), carpet: hex('#7D7F8A'), other: hex('#8E959F') };
const WALL = hex('#E4E1DA'), CEIL = hex('#F2F1EE'), OBJ = hex('#6A717D');
const OBJ_COL = { sofa: hex('#5B6B7A'), bed: hex('#D9D4CA'), table: hex('#8A6A4C'), storage: hex('#C9C2B6'), refrigerator: hex('#D7DADD'), television: hex('#1C1E22'), bathtub: hex('#F4F4F2'), toilet: hex('#F4F4F2'), sink: hex('#EDEDEA'), stove: hex('#2A2C30'), chair: hex('#6C5643') };

function pointInPoly(x, z, poly) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, zi] = poly[i], [xj, zj] = poly[j];
    if ((zi > z) !== (zj > z) && x < ((xj - xi) * (z - zi)) / (zj - zi) + xi) inside = !inside;
  }
  return inside;
}

// Oriented boxes: centre c (world), half extents h, yaw; plus optional holes in local (u along x, y) for walls.
const boxes = [];
for (const r of geometry.rooms) {
  for (const w of r.walls) {
    const [sx, sz] = w.start, [ex, ez] = w.end;
    const len = Math.hypot(ex - sx, ez - sz);
    const yaw = Math.atan2(-(ez - sz), ex - sx); // local +X along the wall
    const holes = r.openings.filter((o) => o.wallId === w.id).map((o) => [o.offset - o.width / 2 - len / 2, o.offset + o.width / 2 - len / 2, w.baseY + o.sill, w.baseY + o.sill + o.height, o.kind]);
    boxes.push({ c: [(sx + ex) / 2, w.baseY + w.height / 2, (sz + ez) / 2], h: [len / 2 + w.thickness / 2 * (w.height < 2 ? 1 : 0.999), w.height / 2, w.thickness / 2], yaw, color: WALL, wall: true, holes });
  }
  for (const o of r.objects) boxes.push({ c: o.center, h: o.size.map((s) => s / 2), yaw: o.yaw, color: OBJ_COL[o.category] ?? OBJ, wall: false, holes: [] });
}
for (const b of boxes) { b.cos = Math.cos(b.yaw); b.sin = Math.sin(b.yaw); }

/** Ray/oriented-box hit. Returns {t, n(world), u, y} or null. Skips hits inside holes (continues to far side). */
function hitBox(b, o, d, tMax) {
  // world → local: rotate by -yaw about Y. Local x' = x cos - z sin ... (inverse of x = x' cos + z' sin, z = -x' sin + z' cos)
  const ox = o[0] - b.c[0], oy = o[1] - b.c[1], oz = o[2] - b.c[2];
  const lo = [ox * b.cos - oz * b.sin, oy, ox * b.sin + oz * b.cos];
  const ld = [d[0] * b.cos - d[2] * b.sin, d[1], d[0] * b.sin + d[2] * b.cos];
  let t0 = -Infinity, t1 = Infinity, axis0 = 0, sign0 = 1;
  for (let a = 0; a < 3; a++) {
    if (Math.abs(ld[a]) < 1e-12) { if (Math.abs(lo[a]) > b.h[a]) return null; continue; }
    let ta = (-b.h[a] - lo[a]) / ld[a], tb = (b.h[a] - lo[a]) / ld[a];
    let s = -1;
    if (ta > tb) { [ta, tb] = [tb, ta]; s = 1; }
    if (ta > t0) { t0 = ta; axis0 = a; sign0 = s; }
    if (tb < t1) t1 = tb;
    if (t0 > t1) return null;
  }
  if (t0 < 1e-4 || t0 > tMax) return null;
  const hit = (t) => [lo[0] + ld[0] * t, lo[1] + ld[1] * t + b.c[1]];
  if (b.holes.length) {
    const [u, y] = hit(t0);
    if (b.holes.some(([u0, u1, y0, y1]) => u > u0 && u < u1 && y > y0 && y < y1)) return null; // through the opening
  }
  const nl = [0, 0, 0]; nl[axis0] = sign0;
  const n = [nl[0] * b.cos + nl[2] * b.sin, nl[1], -nl[0] * b.sin + nl[2] * b.cos];
  return { t: t0, n, local: hit(t0), axis: axis0 };
}

const interiorRooms = geometry.rooms.filter((r) => r.kind !== 'balcony');
const LIGHT = (() => { const v = [0.35, 0.8, 0.45]; const l = Math.hypot(...v); return v.map((x) => x / l); })();

function floorPattern(material, x, z) {
  if (material === 'wood' || material === 'laminate') {
    const plank = material === 'wood' ? 0.14 : 0.19;
    const row = Math.floor(z / plank);
    const seed = Math.sin(row * 12.9898) * 43758.5453;
    const shade = 0.93 + 0.1 * (seed - Math.floor(seed));
    const seam = Math.abs(z / plank - Math.round(z / plank)) < 0.04 ? 0.82 : 1;
    const endSeam = Math.abs(((x + row * 0.37) / 1.2) % 1) < 0.006 ? 0.85 : 1;
    return shade * seam * endSeam;
  }
  if (material === 'tile') {
    const g = 0.3, fx = Math.abs(x / g - Math.round(x / g)), fz = Math.abs(z / g - Math.round(z / g));
    return fx < 0.025 || fz < 0.025 ? 0.78 : 1;
  }
  if (material === 'microcement') return 0.95 + 0.05 * Math.sin(x * 7.1 + Math.sin(z * 5.3) * 2);
  return 1;
}

function shade(o, d) {
  let best = null, tBest = 1e9;
  for (const b of boxes) { const h = hitBox(b, o, d, tBest); if (h) { tBest = h.t; best = { ...h, b }; } }
  // Floor (y=0) and ceiling (y=H) planes
  if (d[1] < 0) {
    const t = -o[1] / d[1];
    if (t < tBest) {
      const x = o[0] + d[0] * t, z = o[2] + d[2] * t;
      const room = geometry.rooms.find((r) => pointInPoly(x, z, r.floor));
      const base = room ? MAT[room.material] : [0.42, 0.44, 0.40];
      const pat = room ? floorPattern(room.material, x, z) : 1;
      const ao = Math.min(1, 0.75 + 0.25 * Math.min(1, t / 2.5));
      return base.map((c) => c * pat * ao * 0.92);
    }
  } else if (d[1] > 0) {
    const t = (H - o[1]) / d[1];
    if (t < tBest) {
      const x = o[0] + d[0] * t, z = o[2] + d[2] * t;
      if (interiorRooms.some((r) => pointInPoly(x, z, r.floor)) || (x > -0.25 && x < 9.65 && z < 0.25 && z > -8.45)) return CEIL.map((c) => c * 0.96);
    }
  }
  if (best) {
    const lambert = Math.max(0, best.n[0] * LIGHT[0] + best.n[1] * LIGHT[1] + best.n[2] * LIGHT[2]);
    const k = 0.62 + 0.38 * lambert;
    // darken near the floor/ceiling junctions (cheap AO)
    const y = o[1] + d[1] * best.t;
    const ao = best.b.wall ? Math.min(1, 0.82 + 0.18 * Math.min(1, y / 0.35) * Math.min(1, (H - y) / 0.35)) : 1;
    return best.b.color.map((c) => c * k * ao);
  }
  // outside: sky above, ground below
  if (d[1] >= 0) { const s = Math.pow(1 - d[1], 2); return [0.55 + 0.25 * s, 0.72 + 0.15 * s, 0.92]; }
  return [0.38, 0.42, 0.36];
}

function encode(rgb, w, h, path) {
  const data = Buffer.alloc(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    data[i * 4] = Math.max(0, Math.min(255, Math.round(rgb[i * 3] * 255)));
    data[i * 4 + 1] = Math.max(0, Math.min(255, Math.round(rgb[i * 3 + 1] * 255)));
    data[i * 4 + 2] = Math.max(0, Math.min(255, Math.round(rgb[i * 3 + 2] * 255)));
    data[i * 4 + 3] = 255;
  }
  writeFileSync(path, jpeg.encode({ data, width: w, height: h }, 85).data);
}

/** Equirect direction for pixel centre (COORDINATES.md). */
function dirFor(u, v, w, h) {
  const lam = ((u + 0.5) / w - 0.5) * 2 * Math.PI, phi = (0.5 - (v + 0.5) / h) * Math.PI;
  return [Math.cos(phi) * Math.sin(lam), Math.sin(phi), -Math.cos(phi) * Math.cos(lam)];
}

if (!skipPanos) {
  for (const r of geometry.rooms) for (const s of r.spots) {
    const eye = [s.position[0], s.position[1] + 1.55, s.position[2]];
    const w = PANO_W, h = PANO_H, rgb = new Float32Array(w * h * 3);
    const t0 = Date.now();
    for (let v = 0; v < h; v++) for (let u = 0; u < w; u++) {
      const c = shade(eye, dirFor(u, v, w, h));
      rgb[(v * w + u) * 3] = c[0]; rgb[(v * w + u) * 3 + 1] = c[1]; rgb[(v * w + u) * 3 + 2] = c[2];
    }
    encode(rgb, w, h, join(outDir, s.pano));
    console.log(`rendered ${s.pano} (${w}×${h}) in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
  }
  // Calibration pano: red −Z, green +X, blue +Y, yellow +Z, magenta −X, dark grey −Y; 10° grid.
  {
    const w = 2048, h = 1024, rgb = new Float32Array(w * h * 3);
    const cols = { '-z': [1, 0, 0], '+x': [0, 1, 0], '+y': [0, 0, 1], '+z': [1, 1, 0], '-x': [1, 0, 1], '-y': [0.2, 0.2, 0.2] };
    for (let v = 0; v < h; v++) for (let u = 0; u < w; u++) {
      const d = dirFor(u, v, w, h);
      const ax = [Math.abs(d[0]), Math.abs(d[1]), Math.abs(d[2])];
      const m = ax.indexOf(Math.max(...ax));
      const key = (d[m] < 0 ? '-' : '+') + 'xyz'[m];
      let c = cols[key];
      const lam = ((u + 0.5) / w - 0.5) * 360, phi = (0.5 - (v + 0.5) / h) * 180;
      const grid = Math.abs(lam / 10 - Math.round(lam / 10)) < 0.03 || Math.abs(phi / 10 - Math.round(phi / 10)) < 0.03;
      const centre = Math.max(...ax) > 0.995; // keep the axis centres clean for the test
      if (grid && !centre) c = c.map((x) => x * 0.55);
      rgb.set(c, (v * w + u) * 3);
    }
    encode(rgb, w, h, join(outDir, 'panos/calibration.jpg'));
    console.log('rendered panos/calibration.jpg');
  }
}

// ------------------------------------------------------------------ derived files via Core
const core = join(root, 'ios/Packages/HomeScanCore');
const swift = existsSync('/usr/local/bin/swiftx') ? 'swiftx' : 'swift';
try {
  execFileSync(swift, ['run', '-c', 'release', 'homescan-core-cli', 'tourdata', join(outDir, 'geometry.json'), join(outDir, 'tour-data.json'), '--lang', 'pt'],
    { cwd: core, stdio: 'inherit' });
} catch (e) {
  console.warn('! homescan-core-cli unavailable; tour-data.json not regenerated (needs a Swift toolchain).');
}
try {
  const tmp = join(root, 'tmp-out/fixture-usdz');
  execFileSync(swift, ['run', '-q', 'homescan-core-cli', 'all', join(outDir, 'geometry.json'), tmp], { cwd: core, stdio: 'ignore' });
  // Core outputs the web viewer cross-checks against (web/tests/unit/crosscheck.test.ts).
  copyFileSync(join(tmp, 'segments.json'), join(outDir, 'core-segments.json'));
  copyFileSync(join(tmp, 'plan.svg'), join(outDir, 'core-plan.svg'));
  execFileSync('python3', [join(root, 'tools/gen-usdz.py'), join(tmp, 'house.glb'), join(outDir, 'demo.usdz')], { stdio: 'inherit' });
} catch {
  console.warn('! usd-core unavailable; demo.usdz not generated. The demo USDZ row shows "Not available in demo".');
}
