// Khronos glTF validator: zero errors required (warnings/infos are printed).
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(new URL('../package.json', import.meta.url));
const validator = require('gltf-validator');
const file = process.argv[2];
const report = await validator.validateBytes(new Uint8Array(readFileSync(file)), { maxIssues: 100 });
const { numErrors, numWarnings, numInfos, messages } = report.issues;
console.log(`== gltf-validator ${file}: ${numErrors} errors, ${numWarnings} warnings, ${numInfos} infos`);
for (const m of messages) if (m.severity <= 1) console.log(`  [${m.severity === 0 ? 'error' : 'warn'}] ${m.code} ${m.pointer ?? ''} ${m.message}`);
console.log(`  ${report.info.totalVertexCount} vertices, ${report.info.totalTriangleCount} triangles, ${report.info.materialCount} materials`);
if (numErrors > 0) { console.error('FAIL: GLB has validation errors'); process.exit(1); }
