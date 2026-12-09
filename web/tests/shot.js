// Screenshots a page of the web folder: node web/tests/shot.js <page path> <out png> [wait ms] [w] [h]
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const root = path.resolve(__dirname, '..', '..');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.webp': 'image/webp', '.glb': 'model/gltf-binary', '.png': 'image/png', '.jpg': 'image/jpeg', '.woff2': 'font/woff2', '.ogg': 'audio/ogg', '.mp3': 'audio/mpeg', '.wasm': 'application/wasm' };
const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(req.url.split('?')[0]));
  fs.readFile(p, (e, b) => { if (e) { res.writeHead(404); res.end(); return; } res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream' }); res.end(b); });
});
server.listen(0, async () => {
  const [page_, out, wait, w, h] = process.argv.slice(2);
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const pg = await b.newPage({ viewport: { width: Number(w || 1600), height: Number(h || 1000) } });
  pg.on('pageerror', (e) => console.log('pageerror', e.message));
  await pg.goto(`http://localhost:${server.address().port}/${page_}`);
  await pg.waitForFunction(() => window.ready, null, { timeout: 120000 }).catch(() => console.log('not ready'));
  await pg.waitForTimeout(Number(wait || 1500));
  await pg.screenshot({ path: out });
  await b.close(); server.close();
});
