// Screenshots every kind of missile in flight round the hero (monsters of the area put down first).
// Usage: node web/tests/missiles.js <out dir> <zone>   (env Q, CAM)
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
  const [out, zone] = [process.argv[2] || '/tmp/shots', process.argv[3] || 'a1z1'];
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const pg = await b.newPage({ viewport: { width: 1280, height: 720 } });
  pg.on('pageerror', (e) => console.log('pageerror', e.message));
  pg.on('response', (r) => { if (r.status() >= 400) console.log('HTTP', r.status(), r.url()); });
  pg.on('console', (m) => { if (m.type() === 'error') console.log('console', m.text()); });
  await pg.goto(`http://localhost:${server.address().port}/web/index.html?q=${process.env.Q || 'medium'}&cam=${process.env.CAM || 1}`);
  await pg.waitForSelector('#title .menu .btn', { timeout: 60000 }).catch(() => {});
  await pg.evaluate(() => window.game.newHero('vanguard', '', false));
  await pg.evaluate(() => window.game.title.hide());
  await pg.waitForTimeout(2500);
  await pg.evaluate(() => window.game.panels.closeTop());
  await pg.evaluate(async (z) => {
    window.game.web.Call('EnterZone', z);
    await window.game.lua.doString(`
      local ns = Web.ns
      local G = ns.Game
      -- Stand where the first pack stood (open ground), with the pack put down.
      local m1 = G.zone.monsters[math.floor(#G.zone.monsters / 2) + 1]
      if m1 then G.player.x, G.player.y = m1.x, m1.y end
      for _, m in ipairs(G.zone.monsters) do m.dead = true; m.deadT = 99 end
      G:UpdateVision(true)
      G.player.life = 1e6
      local kinds = { "arrow", "bone", "knife", "axe", "hammer", "firebolt", "fire_orb", "ice", "venom", "spark", "twister", "arrow" }
      local els = { "phys", "phys", "phys", "phys", "phys", "fire", "fire", "cold", "poison", "light", "phys", "fire" }
      G.missileTest = function()
        local p = G.player
        for i, k in ipairs(kinds) do
          local a = (i - 1) / #kinds * math.pi * 2
          G:SpawnProjectile({ x = p.x + math.cos(a) * 1.5, y = p.y + math.sin(a) * 1.5, vx = math.cos(a) * 2.2, vy = math.sin(a) * 2.2,
            r = 0.2, life = 30, side = 1, pkt = { phys = 1 }, fx = k, element = els[i], pierceAll = true })
        end
      end
      G.missileTest()
    `);
  }, zone);
  for (let k = 0; k < 3; k++) {
    await pg.waitForTimeout(k === 0 ? 1200 : 900);
    await pg.screenshot({ path: path.join(out, `missiles_${zone}_${k}.png`) });
  }
  // Then each kind alone, flying left to right past the hero at its real speed, close up.
  const kinds = ['arrow', 'bone', 'knife', 'axe', 'hammer', 'firebolt', 'fire_orb', 'ice', 'venom', 'spark', 'twister'];
  const els = ['phys', 'phys', 'phys', 'phys', 'phys', 'fire', 'fire', 'cold', 'poison', 'light', 'phys'];
  for (let i = 0; i < kinds.length; i++) {
    await pg.evaluate(async ([k, el]) => {
      await window.game.lua.doString(`
        local G = Web.ns.Game
        local p = G.player
        G.zone.projs = {}
        G:SpawnProjectile({ x = p.x - 1.2, y = p.y + 1.2, vx = 2.4, vy = -2.4, r = 0.2, life = 30, side = 1, pkt = { phys = 1 },
          fx = "${k}", element = "${el}", pierceAll = true })
      `);
    }, [kinds[i], els[i]]);
    await pg.waitForTimeout(700);
    const shot = await pg.screenshot();
    fs.writeFileSync(path.join(out, `one_${kinds[i]}.png`), shot);
  }
  await b.close(); server.close();
});
