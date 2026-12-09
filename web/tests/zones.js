// Screenshots areas of the browser version for checking how they look: each area named, with the
// hero standing at one of its places (landmarks) or at the way in.
// Usage: node web/tests/zones.js <out dir> <zone>[:<place index>] ...   (env Q=low|medium|high, CAM=n, INFO=1, SEED=n, TEX=n)
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '..', '..');
const out = process.argv[2] || '/tmp/shots';
const zones = process.argv.slice(3);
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
  // (CARGS='--flag ...': more switches for the browser, e.g. --enable-precise-memory-info)
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', ...(process.env.CARGS || '').split(' ').filter(Boolean)] });
  const page = await browser.newPage({ viewport: { width: Number(process.env.W || 1280), height: Number(process.env.H || 720) } });
  const errors = [];
  // (each error with the area it came in, and a page error with where in the code)
  let cur = 'start';
  page.on('console', (m) => { if (m.type() === 'error') errors.push(`${m.type()} [${cur}]: ${m.text()}`); });
  page.on('pageerror', (e) => errors.push(`pageerror [${cur}]: ${e.message}\n${(e.stack || '').split('\n').slice(1, 5).join('\n')}`));
  // (INIT='<js>': run in the page before its own scripts, e.g. to set a test switch)
  if (process.env.INIT) await page.addInitScript(process.env.INIT);
  await page.goto(`http://localhost:${port}/web/index.html?q=${process.env.Q || 'low'}&cam=${process.env.CAM || 1}${process.env.TEX ? '&tex=' + process.env.TEX : ''}${process.env.LANG_ ? '&lang=' + process.env.LANG_ : ''}`);
  await page.waitForSelector('#title .menu .btn', { timeout: 60000 }).catch(() => {});
  // (CLS=<class>: another hero than the Vanguard)
  await page.evaluate((c) => window.game.newHero(c, '', false), process.env.CLS || 'vanguard');
  await page.evaluate(() => window.game.title.hide());
  await page.waitForTimeout(1500);
  await page.evaluate(() => window.game.panels.closeTop());
  await page.waitForTimeout(2500);
  if (process.env.MAP) await page.evaluate((m) => { const a = window.game.automap; while (a.mode !== m) a.cycle(); }, Number(process.env.MAP));
  for (const spec of zones) {
    const [zid, which] = spec.split(':');
    cur = spec;
    const t0 = Date.now();
    // Into the area, everything seen, the monsters asleep; the hero stood at a place of it.
    const placed = await page.evaluate(async ([zid, which, mons, seed]) => {
      const lua = window.game.lua;
      // (SEED=n: the same area laid out the same way every run, for comparing pictures)
      if (seed) await lua.doString(`Web.ns.rng.s = ${seed}`);
      // town<n>: the act's town; anything else an area.
      if (/^town\d$/.test(zid)) await window.game.lua.doString(`Web.ns.Game:EnterTown(${zid.slice(4)})`);
      else window.game.web.Call('EnterZone', zid);
      const r = await lua.doString(`
        local ns = Web.ns
        local G = ns.Game
        local z = G.zone
        local m = z.map
        local keep = ${mons ? 'true' : 'false'}
        local target
        if keep then
          -- (the hero kept standing for the picture: an act's monsters would kill a new hero)
          if not G.__keepAlive then
            G.__keepAlive = true
            G.__realDie = G.PlayerDie
            G.PlayerDie = function(self) self.player.life = (self.player.st and self.player.st.maxLife) or 100 end
          end
          -- Beside a pack (of the kind named after "m=", or the first one).
          for _, mo in ipairs(z.monsters) do
            if not target and ("${which || ''}" == "" or "${which || ''}" == "m=" .. (mo.def and mo.def.id or "") or "${which || ''}" == "m") then target = mo end
          end
        else
          for i = #z.monsters, 1, -1 do z.monsters[i] = nil end
        end
        local list = m.places or {}
        local p = list[${which === undefined || which === 'r' || isNaN(Number(which)) ? 0 : Number(which)}]
        for _, q in ipairs(list) do if q.name == "${which}" and not p then p = q end end
        local x, y = m.spawn.x, m.spawn.y
        if p then x, y = p.x, p.y + 6 end
        if ${which === 'r' ? 'true' : 'false'} and m.road then
          -- the middle of the road
          local ks = {}
          for i in pairs(m.road) do ks[#ks + 1] = i end
          table.sort(ks)
          local i = ks[math.floor(#ks / 2)] - 1
          x, y = i % m.w, math.floor(i / m.w)
        end
        if target then x, y = target.x + 3, target.y + 3 end
        local ax, ay = ("${which || ''}"):match("^(%d+),(%d+)$")
        if ax then x, y = tonumber(ax), tonumber(ay) end
        if "${which || ''}" == "hoard" then
          for _, o in ipairs(m.objects) do if o.hoard then x, y = o.x + 3, o.y + 3 end end
          for i = #z.monsters, 1, -1 do z.monsters[i] = nil end
        end
        if "${which || ''}" == "pit" then
          -- Beside the first pit found from the middle of the map.
          local best, bd = nil, 1e9
          for i = 0, m.w * m.h - 1 do
            if m.tiles[i + 1] == 2 then
              local px, py = i % m.w, math.floor(i / m.w)
              local d = (px - m.w / 2) ^ 2 + (py - m.h / 2) ^ 2
              if d < bd then bd, best = d, i end
            end
          end
          if best then x, y = best % m.w + 2, math.floor(best / m.w) + 2 end
        end
        if "${which || ''}" == "wall" then
          -- Just behind a wall as the camera sees it (the wall between the hero and the camera).
          local best, bd = nil, 1e9
          for i = 0, m.w * m.h - 1 do
            local px, py = i % m.w, math.floor(i / m.w)
            if m:walkable(px, py) and m:walkable(px + 1, py + 1) and not m:walkable(px + 2, py + 2) and not m:walkable(px + 3, py + 3)
              and not m:walkable(px + 1, py + 3) and not m:walkable(px + 3, py + 1) then
              local d = (px - m.w / 2) ^ 2 + (py - m.h / 2) ^ 2
              if d < bd then bd, best = d, i end
            end
          end
          if best then x, y = best % m.w, math.floor(best / m.w) end
        end
        if "${which || ''}" == "arch" then
          -- Before the mouth of a passage three tiles wide in a far wall (where the masonry's arch
          -- stands), the nearest to the middle of the map.
          local function wall(px, py) return m:get(px, py) == ns.Map.WALL end
          local best, bd = nil, 1e9
          for i = 0, m.w * m.h - 1 do
            local px, py = i % m.w, math.floor(i / m.w)
            local ok = wall(px, py) and wall(px + 4, py) and not wall(px + 2, py - 1)
            for k = 0, 4 do ok = ok and not wall(px + k, py + 1) and not wall(px + k, py + 2) end
            for k = 1, 3 do ok = ok and not wall(px + k, py) end
            for k = 3, 6 do ok = ok and m:walkable(px + 2, py + k) and m:walkable(px + 3, py + k) end
            local d = (px - m.w / 2) ^ 2 + (py - m.h / 2) ^ 2
            if ok and d < bd then bd, best = d, i end
          end
          if best then x, y = best % m.w + 3, math.floor(best / m.w) + 5 end
        end
        if "${which || ''}" == "behind" then
          -- Just behind a wall (from the camera, which looks from +x, +y), the nearest to the middle:
          -- what the cutaway thins out stands between the camera and the hero.
          local function wall(px, py) return m:get(px, py) == ns.Map.WALL end
          local best, bd = nil, 1e9
          for i = 0, m.w * m.h - 1 do
            local px, py = i % m.w, math.floor(i / m.w)
            local ok = m:walkable(px, py) and m:walkable(px - 1, py) and m:walkable(px, py - 1)
              and wall(px + 1, py + 1) and wall(px + 2, py + 2) and wall(px + 2, py + 1) and wall(px + 1, py + 2)
            local d = (px - m.w / 2) ^ 2 + (py - m.h / 2) ^ 2
            if ok and d < bd then bd, best = d, i end
          end
          if best then x, y = best % m.w + 0.5, math.floor(best / m.w) + 0.5 end
        end
        local nk = ("${which || ''}"):match("^npc_(%a+)$")
        if nk then
          -- Before a townsfolk of that role (npc_quest, npc_vendor, npc_smith, npc_captain).
          for _, o in ipairs(m.objects) do if o.kind == "npc_" .. nk then x, y = o.x + 2, o.y + 2 end end
        end
        if "${which || ''}" == "sidegate" then
          for _, o in ipairs(m.objects) do if o.side then x, y = o.x + 3, o.y + 3 end end
        end
        if "${which || ''}" == "down" then
          -- Before the way down (stairs, a crypt's door, a mine's mouth).
          for _, o in ipairs(m.objects) do if o.kind == "exit" and o.style == "down" then x, y = o.x + 3, o.y + 3 end end
        end
        local want = "${which || ''}"
        if want == "door" or want == "trap" or want == "dooropen" then
          -- In front of the first door (closed: it opens within 2.4 tiles; dooropen: close enough
          -- that it has swung open) or trap.
          local d = want == "dooropen" and 1.6 or 3.4
          for _, o in ipairs(m.objects) do
            if o.kind == (want == "dooropen" and "door" or want) and not target then
              target = o
              if o.kind == "door" then
                x, y = o.x + ((o.axis == "x") and 0 or d), o.y + ((o.axis == "x") and d or 0)
                if not m:walkable(math.floor(x), math.floor(y)) then x, y = o.x - ((o.axis == "x") and 0 or d), o.y - ((o.axis == "x") and d or 0) end
              else
                x, y = o.x + o.dx * 3, o.y + o.dy * 3 + 1.5
              end
            end
          end
        end
        local nx, ny = m:nearestWalkable(math.floor(x), math.floor(y), 12)
        if nx then G.player.x, G.player.y = nx + 0.5, ny + 0.5 end
        return #list .. " places; at " .. math.floor(G.player.x) .. "," .. math.floor(G.player.y)
      `);
      return r;
    }, [zid, which, !!process.env.MONS, Number(process.env.SEED || 0)]).catch((e) => 'eval failed ' + e.message);
    await page.waitForTimeout(Number(process.env.WAIT || 6000));
    // (A new act's opening words shut, and the camera settles back from the story's shot.)
    await page.evaluate(() => { while (window.game.panels.closeTop()) { /* next */ } }).catch(() => {});
    await page.waitForFunction(() => !window.game.world.cine, null, { timeout: 15000 }).catch(() => {});
    await page.waitForTimeout(300);
    const file = path.join(out, `zone_${zid}${which !== undefined ? '_' + which : ''}.png`);
    // PRE='<js>': run in the page before the picture is taken (world = window.game.world).
    // (async: `await import('three')` reaches three.js)
    if (process.env.PRE) { console.log('  pre: ' + await page.evaluate(async (code) => String(await new Function('world', `return (async () => { ${code} })()`)(window.game.world)), process.env.PRE)); await page.waitForTimeout(400); }
    await page.screenshot({ path: file });
    console.log(spec, placed, (Date.now() - t0) + 'ms', file);
    // HEROXY=1: where the hero stands on the screen (pixels).
    if (process.env.HEROXY) console.log('  hero at ' + await page.evaluate(async (hide) => {
      const w = window.game.world;
      const a = w.heroes && w.heroes.avatar && w.heroes.avatar.root;
      const v = a ? a.getWorldPosition(new w.camera.position.constructor()) : null;
      if (hide) w.scene.traverse((o) => { if (o.isInstancedMesh && o.material && o.material.alphaTest > 0) o.visible = false; });
      const p = v || new w.camera.position.constructor(w.heroPos.x + 0.5, 0, w.heroPos.y + 0.5);
      p.project(w.camera);
      return Math.round((p.x + 1) / 2 * innerWidth) + ',' + Math.round((1 - p.y) / 2 * innerHeight);
    }, !!process.env.HIDETREES));
    if (process.env.HIDETREES) { await page.waitForTimeout(500); await page.screenshot({ path: file.replace('.png', '_notrees.png') }); }
    // INFO=1: what one frame drew in all its passes (draw calls, triangles), and the frame time.
    if (process.env.INFO) {
      console.log('  ' + await page.evaluate(async () => {
        const info = window.game.world.renderer.info;
        const frame = () => new Promise((ok) => requestAnimationFrame(ok));
        await frame();
        info.autoReset = false;
        info.reset();
        await frame();
        const { calls, triangles } = info.render;
        info.autoReset = true;
        const at = performance.now();
        let n = 0;
        while (performance.now() - at < 1000) { await frame(); n++; }
        return `${calls} calls, ${triangles} triangles (every pass), ${(1000 / n).toFixed(1)} ms a frame`;
      }));
    }
  }
  console.log(errors.slice(0, 20).join('\n') + (errors.length > 20 ? `\n... ${errors.length} errors in all` : ''));
  await browser.close();
  server.close();
});
