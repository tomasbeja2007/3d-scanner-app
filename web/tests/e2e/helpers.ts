import { expect, type Page } from '@playwright/test';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export const dist = (f: string) => pathToFileURL(resolve(import.meta.dirname, '../../dist', f)).href;

/** Opens a built tour with virtual time paused (?test) and collects console errors + non-local requests. */
export async function open(page: Page, file = 'demo-tour.html', query = '') {
  const errors: string[] = [];
  const requests: string[] = [];
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('request', (r) => requests.push(r.url()));
  await page.goto(`${dist(file)}?test${query}`);
  await page.waitForFunction(() => window.__hs?.ready === true);
  return { errors, requests };
}

export const advance = (page: Page, ms: number) => page.evaluate((ms) => window.__hs!.viewer!.advance(ms), ms);

export async function dive(page: Page, spotId: string) {
  const done = page.evaluate((id) => window.__hs!.viewer!.diveTo(id), spotId);
  await page.waitForFunction(() => window.__hs!.viewer!.animKind === 'dive');
  await advance(page, 1000);
  await done;
  await expect.poll(() => page.evaluate(() => window.__hs!.viewer!.mode)).toBe('pano');
}

/** Renders and reads the WebGL canvas centre pixel (same task, so no preserveDrawingBuffer needed). */
export function centrePixel(page: Page) {
  return page.evaluate(() => {
    const v = window.__hs!.viewer!;
    v.render();
    const gl = v.renderer.getContext();
    const px = new Uint8Array(4);
    gl.readPixels(Math.floor(gl.drawingBufferWidth / 2), Math.floor(gl.drawingBufferHeight / 2), 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
    return [px[0]!, px[1]!, px[2]!];
  });
}

/** Fraction of distinct-looking pixels in the canvas (proves something was drawn). */
export function canvasCoverage(page: Page) {
  return page.evaluate(() => {
    const v = window.__hs!.viewer!;
    v.render();
    const gl = v.renderer.getContext();
    const w = gl.drawingBufferWidth, h = gl.drawingBufferHeight;
    const px = new Uint8Array(w * h * 4);
    gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
    let drawn = 0;
    for (let i = 0; i < px.length; i += 4 * 7) if (px[i + 3]! > 0) drawn++;
    return drawn / (px.length / (4 * 7));
  });
}
