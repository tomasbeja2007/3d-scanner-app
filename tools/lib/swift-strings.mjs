// Extracts user-facing string literals from the app's Swift sources, the way Xcode keys them:
// interpolations become format specifiers (%lld for integers, %@ for everything else).
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

// Call sites whose string literal argument is localized (LocalizedStringKey / LocalizedStringResource / String(localized:)).
const CALLS = [
  'Text', 'Button', 'HSButton', 'Label', 'Toggle', 'Picker', 'TextField', 'Menu',
  'SectionHeader\\(title:', 'navigationTitle\\(Text', 'confirmationDialog', 'alert',
  'String\\(localized:', 'title:', 'message:', 'trailing:', 'label:', 'detail:', 'text:', 'footer:',
  'point\\("[^"]*",', 'field\\(', 'tip\\("[^"]*",', 'count\\([^,()]+,', 'modeChip\\(\\.[a-z]+,', 'group\\(', 'textRow\\("[^"]*",', 'prompt:',
  'prompt: Text', 'formatGroup\\(',
];
// `case .x: "…"` lines inside LocalizedStringResource switches.
const CASE_RE = /case [^:]+:\s*"((?:[^"\\]|\\.)*)"\s*$/;

export function swiftFiles(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...swiftFiles(p));
    else if (name.endsWith('.swift') && !name.startsWith('DesignTokens')) out.push(p);
  }
  return out;
}

export function isIntegerExpr(expr) {
  return /(^|\.)count$|Count$|Number$|^i$|^n$|^floor$|facesBlurred$|roomNumber$|fileCount$|plannedCount$/.test(expr.trim());
}

/** Converts a Swift literal body (with \(…) interpolations) to an Xcode string key. */
export function toKey(body) {
  let out = '';
  for (let i = 0; i < body.length; i++) {
    if (body[i] === '\\' && body[i + 1] === '(') {
      let depth = 1;
      let j = i + 2;
      while (j < body.length && depth > 0) {
        if (body[j] === '(') depth++;
        else if (body[j] === ')') depth--;
        j++;
      }
      out += isIntegerExpr(body.slice(i + 2, j - 1)) ? '%lld' : '%@';
      i = j - 1;
    } else if (body[i] === '\\' && body[i + 1] === '"') { out += '"'; i++; }
    else if (body[i] === '\\' && body[i + 1] === 'n') { out += '\n'; i++; }
    else out += body[i];
  }
  return out;
}

const looksLikeIdentifier = (s) =>
  /^[A-Z][a-z]+[A-Z]\w*$/.test(s) || /^[a-z]+([.-][a-z0-9]+)+$/.test(s) || /^[a-z]+[A-Z]\w*$/.test(s) || /^[a-z]+$/.test(s);

/** All literals at localized positions: [{key, file, line, debugOnly}] */
export function extract(dir) {
  const found = [];
  const lit = '"((?:[^"\\\\]|\\\\.)*)"';
  const callRes = CALLS.map((c) => new RegExp(`${c}\\s*\\(?\\s*${lit}`, 'g'));
  for (const file of swiftFiles(dir)) {
    const lines = readFileSync(file, 'utf8').split('\n');
    let debugDepth = 0;
    lines.forEach((line, idx) => {
      let text = line;
      const t = text.trim();
      if (t.startsWith('//')) return;
      if (t.startsWith('#if DEBUG')) debugDepth++;
      else if (t.startsWith('#if')) debugDepth += debugDepth > 0 ? 1 : 0;
      if (t.startsWith('#endif') && debugDepth > 0) debugDepth--;
      if (/Logger\(|AppLog\.|AppEnvironment\.log|#expect|#require/.test(text) && !/String\(localized:/.test(text)) return;
      text = text.replace(/Text\(verbatim:\s*"(?:[^"\\]|\\.)*"\)/g, '');
      const keys = new Set();
      for (const re of callRes) {
        re.lastIndex = 0;
        let m;
        while ((m = re.exec(text))) keys.add(m[1]);
      }
      // Ternaries of literals on a localized line: cond ? "a" : "b"
      if (keys.size > 0 || /LocalizedStringKey|LocalizedStringResource|String\(localized:|\b(Text|Label|Button|HSButton|SettingsRow)\(|\b(text|title|label):/.test(text)) {
        const tern = new RegExp(`\\?\\s*${lit}\\s*:\\s*${lit}`, 'g');
        let m;
        while ((m = tern.exec(text))) { keys.add(m[1]); keys.add(m[2]); }
      }
      // out[.x] = "…" in LocalizedStringResource dictionaries
      const dict = new RegExp(`\\]\\s*=\\s*${lit}`).exec(text);
      if (dict && /LocalizedStringResource/.test(lines.slice(Math.max(0, idx - 12), idx).join('\n'))) keys.add(dict[1]);
      const c = CASE_RE.exec(text);
      if (c && /LocalizedStringResource/.test(lines.slice(Math.max(0, idx - 30), idx).join('\n'))) keys.add(c[1]);
      const tip = /^\("[^"]+", "((?:[^"\\]|\\.)*)", "((?:[^"\\]|\\.)*)"\),?$/.exec(t);
      if (tip) { keys.add(tip[1]); keys.add(tip[2]); }
      for (const body of keys) {
        if (!body || /^[\s\d·%@+\-.,:()]*$/.test(body)) continue;
        if (looksLikeIdentifier(body)) continue;
        found.push({ key: toKey(body), file, line: idx + 1, debugOnly: debugDepth > 0 || /ComponentGallery/.test(file) });
      }
    });
  }
  return found;
}

/** Unique keys; a key is debug-only when every use is inside #if DEBUG. */
export function uniqueKeys(dir) {
  const map = new Map();
  for (const f of extract(dir)) {
    const prev = map.get(f.key);
    if (!prev) map.set(f.key, { ...f, uses: [`${f.file}:${f.line}`] });
    else { prev.debugOnly = prev.debugOnly && f.debugOnly; prev.uses.push(`${f.file}:${f.line}`); }
  }
  return [...map.values()];
}
