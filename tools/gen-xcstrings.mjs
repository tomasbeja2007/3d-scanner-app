#!/usr/bin/env node
// ios/Localization/*.json (pt-PT source of truth) → ios/HomeScan/Resources/{Localizable,InfoPlist}.xcstrings
// Values: "texto" or { en: {one, other}, pt: {one, other} } for plurals / positional arguments.
// `--check` fails if the generated catalogs are out of date.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const root = join(import.meta.dirname, '..');
const loc = join(root, 'ios/Localization');
const res = join(root, 'ios/HomeScan/Resources');

const unit = (value) => ({ stringUnit: { state: 'translated', value } });
const variations = (forms) => ({ variations: { plural: Object.fromEntries(Object.entries(forms).map(([k, v]) => [k, unit(v)])) } });

function catalog(table, { comment } = {}) {
  const strings = {};
  for (const key of Object.keys(table).sort()) {
    const v = table[key];
    const entry = { localizations: {} };
    if (comment) entry.comment = comment;
    if (typeof v === 'string') {
      entry.localizations['pt-PT'] = unit(v);
    } else {
      const en = v.en, pt = v.pt;
      if (en) entry.localizations.en = en.one ? variations(en) : unit(en.other);
      if (pt) entry.localizations['pt-PT'] = pt.one ? variations(pt) : unit(pt.other);
    }
    strings[key] = entry;
  }
  return JSON.stringify({ sourceLanguage: 'en', strings, version: '1.0' }, null, 2) + '\n';
}

function infoCatalog(table) {
  const strings = {};
  for (const key of Object.keys(table).sort()) {
    strings[key] = { localizations: { en: unit(table[key].en), 'pt-PT': unit(table[key].pt) }, shouldTranslate: true };
  }
  return JSON.stringify({ sourceLanguage: 'en', strings, version: '1.0' }, null, 2) + '\n';
}

const outputs = [
  [join(res, 'Localizable.xcstrings'), catalog(JSON.parse(readFileSync(join(loc, 'Localizable.pt-PT.json'), 'utf8')))],
  [join(res, 'InfoPlist.xcstrings'), infoCatalog(JSON.parse(readFileSync(join(loc, 'InfoPlist.json'), 'utf8')))],
];

const check = process.argv.includes('--check');
let stale = false;
for (const [path, text] of outputs) {
  if (check) {
    if (!existsSync(path) || readFileSync(path, 'utf8') !== text) { console.error(`stale: ${path} (run node tools/gen-xcstrings.mjs)`); stale = true; }
  } else {
    writeFileSync(path, text);
    console.log(`wrote ${path.replace(root + '/', '')}`);
  }
}
if (stale) process.exit(1);
