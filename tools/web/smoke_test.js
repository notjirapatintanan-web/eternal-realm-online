// Web smoke test: loads the Godot web export in Chromium (software WebGL 2),
// plays the prototype (Greenwood Village G02 -> bridge -> South Entrance link -> field -> Tab combat ->
// save), reloads the page to prove the save persists in IndexedDB, then checks
// the Phase 01 tools and the Thai menu. Records console output + screenshots.
// Usage: node tools/web/smoke_test.js <out_dir> http://127.0.0.1:8060/index.html
// Needs the `playwright` npm package and a Chromium build. Exit 1 on failure.
const { chromium } = require('playwright');
const fs = require('fs');
const out = process.argv[2], url = process.argv[3];
const checks = [];
const check = (ok, msg) => { checks.push(`[check] ${ok ? 'PASS' : 'FAIL'} ${msg}`); return ok; };

(async () => {
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const context = await browser.newContext({ viewport: { width: 1600, height: 900 } });
  const page = await context.newPage();
  const logs = [];
  const T0 = Date.now(); page.on("console", m => logs.push(`[${m.type()}] +${((Date.now()-T0)/1000).toFixed(1)}s ${m.text()}`));
  page.on('pageerror', e => logs.push(`[pageerror] ${e.message}`));
  const waitLog = (re, timeout) => page.waitForEvent('console', { predicate: m => re.test(m.text()), timeout }).then(m => m.text()).catch(() => null);
  const boot = async () => {
    const t0 = Date.now();
    const ok = await waitLog(/^OpenGL API/, 180000);
    logs.push(`[test] engine booted: ${!!ok} after ${Date.now() - t0} ms`);
    return !!ok;
  };
  const shot = n => page.screenshot({ path: `${out}/${n}.png` });

  let bootP = boot();
  await page.goto(url);
  const gl2 = await page.evaluate(() => !!document.createElement('canvas').getContext('webgl2'));
  logs.push(`[test] webgl2 available: ${gl2}`);
  const booted = check(await bootP, 'engine boots');
  await page.waitForTimeout(4000);
  await shot('web_menu');

  // --- Phase 02: play
  await page.mouse.click(800, 357); // Start / Continue - Greenwood (P03: 'Play Online' sits above it)
  await page.waitForTimeout(7000);
  await shot('web_game_village');
  // Greenwood Village G02 (48x48): spawn (24.5,27.5) -> straight south along
  // x~24 through the square, over the stone bridge, to the South Entrance
  // prototype link (rect [22,47,4,1]) -> Greenwood Outskirts. Camera zoom 1.3,
  // offset -60 px, so the player's feet sit at (800, 528). Each click is the
  // screen offset of a world step of (0, +2) tiles: (-166, +83) -> (634, 611),
  // clear of the HUD message log (bottom-left) and the hotbar. 27.5 + 2k
  // reaches y = 47.5 (inside the link rect, still on the map) at k = 10.
  const toField = waitLog(/^\[save\] OK map=map_greenwood_outskirts/, 90000);
  let arrived = null;
  toField.then(v => { arrived = v; });
  for (let i = 0; i < 14 && !arrived; i++) {
    await page.mouse.click(634, 611);
    await page.waitForTimeout(3000);
    if (i === 2) await shot('web_game_walking');
    if (i === 5) await shot('web_game_bridge');
  }
  await toField;
  check(!!arrived, 'walked over the bridge to the South Entrance link -> Greenwood Outskirts (autosave on map change)');
  await page.waitForTimeout(2500);
  await shot('web_game_field');
  // Walk into the field (monster spawns are random per session), then fight with Tab.
  // Screen offset of a world step (+5, 0) at zoom 1.3: (416, 208).
  await page.mouse.click(1216, 736);
  await page.waitForTimeout(4000);
  for (let i = 0; i < 10; i++) {
    await page.keyboard.press('Tab');
    await page.waitForTimeout(3000);
    if (i === 1) await shot('web_game_combat');
  }
  await shot('web_game_after_combat');
  await page.keyboard.press('i');
  await page.waitForTimeout(1200);
  await shot('web_game_inventory');
  await page.keyboard.press('i');
  // Esc -> menu window -> "Save and return to main menu"
  const saved = waitLog(/^\[save\] OK/, 20000);
  await page.keyboard.press('Escape');
  await page.waitForTimeout(800);
  await shot('web_game_menu_window');
  await page.mouse.click(800, 577);   // last button: "Save and return to main menu" (G04 added Effects + Lighting above it)
  const saveLine = await saved;
  check(!!saveLine, `saved when returning to the menu: ${saveLine}`);
  const prog = saveLine && saveLine.match(/level=(\d+) exp=(\d+) gold=(\d+)/);
  check(!!(prog && (+prog[1] > 1 || +prog[2] > 0)), `combat gave EXP (level/exp/gold: ${prog && prog.slice(1).join('/')})`);
  // --- Reload IMMEDIATELY: the save must survive even though IndexedDB is
  // written asynchronously (LocalSave also mirrors to localStorage).
  bootP = boot();
  const menuLine = waitLog(/^\[menu\] local save found/, 200000);
  await page.reload();
  await bootP;
  const found = await menuLine;
  const m1 = saveLine && saveLine.match(/map=(\S+) level=(\d+) exp=\d+ gold=(\d+)/);
  const m2 = found && found.match(/level=(\d+) map=(\S+) gold=(\d+)/);
  check(!!(m1 && m2 && m1[1] === m2[2] && m1[2] === m2[1] && m1[3] === m2[3]), `save survives a page reload (saved: ${m1 && m1.slice(1).join('/')}, loaded: ${m2 && [m2[2], m2[1], m2[3]].join('/')})`);
  await page.waitForTimeout(3000);
  await shot('web_menu_after_reload');
  await page.mouse.click(800, 357); // Continue
  await page.waitForTimeout(7000);
  await shot('web_game_continued');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(800);
  await page.mouse.click(800, 577);   // last button: "Save and return to main menu" (G04 added Effects + Lighting above it)
  await page.waitForTimeout(3000);

  // --- Phase 01 regression: test scene, Studio, Thai menu
  await page.mouse.click(800, 576); // Isometric Test Scene
  await page.waitForTimeout(6000);
  await page.mouse.click(1100, 560);
  await page.waitForTimeout(1500);
  await shot('web_scene_walking');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(2000);
  await page.mouse.click(800, 520); // Studio
  await page.waitForTimeout(8000);
  await shot('web_studio');
  await page.keyboard.press('Escape');
  await page.waitForTimeout(2000);
  await page.mouse.click(800, 632); // Language -> Thai
  await page.waitForTimeout(1500);
  await shot('web_menu_th');

  const errors = logs.filter(l => /\[(error|pageerror)\]|SCRIPT ERROR/.test(l));
  check(errors.length === 0, `no console errors (${errors.length})`);
  const all = logs.concat(checks);
  fs.writeFileSync(`${out}/web_console.txt`, all.join('\n'));
  checks.forEach(c => console.log(c));
  await browser.close();
  process.exit(booted && checks.every(c => c.includes('PASS')) ? 0 : 1);
})();
