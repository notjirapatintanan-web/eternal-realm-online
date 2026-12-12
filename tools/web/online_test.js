// Phase 03 browser test: two Chromium tabs (two accounts) play the WEB build
// online against a running zone server and the real Supabase project.
// Usage: ER_A_EMAIL=.. ER_A_PASSWORD=.. ER_B_EMAIL=.. ER_B_PASSWORD=.. \
//   node tools/web/online_test.js <out_dir> http://127.0.0.1:8060/index.html
// Each account must already have a character in slot 1. Exit 1 on failure.
const { chromium } = require('playwright');
const out = process.argv[2], url = process.argv[3];
const checks = [];
const check = (ok, msg) => { checks.push(`[check] ${ok ? 'PASS' : 'FAIL'} ${msg}`); return ok; };

async function player(browser, tag, email, password) {
  const ctx = await browser.newContext({ viewport: { width: 1600, height: 900 } });
  const page = await ctx.newPage();
  const logs = [];
  page.on('console', m => logs.push(`[${tag}] ${m.text()}`));
  page.on('pageerror', e => logs.push(`[${tag} pageerror] ${e.message}`));
  const booted = page.waitForEvent('console', { predicate: m => /^OpenGL API/.test(m.text()), timeout: 180000 });
  await page.goto(url);
  await booted;
  await page.waitForTimeout(3000);
  await page.mouse.click(800, 301);            // main menu: Play Online
  await page.waitForTimeout(3000);
  await page.mouse.click(800, 390);            // e-mail field
  await page.keyboard.type(email, { delay: 15 });
  await page.mouse.click(800, 460);            // password field
  await page.keyboard.type(password, { delay: 15 });
  await page.keyboard.press('Enter');          // sign in
  await page.waitForTimeout(6000);
  await page.screenshot({ path: `${out}/${tag}_characters.png` });
  return { page, logs };
}

(async () => {
  const proxy = process.env.HTTPS_PROXY ? { server: process.env.HTTPS_PROXY, bypass: '127.0.0.1,localhost' } : undefined;
  const browser = await chromium.launch({ proxy, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const a = await player(browser, 'a', process.env.ER_A_EMAIL, process.env.ER_A_PASSWORD);
  const b = await player(browser, 'b', process.env.ER_B_EMAIL, process.env.ER_B_PASSWORD);
  const enterY = Number(process.env.ER_ENTER_Y || 0);
  for (const p of [a, b]) {
    await p.page.mouse.click(800, Number(process.env.ER_SLOT1_Y || 0));   // slot 1
    await p.page.waitForTimeout(500);
    await p.page.mouse.click(800, enterY);                                // Enter the world
  }
  await a.page.waitForTimeout(9000);
  await a.page.mouse.click(900, 560);          // A walks (click the ground)
  await a.page.waitForTimeout(3000);
  await a.page.keyboard.press('Enter');        // focus chat
  await a.page.keyboard.type('hi from the browser', { delay: 20 });
  await a.page.keyboard.press('Enter');
  await a.page.waitForTimeout(3000);
  await a.page.screenshot({ path: `${out}/a_world.png` });
  await b.page.screenshot({ path: `${out}/b_world.png` });
  const all = a.logs.concat(b.logs);
  require('fs').writeFileSync(`${out}/online_console.txt`, all.join('\n'));
  const errors = all.filter(l => /pageerror|SCRIPT ERROR|USER ERROR/.test(l));
  check(errors.length === 0, `no script/page errors (${errors.length})`);
  console.log(checks.join('\n'));
  await browser.close();
  process.exit(checks.every(c => c.includes('PASS')) ? 0 : 1);
})();
