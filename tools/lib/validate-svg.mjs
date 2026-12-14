// Renders the SVG with resvg (Rust SVG renderer); fails on parse errors or a blank render.
import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(new URL('../package.json', import.meta.url));
const { Resvg } = require('@resvg/resvg-js');
const [svgPath, pngPath] = process.argv.slice(2);
const r = new Resvg(readFileSync(svgPath, 'utf8'), { fitTo: { mode: 'width', value: 1600 }, background: '#ffffff', font: { loadSystemFonts: true } });
const img = r.render();
const png = img.asPng();
writeFileSync(pngPath, png);
const px = img.pixels; let dark = 0;
for (let i = 0; i < px.length; i += 4) if (px[i] < 60 && px[i + 1] < 60 && px[i + 2] < 60) dark++;
const frac = dark / (px.length / 4);
console.log(`== resvg ${svgPath}: ${img.width}×${img.height}, ink ${(frac * 100).toFixed(1)}%`);
if (frac < 0.01 || frac > 0.5) { console.error('FAIL: SVG render looks blank or broken'); process.exit(1); }
