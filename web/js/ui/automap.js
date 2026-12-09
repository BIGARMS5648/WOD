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
  }

  apply() {
    this.el.className = ['off', 'corner', 'over'][this.mode];
  }

  setMap(map, look) {
    this.map = map;
    this.w = map.w; this.h = map.h;
    this.tiles = new Uint8Array(map.w * map.h);
    for (let i = 0; i < this.tiles.length; i++) this.tiles[i] = map.tiles.charCodeAt(i) - 48;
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
    // The edges of the rock as lines along the sides of its tiles, for the map laid over the view
    // (its tiles scaled up five times and more drew the walls as steps of square blocks). Runs
    // along a row or a column are joined into one line.
    const edges = [];
    const open = (x, y) => t(x, y) !== WALL;
    const known = (x, y) => fog && fog[y * w + x];
    for (let y = 0; y <= h; y++) {
      let run = -1, side = 0;
      for (let x = 0; x <= w; x++) {
        // a horizontal edge at the top of (x, y): rock on one side, open ground on the other
        let s = 0;
        if (x < w) {
          const up = y > 0 ? t(x, y - 1) : WALL, dn = y < h ? t(x, y) : WALL;
          if ((up === WALL) !== (dn === WALL) && (up === WALL ? (y < h && known(x, y)) : known(x, y - 1))) s = up === WALL ? 1 : 2;
        }
        if (s !== side) { if (side) edges.push(run, y, x, y); run = x; side = s; }
      }
    }
    for (let x = 0; x <= w; x++) {
      let run = -1, side = 0;
      for (let y = 0; y <= h; y++) {
        let s = 0;
        if (y < h) {
          const lf = x > 0 ? t(x - 1, y) : WALL, rt = x < w ? t(x, y) : WALL;
          if ((lf === WALL) !== (rt === WALL) && (lf === WALL ? (x < w && known(x, y)) : known(x - 1, y))) s = lf === WALL ? 1 : 2;
        }
        if (s !== side) { if (side) edges.push(x, run, x, y); run = y; side = s; }
      }
    }
    this.edges = edges;
  }

  update(dt) {
    if (!this.mode || !this.tiles || !this.game.playing) return;
    const world = this.game.world;
    const hero = world.heroPos;
    if (!hero) return;
    this.repaintT -= dt;
    if (this.repaintT <= 0) { this.repaint(world.fogData); this.repaintT = 0.3; }
    // (inside the rim: the frame's border is not the map's)
    const W = this.el.clientWidth, H = this.el.clientHeight;
    if (this.canvas.width !== W || this.canvas.height !== H) { this.canvas.width = W; this.canvas.height = H; }
    const ctx = this.ctx;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, W, H);
    const over = this.mode === 2;
    const k = over ? Math.max(5, Math.min(W, H) / 70) : Math.max(2.2, W / 75);     // pixels to a tile
    const cx = W / 2, cy = H / 2;
    const hx = hero.x + 0.5, hy = hero.y + 0.5;
    const a = k * R2, b = k * R2 * SQUASH;
    const at = (x, y) => [cx + (x - hx - (y - hy)) * a, cy + (x - hx + (y - hy)) * b];
    // The ground: the picture turned and squashed as the view is.
    ctx.imageSmoothingEnabled = true;
    ctx.globalAlpha = over ? 0.6 : 1;
    ctx.setTransform(a, b, -a, b, cx - (hx - hy) * a, cy - (hx + hy) * b);
    ctx.drawImage(this.paint, 0, 0);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.globalAlpha = 1;
    if (over && this.edges) {
      // The rock's edges drawn over the wash, as the genre's maps draw them.
      const e = this.edges;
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
      ctx.strokeStyle = 'rgba(222,198,146,0.92)';
      ctx.lineWidth = 1.4;
      ctx.stroke();
    }
    const fog = world.fogData;
    const seen = (x, y) => fog && fog[Math.floor(y) * this.w + Math.floor(x)] > 0;
    // Ways out, the waygate, the townsfolk.
    ctx.font = `${over ? 13 : 10}px Kodia, Barun, sans-serif`;
    ctx.textAlign = 'center';
    // (the hero's cross in the middle counts as a name already laid there: a way out's name, the hero
    // standing at it, was written through the cross - "얼+붙은 호수")
    this.placed = [{ x: cx, y: cy + 5, half: 6 }];
    for (const o of this.objects) {
      if (!seen(o.x, o.y) && !this.town) continue;
      const [sx, sy] = at(o.x, o.y);
      if (sx < -40 || sy < -20 || sx > W + 40 || sy > H + 20) continue;
      if (o.kind === 'exit') {
        this.mark(ctx, sx, sy, '#e0b860', 4);
        if (over || this.mode === 1) this.text(ctx, o.name, sx, sy - 7, '#e8c878');
      } else if (o.kind === 'waygate') {
        this.mark(ctx, sx, sy, '#6aa8ff', 4);
        if (over) this.text(ctx, o.name, sx, sy - 7, '#9cc4ff');
      } else if (/^npc_/.test(o.kind) && over) {
        this.mark(ctx, sx, sy, '#d0d0d0', 2.5);
        this.text(ctx, o.name, sx, sy - 6, '#d8d0c0');
      } else if (o.kind === 'herocorpse') {
        this.mark(ctx, sx, sy, '#ff5040', 3.5);
      }
    }
    // Companions, then the hero.
    const snap = this.game.snap;
    if (snap && snap.a) for (const r of snap.a) { const [sx, sy] = at(r[2] + 0.5, r[3] + 0.5); this.mark(ctx, sx, sy, '#70e070', 2.5); }
    ctx.save();
    ctx.translate(cx, cy);
    ctx.strokeStyle = '#ffe070';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(-5, 0); ctx.lineTo(5, 0); ctx.moveTo(0, -5); ctx.lineTo(0, 5);
    ctx.stroke();
    ctx.restore();
  }

  mark(ctx, x, y, color, r) {
    ctx.fillStyle = color;
    ctx.strokeStyle = 'rgba(0,0,0,0.8)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(x, y - r); ctx.lineTo(x + r, y); ctx.lineTo(x, y + r); ctx.lineTo(x - r, y); ctx.closePath();
    ctx.fill(); ctx.stroke();
  }

  // (kept whole inside the map: a name by its edge slides in rather than running off it)
  text(ctx, s, x, y, color) {
    if (!s) return;
    const half = ctx.measureText(s).width / 2 + 3, W = ctx.canvas.width, H = ctx.canvas.height;
    // (a name by the top edge stood with the tops of its letters cut off by the rim)
    const fs = parseFloat(ctx.font) || 10;
    x = Math.max(half, Math.min(W - half, x));
    y = Math.max(fs + 3, Math.min(H - 3, y));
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
