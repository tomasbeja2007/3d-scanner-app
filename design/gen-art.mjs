#!/usr/bin/env node
// Generates the app icon variants and line-art illustrations in design/svg/ from one isometric language.
// Usage: node design/gen-art.mjs && (render with tools/render-art.sh)
import { writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const out = join(here, 'svg');
mkdirSync(out, { recursive: true });

const ACCENT = '#3DF2C6';
const INK = '#F3F5F8';
const C30 = Math.cos(Math.PI / 6), S30 = 0.5;

/** Isometric projector: world (x right-back, y up, z left-back) → screen. */
const iso = (cx, cy, s) => (x, y, z) => [cx + s * (x - z) * C30, cy + s * ((x + z) * S30 - y)];
const pts = (p, list) => list.map(([x, y, z]) => p(x, y, z).map((n) => n.toFixed(1)).join(',')).join(' ');
const path = (p, list, close = true) => 'M' + list.map(([x, y, z]) => p(x, y, z).map((n) => n.toFixed(1)).join(' ')).join(' L') + (close ? ' Z' : '');

/** The cutaway room used by the icon and the empty state. W along x, D along z (unit-ish). */
function room(p, { stroke = INK, sw = 2, accent = ACCENT, plane = true, dot = true, glowId = 'glow', planeId = 'plane', h = 0.56, t = 0.07, W = 1.25, D = 0.92, wallFill = 'none', floorFill = 'none', planeX = 0.78 }) {
  const g = [];
  // Floor
  g.push(`<polygon points="${pts(p, [[0, 0, 0], [W, 0, 0], [W, 0, D], [0, 0, D]])}" fill="${floorFill}" stroke="${stroke}" stroke-width="${sw}" stroke-linejoin="round"/>`);
  // Floor boards (subtle, along x)
  for (let k = 1; k < 5; k++) {
    const z = (D * k) / 5;
    g.push(`<path d="${path(p, [[0, 0, z], [W, 0, z]], false)}" stroke="${stroke}" stroke-opacity="0.14" stroke-width="${sw * 0.6}"/>`);
  }
  // Back wall along x at z=0 (thickness toward -z), with a wall top band
  g.push(`<path d="${path(p, [[0, 0, 0], [W, 0, 0], [W, h, 0], [0, h, 0]])}" fill="${wallFill}" stroke="${stroke}" stroke-width="${sw}" stroke-linejoin="round"/>`);
  // Left wall along z at x=0 with a door gap
  const d0 = D * 0.42, d1 = D * 0.74, dh = h * 0.8;
  g.push(`<path d="${path(p, [[0, 0, 0], [0, 0, d0], [0, dh, d0], [0, dh, d1], [0, 0, d1], [0, 0, D], [0, h, D], [0, h, 0]])}" fill="${wallFill}" stroke="${stroke}" stroke-width="${sw}" stroke-linejoin="round"/>`);
  // Wall tops (solid white cut edges, like a dollhouse section)
  g.push(`<path d="${path(p, [[-t, h, -t], [W, h, -t], [W, h, 0], [0, h, 0], [0, h, D], [-t, h, D]])}" fill="${stroke}" stroke="${stroke}" stroke-width="${sw * 0.6}" stroke-linejoin="round"/>`);
  g.push(`<path d="${path(p, [[W, 0, 0], [W, 0, -t], [W, h, -t]], false)}" fill="none" stroke="${stroke}" stroke-width="${sw}" stroke-linejoin="round"/>`);
  g.push(`<path d="${path(p, [[0, 0, D], [-t, 0, D], [-t, h, D]], false)}" fill="none" stroke="${stroke}" stroke-width="${sw}" stroke-linejoin="round"/>`);
  g.push(`<path d="${path(p, [[0, dh, d0], [-t, dh, d0], [-t, dh, d1], [0, dh, d1]], false)}" fill="none" stroke="${stroke}" stroke-opacity="0.6" stroke-width="${sw * 0.7}" stroke-linejoin="round"/>`);
  if (plane) {
    // Accent scan plane parallel to the left wall, sweeping along x
    const top = h + 0.3;
    const a = [planeX, 0, 0], b = [planeX, 0, D], c = [planeX, top, D], d = [planeX, top, 0];
    g.push(`<polygon points="${pts(p, [a, b, c, d])}" fill="url(#${planeId})"/>`);
    g.push(`<path d="${path(p, [a, b], false)}" stroke="${accent}" stroke-width="${sw * 1.4}" stroke-linecap="round"/>`);
    g.push(`<path d="${path(p, [b, c], false)}" stroke="${accent}" stroke-opacity="0.5" stroke-width="${sw * 0.6}" stroke-linecap="round"/>`);
  }
  if (dot) {
    const [x, y] = p(planeX, 0, D * 0.38);
    g.push(`<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${sw * 8}" fill="url(#${glowId})"/>`);
    g.push(`<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${sw * 2.2}" fill="${accent}"/>`);
  }
  return g.join('\n  ');
}

function defs(p, { accent = ACCENT, glowId = 'glow', planeId = 'plane', h = 0.56, planeX = 0.78, D = 0.92 } = {}) {
  const [x1, y1] = p(planeX, 0, D / 2);
  const [x2, y2] = p(planeX, h + 0.3, D / 2);
  return `<radialGradient id="${glowId}"><stop offset="0" stop-color="${accent}" stop-opacity="0.75"/><stop offset="1" stop-color="${accent}" stop-opacity="0"/></radialGradient>
  <linearGradient id="${planeId}" gradientUnits="userSpaceOnUse" x1="${x1.toFixed(1)}" y1="${y1.toFixed(1)}" x2="${x2.toFixed(1)}" y2="${y2.toFixed(1)}"><stop offset="0" stop-color="${accent}" stop-opacity="0.55"/><stop offset="1" stop-color="${accent}" stop-opacity="0.02"/></linearGradient>`;
}

// ---------- App icon ----------
function icon(variant) {
  const s = 372; const p = iso(512 - 0.165 * C30 * s, 512 - s * ((1.25 + 0.92) * S30 - 0.94) / 2 + 6, s);
  const bg = variant === 'light'
    ? `<rect width="1024" height="1024" fill="url(#bg)"/>`
    : variant === 'tinted'
      ? `<rect width="1024" height="1024" fill="#000"/>`
      : `<rect width="1024" height="1024" fill="url(#bg)"/>`;
  const bgGrad = variant === 'light'
    ? `<radialGradient id="bg" cx="0.5" cy="0.38" r="0.8"><stop offset="0" stop-color="#232A33"/><stop offset="1" stop-color="#12161B"/></radialGradient>`
    : `<radialGradient id="bg" cx="0.5" cy="0.38" r="0.8"><stop offset="0" stop-color="#1A1F26"/><stop offset="1" stop-color="#0A0C0F"/></radialGradient>`;
  const stroke = variant === 'tinted' ? '#FFFFFF' : INK;
  const accent = variant === 'tinted' ? '#FFFFFF' : ACCENT;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <defs>
  ${bgGrad}
  ${defs(p, { accent, h: 0.64 })}
  </defs>
  ${bg}
  ${room(p, { stroke, sw: 20, accent, h: 0.64, wallFill: variant === 'tinted' ? 'none' : 'rgba(243,245,248,0.04)' })}
</svg>\n`;
}
for (const v of ['dark', 'light', 'tinted']) writeFileSync(join(out, v === 'dark' ? 'icon.svg' : `icon-${v}.svg`), icon(v));

// ---------- Empty state: a lonely room waiting for a scan ----------
{
  const p = iso(160, 98, 120);
  writeFileSync(join(out, 'empty-state.svg'), `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 260" width="320" height="260">
  <defs>${defs(p, { glowId: 'eg', planeId: 'ep' })}</defs>
  ${room(p, { stroke: 'rgba(243,245,248,0.85)', sw: 2, glowId: 'eg', planeId: 'ep' })}
</svg>\n`);
}

// ---------- Welcome: phone scanning a room corner ----------
{
  const p = iso(150, 120, 150);
  const [px, py] = p(1.25, 0.9, 1.25);
  writeFileSync(join(out, 'welcome.svg'), `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 360 320" width="360" height="320">
  <defs>${defs(p, { glowId: 'wg', planeId: 'wp' })}</defs>
  ${room(p, { stroke: 'rgba(243,245,248,0.85)', sw: 2, glowId: 'wg', planeId: 'wp' })}
  <g transform="translate(${(px + 40).toFixed(1)} ${(py - 30).toFixed(1)}) rotate(-12)">
    <rect x="-22" y="-40" width="44" height="80" rx="9" fill="#0A0C0F" stroke="rgba(243,245,248,0.85)" stroke-width="2"/>
    <rect x="-14" y="-32" width="12" height="12" rx="3" fill="none" stroke="rgba(243,245,248,0.85)" stroke-width="2"/>
    <circle cx="9" cy="-26" r="3" fill="${ACCENT}"/>
  </g>
</svg>\n`);
}

// ---------- Scanning tips: do / don't ----------
function tip(kind) {
  const ok = kind === 'do';
  const p = iso(120, 70, 92);
  const figure = ok
    // phone held at chest height, walking slowly along the wall (dotted path)
    ? `<path d="${path(p, [[0.15, 0, 0.85], [0.85, 0, 0.85]], false)}" stroke="${ACCENT}" stroke-width="2" stroke-dasharray="2 6" stroke-linecap="round"/>
  <circle cx="${p(0.85, 0, 0.85)[0].toFixed(1)}" cy="${p(0.85, 0, 0.85)[1].toFixed(1)}" r="4" fill="${ACCENT}"/>`
    // spinning in the middle of the room (circular arrow), warn colour
    : `<ellipse cx="${p(0.5, 0, 0.5)[0].toFixed(1)}" cy="${p(0.5, 0, 0.5)[1].toFixed(1)}" rx="40" ry="20" fill="none" stroke="#FFB547" stroke-width="2" stroke-dasharray="6 5"/>
  <path d="M${(p(0.5, 0, 0.5)[0] + 40).toFixed(1)} ${p(0.5, 0, 0.5)[1].toFixed(1)} l-6 -8 M${(p(0.5, 0, 0.5)[0] + 40).toFixed(1)} ${p(0.5, 0, 0.5)[1].toFixed(1)} l7 -6" stroke="#FFB547" stroke-width="2" stroke-linecap="round"/>`;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 200" width="240" height="200">
  <defs>${defs(p, { glowId: 'tg' + kind, planeId: 'tp' + kind })}</defs>
  ${room(p, { stroke: 'rgba(243,245,248,0.85)', sw: 2, plane: false, dot: false })}
  ${figure}
</svg>\n`;
}
writeFileSync(join(out, 'tip-do.svg'), tip('do'));
writeFileSync(join(out, 'tip-dont.svg'), tip('dont'));

// ---------- Export format icons (where SF Symbols don't fit) ----------
const fmt = (inner) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 28 28" width="28" height="28" fill="none" stroke="#F3F5F8" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${inner}</svg>\n`;
const formats = {
  'format-tour': `<path d="M4 18 14 23 24 18 24 9 14 4 4 9Z"/><path d="M4 9 14 14 24 9M14 14v9"/><circle cx="14" cy="14" r="2" fill="${ACCENT}" stroke="none"/>`,
  'format-plan': `<path d="M5 5h18v18H5z"/><path d="M5 13h8v10M13 5v4M17 13h6"/>`,
  'format-cube': `<path d="M14 4 23 9v10l-9 5-9-5V9Z"/><path d="M5 9l9 5 9-5M14 14v10"/>`,
  'format-cad': `<path d="M5 23 23 5"/><path d="M5 5h6M5 5v6M23 23h-6M23 23v-6"/><circle cx="14" cy="14" r="3"/>`,
  'format-pano': `<ellipse cx="14" cy="14" rx="10" ry="10"/><ellipse cx="14" cy="14" rx="10" ry="4"/><path d="M14 4v20"/>`,
  'format-table': `<path d="M4 6h20v16H4z"/><path d="M4 11h20M4 16h20M12 6v16"/>`,
  'format-code': `<path d="M10 8 4 14l6 6M18 8l6 6-6 6"/>`,
  'format-capture': `<path d="M4 9V6a2 2 0 0 1 2-2h3M19 4h3a2 2 0 0 1 2 2v3M24 19v3a2 2 0 0 1-2 2h-3M9 24H6a2 2 0 0 1-2-2v-3"/><circle cx="14" cy="14" r="4"/>`,
};
for (const [name, inner] of Object.entries(formats)) writeFileSync(join(out, `${name}.svg`), fmt(inner));
console.log('art written to design/svg');
