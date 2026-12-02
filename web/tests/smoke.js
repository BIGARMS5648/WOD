// Headless smoke test of the browser version: boots, makes a hero, plays a little, screenshots.
// Usage: node web/tests/smoke.js <out dir> [seconds] (serves the repository itself on a free port)
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '..', '..');
const out = process.argv[2] || '/tmp/shots';
const secs = Number(process.argv[3] || 6);
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.jpg': 'image/jpeg',
  '.png': 'image/png', '.glb': 'model/gltf-binary', '.wasm': 'application/wasm', '.ogg': 'audio/ogg', '.woff2': 'font/woff2', '.json': 'application/json' };
const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(req.url.split('?')[0]));
  fs.readFile(p, (err, buf) => {
    if (err) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream' });
    res.end(buf);
  });
});
server.listen(0, async () => {
  const port = server.address().port;
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  page.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') errors.push(m.type() + ': ' + m.text()); });
  page.on('response', (r) => { if (r.status() >= 400) errors.push('HTTP ' + r.status() + ' ' + r.url()); });
  page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
  await page.goto(`http://localhost:${port}/web/index.html?q=${process.env.Q || 'low'}&cam=${process.env.CAM || 1}`);
  await page.waitForSelector('#title .menu .btn', { timeout: 60000 }).catch(() => {});
  await page.screenshot({ path: path.join(out, 'web_title.png') });
  const t0 = Date.now();
  await page.evaluate(() => { window.game.newHero(process_class(), '', false); function process_class() { return window.__cls || 'vanguard'; } }).catch(async () => {
    await page.evaluate(() => window.game.newHero('vanguard', '', false));
  });
  await page.evaluate(() => window.game.title.hide());
  await page.waitForTimeout(1500);
  await page.evaluate(() => window.game.panels.closeTop());
  await page.waitForTimeout(secs * 1000);
  await page.screenshot({ path: path.join(out, 'web_town.png') });
  // Into the first area with auto-play on.
  await page.evaluate(() => { window.game.web.Call('EnterZone', 'a1z1'); window.game.web.Bot(true); window.game.panels.closeTop(); });
  await page.waitForTimeout(secs * 1000);
  await page.screenshot({ path: path.join(out, 'web_field.png') });
  const info = await page.evaluate(() => ({ fps: window.game.snap && window.game.snap.t, zone: window.game.zoneInfo }));
  console.log(JSON.stringify(info));
  console.log(errors.slice(0, 30).join('\n'));
  await browser.close();
  server.close();
});
