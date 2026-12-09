// Opens every window in the browser version and screenshots each. Usage: node web/tests/panels.js <out dir>
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const root = path.resolve(__dirname, '..', '..');
const out = process.argv[2] || '/tmp/shots';
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.png': 'image/png',
  '.glb': 'model/gltf-binary', '.wasm': 'application/wasm', '.ogg': 'audio/ogg', '.woff2': 'font/woff2' };
const server = http.createServer((req, res) => {
  const p = path.join(root, decodeURIComponent(req.url.split('?')[0]));
  fs.readFile(p, (err, buf) => { if (err) { res.writeHead(404); res.end(); return; } res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream' }); res.end(buf); });
});
const window_lua = (page, code) => page.evaluate((c) => window.game.lua.doString(c), code);
server.listen(0, async () => {
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch({ ignoreDefaultArgs: ['--hide-scrollbars'], args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: Number(process.env.W || 1366), height: Number(process.env.H || 768) } });
  const errors = [];
  page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
  page.on('response', (r) => { if (r.status() >= 400) errors.push('HTTP ' + r.status() + ' ' + r.url()); });
  page.on('console', (m) => { if (m.type() === 'error' && !m.text().includes('404')) errors.push(m.text()); });
  await page.goto(`http://localhost:${server.address().port}/web/index.html?q=low${process.env.LANG_ ? '&lang=' + process.env.LANG_ : ''}`);
  await page.waitForSelector('#title .menu .btn', { timeout: 60000 });
  await page.evaluate(() => { window.game.title.hide(); window.game.newHero('vanguard', '', false); });
  await page.waitForTimeout(3000);
  await page.evaluate(() => { const w = window.game.web; w.Call('GainXp', 2000); w.Call('QuestAccept', 'a1q1'); });
  // Things in the stash to lay out in its tabs.
  await window_lua(page, `
    local ns = Web.ns
    local rng = ns.NewRNG(42)
    local G = ns.Game
    G.vault = G.vault or {}
    for i = 1, 34 do G.vault[#G.vault + 1] = ns.Items.Generate(rng, 10 + i, { rarity = 1 + i % 5 }) end
    -- Three acts reached, for the waygate's tabs.
    G.char.maxAct[G.char.diff] = 3
    -- A hireling, for the mercenary's window.
    G.char.hire = ns.HIRELINGS[1].id
    G.char.merc = { level = 3, xp = 40, equip = {} }
    G.mercSt = nil
    G.char.merc.life = G:MercStats().maxLife
    G:EnsureHire()`);
  const shots = [['inv', ['inv', 'char']], ['skills', ['skills']], ['quests', ['quests']], ['talk', ['talk']], ['vendor', ['vendor', 'inv']],
    ['smith', ['smith']], ['captain', ['captain']], ['vault', ['vault']], ['waygate', ['waygate']], ['auto', ['auto', 'help']], ['merc', ['merc', 'inv']], ['menu', ['menu']], ['forge', ['forge', 'inv']],
    // (name:n opens a window at its n-th tab)
    ['recipes', ['forge:1']], ['codex', ['forge:2']], ['skills2', ['skills:1']], ['skills3', ['skills:2']]];
  for (const [name, list] of shots) {
    await page.evaluate((l) => { const P = window.game.panels; P.closeTop(); for (const n of l) { const [w, tab] = n.split(':'); if (tab) P[w === 'forge' ? 'forgeTab' : 'skillTab'] = Number(tab); P.show(w); } P.tickT = 1; }, list);
    await page.waitForTimeout(400);
    await page.screenshot({ path: path.join(out, 'panel_' + name + '.png') });
    // Words broken across lines or run out of their boxes.
    const bad = await page.evaluate(() => {
      const found = [];
      for (const e of document.querySelectorAll('#panels *')) {
        if (e.children.length || !e.textContent.trim() || !e.offsetParent) continue;
        const cs = getComputedStyle(e);
        const t = e.textContent.trim();
        if (e.scrollWidth > e.clientWidth + 1 && cs.display !== 'inline') found.push('over: ' + t);
        else if (!/\s/.test(t)) {
          const r = document.createRange(); r.selectNodeContents(e);
          const tops = new Set([...r.getClientRects()].map((q) => Math.round(q.top)));
          if (tops.size > 1) found.push('broken: ' + t);
        }
      }
      return found;
    });
    if (bad.length) console.log(name + ': ' + bad.slice(0, 12).join(' | '));
    // (in another language, no Korean left on the screen)
    if (process.env.LANG_ && process.env.LANG_ !== 'ko') {
      const ko = await page.evaluate(() => [...new Set((document.body.innerText.match(/[^\n]*[\uac00-\ud7a3][^\n]*/g) || []).map((l) => l.trim()))]);
      if (ko.length) console.log(name + ' korean: ' + ko.slice(0, 10).join(' | '));
    }
  }
  console.log(errors.slice(0, 20).join('\n') || 'no errors');
  await browser.close(); server.close();
});
