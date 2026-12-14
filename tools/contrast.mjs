#!/usr/bin/env node
// Asserts WCAG AA (4.5:1 for text) for every text/background pair listed in shared/tokens.json.
// A background written "token@base" means `token` (with its alpha) composited over `base`.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const { color, contrastPairs } = JSON.parse(readFileSync(join(root, 'shared/tokens.json'), 'utf8'));

const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
function resolve(ref) {
  const [top, base] = ref.split('@');
  const t = color[top];
  if (!t) throw new Error(`Unknown token ${top}`);
  const c = rgb(t.hex);
  if (!base) return c;
  const b = resolve(base);
  const a = t.alpha ?? 1;
  return c.map((x, i) => x * a + b[i] * (1 - a));
}
const lin = (c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const lum = ([r, g, b]) => 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };

let failed = 0;
for (const [fg, bg] of contrastPairs) {
  const r = ratio(resolve(fg), resolve(bg));
  const ok = r >= 4.5;
  if (!ok) failed++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${r.toFixed(2).padStart(5)}:1  ${fg} on ${bg}`);
}
if (failed) { console.error(`\n${failed} pair(s) below WCAG AA 4.5:1`); process.exit(1); }
console.log(`\nAll ${contrastPairs.length} pairs pass WCAG AA.`);
