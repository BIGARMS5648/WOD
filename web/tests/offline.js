// The service worker (web/sw.js): a first visit into town, then the same page with the network cut,
// into town again. Usage: node web/tests/offline.js <out dir>   (exit 1 when the second visit asked
// the server for anything, failed to reach town, or the page threw)
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const root = path.resolve(__dirname, '..', '..');
const out = process.argv[2] || '/tmp/shots';
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.png': 'image/png',
  '.glb': 'model/gltf-binary', '.wasm': 'application/wasm', '.ogg': 'audio/ogg', '.woff2': 'font/woff2', '.webmanifest': 'application/manifest+json' };
let served = 0;
const server = http.createServer((req, res) => {
  served++;
  const p = path.join(root, decodeURIComponent(req.url.split('?')[0]));
  fs.readFile(p, (err, buf) => { if (err) { res.writeHead(404); res.end(); return; } res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream' }); res.end(buf); });
});
const inTown = (page) => page.waitForFunction(() => window.game.world.terrain && !document.getElementById('veil').classList.contains('on'), null, { timeout: 120000 });
server.listen(0, async () => {
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
  // (?sw=1: a browser driven by a test registers no worker otherwise)
  const url = `http://localhost:${server.address().port}/web/index.html?sw=1&q=low`;
  await page.goto(url);
  await page.waitForSelector('#title .menu .btn', { timeout: 90000 });
  await page.evaluate(() => navigator.serviceWorker.ready);
  // (the worker takes the page over from its next load)
  await page.reload();
  await page.waitForSelector('#title .menu .btn', { timeout: 90000 });
  await page.evaluate(() => { window.game.title.hide(); window.game.newHero('vanguard', '', false); });
  await inTown(page);
  await page.waitForTimeout(3000);
  const kept = await page.evaluate(async () => { let n = 0; for (const k of await caches.keys()) n += (await (await caches.open(k)).keys()).length; return n; });
  await ctx.setOffline(true);
  const before = served;
  const failed = [];
  page.on('requestfailed', (r) => failed.push(r.url()));
  await page.reload();
  await page.waitForSelector('#title .menu .btn', { timeout: 90000 });
  await page.evaluate(() => { window.game.title.hide(); window.game.newHero('vanguard', '', false); });
  let ok = true;
  await inTown(page).catch(() => { ok = false; });
  await page.waitForTimeout(3000);
  await page.screenshot({ path: path.join(out, 'offline_town.png') });
  console.log(`kept ${kept} files; offline: ${served - before} asked of the server, ${failed.length} failed, in town ${ok}`);
  for (const f of failed.slice(0, 10)) console.log('  failed', f);
  for (const e of errors) console.log(' ', e);
  await browser.close(); server.close();
  process.exit(ok && served === before && !failed.length && !errors.length ? 0 : 1);
});
