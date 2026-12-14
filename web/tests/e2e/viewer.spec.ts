import { expect, test } from '@playwright/test';
import { statSync } from 'node:fs';
import { resolve } from 'node:path';
import { advance, canvasCoverage, centrePixel, dive, dist, open } from './helpers';

test.describe('offline tour', () => {
  test('opens in the dollhouse with no errors and no network', async ({ page }) => {
    const { errors, requests } = await open(page);
    await advance(page, 200);
    await expect(page.locator('h1')).toHaveText('T2 Almada · Rua Capitão Leitão');
    await expect(page.locator('.meta')).toContainText('T2 · ≈ 73,8');
    await expect(page.locator('[data-mode="dollhouse"]')).toHaveAttribute('aria-selected', 'true');
    expect(await canvasCoverage(page)).toBeGreaterThan(0.15);
    await page.locator('[data-mode="plan"]').click();
    await dive(page, 'spot-cozinha');
    const bad = requests.filter((u) => !/^(file|data|blob):/.test(u));
    expect(bad, 'only file: and data: URLs may be requested').toEqual([]);
    expect(errors).toEqual([]);
  });

  test('stays under the size budget', () => {
    const mb = (f: string) => statSync(resolve(import.meta.dirname, '../../dist', f)).size / 1048576;
    expect(mb('viewer.html')).toBeLessThan(2);
    expect(mb('demo-tour.html')).toBeLessThan(15);
  });

  test('floor plan shows every room with names, areas and totals', async ({ page }) => {
    await open(page);
    await page.keyboard.press('2');
    await expect(page.locator('.plan')).toBeVisible();
    await expect(page.locator('.plan-svg [data-room]')).toHaveCount(7);
    const texts = await page.locator('.plan-svg .p-labels text').allTextContents();
    for (const n of ['Sala', 'Cozinha', 'Quarto', 'Quarto 2', 'Casa de banho', 'Hall', 'Varanda']) expect(texts).toContain(n);
    await expect(page.locator('.sheet-footer')).toContainText('≈ 73,8');
    await expect(page.locator('.sheet-footer')).toContainText('6,1');
    await expect(page.locator('.plan-svg [data-spot]')).toHaveCount(4);
    // Plan text must actually render (sub-pixel font sizes disappear in some browsers).
    const box = await page.locator('.plan-svg .p-labels text').first().boundingBox();
    expect(box!.height).toBeGreaterThan(6);
  });

  test('a plan spot opens the 360° view', async ({ page }) => {
    await open(page);
    await page.locator('[data-mode="plan"]').click();
    await page.locator('.plan-svg [data-spot="spot-quarto"]').click();
    await expect.poll(() => page.evaluate(() => window.__hs!.viewer!.mode)).toBe('pano');
    await advance(page, 400);
    expect(await page.evaluate(() => window.__hs!.viewer!.spot!.spot.id)).toBe('spot-quarto');
  });

  test('the dive ends in 360° with hotspots and a minimap, and rises back', async ({ page }) => {
    await open(page);
    await dive(page, 'spot-sala');
    await advance(page, 50);
    await expect(page.locator('[data-mode="pano"]')).toHaveAttribute('aria-selected', 'true');
    await expect(page.locator('.minimap svg')).toBeVisible();
    const visible = page.locator('.hotspot:not([hidden])');
    expect(await visible.count()).toBeGreaterThan(0);
    // Hop through a hotspot.
    const target = await visible.first().getAttribute('data-spot');
    await page.evaluate((id) => { void window.__hs!.viewer!.hopTo(id!); }, target);
    await page.waitForFunction(() => window.__hs!.viewer!.animKind === 'hop');
    await advance(page, 800);
    expect(await page.evaluate(() => window.__hs!.viewer!.spot!.spot.id)).toBe(target);
    await page.keyboard.press('Escape');
    await advance(page, 1000);
    await expect.poll(() => page.evaluate(() => window.__hs!.viewer!.mode)).toBe('dollhouse');
  });

  test('dive timing: panorama only fades in during the last 350 ms', async ({ page }) => {
    await open(page);
    const p = page.evaluate(() => window.__hs!.viewer!.diveTo('spot-hall'));
    await page.waitForFunction(() => window.__hs!.viewer!.animKind === 'dive');
    const at = async (t: number) => { await page.evaluate((t) => window.__hs!.viewer!.seek(t), t); return page.evaluate(() => ({ o: window.__hs!.viewer!.pano.opacity, fov: window.__hs!.viewer!.camera.fov })); };
    expect((await at(0)).o).toBe(0);
    expect((await at(0.5)).o).toBe(0);
    const mid = await at(0.5);
    expect(mid.fov).toBeGreaterThan(55);
    expect(mid.fov).toBeLessThan(70);
    expect((await at(0.8)).o).toBeGreaterThan(0.3);
    await advance(page, 1000);
    await p;
    expect(await page.evaluate(() => window.__hs!.viewer!.camera.fov)).toBeCloseTo(75, 0);
  });

  test('reduced motion swaps the dive for a 200 ms crossfade', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await open(page);
    const p = page.evaluate(() => window.__hs!.viewer!.diveTo('spot-sala'));
    await page.waitForFunction(() => window.__hs!.viewer!.animKind === 'dive');
    await advance(page, 210);
    await p;
    expect(await page.evaluate(() => window.__hs!.viewer!.mode)).toBe('pano');
  });

  test('switches language, including room names', async ({ page }) => {
    await open(page);
    await page.locator('[data-lang="en"]').click();
    await expect(page.locator('[data-mode="plan"]')).toContainText('Floor plan');
    await expect(page.locator('html')).toHaveAttribute('lang', 'en-GB');
    await page.locator('[data-act="rooms"]').click();
    await expect(page.locator('.drawer')).toContainText('Living room');
    await expect(page.locator('.drawer')).toContainText('Bedroom 2');
    await expect(page.locator('.drawer')).toContainText('73.8');
    await page.keyboard.press('Escape');
    await expect(page.locator('.drawer')).not.toHaveClass(/on/);
  });

  test('contact card calls and opens WhatsApp with the agreed message', async ({ page }) => {
    await open(page);
    await page.locator('[data-act="contact"]').click();
    await expect(page.locator('.contact-card')).toHaveClass(/on/);
    await expect(page.locator('.contact-card a[href^="tel:"]')).toHaveAttribute('href', 'tel:+351912345678');
    const wa = await page.locator('.contact-card a[href^="https://wa.me/"]').getAttribute('href');
    expect(wa).toContain('https://wa.me/351912345678?text=');
    expect(decodeURIComponent(wa!.split('text=')[1]!)).toBe('Olá! Vi o tour 3D do imóvel T2 Almada · Rua Capitão Leitão. Gostava de saber mais.');
  });

  test('rooms drawer focuses a room', async ({ page }) => {
    await open(page);
    await page.locator('[data-act="rooms"]').click();
    await page.locator('.drawer [data-room="cozinha"]').click();
    await advance(page, 900);
    const d = await page.evaluate(() => ({ f: window.__hs!.viewer!.focused, dist: window.__hs!.viewer!.distanceToTarget(), fit: window.__hs!.viewer!.fitDist }));
    expect(d.f).toBe('cozinha');
    expect(d.dist).toBeLessThan(d.fit);
    await expect(page.locator('.room-label.on').first()).toBeVisible();
  });

  test('keyboard: modes, orbit and zoom', async ({ page }) => {
    await open(page);
    const before = await page.evaluate(() => window.__hs!.viewer!.camera.position.toArray());
    await page.keyboard.press('ArrowRight');
    await page.keyboard.press('-');
    const after = await page.evaluate(() => window.__hs!.viewer!.camera.position.toArray());
    expect(after).not.toEqual(before);
    await page.keyboard.press('2');
    await expect(page.locator('[data-mode="plan"]')).toHaveAttribute('aria-selected', 'true');
    await page.keyboard.press('1');
    await expect(page.locator('[data-mode="dollhouse"]')).toHaveAttribute('aria-selected', 'true');
    await expect(page.locator('[aria-live="polite"]')).toContainText(/Modo/);
  });

  test('caps the pixel ratio at 2', async ({ browser }) => {
    const ctx = await browser.newContext({ deviceScaleFactor: 3, viewport: { width: 400, height: 300 } });
    const page = await ctx.newPage();
    await open(page);
    const w = await page.evaluate(() => window.__hs!.viewer!.renderer.domElement.width);
    expect(w).toBe(800);
    await ctx.close();
  });
});

test.describe('in-app bridge', () => {
  test('embed mode hides the chrome and exposes the API', async ({ page }) => {
    await open(page, 'demo-tour.html', '&embed=1');
    await expect(page.locator('header.top')).toBeHidden();
    const api = await page.evaluate(() => Object.keys(window.HomeScanViewer ?? {}).sort());
    expect(api).toEqual(['captureCover', 'diveTo', 'focusRoom', 'pano', 'setLanguage', 'setMode', 'singleRoom']);
    const cover = await page.evaluate(() => window.HomeScanViewer!.captureCover());
    expect(cover.startsWith('data:image/jpeg;base64,')).toBe(true);
    expect(cover.length).toBeGreaterThan(20000);
    await page.evaluate(() => window.HomeScanViewer!.singleRoom('quarto'));
    expect(await page.evaluate(() => [...window.__hs!.viewer!.house.rooms.values()].filter((r) => r.group.visible).map((r) => r.room.id))).toEqual(['quarto']);
    const events: string[] = [];
    await page.exposeFunction('__note', (t: string) => events.push(t));
    await page.evaluate(() => window.addEventListener('homescan', (e) => (window as unknown as { __note(t: string): void }).__note((e as CustomEvent).detail.type)));
    await page.evaluate(() => window.HomeScanViewer!.setMode('plan'));
    await expect.poll(() => events).toContain('modeChanged');
  });

  test('the template keeps exactly one data marker and loads nothing external', async ({ page }) => {
    const html = (await import('node:fs')).readFileSync(resolve(import.meta.dirname, '../../dist/viewer.html'), 'utf8');
    expect(html.split('__HOMESCAN_TOUR_DATA__').length - 1).toBe(1);
    expect(html).not.toMatch(/<script[^>]+src=|<link[^>]+href=|@import|url\(\s*['"]?https?:/i);
    await page.goto(dist('viewer.html'));
    await expect(page.locator('[role="alert"]')).toBeVisible();
  });

  test('without WebGL the plan still works', async ({ page }) => {
    await open(page, 'demo-tour.html', '&nogl');
    await expect(page.locator('.plan')).toBeVisible();
    await expect(page.locator('[data-mode="dollhouse"]')).toHaveCount(0);
    await expect(page.locator('.nogl-note')).toBeVisible();
  });
});

test.describe('calibration', () => {
  // Calibration pano: red −Z, green +X, blue +Y, yellow +Z, magenta −X, dark grey −Y (tools/gen-fixture.mjs).
  const cases: [string, number, number, (c: number[]) => boolean][] = [
    ['−Z red', 0, 0, ([r, g, b]) => r! > 200 && g! < 60 && b! < 60],
    ['+X green', 90, 0, ([r, g, b]) => r! < 60 && g! > 200 && b! < 60],
    ['+Z yellow', 180, 0, ([r, g, b]) => r! > 200 && g! > 200 && b! < 60],
    ['−X magenta', -90, 0, ([r, g, b]) => r! > 200 && g! < 60 && b! > 200],
    ['+Y blue', 0, 85, ([r, g, b]) => r! < 60 && g! < 60 && b! > 200],
    ['−Y grey', 0, -85, ([r, g, b]) => Math.abs(r! - 51) < 20 && Math.abs(g! - 51) < 20 && Math.abs(b! - 51) < 20],
  ];
  test('panoramas are oriented in world space', async ({ page }) => {
    await open(page, 'calibration-tour.html');
    await page.evaluate(() => window.__hs!.viewer!.openPano('spot-sala'));
    await advance(page, 500);
    for (const [name, yaw, pitch, ok] of cases) {
      await page.evaluate(([y, p]) => { const v = window.__hs!.viewer!; v.yaw = (y * Math.PI) / 180; v.pitch = (p * Math.PI) / 180; v.fov = 60; v.advance(17); }, [yaw, pitch]);
      const c = await centrePixel(page);
      expect(ok(c), `${name}: got rgb(${c.join(', ')})`).toBe(true);
    }
  });
});
