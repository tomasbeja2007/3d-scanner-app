// Visual record of the viewer (run with `npm run screenshots`). Output: design/screenshots/viewer/.
import { test, type Page } from '@playwright/test';
import { mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { advance, open } from './helpers';

const out = resolve(import.meta.dirname, '../../../design/screenshots/viewer');
mkdirSync(out, { recursive: true });
test.skip(!process.env.SCREENSHOTS, 'set SCREENSHOTS=1');

const devices = [
  { name: 'desktop', viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 },
  { name: 'mobile', viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true },
];

async function shot(page: Page, file: string) {
  await page.waitForTimeout(50);
  await page.screenshot({ path: resolve(out, file) });
}

for (const d of devices) for (const lang of ['pt', 'en'] as const) {
  test(`${d.name} ${lang}`, async ({ browser }) => {
    test.setTimeout(180_000);
    const { name, ...opts } = d;
    const ctx = await browser.newContext(opts);
    const page = await ctx.newPage();
    await open(page, 'demo-tour.html', `&lang=${lang}`);
    await advance(page, 100);
    await shot(page, `${name}-${lang}-dollhouse.png`);
    await page.evaluate(() => window.__hs!.viewer!.focusRoom('sala'));
    await advance(page, 900);
    await shot(page, `${name}-${lang}-room-focus.png`);
    await page.evaluate(() => window.__hs!.viewer!.fit(false));
    await page.locator('[data-mode="plan"]').click();
    await shot(page, `${name}-${lang}-plan.png`);
    await page.locator('[data-mode="dollhouse"]').click();
    await advance(page, 50);
    const p = page.evaluate(() => window.__hs!.viewer!.diveTo('spot-sala'));
    await page.waitForFunction(() => window.__hs!.viewer!.animKind === 'dive');
    for (const t of [0, 0.5, 1]) {
      await page.evaluate((t) => window.__hs!.viewer!.seek(t), t);
      await shot(page, `${name}-${lang}-dive-${t * 100}.png`);
    }
    await advance(page, 1000);
    await p;
    await advance(page, 50);
    await shot(page, `${name}-${lang}-360.png`);
    await page.locator('[data-act="rooms"]').click();
    await shot(page, `${name}-${lang}-rooms.png`);
    await page.keyboard.press('Escape');
    await page.locator('[data-act="contact"]').click();
    await shot(page, `${name}-${lang}-contact.png`);
    await ctx.close();
  });
}
