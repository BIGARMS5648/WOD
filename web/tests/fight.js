// Screenshots a fight: the hero (auto-play on) beside a pack in an area, a few frames apart.
// Usage: node web/tests/fight.js <out dir> <zone> [class]   (env Q, CAM, W, H, LVL, SKP, KIND, N, GAP)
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
  const [out, zone, cls] = [process.argv[2] || '/tmp/shots', process.argv[3] || 'a1z1', process.argv[4] || 'vanguard'];
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const pg = await b.newPage({ viewport: { width: Number(process.env.W || 1280), height: Number(process.env.H || 720) } });
  // (INIT='js': run in the page before the game's own scripts, to try a setting)
  if (process.env.INIT) await pg.addInitScript(process.env.INIT);
  pg.on('pageerror', (e) => console.log('pageerror', e.message));
  pg.on('response', (r) => { if (r.status() >= 400) console.log('HTTP', r.status(), r.url()); });
  await pg.goto(`http://localhost:${server.address().port}/web/index.html?q=${process.env.Q || 'medium'}&cam=${process.env.CAM || 1}${process.env.LANG_ ? "&lang=" + process.env.LANG_ : ""}`);
  await pg.waitForSelector('#title .menu .btn', { timeout: 60000 }).catch(() => {});
  await pg.evaluate((c) => window.game.newHero(c, '', false), cls);
  await pg.evaluate(() => window.game.title.hide());
  // (until the area is built: the veil over the view lifts once it is)
  const built = () => pg.waitForFunction(() => window.game.world.terrain && !document.getElementById('veil').classList.contains('on'), null, { timeout: 120000 }).catch(() => {});
  await built();
  await pg.waitForTimeout(1000);
  await pg.evaluate(() => window.game.panels.closeTop());
  // (KIND=reaver: beside the first pack of that kind instead of the first champion)
  await pg.evaluate(async ([z, kind, lv, skp]) => {
    window.game.web.Call('EnterZone', z);
    await window.game.lua.doString(`
      local ns = Web.ns
      local G = ns.Game
      -- A sturdier hero, beside the first pack.
      -- (LVL=n for a later act's areas)
      local lvl = ${lv}
      G.char.level = lvl
      -- (SKP=1: the points of those levels to spend too, so the bot fights with the build's skills)
      if ${skp ? 'true' : 'false'} then G.char.skillPts = (G.char.skillPts or 0) + lvl - 1 end
      for k in pairs(G.char.stats) do G.char.stats[k] = G.char.stats[k] + math.max(20, lvl * 2) end
      G:Recalc()
      G.player.life = G.player.st.maxLife
      local m = G.zone.monsters[1]
      local kind = ${JSON.stringify(kind)}
      for _, x in ipairs(G.zone.monsters) do
        if (kind ~= '' and x.def.id == kind) or (kind == '' and (x.rarity or 0) >= 1) then m = x; break end
      end
      local nx, ny = G.zone.map:nearestWalkable(math.floor(m.x + 4), math.floor(m.y + 4), 8)
      G.player.x, G.player.y = nx + 0.5, ny + 0.5
      G:UpdateVision(true)
    `);
    window.game.web.Bot(true);
  }, [zone, process.env.KIND || '', Number(process.env.LVL || 12), !!process.env.SKP]);
  await pg.waitForTimeout(500);
  await built();
  // (N=frames, GAP=ms between them: a close look at a blow's few frames)
  const n = Number(process.env.N || 4), gap = Number(process.env.GAP || 1200);
  for (let k = 0; k < n; k++) {
    await pg.waitForTimeout(k === 0 ? 5000 : gap);
    await pg.screenshot({ path: path.join(out, `fight_${zone}_${k}.png`) });
  }
  await b.close(); server.close();
});
