import { defineConfig } from 'vitest/config';
import type { Plugin } from 'vite';
import { viteSingleFile } from 'vite-plugin-singlefile';
import { createReadStream, existsSync, statSync } from 'node:fs';
import { join, resolve, extname } from 'node:path';

const fixtureDir = resolve(import.meta.dirname, '../shared/fixtures/demo-t2');

/** Dev only: serves the demo fixture at /fixture/ so `npm run dev` shows the demo T2. */
function serveFixture(): Plugin {
  return {
    name: 'serve-fixture',
    configureServer(server) {
      server.middlewares.use('/fixture', (req, res, next) => {
        const p = join(fixtureDir, decodeURIComponent((req.url ?? '/').split('?')[0] ?? '/'));
        if (!p.startsWith(fixtureDir) || !existsSync(p) || !statSync(p).isFile()) return next();
        const types: Record<string, string> = { '.json': 'application/json', '.jpg': 'image/jpeg', '.usdz': 'model/vnd.usdz+zip' };
        res.setHeader('Content-Type', types[extname(p)] ?? 'application/octet-stream');
        createReadStream(p).pipe(res);
      });
    },
  };
}

export default defineConfig({
  base: './',
  plugins: [serveFixture(), viteSingleFile({ removeViteModuleLoader: true })],
  build: {
    target: 'es2020',
    assetsInlineLimit: Number.MAX_SAFE_INTEGER,
    cssCodeSplit: false,
    chunkSizeWarningLimit: 2000,
    reportCompressedSize: false,
  },
  test: {
    include: ['tests/unit/**/*.test.ts'],
    environment: 'node',
  },
});
