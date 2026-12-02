// Screenshots the bags with a mix of things in them: node web/tests/bag.js <out png>
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const root = path.resolve(__dirname, '..', '..');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.jpg': 'image/jpeg',
  '.png': 'image/png', '.glb': 'model/gltf-binary', '.wasm': 'application/wasm', '.ogg': 'audio/ogg', '.woff2': 'font/woff2', '.json': 'application/json' };
const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(req.url.split('?')[0]));
  fs.readFile(p, (e, b) => { if (e) { res.writeHead(404); res.end(); return; } res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream' }); res.end(b); });
});
server.listen(0, async () => {
  const out = process.argv[2] || '/tmp/bag.png';
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const pg = await b.newPage({ viewport: { width: Number(process.env.W || 1366), height: Number(process.env.H || 768) } });
  pg.on('pageerror', (e) => console.log('pageerror', e.message));
  await pg.goto(`http://localhost:${server.address().port}/web/index.html?q=low`);
  await pg.waitForSelector('#title .menu .btn', { timeout: 60000 }).catch(() => {});
  await pg.evaluate(() => window.game.newHero('vanguard', '', false));
  await pg.evaluate(() => window.game.title.hide());
  await pg.waitForTimeout(1500);
  pg.on('console', (m) => console.log('console', m.text()));
  await pg.evaluate(async () => {
    await window.game.lua.doString(`
      local ns = Web.ns
      local G, Items = ns.Game, ns.Items
      local rng = ns.NewRNG(11)
      for _ = 1, 30 do
        local it = Items.Generate(rng, 25, { class = "vanguard" })
        if G:CanCarry(it) then G.char.inv[#G.char.inv + 1] = it end
      end
      G.char.inv[#G.char.inv + 1] = Items.LightKey(30)
      return #G.char.inv
    `).then((n) => console.log('items in bag', n));
    window.game.panels.closeTop();
    window.game.panels.show('inv');
  });
  await pg.waitForTimeout(1500);
  await pg.screenshot({ path: out });
  await b.close(); server.close();
});
