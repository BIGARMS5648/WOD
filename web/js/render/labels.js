// Ashen Abyss (web): text over the world (names, drop labels, life bars, damage), as HTML
// so Korean text stays sharp at any size. Elements are pooled and moved each frame.
import * as THREE from 'three';
import { safe } from '../ui/kit.js';

const v = new THREE.Vector3();
// A life bar's liquid by the colour asked for (game.css): a unique's gold, a boss's amber, a
// hireling's green; any other the console's red.
const BAR_LOOK = { '#e8c070': 'u', '#ff8a30': 'b', '#3fd84c': 'g' };
let numbersOn = true;
try { numbersOn = localStorage.getItem('ashen-abyss-numbers') !== '0'; } catch (e) { /* storage unavailable */ }

export class Labels {
  static get numbers() { return numbersOn; }
  static set numbers(on) {
    numbersOn = !!on;
    try { localStorage.setItem('ashen-abyss-numbers', on ? '1' : '0'); } catch (e) { /* storage unavailable */ }
  }

  constructor(root) {
    this.root = root;
    this.pools = {};
    this.used = {};
    this.floats = [];
    this.camera = null;
    this.w = 1; this.h = 1;
    this.sa = { t: 0, r: 0, b: 0, l: 0 };
    this.plates = [];
    this.tags = [];
    this.widths = new Map();
    this.measure = null;
    this.up = 1;
    // (measured again once a font arrives: the widths taken in the fallback's are not its)
    if (document.fonts && document.fonts.addEventListener) document.fonts.addEventListener('loadingdone', () => this.widths.clear());
  }

  // A ground name's width on the screen, its box included (measured in the labels' own font, once
  // per name: an estimate by the number of letters left wide gaps between short names and let long
  // ones run into each other).
  tagWidth(text) {
    let w = this.widths.get(text);
    if (w) return w;
    if (!this.measure) {
      this.measure = document.createElement('canvas').getContext('2d');
      const probe = this.el('drop');
      const cs = getComputedStyle(probe);
      this.measure.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
      this.used.drop--;
      probe.style.display = 'none';
    }
    w = Math.ceil(this.measure.measureText(text).width) + 12;
    if (this.widths.size > 2000) this.widths.clear();
    this.widths.set(text, w);
    return w;
  }

  // A rising number's or word's width on the screen, in its own font (a small screen sets it smaller).
  floatWidth(text, big) {
    const key = (big ? '!' : '') + text;
    let w = this.widths.get(key);
    if (w) return w;
    const probe = this.floatProbe || (this.floatProbe = document.createElement('div'));
    if (!probe.parentNode) { probe.style.cssText = 'position:absolute;left:0;top:0;visibility:hidden;transform:none'; this.root.appendChild(probe); }
    probe.className = big ? 'lbl dmg crit' : 'lbl dmg';
    const cs = getComputedStyle(probe);
    const m = this.floatMeasure || (this.floatMeasure = document.createElement('canvas').getContext('2d'));
    m.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
    w = Math.ceil(m.measureText(text).width);
    this.widths.set(key, w);
    return w;
  }

  setView(camera, w, h) {
    this.camera = camera; this.w = w; this.h = h;
    // (on a large screen the names are set larger, as the windows are: panels.js uiUp, --ui-up)
    const up = Math.max(1, Math.min(1.3, window.innerHeight / 860, window.innerWidth / 1500));
    if (Math.abs(up - this.up) > 0.001) { this.up = up; this.measure = null; this.widths.clear(); }
  }

  // World point (game x, y and height) to screen pixels, or null behind the camera / off screen.
  project(x, y, z) {
    v.set(x, z, y).project(this.camera);
    if (v.z > 1 || v.z < -1) return null;
    const sx = (v.x * 0.5 + 0.5) * this.w, sy = (-v.y * 0.5 + 0.5) * this.h;
    if (sx < -200 || sy < -100 || sx > this.w + 200 || sy > this.h + 100) return null;
    return [sx, sy];
  }

  begin() {
    for (const k in this.used) this.used[k] = 0;
    const st = document.documentElement.style;
    this.hud = Number(st.getPropertyValue('--hud-s')) || 1;
    this.hudOx = Number(st.getPropertyValue('--hud-ox')) || 0;
    // (on a phone, the edges its notch, rounded corners and home bar take: names keep inside them,
    // and the console stands above the home bar)
    this.sa = safe();
    // The map in the corner, which names keep clear of (in the labels' own coordinates).
    const map = document.getElementById('automap');
    this.mapRect = null;
    if (map && map.classList.contains('corner')) {
      const r = map.getBoundingClientRect(), o = this.root.getBoundingClientRect();
      if (r.width > 0) this.mapRect = { l: r.left - o.left - 3, t: r.top - o.top - 3, r: r.right - o.left + 3, b: r.bottom - o.top + 3 };
    }
    // The life bar of what is under the pointer, at the top: names there go below it (as Diablo's
    // own bar hides what lies behind it), so that its words are never written over.
    const tg = document.getElementById('target');
    this.barRect = null;
    if (tg && tg.style.display !== 'none' && !tg.classList.contains('hidden')) {
      const r = tg.getBoundingClientRect(), o = this.root.getBoundingClientRect();
      // (with the plate under the bar, which may reach past the bar's ends)
      const q = tg.lastChild && tg.lastChild.offsetParent ? tg.lastChild.getBoundingClientRect() : r;
      if (r.width > 0) this.barRect = { l: Math.min(r.left, q.left) - o.left - 4, t: r.top - o.top - 4, r: Math.max(r.right, q.right) - o.left + 4, b: Math.max(r.bottom, q.bottom) - o.top + 4 };
    }
    // The area's name and the hunt's line in the top corner: a name laid beside them read as a
    // third line of theirs.
    const zl = document.getElementById('zoneline');
    this.lineRect = null;
    if (zl && zl.offsetParent && zl.textContent.trim()) {
      const r = zl.getBoundingClientRect(), o = this.root.getBoundingClientRect();
      if (r.width > 0) this.lineRect = { l: r.left - o.left - 10, t: r.top - o.top - 4, r: r.right - o.left + 10, b: r.bottom - o.top + 4 };
    }
    // (and the hireling's portrait and what the hero has on, in the other top corner)
    this.mercRect = null;
    for (const id of ['merc', 'buffs']) {
      const mc = document.getElementById(id);
      if (!mc || mc.classList.contains('hidden')) continue;
      const r = mc.getBoundingClientRect(), o = this.root.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) continue;
      const q = { l: r.left - o.left - 6, t: r.top - o.top - 4, r: r.right - o.left + 6, b: r.bottom - o.top + 4 }, m = this.mercRect;
      this.mercRect = m ? { l: Math.min(m.l, q.l), t: Math.min(m.t, q.t), r: Math.max(m.r, q.r), b: Math.max(m.b, q.b) } : q;
    }
    // The open windows: what stands under one has its name hidden with it, and a name reaching in
    // under a window's edge slides out beside it (a townsman's was cut in half by the edge).
    this.panelRects = [];
    for (const pn of document.querySelectorAll('#panels > .panel')) {
      const r = pn.getBoundingClientRect(), o = this.root.getBoundingClientRect();
      if (r.width > 0 && r.height > 0) this.panelRects.push({ l: r.left - o.left - 2, t: r.top - o.top - 2, r: r.right - o.left + 2, b: r.bottom - o.top + 2 });
    }
    // (and the banner under it - an area's name on entering, a new level, a boss's name and words:
    // a name it lies over is hidden while it stands, as it is gone in a moment; pushed down below it,
    // a chest's name came to rest by the hero, far from the chest)
    const bn = document.getElementById('banner');
    this.bannerRect = null;
    if (bn && !bn.classList.contains('hidden') && !bn.classList.contains('under') && Number(bn.style.opacity || 0) > 0.05) {
      const r = bn.getBoundingClientRect(), o = this.root.getBoundingClientRect();
      if (r.width > 0) this.bannerRect = { l: r.left - o.left - 4, t: r.top - o.top - 4, r: r.right - o.left + 4, b: r.bottom - o.top + 4 };
    }
    // (and the log's lines at the bottom left, read here with the rest before anything is moved)
    this.logLines = [];
    const log = document.getElementById('log');
    if (log && !log.classList.contains('off') && !log.classList.contains('hidden')) {
      const o = this.root.getBoundingClientRect();
      for (const d of log.children) {
        if (Number(d.style.opacity || 1) < 0.02) { if (d.classList.contains('yield')) d.classList.remove('yield'); continue; }
        const r = d.getBoundingClientRect();
        if (r.width > 0) this.logLines.push({ d, l: r.left - o.left, t: r.top - o.top, r: r.right - o.left, b: r.bottom - o.top });
      }
    }
  }

  // Whether a box (centred at cx, resting on bottom) lies under the banner.
  underBanner(cx, bottom, w, h) {
    const z = this.bannerRect;
    return !!z && !(cx + w / 2 < z.l || cx - w / 2 > z.r || bottom < z.t || bottom - h > z.b);
  }

  // Keeps a name's box [cx ± w/2, bottom - h .. bottom] off the map in the corner: beside it if
  // what it names is beside the map, below it if below. Returns the new [cx, bottom].
  clearOfMap(cx, bottom, w, h) {
    const m = this.mapRect;
    if (m && !(cx + w / 2 < m.l || cx - w / 2 > m.r || bottom < m.t || bottom - h > m.b)) {
      if (cx < m.l) cx = m.l - w / 2 - 1;
      else bottom = Math.max(bottom, m.b + h + 1);
    }
    // (and below the target's bar at the top, the area's line and the hireling's portrait)
    return [cx, this.below(cx, bottom, w, h, [this.barRect, this.lineRect, this.mercRect])];
  }

  // A box's bottom brought below each of these it lies on, again for each the last move left it on
  // (brought under the area's line in the corner, a name came to lie on the banner set under it).
  below(cx, bottom, w, h, zones) {
    for (let pass = 0; pass < 4; pass++) {
      let moved = false;
      for (const z of zones) {
        if (z && !(cx + w / 2 < z.l || cx - w / 2 > z.r || bottom < z.t || bottom - h > z.b)) { bottom = z.b + h + 1; moved = true; }
      }
      if (!moved) break;
    }
    return bottom;
  }

  // Whether a box (centred at cx, resting on bottom) lies over the map, the target bar, the area's
  // line or the hireling's portrait.
  inZones(cx, bottom, w, h) {
    for (const z of [this.mapRect, this.barRect, this.lineRect, this.mercRect]) {
      if (z && !(cx + w / 2 < z.l || cx - w / 2 > z.r || bottom < z.t || bottom - h > z.b)) return true;
    }
    return false;
  }

  // Whether a point lies under an open window.
  underPanel(sx, sy) {
    for (const r of this.panelRects || []) if (sx > r.l && sx < r.r && sy > r.t && sy < r.b) return true;
    return false;
  }

  // Slides a box out from under the edge of an open window, to the side its centre is on.
  besidePanels(cx, bottom, w, h) {
    for (const r of this.panelRects || []) {
      if (cx + w / 2 <= r.l || cx - w / 2 >= r.r || bottom <= r.t || bottom - h >= r.b) continue;
      cx = cx < (r.l + r.r) / 2 ? r.l - w / 2 - 1 : r.r + w / 2 + 1;
    }
    return cx;
  }

  // Under the bottom panel or an orb: a name there would show half hidden behind them, so it is
  // not shown (what it names is hidden there too).
  underHud(sx, sy) {
    const k = this.hud || 1, ox = this.hudOx || 0, H = this.h - (this.sa ? this.sa.b : 0);
    if (sy > H - 128 * k && sx > ox && sx < this.w - ox) return true;
    const m = this.mapRect;
    if (m && sx > m.l && sx < m.r && sy > m.t && sy < m.b) return true;
    // (the angels and orbs at the console's ends: 377 of its 1977 pixels each, 228 high)
    return sy > H - 228 * k && ((sx > ox && sx < ox + 377 * k) || (sx < this.w - ox && sx > this.w - ox - 377 * k));
  }

  el(kind) {
    const pool = this.pools[kind] || (this.pools[kind] = []);
    const n = this.used[kind] || 0;
    this.used[kind] = n + 1;
    let e = pool[n];
    if (!e) {
      e = document.createElement('div');
      e.className = kind === 'bar' ? 'bar' : 'lbl ' + kind;
      if (kind === 'bar') e.appendChild(document.createElement('i'));
      this.root.appendChild(e);
      pool.push(e);
      e._text = null;
    }
    e.style.display = '';
    return e;
  }

  // A creature's plate: its life bar and, over it, its name. Plates are laid out together at the
  // end of the frame so that in a crowd none hides another's name: each, from the nearest (or the
  // one under the pointer) back, rises above those already placed where they would overlap.
  plate(x, y, z, { bar, name, pri = 0 }) {
    const s = this.project(x, y, z);
    // (only for a body in sight: one past the side of the screen had its name slid in to the edge,
    // over nothing - or over a guard standing there, who seemed to be the captain)
    if (!s || s[0] < -12 || s[0] > this.w + 12) return;
    if (!this.underHud(s[0], s[1]) && !this.underPanel(s[0], s[1])) this.plates.push({ sx: s[0], sy: s[1], bar, name, pri });
  }

  layoutPlates() {
    const list = this.plates.sort((a, b) => (b.pri - a.pri) || (b.sy - a.sy));
    const placed = [];
    for (const p of list) {
      const big = p.name && p.name.kind === 'boss', boxed = p.name && p.name.kind === 'oname';
      const up = this.up;
      // (measured in the names' own font: reckoned at 12 pixels a letter, an English name was taken
      // for twice its width and pushed about for room it did not need)
      const nameW = !p.name ? 0 : big ? p.name.text.length * 15 * up + 8 : this.tagWidth(p.name.text) + (boxed ? 4 : -4);
      const w = Math.max(p.bar ? p.bar.w : 0, nameW);
      const h = (p.bar ? 10 : 0) + (p.name ? Math.round((big ? 19 : boxed ? 19 : 16) * up) : 0);
      // (a plate by the screen's edge slides in, so that no name is cut off)
      p.sx = Math.max(this.sa.l + w / 2 + 2, Math.min(this.w - this.sa.r - w / 2 - 2, p.sx));
      let b0 = p.sy;
      [p.sx, b0] = this.clearOfMap(p.sx, b0, w, h);
      // (slid out from under a window's edge before it takes its place among the others: slid after,
      // two townsmen's names between two windows were written into each other)
      p.sx = this.besidePanels(p.sx, b0, w, h);
      // (up past the names already laid; but where that would put it back under the bar at the
      // top, the map or the screen's edge - a chest's name under the target bar, pushed up again
      // by the champion's name laid below the bar - down past them instead)
      const settle = (dir) => {
        let bottom = b0;
        for (let pass = 0; pass < 12; pass++) {
          let moved = false;
          for (const q of placed) {
            if (Math.abs(q.cx - p.sx) * 2 < q.w + w && bottom > q.top && bottom - h < q.bottom) { bottom = dir < 0 ? q.top - 1 : q.bottom + h + 1; moved = true; }
          }
          if (!moved) break;
        }
        return bottom;
      };
      let bottom = settle(-1);
      // (a body whose head is at the top edge: the point over the head, a little past the edge,
      // still counts as on the screen - the keeper's name stood out of sight above her)
      const onTop = p.sy > -40;
      if ((onTop && bottom - h < 2) || this.inZones(p.sx, bottom, w, h)) bottom = settle(1);
      // (nor off the screen's top: a townsman by the top edge had his name cut in half there)
      // (and, so brought down, kept off the map again: a chandler's name by the top edge came down
      // over the map's corner)
      if (onTop && bottom - h < 2) [p.sx, bottom] = this.clearOfMap(p.sx, h + 2, w, h);
      const sx0 = p.sx, by0 = bottom;
      p.sx = this.besidePanels(p.sx, bottom, w, h);
      // (slid out beside a window into the map's corner - the chandler's name by the game menu -
      // it goes under the map and the area's line instead)
      bottom = this.below(p.sx, bottom, w, h, [this.mapRect, this.lineRect, this.barRect]);
      // (moved again so late, its place among the others is taken again, below them)
      if (p.sx !== sx0 || bottom !== by0) { b0 = bottom; bottom = settle(1); }
      if (this.underBanner(p.sx, bottom, w, h)) continue;
      placed.push({ cx: p.sx, w, top: bottom - h, bottom });
      if (p.bar) {
        const e = this.el('bar');
        e.style.width = p.bar.w + 'px';
        e.style.transform = `translate(${(p.sx - p.bar.w / 2).toFixed(1)}px, ${(bottom - 8).toFixed(1)}px)`;
        const i = e.firstChild;
        i.style.width = (Math.max(0, Math.min(1, p.bar.frac)) * 100).toFixed(1) + '%';
        if (i._c !== p.bar.color) { i.className = BAR_LOOK[p.bar.color] || ''; i._c = p.bar.color; }
      }
      if (p.name) {
        const e = this.el(p.name.kind);
        if (e._text !== p.name.text) { e.textContent = p.name.text; e._text = p.name.text; }
        if (e._color !== p.name.color) { e.style.color = p.name.color; e._color = p.name.color; }
        e.style.transform = `translate(${p.sx.toFixed(1)}px, ${(bottom - (p.bar ? 10 : 0)).toFixed(1)}px) translate(-50%, -100%)`;
        if (e.style.opacity) e.style.opacity = '';
      }
    }
    this.plates.length = 0;
    this.placed = placed;
  }

  // The name of a thing on the ground (clickable: uid). As in Diablo II, names never lie over one
  // another: from the nearest back (the better thing first), each takes the first free row at or
  // near its own, above or below, clear of the others and of the creatures' plates.
  tag(x, y, z, text, color, uid, pri = 0) {
    const s = this.project(x, y, z);
    // (only for a thing on the screen: zoomed in, one still in sight past the top edge had its name
    // pushed down onto the top row, over nothing)
    if (!s || s[1] < -12 || s[0] < 0 || s[0] > this.w) return;
    if (!this.underHud(s[0], s[1]) && !this.underPanel(s[0], s[1])) this.tags.push({ sx: s[0], sy: s[1], text, color, uid, pri });
  }

  layoutTags() {
    const list = this.tags.sort((a, b) => (b.pri - a.pri) || (b.sy - a.sy));
    const placed = (this.placed || []).slice();
    const H = Math.round(18 * this.up);
    // (no row over the area's line in the corner or the bar and banner at the top, above the
    // screen's top or down on the console)
    for (const z of [this.lineRect, this.barRect]) if (z) placed.push({ cx: (z.l + z.r) / 2, w: z.r - z.l, top: z.t, bottom: z.b });
    const lowest = this.h - this.sa.b - 128 * (this.hud || 1) - H - 2;
    const free = (cx, w, top) => {
      if (top < 2 + this.sa.t || top > lowest) return false;
      for (const q of placed) if (Math.abs(q.cx - cx) * 2 < q.w + w && top < q.bottom && top + H > q.top) return false;
      return true;
    };
    for (const t of list) {
      const w = this.tagWidth(t.text) + 4;
      t.sx = Math.max(this.sa.l + w / 2 + 2, Math.min(this.w - this.sa.r - w / 2 - 2, t.sx));
      [t.sx, t.sy] = this.clearOfMap(t.sx, t.sy, w, H);
      // (rows further and further off, above and below, until one is free: a heap of loot once ran
      // out of rows and laid its last name over another's)
      let top = t.sy - H;
      for (let i = 1; i < 80 && !free(t.sx, w, top); i++) top = t.sy - H + (i % 2 ? -1 : 1) * Math.ceil(i / 2) * (H + 1);
      t.sx = this.besidePanels(t.sx, top + H, w, H);
      if (this.underBanner(t.sx, top + H, w, H)) continue;
      placed.push({ cx: t.sx, w, top, bottom: top + H });
      const e = this.el('drop');
      if (e._text !== t.text) { e.textContent = t.text; e._text = t.text; }
      if (e._color !== t.color) { e.style.color = t.color; e._color = t.color; }
      e.dataset.uid = t.uid;
      e.style.transform = `translate(${t.sx.toFixed(1)}px, ${top.toFixed(1)}px) translate(-50%, 0)`;
    }
    this.tags.length = 0;
    this.allPlaced = placed;
  }

  // A line of the log laid over a name gives way, nearly fading out while the name is under it:
  // the portal's and the smith's names stood half hidden behind the "Level 2 reached!" plates for
  // the ten seconds those stay. (Moved off it, a name came loose from what it names; and the log
  // says again what the banner and the bag already show.)
  yieldLog() {
    const placed = this.allPlaced || [];
    for (const ln of this.logLines || []) {
      const hit = placed.some((q) => q.cx + q.w / 2 > ln.l && q.cx - q.w / 2 < ln.r && q.bottom > ln.t && q.top < ln.b);
      if (ln.d.classList.contains('yield') !== hit) ln.d.classList.toggle('yield', hit);
    }
  }

  end() {
    this.layoutPlates();
    this.layoutTags();
    this.yieldLog();
    for (const kind in this.pools) {
      const pool = this.pools[kind], n = this.used[kind] || 0;
      for (let i = n; i < pool.length; i++) if (pool[i].style.display !== 'none') pool[i].style.display = 'none';
    }
  }

  text(kind, x, y, z, text, color, extra) {
    const s = this.project(x, y, z);
    if (!s) return null;
    const e = this.el(kind);
    if (e._text !== text) { e.textContent = text; e._text = text; }
    if (color && e._color !== color) { e.style.color = color; e._color = color; }
    const ox = extra && extra.dx || 0, oy = extra && extra.dy || 0;
    e.style.transform = `translate(${(s[0] + ox).toFixed(1)}px, ${(s[1] + oy).toFixed(1)}px) translate(-50%, -100%)`;
    if (extra && extra.opacity !== undefined) e.style.opacity = extra.opacity; else if (e.style.opacity) e.style.opacity = '';
    return e;
  }

  bar(x, y, z, width, frac, color) {
    const s = this.project(x, y, z);
    if (!s) return;
    const e = this.el('bar');
    e.style.width = width + 'px';
    e.style.transform = `translate(${(s[0] - width / 2).toFixed(1)}px, ${(s[1] - 8).toFixed(1)}px)`;
    const i = e.firstChild;
    i.style.width = (Math.max(0, Math.min(1, frac)) * 100).toFixed(1) + '%';
    if (i._c !== color) { i.className = BAR_LOOK[color] || ''; i._c = color; }
  }

  // Damage numbers and the like rise and fade.
  // Numbers rising off what is hit (the game menu turns them off, as Diablo II has none).
  floatText(x, y, z, text, r, g, b, big) {
    if (!Labels.numbers && text !== '!') return;
    // (blows landing together on a pack - a cleave, a nova - would rise as one smudge of digits:
    // each starts beside or over those just begun there, to alternate sides)
    let n = 0;
    for (const o of this.floats) if (o.t < 0.35 && Math.abs(o.x - x) + Math.abs(o.y - y) < 1.6) n++;
    const side = n % 2 ? 1 : -1, step = Math.ceil(n / 2);
    // (by the label's own width: a word - a miss, an immunity - is three digits wide, and words
    // set apart as digits are ran together into one smear)
    const str = String(text);
    const w = this.floatWidth(str, big);
    let dx = (Math.random() - 0.5) * 10 + (n ? side * Math.max(22, w * 0.5 + 12) * Math.min(2, step) : 0);
    let lift = Math.min(3, Math.floor(n / 2)) * 0.32;
    // (and clear, on the screen, of those still rising there: misses at a pack from several sides,
    // a tile or two apart, ran together into one word. The nearest free place along the row of those
    // at its height, not far off; else a row higher.)
    for (let row = 0; row < 3; row++) {
      const s = this.project(x, y, z + lift);
      if (!s) break;
      const taken = [];
      for (const o of this.floats) {
        if (o.t > 0.6) continue;
        const q = this.project(o.x, o.y, o.z + o.lift + (o.t / 0.9) * 1.4);
        if (q && Math.abs(q[1] - s[1]) < (big || o.big ? 21 : 16)) taken.push([q[0] + o.dx - o.w / 2 - 5, q[0] + o.dx + o.w / 2 + 5]);
      }
      const half = w / 2, want = s[0] + dx;
      const free = (c) => taken.every(([a, b]) => c + half <= a || c - half >= b);
      if (free(want)) break;
      let best = null;
      for (const [a, b] of taken) {
        for (const c of [a - half, b + half]) {
          if (Math.abs(c - want) < 90 && free(c) && (best === null || Math.abs(c - want) < Math.abs(best - want))) best = c;
        }
      }
      if (best !== null) { dx = best - s[0]; break; }
      lift += 0.42;
    }
    this.floats.push({ x, y, z, text: str, color: `rgb(${(r * 255) | 0},${(g * 255) | 0},${(b * 255) | 0})`, big, t: 0, w, dx, lift });
  }

  // (a number whose rise would cross a name plate - the one struck wears its plate over its head -
  // starts just above the plate, or where that is far, beside it: "-193" was written through
  // "별빛 망령", and lifted over two plates it rose far off what was struck)
  floatClear(f) {
    const placed = this.placed;
    if (!placed || !placed.length) return [0, 0];
    const a = this.project(f.x, f.y, f.z + f.lift), b = this.project(f.x, f.y, f.z + f.lift + 1.4);
    if (!a || !b) return [0, 0];
    const cx = a[0] + f.dx, hgt = (f.big ? 22 : 15) * this.up * 1.25;
    const hits = (x, oy) => placed.filter((q) => Math.abs(q.cx - x) * 2 < q.w + f.w && q.top < a[1] + oy && q.bottom > b[1] + oy - hgt);
    let oy = 0;
    for (let pass = 0; pass < 4; pass++) {
      const hs = hits(cx, oy);
      if (!hs.length) break;
      oy = Math.min(...hs.map((q) => q.top)) - 2 - a[1];
    }
    if (oy === 0) return [0, 0];
    let ddx = 0;
    if (-oy > 48 * this.up) {
      // (beside: past the left or the right of the plates in its way, the nearer side that is clear)
      const hs = hits(cx, 0);
      const l = Math.min(...hs.map((q) => q.cx - q.w / 2)) - f.w / 2 - 4, r = Math.max(...hs.map((q) => q.cx + q.w / 2)) + f.w / 2 + 4;
      const sides = Math.abs(l - cx) <= Math.abs(r - cx) ? [l, r] : [r, l];
      const side = sides.find((x) => !hits(x, 0).length);
      if (side !== undefined) { ddx = side - cx; oy = 0; }
    }
    // (and clear of the numbers already moved there: two set beside one plate stood on one spot)
    const x = cx + ddx;
    for (let i = 0; i < 4; i++) {
      const y = a[1] + oy;
      const clash = this.floats.some((o) => {
        if (o === f || o.oy === undefined || o.t > 0.6) return false;
        const q = this.project(o.x, o.y, o.z + o.lift + (o.t / 0.9) * 1.4);
        return q && Math.abs(q[0] + o.dx - x) * 2 < o.w + f.w + 6 && Math.abs(q[1] + o.oy - y) < hgt;
      });
      if (!clash) break;
      oy -= hgt;
    }
    return [ddx, oy];
  }

  drawFloats(dt) {
    for (let i = this.floats.length - 1; i >= 0; i--) {
      const f = this.floats[i];
      f.t += dt;
      const k = f.t / 0.9;
      if (k >= 1) { this.floats.splice(i, 1); continue; }
      if (f.oy === undefined) { const [ddx, oy] = this.floatClear(f); f.dx += ddx; f.oy = oy; }
      const e = this.text(f.big ? 'dmg crit' : 'dmg', f.x, f.y, f.z + f.lift + k * 1.4, f.text, f.color, { dx: f.dx, dy: f.oy, opacity: 1 - k * k });
      if (e && f.big) e.style.transform += ` scale(${1.25 - Math.min(0.25, k)})`;
    }
  }
}
