#!/usr/bin/env node
// Copy checks for EN + pt-PT (CLAUDE.md › Copy):
//  - every user-facing Swift string has a pt-PT translation (and no translation is orphaned)
//  - placeholders match between key and translation
//  - pt-PT only: fails on Brazilian Portuguese ("você", "tela", "celular", "arquivo", "baixar", …)
//  - no exclamation marks, no emoji, sentence case
//  - the viewer's own pt/en tables obey the same rules
//  - generated .xcstrings are up to date
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';
import { uniqueKeys } from './lib/swift-strings.mjs';

const root = join(import.meta.dirname, '..');
const errors = [];
const fail = (m) => errors.push(m);

const BRAZILIAN = [
  /\bvocê(s)?\b/i, /\btela(s)?\b/i, /\bcelular(es)?\b/i, /\barquivo(s)?\b/i, /\bbaixar\b/i, /\bbaixe\b/i,
  /\bcontato(s)?\b/i, /\busuário(s)?\b/i, /\bregistro(s)?\b/i, /\bacessar\b/i, /\bsalvar\b/i, /\bsalvo(s)?\b/i,
  /\bequipe\b/i, /\bônibus\b/i, /\bgerenciar\b/i, /\bcadastr/i, /\bplanilha/i, /\bmouse\b/i,
];
const EMOJI = /[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{1F000}-\u{1F2FF}]/u;
const placeholders = (s) => (s.match(/%(\d+\$)?(lld|@|d|f|lf)/g) ?? []).map((p) => p.replace(/\d+\$/, '')).sort().join(',');

function checkCopy(where, s, lang) {
  if (s.includes('!')) fail(`${where}: no exclamation marks — "${s}"`);
  if (EMOJI.test(s)) fail(`${where}: no emoji — "${s}"`);
  if (lang === 'pt') for (const re of BRAZILIAN) if (re.test(s)) fail(`${where}: Brazilian Portuguese (${re}) — "${s}"`);
  // Sentence case: flag Title Case Phrases (3+ capitalised words, ignoring known proper nouns).
  const proper = /^(iPhone|iPad|Mac|LiDAR|RoomPlan|WhatsApp|AutoCAD|Blender|Nerfstudio|Home|Scan|Files|Settings|Definições|Ficheiros|Armazenamento|Continue|Continuar|USDZ|GLB|OBJ|PDF|DXF|SVG|CSV|JSON|JPEG|HTML|A4|3D|T\d|English|Português|Ana|Ribeiro|Imobiliária|Exemplo|Almada|Rua|Capitão|Leitão)$/;
  const words = s.replace(/[^\p{L}\d ]/gu, ' ').split(/\s+/).filter(Boolean);
  const caps = words.slice(1).filter((w) => /^\p{Lu}/u.test(w) && !proper.test(w));
  if (words.length >= 3 && caps.length >= 2 && caps.length >= (words.length - 1) * 0.6) fail(`${where}: use sentence case — "${s}"`);
}

// 1. Swift UI strings ↔ pt-PT table
const table = JSON.parse(readFileSync(join(root, 'ios/Localization/Localizable.pt-PT.json'), 'utf8'));
const keys = uniqueKeys(join(root, 'ios/HomeScan'));
const shipping = keys.filter((k) => !k.debugOnly);
for (const k of shipping) {
  const v = table[k.key];
  if (v === undefined) { fail(`missing pt-PT for "${k.key}" (${k.uses[0].replace(root + '/', '')})`); continue; }
  checkCopy(`en "${k.key}"`, k.key, 'en');
  const pts = typeof v === 'string' ? [v] : Object.values(v.pt ?? {});
  const ens = typeof v === 'string' ? [] : Object.values(v.en ?? {});
  for (const p of pts) {
    checkCopy(`pt "${k.key}"`, p, 'pt');
    const want = placeholders(k.key);
    // A "one" plural form may omit the number; otherwise placeholders must match.
    if (placeholders(p) !== want && !(typeof v !== 'string' && p === v.pt?.one)) fail(`placeholders differ: "${k.key}" → "${p}"`);
  }
  for (const e of ens) checkCopy(`en "${k.key}"`, e, 'en');
}
const known = new Set(keys.map((k) => k.key));
for (const key of Object.keys(table)) if (!known.has(key)) fail(`unused translation "${key}" (remove it or use it)`);

// 2. Info.plist strings
const info = JSON.parse(readFileSync(join(root, 'ios/Localization/InfoPlist.json'), 'utf8'));
for (const [k, v] of Object.entries(info)) { checkCopy(`InfoPlist ${k} en`, v.en, 'en'); checkCopy(`InfoPlist ${k} pt`, v.pt, 'pt'); }

// 3. Viewer strings (web/src/i18n/strings.ts › STRINGS). `whatsappMessage` is the buyer's prefilled
//    WhatsApp text from the spec (sent by them, not UI chrome), so it may open with "Olá!".
const web = readFileSync(join(root, 'web/src/i18n/strings.ts'), 'utf8');
const start = web.indexOf('export const STRINGS');
const body = web.slice(start, web.indexOf('\n};', start));
let lang = null;
let viewerCount = 0;
for (const line of body.split('\n')) {
  const l = /^\s{2}(pt|en):\s*\{/.exec(line);
  if (l) { lang = l[1]; continue; }
  const m = /^\s+(\w+):\s*'((?:[^'\\]|\\.)*)',?$/.exec(line);
  if (!m || !lang || m[1] === 'whatsappMessage') continue;
  checkCopy(`viewer ${lang}.${m[1]}`, m[2], lang);
  viewerCount++;
}
if (viewerCount < 20) fail(`viewer: parsed only ${viewerCount} strings from strings.ts`);

// 4. Generated catalogs in sync
try { execFileSync('node', [join(root, 'tools/gen-xcstrings.mjs'), '--check'], { stdio: 'pipe' }); }
catch (e) { fail(String(e.stderr || e.message).trim()); }

if (errors.length) {
  console.error(errors.map((e) => `✗ ${e}`).join('\n'));
  console.error(`\ncheck-translations: ${errors.length} problem(s)`);
  process.exit(1);
}
console.log(`check-translations: OK — ${shipping.length} app strings (+${keys.length - shipping.length} debug-only), ${Object.keys(info).length} Info.plist strings, ${viewerCount} viewer strings, catalogs in sync`);
