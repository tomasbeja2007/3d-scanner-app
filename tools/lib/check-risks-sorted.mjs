// KNOWN_RISKS.md rows must be numbered 1..n and sorted by the Likelihood column (percent, descending).
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
const text = readFileSync(join(import.meta.dirname, '../../KNOWN_RISKS.md'), 'utf8');
const rows = [...text.matchAll(/^\|\s*(\d+)\s*\|\s*(\d+)\s*%\s*\|/gm)].map((m) => ({ n: Number(m[1]), p: Number(m[2]) }));
if (rows.length < 10) { console.error(`only ${rows.length} risk rows`); process.exit(1); }
rows.forEach((r, i) => { if (r.n !== i + 1) { console.error(`row ${i + 1} numbered ${r.n}`); process.exit(1); } });
for (let i = 1; i < rows.length; i++) if (rows[i].p > rows[i - 1].p) { console.error(`row ${rows[i].n} (${rows[i].p} %) above ${rows[i - 1].p} %`); process.exit(1); }
console.log(`${rows.length} risks, sorted`);
