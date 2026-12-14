// Procedural floor and shadow textures (canvas, deterministic). One texture tile = TILE_M metres.
import * as THREE from 'three';
import { COLORS } from '../ui/tokens';

export const TILE_M = 2;
const SIZE = 512;

function rng(seed: number) {
  let s = seed >>> 0;
  return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}
function shade(hex: string, k: number): string {
  const n = parseInt(hex.slice(1), 16);
  const ch = (v: number) => Math.round(Math.min(255, Math.max(0, v * k)));
  return `rgb(${ch((n >> 16) & 255)},${ch((n >> 8) & 255)},${ch(n & 255)})`;
}
function canvas(): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const c = document.createElement('canvas');
  c.width = c.height = SIZE;
  return [c, c.getContext('2d')!];
}
function noise(g: CanvasRenderingContext2D, r: () => number, amount: number, dots = 9000, size = 2) {
  for (let i = 0; i < dots; i++) {
    g.fillStyle = r() > 0.5 ? `rgba(255,255,255,${amount * r()})` : `rgba(0,0,0,${amount * r()})`;
    g.fillRect(r() * SIZE, r() * SIZE, size, size);
  }
}

function planks(g: CanvasRenderingContext2D, base: string, widthM: number, r: () => number, grain: boolean) {
  const px = SIZE / TILE_M;
  const w = widthM * px;
  for (let x = 0; x < SIZE; x += w) {
    let y = -r() * 1.2 * px;
    while (y < SIZE) {
      const len = (0.9 + r() * 1.0) * px;
      g.fillStyle = shade(base, 0.88 + r() * 0.2);
      g.fillRect(x, y, w, len);
      if (grain) {
        for (let k = 0; k < 7; k++) {
          g.strokeStyle = `rgba(60,35,15,${0.05 + r() * 0.07})`;
          g.lineWidth = 0.6 + r();
          const gx = x + r() * w;
          g.beginPath(); g.moveTo(gx, y); g.bezierCurveTo(gx + (r() - 0.5) * 6, y + len / 3, gx + (r() - 0.5) * 6, y + (2 * len) / 3, gx, y + len); g.stroke();
        }
      }
      g.fillStyle = 'rgba(30,20,10,0.35)';
      g.fillRect(x, y, w, 1.2);
      y += len;
    }
    g.fillStyle = 'rgba(30,20,10,0.4)';
    g.fillRect(x, 0, 1.2, SIZE);
  }
}

const cache = new Map<string, THREE.Texture>();

export function floorTexture(material: string): THREE.Texture {
  const hit = cache.get(material);
  if (hit) return hit;
  const [c, g] = canvas();
  const key = (`floor.${material}` in COLORS ? `floor.${material}` : 'floor.other') as keyof typeof COLORS;
  const base = COLORS[key];
  const r = rng(material.length * 977 + 13);
  g.fillStyle = base;
  g.fillRect(0, 0, SIZE, SIZE);
  switch (material) {
    case 'wood': planks(g, base, 0.18, r, true); break;
    case 'laminate': planks(g, base, 0.2, r, false); noise(g, r, 0.05); break;
    case 'tile': {
      const px = SIZE / TILE_M, step = 0.5 * px;
      for (let x = 0; x < SIZE; x += step) for (let y = 0; y < SIZE; y += step) { g.fillStyle = shade(base, 0.95 + r() * 0.08); g.fillRect(x + 1, y + 1, step - 2, step - 2); }
      g.fillStyle = 'rgba(80,80,75,0.45)';
      for (let x = 0; x <= SIZE; x += step) { g.fillRect(x - 1, 0, 2, SIZE); g.fillRect(0, x - 1, SIZE, 2); }
      break;
    }
    case 'microcement':
      for (let i = 0; i < 60; i++) {
        const x = r() * SIZE, y = r() * SIZE, rad = 30 + r() * 90;
        const gr = g.createRadialGradient(x, y, 0, x, y, rad);
        const a = 0.05 + r() * 0.06;
        gr.addColorStop(0, r() > 0.5 ? `rgba(255,255,255,${a})` : `rgba(0,0,0,${a})`);
        gr.addColorStop(1, 'rgba(0,0,0,0)');
        g.fillStyle = gr; g.fillRect(0, 0, SIZE, SIZE);
      }
      noise(g, r, 0.04, 6000, 1);
      break;
    case 'carpet': noise(g, r, 0.12, 40000, 1.5); break;
    default: noise(g, r, 0.04, 5000, 2);
  }
  const tex = new THREE.CanvasTexture(c);
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  cache.set(material, tex);
  return tex;
}

/** Soft radial blob used for the baked contact shadows. */
export function shadowTexture(): THREE.Texture {
  const hit = cache.get('__shadow');
  if (hit) return hit;
  const c = document.createElement('canvas');
  c.width = c.height = 128;
  const g = c.getContext('2d')!;
  const gr = g.createRadialGradient(64, 64, 0, 64, 64, 64);
  gr.addColorStop(0, 'rgba(0,0,0,0.55)');
  gr.addColorStop(0.55, 'rgba(0,0,0,0.28)');
  gr.addColorStop(1, 'rgba(0,0,0,0)');
  g.fillStyle = gr;
  g.fillRect(0, 0, 128, 128);
  const tex = new THREE.CanvasTexture(c);
  cache.set('__shadow', tex);
  return tex;
}
