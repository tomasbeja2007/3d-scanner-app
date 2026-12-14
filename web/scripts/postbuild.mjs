// After `vite build`: dist/index.html → dist/viewer.html (template with the data marker, shipped in the app),
// plus dist/demo-tour.html (demo T2 with embedded 2048×1024 panoramas, as the app exports it)
// and dist/calibration-tour.html (calibration panorama on every spot, for the e2e orientation test).
import { readFileSync, writeFileSync, mkdirSync, copyFileSync, statSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import jpeg from 'jpeg-js';

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const root = join(web, '..');
const fx = join(root, 'shared/fixtures/demo-t2');
const MARKER = '__HOMESCAN_TOUR_DATA__';
const EXPORT_W = 2048, QUALITY = 80;

const template = readFileSync(join(web, 'dist/index.html'), 'utf8');
const count = template.split(MARKER).length - 1;
if (count !== 1) throw new Error(`viewer template must contain the data marker exactly once (found ${count})`);
if (/<script[^>]+src=|<link[^>]+href=["']?https?:/i.test(template)) throw new Error('viewer must not reference external scripts or styles');
writeFileSync(join(web, 'dist/viewer.html'), template);
const appCopy = join(root, 'ios/HomeScan/Resources/Viewer/viewer.html');
mkdirSync(dirname(appCopy), { recursive: true });
copyFileSync(join(web, 'dist/viewer.html'), appCopy);

/** Same escaping as HomeScanCore TourData.scriptSafeJSON. */
export function scriptSafe(json) {
  return json.replace(/<\//g, '<\\/').replace(/<!--/g, '<\\u0021--').replace(/\u2028/g, '\\u2028').replace(/\u2029/g, '\\u2029');
}
/** Replaces the marker; a function replacement so "$" in the data is never special. */
const inject = (html, data) => html.replace(MARKER, () => scriptSafe(JSON.stringify(data)));

function exportJPEG(file) {
  const src = jpeg.decode(readFileSync(file), { maxMemoryUsageInMB: 1024, formatAsRGBA: true });
  if (src.width <= EXPORT_W) return 'data:image/jpeg;base64,' + readFileSync(file).toString('base64');
  const k = src.width / EXPORT_W, w = EXPORT_W, h = Math.round(src.height / k);
  const out = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const sx0 = Math.floor(x * k), sy0 = Math.floor(y * k), sx1 = Math.max(sx0 + 1, Math.floor((x + 1) * k)), sy1 = Math.max(sy0 + 1, Math.floor((y + 1) * k));
    let r = 0, g = 0, b = 0, n = 0;
    for (let sy = sy0; sy < sy1; sy++) for (let sx = sx0; sx < sx1; sx++) { const i = (sy * src.width + sx) * 4; r += src.data[i]; g += src.data[i + 1]; b += src.data[i + 2]; n++; }
    const o = (y * w + x) * 4;
    out[o] = r / n; out[o + 1] = g / n; out[o + 2] = b / n; out[o + 3] = 255;
  }
  return 'data:image/jpeg;base64,' + jpeg.encode({ data: out, width: w, height: h }, QUALITY).data.toString('base64');
}

const data = JSON.parse(readFileSync(join(fx, 'tour-data.json'), 'utf8'));
const demoContact = { name: 'Ana Ribeiro', agency: 'Imobiliária Exemplo', phone: '+351 912 345 678', whatsapp: '+351 912 345 678' };
const demo = { ...data, contact: demoContact, spots: data.spots.map((s) => ({ ...s, pano: exportJPEG(join(fx, s.pano)) })) };
writeFileSync(join(web, 'dist/demo-tour.html'), inject(template, demo));

const calib = exportJPEG(join(fx, 'panos/calibration.jpg'));
writeFileSync(join(web, 'dist/calibration-tour.html'), inject(template, { ...data, spots: data.spots.map((s) => ({ ...s, pano: calib })) }));

const mb = (f) => (statSync(join(web, 'dist', f)).size / 1048576).toFixed(2) + ' MB';
console.log(`viewer.html ${mb('viewer.html')} · demo-tour.html ${mb('demo-tour.html')} · calibration-tour.html ${mb('calibration-tour.html')}`);
