// Ashen Abyss (web): the map of the area as far as it has been seen (M or Tab: in the corner, laid
// over the whole view, off), turned to the quarter view as the ground is: walls and cliffs as bright
// edges, open ground faint, water and the road in their colours; the ways out named, the waygate,
// the townsfolk, the hero's companions and the hero.
const PITCH = 42 * Math.PI / 180;      // world.js CAM_PITCH
const SQUASH = Math.sin(PITCH);
const R2 = Math.SQRT1_2;
const MODE_KEY = 'ashen-abyss-map';
const WALL = 0, FLOOR = 1, PIT = 2, PROP = 3;
// (washes under the lines, not fills: a town ringed by the void showed as a bright violet slab)
const LIQUID = { water: [70, 110, 160], swamp: [80, 110, 60], ice: [130, 165, 195], lava: [210, 80, 30], void: [86, 48, 150] };

export class Automap {
  constructor(game) {
    this.game = game;
    let m = 1;
    try { const v = localStorage.getItem(MODE_KEY); if (v !== null) m = Number(v) || 0; } catch (e) { /* none */ }
    this.mode = m;                       // 0 off, 1 corner, 2 over the view
    this.el = document.createElement('div');
    this.el.id = 'automap';
    this.canvas = document.createElement('canvas');
    this.el.appendChild(this.canvas);
    // Under the names floating over the world, so that nothing of them is hidden.
    const game_ = document.getElementById('game');
    game_.insertBefore(this.el, document.getElementById('labels'));
    this.ctx = this.canvas.getContext('2d');
    this.tiles = null;
    this.paint = document.createElement('canvas');
    this.pctx = this.paint.getContext('2d');
    this.repaintT = 0;
    this.apply();
  }

  cycle() {
    this.mode = (this.mode + 1) % 3;
    try { localStorage.setItem(MODE_KEY, String(this.mode)); } catch (e) { /* none */ }
    this.apply();
    this.repaintT = 0;
    // (the banner and the target's bar keep clear of the map in the corner, or take its room back)
    if (this.game.panels) this.game.panels.placeTop();
  }

  apply() {
    this.el.className = ['off', 'corner', 'over'][this.mode];
  }

  setMap(map, look) {
    this.map = map;
    this.w = map.w; this.h = map.h;
    this.tiles = new Uint8Array(map.w * map.h);
    for (let i = 0; i < this.tiles.length; i++) this.tiles[i] = map.tiles.charCodeAt(i) - 48;
    // What the map laid over the view draws as an edge: rock, and the woods and boulder fields that
    // close the open lands in (a tree or a stone alone in the open, no more than one of its sides
    // against another, is left out); water's edge apart, in its own colour. (Rock alone: on the
    // first beach, ringed by woods and stones, the map over the view showed two short strokes.)
    const W = map.w, H = map.h, tl = this.tiles;
    const at = (x, y) => (x < 0 || y < 0 || x >= W || y >= H) ? WALL : tl[y * W + x];
    this.solid = new Uint8Array(W * H);
    this.wet = new Uint8Array(W * H);
    for (let y = 0; y < H; y++) {
      for (let x = 0; x < W; x++) {
        const i = y * W + x, k = tl[i];
        if (k === WALL) this.solid[i] = 1;
        else if (k === PROP) {
          let n = 0;
          for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const j = at(x + dx, y + dy); if (j === WALL || j === PROP) n++; }
          if (n >= 2) this.solid[i] = 1;
        } else if (k === PIT) this.wet[i] = 1;
      }
    }
    this.road = map.road || null;
    this.liquid = LIQUID[(look && look.liquid) || 'water'];
    this.paint.width = map.w; this.paint.height = map.h;
    this.img = this.pctx.createImageData(map.w, map.h);
    this.objects = map.objects || [];
    this.town = !!(map.info && map.info.town);
    this.repaintT = 0;
  }

  // The picture of what has been seen, one pixel to a tile (redrawn a few times a second).
  repaint(fog) {
    const { w, h, tiles } = this;
    const d = this.img.data;
    const t = (x, y) => (x < 0 || y < 0 || x >= w || y >= h) ? WALL : tiles[y * w + x];
    const lq = this.liquid;
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const i = y * w + x, o = i * 4;
        if (!fog || !fog[i]) { d[o + 3] = 0; continue; }
        const k = tiles[i];
        let r = 0, g = 0, b = 0, a = 0;
        if (k === WALL) {
          // An edge where rock meets open ground.
          if (t(x - 1, y) !== WALL || t(x + 1, y) !== WALL || t(x, y - 1) !== WALL || t(x, y + 1) !== WALL) { r = 214; g = 190; b = 140; a = 235; }
        } else if (k === PIT) { [r, g, b] = lq; a = 105; }
        else if (k === PROP) { r = 120; g = 130; b = 95; a = 90; }
        else if (this.road && this.road.charCodeAt(i) === 49) { r = 185; g = 160; b = 115; a = 120; }
        else { r = 150; g = 140; b = 120; a = 46; }
        d[o] = r; d[o + 1] = g; d[o + 2] = b; d[o + 3] = a;
      }
    }
    this.pctx.putImageData(this.img, 0, 0);
    // The edges of the rock (and of the woods, and the water's) as lines for the map laid over the
    // view, traced between the middles of the tiles (marching squares): a wall that runs aslant is
    // drawn as one slanting line, as the genre's maps draw it, not as the steps of its square tiles.
    // Lines on one line are joined.
    this.edges = this.trace(this.solid, fog);
    this.shore = this.trace(this.wet, fog);
  }

  trace(mask, fog) {
    const { w, h } = this;
    const wall = (x, y) => (x < 0 || y < 0 || x >= w || y >= h) ? (mask === this.solid ? 1 : 0) : mask[y * w + x];
    const known = (x, y) => x >= 0 && y >= 0 && x < w && y < h && fog && fog[y * w + x] && !this.solid[y * w + x] && !this.wet[y * w + x];
    const segs = [];
    // (the four sides' middles of the square between the middles of tiles x..x+1, y..y+1)
    const T = (x, y) => [x + 1, y + 0.5], R = (x, y) => [x + 1.5, y + 1], B = (x, y) => [x + 1, y + 1.5], Lf = (x, y) => [x + 0.5, y + 1];
    const CASES = [[], [[Lf, B]], [[B, R]], [[Lf, R]], [[T, R]], [[T, R], [Lf, B]], [[T, B]], [[Lf, T]],
      [[Lf, T]], [[T, B]], [[Lf, T], [B, R]], [[T, R]], [[Lf, R]], [[B, R]], [[Lf, B]], []];
    for (let y = -1; y < h; y++) {
      for (let x = -1; x < w; x++) {
        const c = wall(x, y) * 8 + wall(x + 1, y) * 4 + wall(x + 1, y + 1) * 2 + wall(x, y + 1);
        if (c === 0 || c === 15) continue;
        if (!known(x, y) && !known(x + 1, y) && !known(x + 1, y + 1) && !known(x, y + 1)) continue;
        for (const [p, q] of CASES[c]) {
          let [x1, y1] = p(x, y), [x2, y2] = q(x, y);
          if (x2 < x1 || (x2 === x1 && y2 < y1)) [x1, y1, x2, y2] = [x2, y2, x1, y1];
          segs.push([x1, y1, x2, y2]);
        }
      }
    }
    // (joined along each line: one key to a line, its pieces in order along it)
    const lines = new Map();
    for (const g of segs) {
      const dx = Math.sign(g[2] - g[0]), dy = Math.sign(g[3] - g[1]);
      const key = dx === 0 ? 'v' + g[0] : dy === 0 ? 'h' + g[1] : (dy > 0 ? 'd' + (g[1] - g[0]) : 'a' + (g[1] + g[0]));
      if (!lines.has(key)) lines.set(key, []);
      lines.get(key).push(g);
    }
    const edges = [];
    for (const list of lines.values()) {
      list.sort((u, v) => u[0] - v[0] || u[1] - v[1]);
      let cur = list[0].slice();
      for (let i = 1; i < list.length; i++) {
        const g = list[i];
        if (g[0] === cur[2] && g[1] === cur[3]) { cur[2] = g[2]; cur[3] = g[3]; } else { edges.push(...cur); cur = g.slice(); }
      }
      edges.push(...cur);
    }
    return edges;
  }

  update(dt) {
    if (!this.mode || !this.tiles || !this.game.playing) return;
    const world = this.game.world;
    const hero = world.heroPos;
    if (!hero) return;
    this.repaintT -= dt;
    if (this.repaintT <= 0) { this.repaint(world.fogData); this.repaintT = 0.3; }
    // (inside the rim: the frame's border is not the map's)
    // (drawn at the screen's own pixels: at the canvas's CSS size a sharp screen showed the lines and
    // the names soft)
    const W = this.el.clientWidth, H = this.el.clientHeight;
    const dpr = Math.min(3, window.devicePixelRatio || 1);
    const PW = Math.round(W * dpr), PH = Math.round(H * dpr);
    if (this.canvas.width !== PW || this.canvas.height !== PH) { this.canvas.width = PW; this.canvas.height = PH; }
    this.cw = W; this.ch = H;
    const ctx = this.ctx;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, W, H);
    const over = this.mode === 2;
    // (laid over the view, the names and marks grow with the windows on a large screen, as the map
    // itself does: at 1920 x 1080 its 13px names read as specks)
    const u = this.u = over ? (Number(document.documentElement.style.getPropertyValue('--ui-up')) || 1) : 1;
    const k = over ? Math.max(5, Math.min(W, H) / 70) : Math.max(2.2, W / 75);     // pixels to a tile
    let cx = W / 2, cy = H / 2;
    // (laid over the view, centred on the hero where it stands on the screen, as Diablo II's is: the
    // console's lift shows the hero above the middle, and a window open at one side moves the view
    // aside, panels.js - the map's mark stood off the hero by both)
    if (over && world.labels) { const s = world.labels.project(hero.x, hero.y, 0); if (s) [cx, cy] = s; }
    const hx = hero.x + 0.5, hy = hero.y + 0.5;
    const a = k * R2, b = k * R2 * SQUASH;
    const at = (x, y) => [cx + (x - hx - (y - hy)) * a, cy + (x - hx + (y - hy)) * b];
    // The ground: the picture turned and squashed as the view is.
    ctx.imageSmoothingEnabled = true;
    ctx.globalAlpha = over ? 0.42 : 1;
    ctx.setTransform(a * dpr, b * dpr, -a * dpr, b * dpr, (cx - (hx - hy) * a) * dpr, (cy - (hx + hy) * b) * dpr);
    ctx.drawImage(this.paint, 0, 0);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.globalAlpha = 1;
    if (over && this.edges) {
      // The rock's edges drawn over the wash, as the genre's maps draw them; the water's in its colour.
      const lq = this.liquid;
      for (const [e, col] of [[this.shore, `rgba(${lq[0] + 50},${lq[1] + 50},${lq[2] + 50},0.9)`], [this.edges, 'rgba(222,198,146,0.92)']]) {
        if (!e || !e.length) continue;
        ctx.beginPath();
        for (let i = 0; i < e.length; i += 4) {
          const [x1, y1] = at(e[i], e[i + 1]), [x2, y2] = at(e[i + 2], e[i + 3]);
          if ((x1 < -10 && x2 < -10) || (x1 > W + 10 && x2 > W + 10) || (y1 < -10 && y2 < -10) || (y1 > H + 10 && y2 > H + 10)) continue;
          ctx.moveTo(x1, y1); ctx.lineTo(x2, y2);
        }
        ctx.lineCap = 'round';
        ctx.strokeStyle = 'rgba(0,0,0,0.55)';
        ctx.lineWidth = 3.2;
        ctx.stroke();
        ctx.strokeStyle = col;
        ctx.lineWidth = 1.4;
        ctx.stroke();
      }
    }
    const fog = world.fogData;
    const seen = (x, y) => fog && fog[Math.floor(y) * this.w + Math.floor(x)] > 0;
    // Ways out, the waygate, the townsfolk.
    // (the corner's names grow with the map on a large screen: 10px under a 289px map read as specks)
    ctx.font = `${over ? Math.round(13 * u) : Math.max(10, Math.round(W / 23))}px ${this.game.lang ? 'KodiaHangul' : 'Kodia'}, Barun, sans-serif`;
    ctx.textAlign = 'center';
    // (the hero's cross in the middle counts as a name already laid there: a way out's name, the hero
    // standing at it, was written through the cross - "얼+붙은 호수")
    this.placed = [{ x: cx, y: cy + 5 * u, half: 6 * u }];
    for (const o of this.objects) {
      if (!seen(o.x, o.y) && !this.town) continue;
      const [sx, sy] = at(o.x, o.y);
      if (sx < -40 || sy < -20 || sx > W + 40 || sy > H + 20) continue;
      if (o.kind === 'exit') {
        this.mark(ctx, sx, sy, '#e0b860', 4);
        if (over || this.mode === 1) this.text(ctx, o.name, sx, sy - 7 * u, '#e8c878', [sx, sy]);
      } else if (o.kind === 'waygate') {
        this.mark(ctx, sx, sy, '#6aa8ff', 4);
        if (over) this.text(ctx, o.name, sx, sy - 7 * u, '#9cc4ff', [sx, sy]);
      } else if (/^npc_/.test(o.kind) && over) {
        // (a mark only, as Diablo II's map: the townsfolk wear their names in the world already, and
        // the map's names were written over those)
        this.mark(ctx, sx, sy, '#d0d0d0', 2.5);
      } else if (o.kind === 'herocorpse') {
        this.mark(ctx, sx, sy, '#ff5040', 3.5);
      }
    }
    // Companions, then the hero.
    const snap = this.game.snap;
    // The quest giver with a task to give or one to hand in: its "!" or "?" in gold, in the corner
    // map too (in a short window the one over its head stood above the top of the view as the hero
    // came into town), and held at the map's edge when it stands beyond it, showing the way.
    if (snap && snap.o) {
      for (const r of snap.o) {
        if (r[1] !== 'npc_quest' || !r[4]) continue;
        let [sx, sy] = at(r[2], r[3]);
        const fs = Math.round((over ? 17 : Math.max(13, W / 15)) * (over ? u : 1));
        sx = Math.max(fs * 0.4, Math.min(W - fs * 0.4, sx));
        sy = Math.max(fs, Math.min(H - 2, sy + fs * 0.35));
        ctx.font = `bold ${fs}px Georgia, serif`;
        ctx.lineWidth = 3.5;
        ctx.strokeStyle = 'rgba(0,0,0,0.9)';
        const g = 0.82 + 0.18 * Math.sin(performance.now() / 160);
        ctx.fillStyle = `rgb(255,${Math.round(196 * g)},${Math.round(40 * g)})`;
        const s = r[4] === 2 ? '?' : '!';
        ctx.strokeText(s, sx, sy);
        ctx.fillText(s, sx, sy);
      }
    }
    if (snap && snap.a) for (const r of snap.a) { const [sx, sy] = at(r[2] + 0.5, r[3] + 0.5); this.mark(ctx, sx, sy, '#70e070', 2.5); }
    ctx.save();
    ctx.translate(cx, cy);
    ctx.strokeStyle = '#ffe070';
    ctx.lineWidth = 2 * u;
    ctx.beginPath();
    ctx.moveTo(-5 * u, 0); ctx.lineTo(5 * u, 0); ctx.moveTo(0, -5 * u); ctx.lineTo(0, 5 * u);
    ctx.stroke();
    ctx.restore();
  }

  mark(ctx, x, y, color, r) {
    r *= this.u || 1;
    ctx.fillStyle = color;
    ctx.strokeStyle = 'rgba(0,0,0,0.8)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(x, y - r); ctx.lineTo(x + r, y); ctx.lineTo(x, y + r); ctx.lineTo(x - r, y); ctx.closePath();
    ctx.fill(); ctx.stroke();
  }

  // (kept whole inside the map: a name by its edge slides in rather than running off it)
  text(ctx, s, x, y, color, mark) {
    if (!s) return;
    const half = ctx.measureText(s).width / 2 + 3, W = this.cw, H = this.ch;
    // (a name by the top edge stood with the tops of its letters cut off by the rim)
    const fs = parseFloat(ctx.font) || 10;
    x = Math.max(half, Math.min(W - half, x));
    y = Math.max(fs + 3, Math.min(H - 3, y));
    // (a way out by the top edge: its name, pushed down off the rim, was written over its own mark -
    // there it goes under the mark instead)
    if (mark) {
      const r = 4 * (this.u || 1);
      if (Math.abs(x - mark[0]) < half + r && y + fs * 0.15 > mark[1] - r && y - fs * 0.8 < mark[1] + r) y = Math.min(H - 3, mark[1] + r + fs);
    }
    // (two names side by side in the small corner map ran into one another: the second goes under
    // its mark, or is left out)
    const hits = (yy) => (this.placed || []).some((r) => Math.abs(r.x - x) < r.half + half && Math.abs(r.y - yy) < fs + 1);
    if (hits(y)) {
      const below = Math.min(H - 3, y + fs + 12);
      if (hits(below)) return;
      y = below;
    }
    if (this.placed) this.placed.push({ x, y, half });
    ctx.lineWidth = 3;
    ctx.strokeStyle = 'rgba(0,0,0,0.85)';
    ctx.strokeText(s, x, y);
    ctx.fillStyle = color;
    ctx.fillText(s, x, y);
  }
}
