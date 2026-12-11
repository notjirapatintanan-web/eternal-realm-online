// Web smoke test: loads the Godot web export in Chromium (software WebGL 2),
// records console output and takes screenshots of menu, test scene and Studio.
// Usage: node tools/web/smoke_test.js <out_dir> http://127.0.0.1:8060/index.html
// Needs the `playwright` npm package and a Chromium build.
const { chromium } = require('playwright');
const out = process.argv[2], url = process.argv[3];
(async () => {
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 } });
  const logs = [];
  page.on('console', m => logs.push(`[${m.type()}] ${m.text()}`));
  page.on('pageerror', e => logs.push(`[pageerror] ${e.message}`));
  const t0 = Date.now();
  await page.goto(url);
  const gl2 = await page.evaluate(() => !!document.createElement('canvas').getContext('webgl2'));
  logs.push(`[test] webgl2 available: ${gl2}`);
  // Boot is done when the engine reports its renderer.
  const booted = await page.waitForEvent('console', { predicate: m => m.text().startsWith('OpenGL API'), timeout: 180000 }).then(() => true).catch(() => false);
  logs.push(`[test] engine booted: ${booted} after ${Date.now() - t0} ms`);
  await page.waitForTimeout(4000);
  await page.screenshot({ path: `${out}/web_menu.png` });
  await page.mouse.click(800, 466); // Isometric Test Scene
  await page.waitForTimeout(6000);
  await page.screenshot({ path: `${out}/web_scene.png` });
  await page.mouse.click(1100, 560); // click-to-move toward SE-ish
  await page.waitForTimeout(800);
  await page.screenshot({ path: `${out}/web_scene_walking.png` });
  await page.waitForTimeout(3000);
  await page.keyboard.press('Escape');
  await page.waitForTimeout(2000);
  await page.mouse.click(800, 410); // Studio
  await page.waitForTimeout(8000);
  await page.screenshot({ path: `${out}/web_studio.png` });
  await page.keyboard.press('Escape'); // back to menu
  await page.waitForTimeout(2000);
  await page.mouse.click(800, 522); // Language toggle -> Thai (bundled Noto Sans Thai)
  await page.waitForTimeout(1500);
  await page.screenshot({ path: `${out}/web_menu_th.png` });
  const errors = logs.filter(l => /\[(error|pageerror)\]|SCRIPT ERROR/.test(l));
  logs.push(`[test] errors: ${errors.length}`);
  require('fs').writeFileSync(`${out}/web_console.txt`, logs.join('\n'));
  await browser.close();
  process.exit(booted && errors.length === 0 ? 0 : 1);
})();
