// Ashen Abyss (web): the windows. Left side: character, skills, quests, townsfolk, stash, waygate,
// crucible, hireling; right side: bags, auto-play. Each reads its data from the game (view.lua)
// when opened or when the game says it changed, and acts through the game's own functions.
import { h, rich, itemCell, button, withTip, showTip, hideTip, comma, L, keyed as keyText, TOUCH, tapTwice, againWords, safe,
  KEY_ACTIONS, boundKey, bindKey, resetKeys, keyLabel, capOf } from './kit.js';
import { iconStyle } from './icons.js';
import { portraitInto } from './portrait.js';
import { Labels } from '../render/labels.js';

// A button's words with its key on a small keycap after them, rather than the key in brackets.
// (no keycap on a phone, which has no keys)
const keyed = (text, key) => (TOUCH ? text : h('span', { class: 'keyed' }, text, h('span', { class: 'kc' }, capOf(key))));

// A stone of the forge: its gem's picture in its family's tint, its rank over it.
function gem(icon, color, size, numeral) {
  const g = h('i', { class: 'gem', style: { width: size + 'px', height: size + 'px' } }, numeral || '');
  const st = iconStyle(icon, size);
  Object.assign(g.style, st);
  g.style.setProperty('--tint', color);
  // (the tint is cut to the stone's own shape: the pictures' ground is see-through, and a whole
  // square of it showed as a pastel tile behind the stone)
  // (made absolute: a relative url in a custom property is read against the stylesheet's folder)
  g.style.setProperty('--mi', String(st.backgroundImage).replace(/url\((['"]?)(?![a-z]+:|\/)/, (m, q) => `url(${q}${new URL('.', document.baseURI).href}`));
  g.style.setProperty('--ms', st.backgroundSize || 'auto');
  g.style.setProperty('--mp', st.backgroundPosition || '0 0');
  return g;
}

const LEFT = new Set(['char', 'skills', 'quests', 'talk', 'vendor', 'smith', 'captain', 'vault', 'waygate', 'forge', 'merc', 'help']);
const RIGHT = new Set(['inv', 'auto']);
// (the colour of a price more than the hero's gold, in a tip)
const SHORT = '#ff6a55';
// Windows that belong to a place: they close when the hero walks away.
const SERVICE = { talk: 'npc_quest', vendor: 'npc_vendor', smith: 'npc_smith', captain: 'npc_captain', vault: 'stash', waygate: 'waygate' };
const KEYS = { c: 'char', i: 'inv', b: 'inv', k: 'skills', j: 'quests', l: 'quests', h: 'help', o: 'merc', u: 'forge' };

// The faint outline an empty gear slot shows, so the doll and the smith's row say what goes where.
const GHOST = { weapon: 'sword_2', offhand: 'shield_2', helm: 'helm_2', chest: 'chest_2', gloves: 'gloves_2', boots: 'boots_2',
  belt: 'belt_1', amulet: 'amulet_1', ring1: 'ring_1', ring2: 'ring_1' };

// How much larger than their own size the windows, the tips and the log are drawn on a large screen
// (as the console grows with it): 1 up to about 1500 x 860, at most 1.3. Kept in --ui-up for the CSS.
function uiUp() {
  const up = Math.max(1, Math.min(1.3, window.innerHeight / 860, window.innerWidth / 1500));
  document.documentElement.style.setProperty('--ui-up', up.toFixed(3));
  return up;
}

export class Panels {
  constructor(game) {
    this.game = game;
    this.root = document.getElementById('panels');
    this.open = new Map();
    this.builders = {
      inv: () => this.inv(), char: () => this.char(), skills: () => this.skills(), quests: () => this.quests(),
      talk: () => this.talk(), vendor: () => this.vendor(), smith: () => this.smith(), captain: () => this.captain(),
      vault: () => this.vault(), waygate: () => this.waygate(), merc: () => this.merc(), help: () => this.help(),
      auto: () => this.auto(), forge: () => this.forge(), menu: () => this.menu(), keys: () => this.keys(),
    };
    window.addEventListener('resize', () => this.fit());
    uiUp();
    this.longPress(this.root);
  }

  // A finger held on a thing in a window does what a right click does (iOS sends no context menu;
  // where the browser sends its own, only the first of the two counts).
  longPress(root) {
    let hold = null, fired = 0, eat = 0;
    const cancel = () => { if (hold) { clearTimeout(hold.t); hold = null; } };
    root.addEventListener('pointerdown', (e) => {
      if (e.pointerType === 'mouse') return;
      cancel();
      const target = e.target, x = e.clientX, y = e.clientY;
      hold = { x, y, t: setTimeout(() => {
        hold = null;
        fired = performance.now();
        target.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: x, clientY: y, button: 2 }));
      }, 480) };
    });
    root.addEventListener('pointermove', (e) => { if (hold && Math.hypot(e.clientX - hold.x, e.clientY - hold.y) > 10) cancel(); });
    // (the finger lifted after a long press: the click that follows is not also a click)
    window.addEventListener('pointerup', (e) => { if (e.pointerType !== 'mouse' && fired && performance.now() - fired < 4000) { eat = performance.now() + 800; fired = 0; } cancel(); }, true);
    root.addEventListener('pointercancel', cancel);
    root.addEventListener('contextmenu', (e) => {
      if (!e.isTrusted) return;
      // (the browser's own, after ours or in its place)
      if (fired) { e.preventDefault(); e.stopImmediatePropagation(); return; }
      if (hold) { cancel(); fired = performance.now(); }
    }, true);
    window.addEventListener('click', (e) => { if (performance.now() < eat) { eat = 0; e.preventDefault(); e.stopImmediatePropagation(); } }, true);
  }

  // A window on each side that together are wider than the view are both scaled down to fit
  // (as at a low resolution), never laid one over the other.
  fit() {
    let left = null, right = null;
    for (const p of this.open.values()) {
      if (p.classList.contains('left')) left = p;
      else if (p.classList.contains('right')) right = p;
    }
    for (const p of [left, right]) if (p) { p.style.transform = ''; p.style.removeProperty('--fit'); }
    const lw = left ? left.offsetWidth : 0, rw = right ? right.offsetWidth : 0;
    const S = safe(), W = window.innerWidth - S.l - S.r, H = window.innerHeight - S.t - S.b;
    const room = W - 28 - (left && right ? 10 : 0);
    // (on a large screen the windows are drawn larger, as the console is: at 1920 x 1080 they stood
    // at their 1280 size, a third of the height, in 12px letters)
    const up = uiUp();
    let s = Math.min(up, room / Math.max(1, lw + rw));
    // And by height: a window taller than the room above the bottom panel is scaled down too
    // (not below what can still be read; past that its body scrolls).
    const hud = Number(document.documentElement.style.getPropertyValue('--hud-s')) || 1;
    const roomH = H - 40 - 128 * hud;
    // (on a screen too low for that, as a phone held sideways, a window comes down over the bottom
    // panel rather than leave half the bag to a scroll bar)
    const fullH = H - 28;
    // (how small a window may be drawn before its body scrolls instead: on a screen of two or three
    // pixels to the point, as a phone's, its letters stay sharp smaller, and the bag's last row - the
    // gold and its two buttons - was left 14 points under the frame)
    const floor = (p) => (p.classList.contains('tall') && (window.devicePixelRatio || 1) >= 2 ? 0.56 : 0.62);
    for (const p of [left, right]) {
      if (!p) continue;
      p.classList.remove('tall');
      p.style.maxHeight = 'none';
      const need = p.offsetHeight;
      p.style.maxHeight = '';
      if (need > roomH && roomH / need < 0.62) p.classList.add('tall');
      const room = p.classList.contains('tall') ? fullH : roomH;
      s = Math.min(s, need > room ? Math.max(floor(p), room / need) : room / need);
    }
    // A middle window (the game menu, a talk) the same way, about its centre.
    for (const p of this.open.values()) {
      if (!p.classList.contains('center')) continue;
      p.style.transform = ''; p.style.removeProperty('--fit');
      p.classList.remove('tall');
      p.style.maxHeight = 'none';
      const need = p.offsetHeight, wide = p.offsetWidth;
      p.style.maxHeight = '';
      if (need > roomH && roomH / need < 0.62) p.classList.add('tall');
      const room = p.classList.contains('tall') ? fullH : roomH;
      const c = Math.min(up, (W - 28) / Math.max(1, wide), need > room ? Math.max(floor(p), room / need) : room / need);
      if (Math.abs(c - 1) > 0.001) { p.style.transform = `translate(-50%, -50%) scale(${c.toFixed(3)})`; p.style.setProperty('--fit', c.toFixed(3)); }
    }
    if (Math.abs(s - 1) > 0.001) {
      for (const p of [left, right]) {
        if (!p) continue;
        p.style.transformOrigin = p === left ? '0 0' : '100% 0';
        p.style.transform = `scale(${s.toFixed(3)})`;
        p.style.setProperty('--fit', s.toFixed(3));
      }
    }
    for (const p of this.open.values()) this.markMore(p);
    this.placeOverlays(left, right);
    this.shiftView(left, right);
  }

  // As in Diablo II, a window open at one side moves the view aside: the hero stands in the middle
  // of the room left beside it (on a phone the bag or a talk came over half the view, and the hero
  // stood half under its edge).
  shiftView(left, right) {
    const world = this.game.world;
    if (!world) return;
    const W = window.innerWidth;
    const l = left ? Math.max(0, left.getBoundingClientRect().right) : 0;
    const r = right ? Math.min(W, right.getBoundingClientRect().left) : W;
    world.viewShift = left || right ? Math.round((l + r) / 2 - W / 2) : 0;
  }

  // A body with more below its edge fades out there (a phone shows no scroll bar until it is
  // dragged, and the merchant's last row of gamble wares read as cut off by the frame).
  markMore(p) {
    const b = p.querySelector('.pbody');
    if (b) b.classList.toggle('more', b.scrollHeight - b.clientHeight - b.scrollTop > 2);
  }

  // The banner and the target's bar, centred in the room between the windows and the map in the
  // top corner; a banner too wide for that room goes down below the map, between the windows only.
  // (called again by the HUD when a banner's words change)
  placeTop(left, right) {
    if (left === undefined) {
      left = right = null;
      for (const p of this.open.values()) { if (p.classList.contains('left')) left = p; else if (p.classList.contains('right')) right = p; }
    }
    const banner = document.getElementById('banner'), target = document.getElementById('target');
    if (!left && !right) {
      for (const e of [banner, target]) if (e) { e.style.left = ''; e.style.top = ''; }
      if (banner) banner.classList.remove('side');
      this.bannerUnder(banner);
      return;
    }
    const l = left ? left.getBoundingClientRect().right + 8 : safe().l + 8;
    const r = right ? right.getBoundingClientRect().left - 8 : window.innerWidth - safe().r - 8;
    let mapL = window.innerWidth, under = 0;
    for (const id of ['automap', 'zoneline']) {
      const e = document.getElementById(id);
      if (!e || !e.offsetParent || (id === 'automap' && !e.classList.contains('corner'))) continue;
      const q = e.getBoundingClientRect();
      if (q.width > 0) { mapL = Math.min(mapL, q.left - 8); under = Math.max(under, q.bottom + 8); }
    }
    const rr = Math.min(r, mapL);
    if (banner) {
      const w = banner.firstChild ? Math.max(banner.firstChild.offsetWidth, banner.lastChild.offsetWidth) : 0;
      const fits = rr - l >= w + 24;
      banner.style.left = ((l + (fits ? rr : r)) / 2).toFixed(0) + 'px';
      // (under the map its empty padding comes off the top, so its words start just under the plate)
      banner.classList.toggle('side', !fits);
      banner.style.top = fits ? '' : under.toFixed(0) + 'px';
    }
    if (target) target.style.left = rr - l >= Math.min(340, target.offsetWidth || 340) ? ((l + rr) / 2).toFixed(0) + 'px' : '';
    this.bannerUnder(banner);
  }

  // (a window in the middle - the game menu - came down over the banner's ornament: the banner is
  // put off while such a window stands over its place)
  bannerUnder(banner) {
    if (!banner) return;
    banner.classList.remove('under');
    const b = banner.getBoundingClientRect();
    let over = false;
    for (const p of this.open.values()) {
      if (!p.classList.contains('center')) continue;
      const q = p.getBoundingClientRect();
      if (q.top < b.bottom && q.bottom > b.top && q.left < b.right && q.right > b.left) over = true;
    }
    banner.classList.toggle('under', over);
  }

  // What the HUD writes over the world kept clear of the windows: the banner and the target's bar
  // centred in the room between them, and the message lines beside a window that comes down as far
  // as they are (not half under it), gone where no room is left between the windows.
  placeOverlays(left, right) {
    this.placeTop(left, right);
    // An orb's numbers that a window lies over keep out of sight (on a phone, where they always
    // stand, the life plate's last figure stuck out past the window's edge as a stray "2").
    for (const s of document.querySelectorAll('#hud .con .stat')) {
      const a = s.getBoundingClientRect();
      const over = [left, right].some((p) => {
        if (!p) return false;
        const b = p.getBoundingClientRect();
        return b.left < a.right && b.right > a.left && b.top < a.bottom && b.bottom > a.top;
      });
      s.classList.toggle('under', over);
    }
    const log = document.getElementById('log');
    if (!log) return;
    const st = document.documentElement.style;
    const hud = Number(st.getPropertyValue('--hud-s')) || 1;
    const S = safe();
    const top = window.innerHeight - S.b - 176 * hud - 6 - 150;
    const reach = (p) => p && p.getBoundingClientRect().bottom > top;
    if (!reach(left) && !reach(right)) { log.style.left = ''; log.style.width = ''; log.classList.remove('off'); return; }
    const base = (Number(st.getPropertyValue('--hud-ox')) || 0) + 380 * hud;
    const l = Math.max(base, reach(left) ? left.getBoundingClientRect().right + 12 : 0);
    const r = reach(right) ? right.getBoundingClientRect().left - 12 : window.innerWidth - S.r - 12;
    const w = Math.min(460 * uiUp(), r - l);
    log.style.left = l.toFixed(0) + 'px';
    log.style.width = Math.max(0, w).toFixed(0) + 'px';
    log.classList.toggle('off', w < 200);
  }

  get web() { return this.game.web; }
  J(s) { return s && s !== 'null' ? JSON.parse(s) : null; }

  key(k) {
    if (KEYS[k]) { this.toggle(KEYS[k]); return true; }
    // Esc shuts the top window; with none open it brings up the game menu (as Diablo II's).
    if (k === 'escape') { if (this.closeTop()) return true; this.show('menu'); return true; }
    return false;
  }

  toggle(name) { if (this.open.has(name)) this.close(name); else this.show(name); }

  show(name) {
    // One window to a side.
    for (const other of [...this.open.keys()]) {
      if (other === name) continue;
      if ((LEFT.has(name) && LEFT.has(other)) || (RIGHT.has(name) && RIGHT.has(other)) || (!LEFT.has(name) && !RIGHT.has(name))) this.close(other);
    }
    let p = this.open.get(name);
    if (!p) {
      p = h('div', { class: 'panel ' + (LEFT.has(name) ? 'left' : RIGHT.has(name) ? 'right' : 'center') });
      p.dataset.name = name;
      p.addEventListener('mousedown', (e) => e.stopPropagation());
      this.root.appendChild(p);
      this.open.set(name, p);
      this.game.audio.play(name === 'talk' || name === 'quests' || name === 'story' ? 'page' : 'click');
    }
    this.render(name);
  }

  close(name) {
    const p = this.open.get(name);
    if (!p) return;
    if (name === 'keys') this.stopWaiting();
    p.remove();
    this.open.delete(name);
    if (name === 'waygate') this.wayAct = undefined;
    hideTip();
    this.fit();
  }

  closeTop() {
    // (a story being told is the topmost thing on screen)
    if (this.game.cinema && this.game.cinema.open) { this.game.cinema.close(); return true; }
    if (!this.open.size) return false;
    for (const n of [...this.open.keys()]) this.close(n);
    return true;
  }

  render(name) {
    const p = this.open.get(name);
    if (!p) return;
    const scroll = p.querySelector('.scroll') ? p.querySelector('.scroll').scrollTop : 0;
    p.innerHTML = '';
    const body = this.builders[name]();
    if (!body) { this.close(name); return; }
    const head = h('div', { class: 'head' }, h('h2', { html: rich(body.title || '') }), h('button', { class: 'x', onclick: () => this.close(name) }));
    p.appendChild(head);
    // The body scrolls when the window is taller than the view.
    body.el.classList.add('pbody');
    body.el.addEventListener('scroll', () => this.markMore(p), { passive: true });
    p.appendChild(body.el);
    if (body.width) p.style.width = body.width + 'px';
    const sc = p.querySelector('.scroll');
    if (sc) sc.scrollTop = scroll;
    this.fit();
  }

  refresh(names) {
    for (const n of names || this.open.keys()) if (this.open.has(n)) this.render(n);
  }

  // The game's frame: open windows the world asked for, refresh what changed, close windows of a
  // place left behind.
  update(snap) {
    if (snap.service) {
      const k = snap.service;
      if (k === 'npc_quest') this.show('talk');
      else if (k === 'npc_vendor') { this.show('vendor'); this.show('inv'); }
      else if (k === 'npc_smith') { this.show('smith'); this.show('inv'); }
      else if (k === 'npc_captain') this.show('captain');
      else if (k === 'stash') { this.show('vault'); this.show('inv'); }
      else if (k === 'waygate') this.show('waygate');
    }
    // The story is told on the whole screen (not while the auto-hunt plays on).
    if (snap.story && !(this.game.snap && this.game.snap.hud.bot)) this.game.cinema.play(snap.story);
    if (snap.dirty) {
      const d = new Set(snap.dirty);
      const want = [];
      if (d.has('inv') || d.has('vendor') || d.has('stats')) want.push('inv', 'vendor', 'smith', 'vault', 'char', 'merc');
      if (d.has('stats') || d.has('hud')) want.push('char', 'skills');
      if (d.has('quests')) want.push('quests', 'talk');
      if (d.has('vendor')) want.push('captain');
      this.refresh([...new Set(want)].filter((n) => this.open.has(n)));
    }
    this.tickT = (this.tickT || 0) + 1;
    if (this.tickT % 15 === 0) {
      for (const [name] of this.open) {
        const kind = SERVICE[name];
        if (kind && !this.near(kind)) this.close(name);
      }
    }
  }

  near(kind) {
    const s = this.game.snap;
    if (!s) return false;
    for (const o of s.o) if (o[1] === kind && Math.hypot(o[2] - s.p.x, o[3] - s.p.y) < 5.5) return true;
    return false;
  }

  call(fn, ...args) { const r = this.J(this.web.Call(fn, ...args)); return r && r[0]; }

  // ------------------------------------------------------------ bags and gear
  inv() {
    const d = this.J(this.web.Inv());
    const el = h('div', { style: { width: '392px' } });
    // The paper doll as Diablo II's: each place shaped as what goes in it (a weapon long, a ring
    // small), the hand weapons under the I / II tabs of the two sets.
    const U = 32, TOP = 24;
    const doll = h('div', { class: 'doll' });
    const AT = { weapon: [6, TOP, 2, 4], gloves: [6, TOP + 4 * U + 8, 2, 2],
      helm: [158, 4, 2, 2], amulet: [230, 20, 1, 1], chest: [158, 4 + 2 * U + 6, 2, 3],
      ring1: [120, 4 + 5 * U + 12, 1, 1], belt: [158, 4 + 5 * U + 12, 2, 1], ring2: [230, 4 + 5 * U + 12, 1, 1],
      offhand: [310, TOP, 2, 4], boots: [310, TOP + 4 * U + 8, 2, 2] };
    const NAMES = L({ weapon: '무기', offhand: '보조', helm: '머리', chest: '몸통', gloves: '손', boots: '발', belt: '허리', amulet: '목', ring1: '반지', ring2: '반지' },
      { weapon: 'Weapon', offhand: 'Off hand', helm: 'Head', chest: 'Body', gloves: 'Hands', boots: 'Feet', belt: 'Waist', amulet: 'Neck', ring1: 'Ring', ring2: 'Ring' });
    for (const slot in AT) {
      const v = d.equip[slot];
      const [x, y, cw, ch] = AT[slot];
      const c = itemCell(v, {
        w: cw * U, h: ch * U, ghost: v ? null : GHOST[slot],
        onClick: () => { if (v) { this.call('Unequip', slot); this.refresh(['inv', 'char']); } },
        tipFn: () => (v ? this.J(this.web.ItemTip('equip', slot, false)) : [[NAMES[slot] + L(' (비어 있음)', ' (empty)'), '#a89880']]),
      });
      Object.assign(c.style, { position: 'absolute', left: x + 'px', top: y + 'px' });
      doll.appendChild(c);
    }
    for (const x of [6, 310]) {
      doll.appendChild(h('div', { class: 'wset', style: { left: x + 'px' } },
        button('I', () => { if (d.weaponSet !== 1) this.call('SwapWeapons'); this.refresh(['inv']); }, { sel: d.weaponSet === 1, tipFn: () => [[L('무기 1조 (X로 바꾸기)', 'Weapon set I (X swaps)'), '#e6e6e6']] }),
        button('II', () => { if (d.weaponSet !== 2) this.call('SwapWeapons'); this.refresh(['inv']); }, { sel: d.weaponSet === 2, tipFn: () => [[L('무기 2조 (X로 바꾸기)', 'Weapon set II (X swaps)'), '#e6e6e6']] })));
    }
    doll.appendChild(h('div', { class: 'who' }, h('div', { class: 'nm' }, d.class), h('div', { class: 'dim' }, L('레벨 ', 'Level ') + d.level), h('div', { class: 'dim' }, L('전투력 ', 'Power ') + comma(d.power))));
    el.appendChild(doll);
    // The bags: a grid of ten by four, each thing taking its own room in it.
    const CELL = 38;
    const grid = h('div', { class: 'bag', style: { width: d.bagW * CELL + 'px', height: d.bagH * CELL + 'px' } });
    for (let y = 0; y < d.bagH; y++) for (let x = 0; x < d.bagW; x++) {
      grid.appendChild(h('div', { class: 'slotbg', style: { left: x * CELL + 'px', top: y * CELL + 'px', width: CELL + 'px', height: CELL + 'px' } }));
    }
    const vendorOpen = this.open.has('vendor'), vaultOpen = this.open.has('vault'), mercOpen = this.open.has('merc');
    // (Anything that found no room in the grid waits in a row under it.)
    const over = h('div', { class: 'bagover' });
    for (let i = 0; i < d.inv.length; i++) {
      const v = d.inv[i];
      if (!v) continue;
      const idx = i + 1;
      const [ax, ay, aw, ah] = v.at || [0, 0, 1, 1];
      const cell = itemCell(v, {
        w: aw * CELL, h: ah * CELL, mark: v && v.better ? '+' : null,
        onClick: (e) => {
          if (!v) return;
          if (e.shiftKey) this.call('DropItem', idx);
          else if (this.open.has('forge')) { this.forgeTake(idx); return; }
          else if (mercOpen) this.call('MercEquip', idx);
          else this.call('Equip', idx);
          this.refresh(['inv', 'char', 'merc']);
        },
        onRight: () => {
          if (!v) return;
          if (vendorOpen) this.call('SellItem', idx);
          else if (vaultOpen) this.call('VaultPut', idx);
          else if (v.unid) this.call('ReadIdentify', idx);
          // (a phone has no Shift: there a long press, where it does nothing else, drops it)
          else if (TOUCH) this.call('DropItem', idx);
          this.refresh(['inv', 'char', 'vault', 'vendor']);
        },
        tipFn: () => {
          if (!v) return null;
          const t = this.J(this.web.ItemTip('inv', idx, true));
          const hints = vendorOpen ? L('우클릭: 판매', 'Right click: sell') : vaultOpen ? L('우클릭: 보관함에 넣기', 'Right click: put in the stash')
            : (v.unid ? L('우클릭: 감정 두루마리로 감정', 'Right click: identify with a scroll') : v.unusable || v.charm ? (TOUCH ? L('길게 누르기: 버리기', 'Long press: drop') : L('{{Shift}}+클릭: 버리기', '{{Shift}}+click: drop'))
              : TOUCH ? L('누르기: 착용 · 길게 누르기: 버리기', 'Tap: wear · Long press: drop') : L('클릭: 착용 · {{Shift}}+클릭: 버리기', 'Click: wear · {{Shift}}+click: drop'));
          t.lines.push(['', null], [hints, '#80ccff']);
          return t;
        },
      });
      if (v.at) {
        Object.assign(cell.style, { position: 'absolute', left: ax * CELL + 'px', top: ay * CELL + 'px' });
        grid.appendChild(cell);
      } else {
        over.appendChild(cell);
      }
    }
    el.appendChild(grid);
    if (over.children.length) el.appendChild(over);
    el.appendChild(h('div', { class: 'invfoot' },
      h('span', { class: 'gold' }, comma(d.gold) + L(' 금화', ' gold')),
      button(L('정리', 'Sort'), () => { this.call('SortInventory'); this.refresh(['inv']); }),
      button(L('더 좋은 장비 착용', 'Wear better gear'), () => { this.web.Call('BotEquip'); this.refresh(['inv', 'char']); })));
    return { title: L('가방과 장비', 'Inventory'), el };
  }

  // ------------------------------------------------------------ character
  char() {
    const d = this.J(this.web.Char());
    const el = h('div', { class: 'charsheet', style: { width: '360px' } });
    // (A hero left unnamed goes by the class's name: shown once.)
    el.appendChild(d.name && d.name !== d.class
      ? h('div', { class: 'row2' }, h('div', { class: 'fld big' }, d.name), h('div', { class: 'fld' }, d.class))
      : h('div', { class: 'fld big', style: { marginBottom: '6px' } }, d.class));
    el.appendChild(h('div', { class: 'row3' },
      h('div', { class: 'cap' }, d.maxLevel ? L('초월 등급', 'Paragon') : L('레벨', 'Level')), h('div', { class: 'cap' }, d.maxLevel ? L('초월 경험치', 'Paragon XP') : L('경험치', 'Experience')),
      h('div', { class: 'cap' }, d.maxLevel ? L('다음 등급', 'Next rank') : L('다음 레벨', 'Next level')),
      h('div', { class: 'fld' }, String(d.maxLevel ? d.rank : d.level)), h('div', { class: 'fld' }, comma(d.maxLevel ? d.rankXp : d.xp)),
      h('div', { class: 'fld' }, comma(d.maxLevel ? d.rankNeed : d.xpNeed))));
    const DER = { might: [[L('공격 피해', 'Damage'), 'dmg'], [L('공격 주기', 'Attack time'), 'speed']], agility: [[L('명중', 'Accuracy'), 'acc'], [L('회피', 'Evasion'), 'eva']],
      vigor: [[L('생명력', 'Life'), 'life'], [L('생명력 재생', 'Life regen'), 'lifeRegen']], spirit: [[L('마나', 'Mana'), 'mana'], [L('마나 재생', 'Mana regen'), 'manaRegen']] };
    for (const a of d.attrs) {
      const plus = d.statPts > 0 ? button('+', (e) => { this.call('AddStat', a.key, e.shiftKey ? 5 : 1); this.refresh(['char', 'inv']); }) : h('span');
      plus.classList.add('plus');
      el.appendChild(h('div', { class: 'attr' },
        h('div', { class: 'cap big' }, a.name),
        h('div', { class: 'fld big', style: { color: a.total > a.base ? '#60b0ff' : '' } }, String(a.total)), plus,
        h('div', { class: 'der' }, ...DER[a.key].map(([n, k]) => h('div', { class: 'pair' }, h('span', { class: 'cap' }, n), h('span', { class: 'fld' }, d.vals[k]))))));
    }
    el.appendChild(h('div', { class: 'pair wide' }, h('span', { class: 'cap' }, L('남은 능력치 점수', 'Stat points left')), h('span', { class: 'fld', style: { color: d.statPts ? '#40ff40' : '' } }, String(d.statPts)),
      h('span', { class: 'cap' }, L('치명타', 'Critical')), h('span', { class: 'fld' }, d.vals.crit)));
    const GRID = L([['방어도', 'armor', '방어 확률', 'block'], ['이동 속도', 'move', '모든 기술', 'skills'], ['마법 발견', 'mf', '금화 획득', 'gf'],
      ['생명력 흡수', 'leech', '피해 감소', 'dr'], ['저항 관통', 'pen', '분쇄 확률', 'sunder'], ['경직 회복', 'recovery', '처치 / 사망', 'kills']],
    [['Armor', 'armor', 'Block', 'block'], ['Move speed', 'move', 'All skills', 'skills'], ['Magic find', 'mf', 'Gold find', 'gf'],
      ['Life leech', 'leech', 'Damage cut', 'dr'], ['Resist pierce', 'pen', 'Sunder', 'sunder'], ['Hit recovery', 'recovery', 'Kills/deaths', 'kills']]);
    const g = h('div', { class: 'grid2' });
    for (const [a, ak, b, bk] of GRID) g.append(h('span', { class: 'cap' }, a), h('span', { class: 'fld' }, d.vals[ak]), h('span', { class: 'cap' }, b), h('span', { class: 'fld' }, d.vals[bk]));
    el.appendChild(g);
    const RES = [['fire', L('화염 저항', 'Fire resist'), '#ff8040'], ['cold', L('냉기 저항', 'Cold resist'), '#80c8ff'], ['light', L('번개 저항', 'Lightning resist'), '#c8d0ff'], ['poison', L('독 저항', 'Poison resist'), '#80ff60']];
    el.appendChild(h('div', { class: 'res' }, ...RES.map(([k, n, c]) => {
      const r = d.res[k];
      return h('div', {}, h('div', { class: 'cap', style: { color: c } }, n), h('div', { class: 'fld', style: { color: r < 0 ? '#ff5040' : (r >= d.maxRes ? '#ffd060' : '') } }, r + '%'));
    })));
    // (the difficulty and the sets worn, each on a captioned plate like every other value here)
    const foot = h('div', { class: 'pair foot' }, h('span', { class: 'cap' }, L('난이도', 'Difficulty')), h('span', { class: 'fld' }, d.diff));
    for (const st of d.sets) foot.append(h('span', { class: 'cap' }, L('세트', 'Set')), h('span', { class: 'fld', style: { color: '#4ddf4d' } }, st));
    el.appendChild(foot);
    el.appendChild(h('div', { class: 'btnrow' },
      button(L('능력치 되돌리기', 'Reset stats'), (e) => { if (e.shiftKey) { this.call('Respec', 'stats'); this.refresh(['char']); } }, {
        onHold: () => { this.call('Respec', 'stats'); this.refresh(['char']); },
        tipFn: () => [[L('능력치 되돌리기', 'Reset stats'), '#ffd966'], [L('나눠 준 능력치 점수를 모두 돌려받습니다.', 'Gives back every stat point spent.'), '#e6e6e6'],
          [d.respecCost === 0 ? L(`무료 (남은 횟수 ${d.respec})`, `Free (${d.respec} left)`) : L(`비용: ${comma(d.respecCost)} 금화`, `Cost: ${comma(d.respecCost)} gold`), d.respecCost === 0 ? '#66ff66' : '#ffd94d'],
          [TOUCH ? L('마을에서 길게 누르기', 'Long press in town') : L('마을에서 {{Shift}}+클릭', '{{Shift}}+click in town'), '#80ccff']] }),
      button(L('영웅 선택', 'Heroes'), () => { this.game.toTitle(); })));
    return { title: L('캐릭터', 'Character'), el };
  }

  // ------------------------------------------------------------ skills
  skills() {
    const d = this.J(this.web.Skills());
    const el = h('div', { style: { width: '460px' } });
    const tabs = h('div', { class: 'tabs' });
    this.skillTab = this.skillTab || 0;
    d.trees.forEach((t, i) => tabs.appendChild(button(t.name || (L('갈래 ', 'Tree ') + (i + 1)), () => { this.skillTab = i; this.render('skills'); }, { sel: this.skillTab === i })));
    el.appendChild(tabs);
    const tree = d.trees[this.skillTab];
    // (on a short window, a sideways phone, the rows close up so all six and the points left
    // still show above the console)
    const short = window.innerHeight < 480;
    const board = h('div', { class: 'tree' + (short ? ' short' : '') });
    // Arrows from each skill to those it opens (as Diablo II's tree), lit once it is learned. As there,
    // they run at right angles, never slanting, and stay clear of the other skills and of each other's
    // ways: of the few ways each could go (straight on; along the row and down into the top; down the
    // column and into the side; down the gap between two columns, or round the outside), each takes the
    // one with the fewest bends that crosses no skill and meets no other arrow but those of the same
    // skill, which may share a stretch as one trunk.
    // (the rows stand far enough apart for an arrow between two that touch: at 8px, and 2px on a short
    // window, a skill's arrow to the one under it was only its head, a stray "ㅂ" between the frames)
    const COLW = 110, ROWH = short ? 46 : 66, CW = 64, CH = short ? 36 : 50, HALF = short ? 19 : 26;
    const rows = Math.max(1, ...tree.skills.map((s) => s.row || 1));
    const NS = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('class', 'links');
    svg.setAttribute('width', 2 * COLW + CW);
    svg.setAttribute('height', (rows - 1) * ROWH + CH);
    const byId = {};
    for (const s of tree.skills) byId[s.id] = s;
    const at = (s) => [(s.col - 1) * COLW + CW / 2, (s.row - 1) * ROWH + CH / 2];
    const ways = (p, s) => {
      const [ax, ay] = at(p), [bx, by] = at(s), H = HALF;
      const dx = Math.sign(s.col - p.col), dy = Math.sign(s.row - p.row);
      if (!dy) return [[[ax + dx * H, ay], [bx - dx * (H + 1), by]]];
      const out = [];
      const round = (gx, side) => [[ax + side * H, ay], [gx, ay], [gx, by], [bx + side * (H + 1), by]];
      if (!dx) {
        out.push([[ax, ay + dy * H], [bx, by - dy * (H + 1)]]);
        // (round the outside first from an outer column, so the way leaves the gaps to the others)
        for (const side of p.col === 3 ? [1, -1] : [-1, 1]) out.push(round(ax + side * COLW / 2, side));
        return out;
      }
      out.push([[ax + dx * H, ay], [bx, ay], [bx, by - dy * (H + 1)]]);
      out.push([[ax, ay + dy * H], [ax, by], [bx - dx * (H + 1), by]]);
      const gaps = [...new Set([bx - dx * COLW / 2, ax + dx * COLW / 2])];
      for (const gx of gaps) out.push([[ax + dx * H, ay], [gx, ay], [gx, by], [bx - dx * (H + 1), by]]);
      // (out of the bottom and along the gap over the row it opens into: where the skill's sides are
      // taken by others' ways, or the skills stand in the way of the rest)
      const my = by - dy * ROWH / 2;
      out.push([[ax, ay + dy * H], [ax, my], [bx, my], [bx, by - dy * (H + 1)]]);
      for (const gx of gaps) {
        out.push([[ax, ay + dy * H], [ax, my], [gx, my], [gx, by], [bx - dx * (H + 1), by]]);
        out.push([[ax + dx * H, ay], [gx, ay], [gx, my], [bx, my], [bx, by - dy * (H + 1)]]);
      }
      return out;
    };
    // (a way's straight stretches, each as its two ends in order, low to high)
    const stretches = (pts) => pts.slice(1).map(([x2, y2], i) => {
      const [x1, y1] = pts[i];
      return [Math.min(x1, x2), Math.min(y1, y2), Math.max(x1, x2), Math.max(y1, y2)];
    });
    const meet = (a, b) => a[0] <= b[2] + 2 && b[0] <= a[2] + 2 && a[1] <= b[3] + 2 && b[1] <= a[3] + 2;
    const cost = (link, pts, chosen) => {
      const [p, s] = link, mine = stretches(pts), n = pts.length;
      // (a last stretch too short to hold a head that can be seen counts as more bends)
      let c = n + (n > 2 && Math.hypot(pts[n - 1][0] - pts[n - 2][0], pts[n - 1][1] - pts[n - 2][1]) < 5 ? 3 : 0);
      for (const q of tree.skills) {
        if (q === p || q === s) continue;
        const [qx, qy] = at(q), box = [qx - HALF, qy - HALF, qx + HALF, qy + HALF];
        if (mine.some((m) => m[0] < box[2] && box[0] < m[2] && m[1] < box[3] && box[1] < m[3])) c += 1000;
      }
      for (const [other, way] of chosen) {
        if (other === link || other[0] === p) continue;
        const theirs = stretches(way);
        for (const m of mine) for (const t of theirs) if (meet(m, t)) c += other[1] === s ? 5 : 100;
      }
      return c;
    };
    const links = [];
    for (const s of tree.skills) for (const pid of s.pre || []) if (byId[pid]) links.push([byId[pid], s, byId[pid].rank > 0]);
    const chosen = new Map();
    // (twice over: the second time each looks again, knowing the ways all the others took)
    for (let pass = 0; pass < 2; pass++) for (const link of links) {
      let best = null, bestCost = Infinity;
      for (const way of ways(link[0], link[1])) {
        const c = cost(link, way, chosen);
        if (c < bestCost) { best = way; bestCost = c; }
      }
      chosen.set(link, best);
    }
    // (the lit ones drawn last, over the dark where two share a stretch)
    links.sort((x, y) => x[2] - y[2]);
    for (const link of links) {
      const lit = link[2], pts = chosen.get(link), n = pts.length;
      const [x2, y2] = pts[n - 1], [xp, yp] = pts[n - 2];
      const seg = Math.hypot(x2 - xp, y2 - yp) || 1, ux = (x2 - xp) / seg, uy = (y2 - yp) / seg;
      // The head: a filled point at the end, along the last stretch (a stroked chevron of a few pixels,
      // between two rows that touch, blurred into a flat bar: "⊥"); the shaft stops at its base.
      const hl = Math.min(short ? 6 : 8, seg * 0.75), hw = hl * 0.5;
      if (n > 2 || seg - hl > 2) {
        const shaft = pts.slice(0, -1).concat([[x2 - ux * (hl - 1), y2 - uy * (hl - 1)]]);
        const line = document.createElementNS(NS, 'path');
        line.setAttribute('d', 'M' + shaft.map(([x, y]) => `${x},${y}`).join(' L'));
        if (lit) line.setAttribute('class', 'lit');
        svg.appendChild(line);
      }
      const bx = x2 - ux * hl, by = y2 - uy * hl;
      const head = document.createElementNS(NS, 'path');
      head.setAttribute('d', `M${x2},${y2} L${bx - uy * hw},${by + ux * hw} L${bx + uy * hw},${by - ux * hw} Z`);
      head.setAttribute('class', 'head' + (lit ? ' lit' : ''));
      svg.appendChild(head);
    }
    board.appendChild(svg);
    for (const s of tree.skills) {
      const c = h('div', { class: 'cell skill' + (s.rank ? ' have' : '') + (s.can ? ' can' : ''), style: { gridRow: s.row, gridColumn: s.col } });
      const ic = h('div', { class: 'ic' });
      Object.assign(ic.style, iconStyle(s.icon, short ? 28 : 42));
      if (!s.rank && !s.can) ic.style.filter = 'grayscale(1) brightness(0.55)';
      c.appendChild(ic);
      c.appendChild(h('div', { class: 'n' }, String(s.rank)));
      c.addEventListener('click', (e) => {
        if (!s.can) return;
        // (a finger's first tap only reads the skill, its tip shown; the same skill tapped again
        // learns it: a tap both showed the tip and spent the point, before it could be read)
        if (TOUCH && this.armedSkill !== s.id) { this.armedSkill = s.id; return; }
        for (let i = 0; i < (e.shiftKey ? 5 : 1); i++) if (!this.call('AddSkill', s.id)) break;
        this.refresh(['skills', 'char']);
      });
      // Right-click: put it on a slot of the belt (the next free one after the basic attack).
      c.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        if (!s.rank || s.passive) return;
        this.slotPicker(e, s.id, d.slots);
      });
      withTip(c, () => {
        const lines = this.J(this.web.SkillTip(s.id));
        if (s.rank && !s.passive) lines.push([L('우클릭: 기술 칸에 놓기', 'Right click: put on a skill slot'), '#80ccff']);
        return lines;
      });
      board.appendChild(c);
    }
    el.appendChild(board);
    el.appendChild(h('div', { class: 'btnrow' }, h('span', { class: 'pts' }, L('남은 기술 점수 ', 'Skill points left '), h('b', { style: { color: d.points ? '#40ff40' : '' } }, String(d.points))),
      button(L('기술 되돌리기', 'Reset skills'), (e) => { if (e.shiftKey) { this.call('Respec', 'skills'); this.refresh(['skills']); } }, {
        onHold: () => { this.call('Respec', 'skills'); this.refresh(['skills']); },
        tipFn: () => [[L('기술 되돌리기', 'Reset skills'), '#ffd966'], [L('배운 기술 점수를 모두 돌려받습니다.', 'Gives back every skill point learned.'), '#e6e6e6'],
          [d.respecCost === 0 ? L(`무료 (남은 횟수 ${d.respec})`, `Free (${d.respec} left)`) : L(`비용: ${comma(d.respecCost)} 금화`, `Cost: ${comma(d.respecCost)} gold`), '#ffd94d'], [TOUCH ? L('마을에서 길게 누르기', 'Long press in town') : L('마을에서 {{Shift}}+클릭', '{{Shift}}+click in town'), '#80ccff']] })));
    return { title: L('기술', 'Skills'), el };
  }

  slotPicker(e, id, slots) {
    const old = document.getElementById('picker');
    if (old) old.remove();
    const box = h('div', { id: 'picker', class: 'picker', style: { left: e.clientX + 'px', top: e.clientY + 'px' } });
    // The six slots as the console has them, each in its slot's frame with the skill it holds and,
    // for a mouse, its key on a keycap at the corner; the one holding this skill lit. (once a row of
    // bare words, "좌클릭 우클릭 Q W E R", that showed nothing of what each held; a phone has no keys,
    // so there the slots go without the keycaps, as on its console)
    const hs = (this.game.hud && this.game.hud.slots) || [];
    const keys = [L('좌', 'LMB'), L('우', 'RMB'), 'Q', 'W', 'E', 'R'];
    const keyNames = [L('왼쪽 클릭', 'Left click'), L('오른쪽 클릭', 'Right click'), ...['Q', 'W', 'E', 'R'].map((k) => L(k + ' 키', k + ' key'))];
    const lang = (this.game.data && this.game.data.lang) || 1;
    // (grown with the windows; the icon in the frame's well, two thirds of it, as on the console)
    const S = Math.round(56 * (Number(document.documentElement.style.getPropertyValue('--ui-up')) || 1)), I = Math.round(S * 2 / 3), O = (S - I) >> 1;
    for (let i = 0; i < 6; i++) {
      const cur = hs[i] && hs[i].id, sk = cur && this.game.data.skills[cur];
      const ic = h('div', { class: 'ic', style: { left: O + 'px', top: O + 'px', width: I + 'px', height: I + 'px' } });
      const c = h('div', { class: 'slot' + (cur === id ? ' on' : ''), style: { width: S + 'px', height: S + 'px' } }, ic);
      if (sk) Object.assign(ic.style, iconStyle(sk.icon || cur, I));
      if (!TOUCH) {
        c.appendChild(h('div', { class: 'key' + (keys[i].length > 1 ? ' wide' : '') }, keys[i]));
        const name = sk && (Array.isArray(sk.name) ? sk.name[lang - 1] || sk.name[0] : sk.name);
        withTip(c, () => [[keyNames[i], '#ffd966'], sk ? name : [L('빈 칸', 'Empty slot'), '#a0a0a0']]);
      }
      c.addEventListener('click', () => { hideTip(); this.web.Call('SetSlot', i + 1, id); box.remove(); });
      box.appendChild(c);
    }
    document.body.appendChild(box);
    // (kept whole on the screen: a skill low in the tree, on a short screen, opened it half under the
    // bottom edge)
    const r = box.getBoundingClientRect(), sa = safe();
    box.style.left = Math.max(4 + sa.l, Math.min(e.clientX, window.innerWidth - sa.r - r.width - 4)) + 'px';
    box.style.top = Math.max(4 + sa.t, Math.min(e.clientY, window.innerHeight - sa.b - r.height - 4)) + 'px';
    setTimeout(() => window.addEventListener('mousedown', function off(ev) { if (!box.contains(ev.target)) { box.remove(); window.removeEventListener('mousedown', off); } }), 0);
  }

  // ------------------------------------------------------------ quests
  quests() {
    // As in Diablo II: the act's six quests as medallions, lit when done, glowing while under way,
    // dark until offered; the one picked is told beneath them.
    const d = this.J(this.web.Quests());
    const el = h('div', { class: 'questlog', style: { width: '420px' } });
    this.questAct = this.questAct || d.act;
    const tabs = h('div', { class: 'tabs' });
    d.acts.forEach((a, i) => tabs.appendChild(button(L(String(i + 1) + '막', 'Act ' + (i + 1)), () => { this.questAct = i + 1; this.questPick = null; this.render('quests'); }, { sel: this.questAct === i + 1, off: !a.open })));
    el.appendChild(tabs);
    const act = d.acts[this.questAct - 1];
    el.appendChild(h('h3', { class: 'acttitle' }, act.name));
    const list = act.quests;
    let pick = list.find((q) => q.id === this.questPick);
    if (!pick) pick = list.find((q) => q.state === 2) || list.find((q) => q.state === 1) || list.find((q) => q.state === 0 && q.avail)
      || [...list].reverse().find((q) => q.state === 3) || list[0];
    // (each medallion its own picture: two hunts in an act wore the same sword, two named foes the
    // same reaper - the second of a kind takes the next of its pictures)
    const GEMS = ['gem_diamond', 'gem_ruby', 'gem_emerald', 'gem_sapphire', 'amulet_3'];
    const PICS = { kill: ['basic_melee', 'v_cleave', 'v_whirl'], named: ['g_reaper', 's_doom', 'g_dread'], boss: ['v_execute', 'v_shatter'] };
    const nth = {}, pics = new Map();
    for (const q of list) {
      const k = PICS[q.kind] ? q.kind : 'gem', n = nth[k] = (nth[k] || 0) + 1;
      pics.set(q, k === 'gem' ? GEMS[(this.questAct - 2 + n) % GEMS.length] : PICS[k][(n - 1) % PICS[k].length]);
    }
    const icon = (q) => pics.get(q);
    const stateOf = (q) => (q.state === 3 ? 'done' : q.state === 2 ? 'report' : q.state === 1 ? 'active' : (q.avail ? 'open' : 'locked'));
    const grid = h('div', { class: 'medals' });
    for (const q of list) {
      const st = stateOf(q);
      const i = h('i');
      Object.assign(i.style, iconStyle(icon(q), 54));
      const m = h('button', { class: 'medal ' + st + (q === pick ? ' sel' : ''), title: q.name }, i, h('span', { class: 'mn' }, q.name));
      m.addEventListener('click', () => { this.questPick = q.id; this.game.audio.play('click'); this.render('quests'); });
      grid.appendChild(m);
    }
    el.appendChild(grid);
    if (pick) {
      const st = stateOf(pick);
      const a = d.acts[this.questAct - 1] || {};
      const who = a.giver ? L(`${a.town}의 ${a.giver}`, `${a.giver} in ${a.town}`) : L('마을', 'town');
      // (where it stands, what to do next, and the words of the quest, each on a line of its own)
      const label = L({ done: '완료', report: '보고할 차례', active: '진행 중', open: '받을 수 있음', locked: '아직 열리지 않음' },
        { done: 'Done', report: 'Ready to report', active: 'In progress', open: 'Available', locked: 'Not open yet' })[st];
      const todo = L({ report: `${who}에게 보고하세요.`, open: `${who}에게 말을 거세요.` }, { report: `Report to ${who}.`, open: `Speak to ${who}.` })[st];
      const box = h('div', { class: 'slab qtell ' + st },
        h('div', { class: 'qn' }, pick.name),
        h('div', { class: 'qs' }, label),
        todo ? h('div', { class: 'qto' }, todo) : null,
        h('div', { class: 'qd' }, st === 'locked' ? L('앞선 퀘스트를 마치면 열립니다.', 'Opens when the quest before it is done.') : pick.desc));
      if (pick.count && pick.state === 1) {
        const f = Math.max(0, Math.min(1, pick.prog / pick.count));
        box.appendChild(h('div', { class: 'qbar' }, h('i', { style: { width: (f * 100).toFixed(1) + '%' } }), h('span', {}, `${pick.prog} / ${pick.count}`)));
      }
      if (pick.zone) box.appendChild(h('div', { class: 'qr' }, L('장소: ', 'Where: ') + pick.zone));
      box.appendChild(h('div', { class: 'qr' }, L('보상: ', 'Reward: ') + pick.reward));
      el.appendChild(box);
    }
    return { title: L('퀘스트', 'Quests'), el };
  }

  talk() {
    const d = this.J(this.web.Talk());
    if (!d) return null;
    const el = h('div', { class: 'talk', style: { width: '440px' } });
    const face = h('div', { class: 'face' });
    Object.assign(face.style, iconStyle(d.face, 112));
    el.appendChild(h('div', { class: 'talktop' }, face, h('div', {},
      h('div', { class: 'who' }, d.who),
      d.quest ? h('div', { class: 'topic', style: { color: d.quest.state === 2 ? '#66ff66' : '#ffd060' } }, d.quest.name + (d.quest.state === 1 ? L('  (진행 중)', '  (in progress)') : '')) : null,
      d.quest && d.quest.state !== 1 ? h('div', { class: 'reward' }, L('보상: ', 'Reward: ') + d.quest.reward) : null)));
    const text = this.spoken ? this.spoken : d.text;
    el.appendChild(h('div', { class: 'slab words', html: rich(text) }, !this.spoken && d.goal ? h('div', { class: 'goal' }, L('목표: ', 'Goal: ') + d.goal) : null));
    const row = h('div', { class: 'btnrow' });
    if (this.spoken) {
      row.appendChild(button(L('계속', 'Continue'), () => { this.spoken = null; this.render('talk'); }));
    } else if (d.quest && d.quest.state === 0) {
      row.appendChild(button(L('수락', 'Accept'), () => { this.call('QuestAccept', d.quest.id); this.close('talk'); }));
    } else if (d.quest && d.quest.state === 2) {
      row.appendChild(button(L('보고하기', 'Report'), () => { this.spoken = d.done; this.call('QuestTurnIn', d.quest.id); this.render('talk'); }));
    }
    row.appendChild(button(L('퀘스트 목록', 'Quest log'), () => this.show('quests')));
    el.appendChild(row);
    return { title: d.town, el };
  }

  // ------------------------------------------------------------ townsfolk
  vendor() {
    const d = this.J(this.web.Vendor());
    const CELL = 36, GW = 10, GH = 6;
    const el = h('div', { style: { width: GW * CELL + 12 + 'px' } });
    // The counter: a grid as the bags', each thing in its own room.
    const stock = h('div', { class: 'bag stock', style: { width: GW * CELL + 'px', height: GH * CELL + 'px' } });
    for (let y = 0; y < GH; y++) for (let x = 0; x < GW; x++) {
      stock.appendChild(h('div', { class: 'slotbg', style: { left: x * CELL + 'px', top: y * CELL + 'px', width: CELL + 'px', height: CELL + 'px' } }));
    }
    d.items.forEach((v, i) => {
      if (!v || !v.at) return;
      const [ax, ay, aw, ah] = v.at;
      const cell = itemCell(v, { w: aw * CELL, h: ah * CELL, mark: v.better ? '+' : null,
        onClick: () => { this.call('BuyItem', i + 1); this.refresh(['vendor', 'inv']); },
        tipFn: () => { const t = this.J(this.web.ItemTip('vendor', i + 1, true)); t.lines.push(['', null], [L(`클릭: 구매 - ${comma(t.price)} 금화`, `Click: buy - ${comma(t.price)} gold`), t.price > d.gold ? SHORT : '#80ccff']); return t; } });
      Object.assign(cell.style, { position: 'absolute', left: ax * CELL + 'px', top: ay * CELL + 'px' });
      stock.appendChild(cell);
    });
    el.appendChild(stock);
    // The supplies, as wares on the counter: each its picture in a belt slot with how many are carried on
    // it, its name and price beside it (they were four text buttons, "생명 물약 32 G (4)").
    const ware = (icon, name, price, have, fn, tip) => {
      const c = h('div', { class: 'cell' }, h('div', { class: 'ic', style: iconStyle(icon, 32) }), h('div', { class: 'n' }, String(have)));
      const t = h('div', { class: 'ware' }, c, h('div', { class: 'wn' }, h('div', {}, name), h('div', { class: 'wp' + (price > d.gold ? ' short' : '') }, `${comma(price)} G`)));
      tapTwice(t, fn);
      return withTip(t, () => againWords([[name, '#ffd966'], [L(`가격: ${comma(price)} 금화  ·  가진 수: ${have}`, `Price: ${comma(price)} gold  ·  carried: ${have}`), price > d.gold ? SHORT : '#ffd94d'],
        ...(tip ? [[tip, '#80ccff']] : []), [TOUCH ? L('누르기: 구매', 'Tap: buy') : L('클릭: 구매  ·  {{Shift}}+클릭: 5개', 'Click: buy  ·  {{Shift}}+click: 5'), '#b3b3b3']]));
    };
    el.appendChild(h('div', { class: 'wares' },
      ware('potion_life', L('생명 물약', 'Life potion'), d.potion, d.potions.life, (e) => { this.call('BuyPotion', 'life', e.shiftKey ? 5 : 1); this.refresh(['vendor', 'inv']); }),
      ware('potion_mana', L('마나 물약', 'Mana potion'), d.potion, d.potions.mana, (e) => { this.call('BuyPotion', 'mana', e.shiftKey ? 5 : 1); this.refresh(['vendor', 'inv']); }),
      ware('recall', L('차원문 두루마리', 'Portal scroll'), d.tp, d.scrolls.tp || 0, (e) => { this.call('BuyScroll', 'tp', e.shiftKey ? 5 : 1); this.refresh(['vendor']); },
        L('마을 귀환 {{T}}에 하나씩 듭니다.', 'Each trip to town {{T}} uses one.')),
      ware('tome_1', L('감정 두루마리', 'Identify scroll'), d.id, d.scrolls.id || 0, (e) => { this.call('BuyScroll', 'id', e.shiftKey ? 5 : 1); this.refresh(['vendor']); },
        TOUCH ? L('가방의 미확인 장비를 길게 눌러 감정합니다.', 'Long-press unidentified gear in the bag to identify it.') : L('가방의 미확인 장비를 우클릭해 감정합니다.', 'Right click unidentified gear in the bag to identify it.'))));
    el.appendChild(h('div', { class: 'btnrow' }, button(L(`잡템 판매 (${d.sellMax} 이하)`, `Sell junk (${d.sellMax} or less)`), () => { this.web.Call('SellJunkNow'); this.refresh(['vendor', 'inv']); })));
    el.appendChild(h('div', { class: 'sub' }, L('도박  ', 'Gamble  '), h('span', { class: 'dim' }, L('종류를 골라 미확인 장비 구매', 'Pick a kind to buy unidentified gear'))));
    const gam = h('div', { class: 'gamble slab' });
    for (const g of d.gamble) {
      const c = h('div', { class: 'cell', style: { width: '36px', height: '36px' } });
      const ic = h('div', { class: 'ic' });
      Object.assign(ic.style, iconStyle(g.icon, 28));
      ic.style.filter = 'brightness(0.85)';
      c.appendChild(ic);
      tapTwice(c, () => { this.call('Gamble', g.base); this.refresh(['vendor', 'inv']); });
      withTip(c, () => againWords([[g.name, '#ffd966'], [L(`아이템 레벨 ${d.shopLevel}`, `Item level ${d.shopLevel}`), '#b3b3b3'], [L(`가격: ${comma(g.price)} 금화`, `Price: ${comma(g.price)} gold`), g.price > d.gold ? SHORT : '#ffd94d'],
        [L('마법 이상이 나오며, 희귀는 열 번에 한 번, 세트·고유는 아주 드물게 나옵니다.', 'Always magic or better: rare one time in ten, set and unique very seldom.'), '#80ccff'],
        [L('클릭: 구매', 'Click: buy'), '#b3b3b3']]));
      gam.appendChild(c);
    }
    el.appendChild(gam);
    return { title: `${L('상인', 'Merchant')}  |cffb0a080${d.who}|r`, el };
  }

  smith() {
    const d = this.J(this.web.Smith());
    const el = h('div', { style: { width: '380px' } });
    el.appendChild(h('div', { class: 'btnrow' }, button(d.repair > 0 ? L(`모두 수리  ${comma(d.repair)} 금화`, `Repair all  ${comma(d.repair)} gold`) : L('고칠 것이 없습니다', 'Nothing to repair'), () => { this.call('RepairAll'); this.refresh(['smith', 'inv']); }, { off: d.repair <= 0, short: d.repair > d.gold })));
    el.appendChild(h('div', { class: 'sub' }, L('장비 강화  ', 'Enhance  '), h('span', { class: 'dim' }, TOUCH ? L('착용한 장비를 누릅니다 (+1마다 능력치 4%)', 'Tap worn gear (+4% stats a step)') : L('착용한 장비를 클릭 (+1마다 능력치 4%)', 'Click worn gear (+4% stats a step)'))));
    const row = h('div', { class: 'enh slab' });
    for (const s of d.slots) {
      const v = s.item;
      const box = h('div', { class: 'enhcell' });
      box.appendChild(itemCell(v, { size: 32, ghost: v ? null : GHOST[s.slot], onClick: () => { if (v) { this.call('Enhance', 'equip', s.slot); this.refresh(['smith', 'inv', 'char']); } },
        tipFn: () => { if (!v) return [[s.name, '#cccccc']]; const t = this.J(this.web.ItemTip('equip', s.slot, false)); t.lines.push(['', null], [L(`클릭: +${v.plus + 1} 강화 - ${comma(v.cost)} 금화`, `Click: enhance to +${v.plus + 1} - ${comma(v.cost)} gold`), v.cost > d.gold ? SHORT : '#80ccff']); return t; } }));
      if (v && v.dur !== false) {
        const pct = Math.round(v.dur * 100);
        box.appendChild(h('div', { class: 'dur', style: { color: v.dur <= 0 ? '#ff4030' : (v.dur < 0.25 ? '#ffbf30' : '#b3b3a6') } }, pct + '%'));
      }
      row.appendChild(box);
    }
    el.appendChild(row);
    el.appendChild(h('div', { class: 'dim note' }, L('숫자는 남은 내구도입니다. 다 닳은 장비는 효과가 없으니 빨갛게 되기 전에 고치세요. 활·화살통·장신구는 닳지 않습니다.',
      'The numbers are durability left. Worn-out gear does nothing, so mend it before it turns red. Bows, quivers and jewellery never wear.')));
    return { title: `${L('대장장이', 'Smith')}  |cffb0a080${d.who}|r`, el };
  }

  captain() {
    const d = this.J(this.web.Captain());
    const el = h('div', { style: { width: '440px' } });
    el.appendChild(h('div', { class: 'dim note' }, ...keyText(L(`용병은 곁에서 함께 싸우며 레벨이 오르고, 무기·투구·갑옷을 따로 입습니다. ${TOUCH ? '왼쪽 위 용병 초상을 누르면 용병 창이 열립니다.' : '용병 창은 {{O}} 키입니다.'} 새로 고용하면 지금 용병은 떠나고 입던 장비는 가방으로 돌아옵니다.`,
      `A hireling fights at your side, gains levels and wears its own weapon, helm and armor. ${TOUCH ? 'Tap its portrait at the top left for its window.' : '{{O}} opens its window.'} Hiring another sends the current one away and its gear back to your bag.`))));
    for (const m of d.list) {
      const face = h('div', { class: 'cell', style: { width: '48px', height: '48px' } }, h('div', { class: 'ic' }));
      Object.assign(face.firstChild.style, iconStyle(m.icon, 40));
      portraitInto(face.firstChild, m.sprite);
      let label, off = false, state = '', color = '', cost = 0;
      if (m.dead) { label = L(`되살리기 ${comma(d.revive)} G`, `Revive ${comma(d.revive)} G`); state = L('쓰러짐', 'Fallen'); color = '#ff7359'; cost = d.revive; }
      else if (m.on) { label = L('고용 중', 'Hired'); off = true; state = L('레벨 ', 'Level ') + m.level; color = '#66ff66'; }
      else { label = L(`고용 ${comma(d.hire)} G`, `Hire ${comma(d.hire)} G`); cost = d.hire; }
      el.appendChild(h('div', { class: 'merc slab' }, face,
        h('div', { class: 'md' }, h('div', { class: 'nm' }, m.name), h('div', {}, m.desc), h('div', { class: 'dim' }, L('무기: ', 'Arms: ') + m.arms)),
        h('div', { class: 'mb' }, button(label, () => { if (m.dead) this.call('ReviveMerc'); else this.call('Hire', m.id); this.refresh(['captain', 'inv', 'merc']); }, { off, short: cost > d.gold }),
          h('div', { style: { color, fontSize: '12px', textAlign: 'center' } }, state))));
    }
    return { title: `${L('용병 고용', 'Hirelings')}  |cffb0a080${d.who}|r`, el };
  }

  vault() {
    const d = this.J(this.web.Vault());
    const CELL = 34;
    const tab = Math.min(this.vaultPage || 0, d.tabs - 1);
    const el = h('div', { class: 'vault', style: { width: d.w * CELL + 12 + 'px' } });
    const tabs = h('div', { class: 'tabs' });
    for (let p = 0; p < d.tabs; p++) {
      tabs.appendChild(button(['I', 'II', 'III', 'IV'][p], () => { this.vaultPage = p; this.render('vault'); }, { sel: tab === p }));
    }
    // The tab's grid, each thing taking its own room in it (as in the bags).
    const grid = h('div', { class: 'bag', style: { width: d.w * CELL + 'px', height: d.h * CELL + 'px' } });
    for (let y = 0; y < d.h; y++) for (let x = 0; x < d.w; x++) {
      grid.appendChild(h('div', { class: 'slotbg', style: { left: x * CELL + 'px', top: y * CELL + 'px', width: CELL + 'px', height: CELL + 'px' } }));
    }
    d.items.forEach((v, i) => {
      if (!v || !v.at || v.at[4] !== tab + 1) return;
      const idx = i + 1;
      const [ax, ay, aw, ah] = v.at;
      const cell = itemCell(v, { w: aw * CELL, h: ah * CELL,
        onClick: () => { this.call('VaultTake', idx); this.refresh(['vault', 'inv']); },
        tipFn: () => { const t = this.J(this.web.ItemTip('vault', idx, true)); t.lines.push(['', null], [L('클릭: 가방으로 꺼내기', 'Click: take out to the bag'), '#80ccff']); return t; } });
      Object.assign(cell.style, { position: 'absolute', left: ax * CELL + 'px', top: ay * CELL + 'px' });
      grid.appendChild(cell);
    });
    el.append(tabs, grid, h('div', { class: 'dim note' }, L(`모든 영웅이 함께 쓰는 보관함입니다 (${d.count} / ${d.max}). ${TOUCH ? '가방에서 길게 누르면 넣습니다.' : '가방에서 우클릭하면 넣습니다.'}`, `A stash all your heroes share (${d.count} / ${d.max}). ${TOUCH ? 'Long-press in the bag to put things in.' : 'Right click in the bag to put things in.'}`)));
    return { title: L('보관함', 'Stash'), el };
  }

  waygate() {
    const d = this.J(this.web.Waygate());
    const el = h('div', { style: { width: '420px' } });
    if (d.diffs.length > 1) {
      el.appendChild(h('div', { class: 'tabs' }, ...d.diffs.map((x) => button(x.name, () => { this.call('SetDifficulty', x.d); this.render('waygate'); }, { sel: x.d === d.diff }))));
    }
    // As Diablo II's: a tab for each act reached (the one the hero is in first), its gates below.
    const open = d.acts.map((a, i) => (a.open ? i : -1)).filter((i) => i >= 0);
    if (this.wayAct === undefined || !open.includes(this.wayAct)) this.wayAct = open.includes(d.act - 1) ? d.act - 1 : open[open.length - 1];
    if (open.length > 1) {
      el.appendChild(h('div', { class: 'tabs acts' }, ...open.map((i) => button(L('제' + (i + 1) + '막', 'Act ' + (i + 1)), () => { this.wayAct = i; this.render('waygate'); }, { sel: i === this.wayAct }))));
    }
    d.acts.forEach((a, ai) => {
      if (!a.open || ai !== this.wayAct) return;
      el.appendChild(h('h3', { class: 'acttitle' }, a.name));
      el.appendChild(h('div', { class: 'way' }, button(a.town, () => { this.call('WaygateTravel', ai + 1); this.close('waygate'); })));
      const list = h('div', { class: 'ways' });
      for (const z of a.zones) {
        list.appendChild(button([h('span', { class: 'nm' }, (z.blight ? '☠ ' : '') + z.name), h('span', { class: 'lv' }, L('레벨 ', 'Lv ') + z.level)], () => { this.call('WaygateTravel', z.id); this.close('waygate'); }, { off: !z.known }));
      }
      el.appendChild(list);
    });
    if (d.seal) el.appendChild(h('div', { class: 'btnrow' }, button(L('봉인의 방 열기', 'Open the Sealed Chamber'), () => { this.call('OpenSeal'); this.close('waygate'); })));
    return { title: L('차원문', 'Waygate'), el };
  }

  merc() {
    const d = this.J(this.web.Merc());
    const el = h('div', { style: { width: '340px' } });
    if (!d) { el.appendChild(h('div', { class: 'dim note' }, L('마을의 용병 대장에게서 용병을 고용할 수 있습니다.', 'Hire one from the captain in town.'))); return { title: L('용병', 'Hireling'), el }; }
    // (its likeness beside its name, as Diablo II's hireling screen: the window had only words over
    // a wide slab of three slots)
    const face = h('div', { class: 'cell face' }, h('div', { class: 'ic' }));
    Object.assign(face.firstChild.style, iconStyle(d.icon, 52));
    portraitInto(face.firstChild, d.sprite);
    if (d.dead) face.classList.add('dead');
    el.appendChild(h('div', { class: 'mhead' }, face, h('div', {},
      h('div', { class: 'nm big' }, `${d.name}  ${L('레벨', 'Level')} ${d.level}` + (d.dead ? L('  (쓰러짐)', '  (fallen)') : '')),
      h('div', { class: 'dim' }, L(`생명력 ${d.life} / ${d.maxLife}  ·  방어도 ${d.armor}`, `Life ${d.life} / ${d.maxLife}  ·  Armor ${d.armor}`)),
      h('div', { class: 'dim' }, L(`경험치 ${comma(d.xp)} / ${comma(d.xpNeed)}`, `XP ${comma(d.xp)} / ${comma(d.xpNeed)}`)))));
    // Shaped and set as on the hero's doll: the weapon long at the side, the helm above the
    // body in the middle; empty ones outlined.
    const row = h('div', { class: 'enh slab merc-doll' });
    const mid = h('div', { class: 'col' });
    const U = 32, SHAPE = { weapon: [2, 4], helm: [2, 2], chest: [2, 3] };
    const MGHOST = { weapon: (d.arm || 'sword') + '_2', helm: 'helm_2', chest: 'chest_2' };
    const NAMES = L({ weapon: '무기', helm: '머리', chest: '몸통' }, { weapon: 'Weapon', helm: 'Head', chest: 'Body' });
    for (const slot of ['weapon', 'helm', 'chest']) {
      const v = d.equip[slot];
      (slot === 'weapon' ? row : mid).appendChild(itemCell(v, { w: SHAPE[slot][0] * U, h: SHAPE[slot][1] * U, ghost: v ? null : MGHOST[slot],
        onClick: () => { if (v) { this.call('MercUnequip', slot); this.refresh(['merc', 'inv']); } },
        tipFn: () => (v ? this.J(this.web.ItemTip('merc', slot, false)) : [[NAMES[slot] + L(' (비어 있음)', ' (empty)'), '#a89880']]) }));
    }
    row.appendChild(mid);
    el.appendChild(row);
    el.appendChild(h('div', { class: 'dim note' }, TOUCH ? L('이 창이 열려 있는 동안 가방의 장비를 누르면 용병에게 입힙니다.', 'While this is open, tap gear in the bag to dress the hireling.') : L('이 창이 열려 있는 동안 가방의 장비를 클릭하면 용병에게 입힙니다.', 'While this is open, click gear in the bag to dress the hireling.')));
    return { title: L('용병', 'Hireling'), el };
  }

  // ------------------------------------------------------------ the crucible
  forge() {
    const d = this.J(this.web.Forge());
    this.pot = this.pot || { items: [], stones: [] };
    const pot = this.pot;
    const el = h('div', { style: { width: '420px' } });
    this.forgeTab = this.forgeTab || 0;
    el.appendChild(h('div', { class: 'tabs' }, ...L(['도가니', '조합법', '각인 도감'], ['Crucible', 'Recipes', 'Inscriptions']).map((n, i) => button(n, () => { this.forgeTab = i; this.render('forge'); }, { sel: this.forgeTab === i }))));
    if (this.forgeTab === 1) {
      const list = h('div', { class: 'scroll', style: { maxHeight: '60vh' } });
      for (const r of d.recipes) list.appendChild(h('div', { class: 'quest' }, h('div', { class: 'qn', style: { color: '#ffd060' } }, r.name), h('div', { class: 'qd', html: rich(r.desc) })));
      el.appendChild(list);
      return { title: L('도가니', 'Crucible'), el };
    }
    if (this.forgeTab === 2) {
      const list = h('div', { class: 'scroll', style: { maxHeight: '60vh' } });
      for (const i of d.inscriptions) {
        const gems = h('span', { class: 'gems' }, ...i.seq.map(([, c, ic]) => gem(ic, c, 16)));
        list.appendChild(h('div', { class: 'quest' }, h('div', { class: 'qn', style: { color: '#ffd060' } }, i.name, h('span', { class: 'st dim', style: { marginLeft: '10px' } }, `${i.where} · ${L('소켓', 'sockets')} ${i.seq.length} · ${L('레벨', 'level')} ${i.level}`)),
          h('div', { class: 'qd ins' }, gems, h('span', { style: { color: '#8cbfff' } }, i.stats))));
      }
      el.appendChild(list);
      return { title: L('도가니', 'Crucible'), el };
    }
    // The pot: what is in it, what it will make.
    el.appendChild(h('div', { class: 'sub' }, L('재료  ', 'Ingredients  '), h('span', { class: 'dim' }, TOUCH ? L('가방의 장비와 아래 각인석을 눌러 넣습니다', 'Tap gear in the bag or stones below') : L('가방의 장비와 아래 각인석을 클릭해 넣습니다', 'Click gear in the bag or stones below'))));
    const inv = this.J(this.web.Inv());
    const row = h('div', { class: 'enh slab' });
    for (let i = 0; i < d.maxItems; i++) {
      const idx = pot.items[i];
      const v = idx ? inv.inv[idx - 1] : null;
      row.appendChild(itemCell(v, { size: 44, onClick: () => { if (idx) { pot.items.splice(i, 1); this.render('forge'); } } }));
    }
    for (let i = 0; i < d.maxStones; i++) {
      const st = pot.stones[i];
      const c = h('div', { class: 'cell stone', style: { width: '30px', height: '30px' } });
      if (st) {
        const info = d.stones.find((x) => x.fam === st[0] && x.rank === st[1]);
        c.appendChild(gem(info.icon, info.color, 26, info.numeral));
        c.addEventListener('click', () => { pot.stones.splice(i, 1); this.render('forge'); });
      }
      row.appendChild(c);
    }
    el.appendChild(row);
    const itemsArg = pot.items.join(','), stonesArg = pot.stones.map((s) => s[0] + ':' + s[1]).join(',');
    const prev = this.J(this.web.ForgePreview(itemsArg, stonesArg));
    el.appendChild(h('div', { class: 'recipe' }, prev ? h('div', {}, h('b', { style: { color: '#ffd060' } }, prev.name), h('div', { class: 'dim', html: rich(prev.desc) }))
      : h('div', { class: 'dim' }, this.forgeResult ? '' : L('맞는 조합이 없습니다.', 'No recipe matches.')), this.forgeResult ? h('div', { html: rich(this.forgeResult), style: { color: '#66ff66' } }) : null));
    el.appendChild(h('div', { class: 'btnrow' }, button(L('조합하기', 'Transmute'), () => {
      const r = this.J(this.web.ForgeWork(itemsArg, stonesArg));
      if (r) { this.forgeResult = r.text; this.pot = { items: [], stones: [] }; } else this.game.audio.play('deny');
      this.refresh(['forge', 'inv']);
    }, { off: !prev }), button(L('비우기', 'Empty'), () => { this.pot = { items: [], stones: [] }; this.forgeResult = null; this.render('forge'); })));
    // The pouch.
    el.appendChild(h('div', { class: 'sub' }, L('각인석 주머니  ', 'Stone pouch  '), h('span', { class: 'dim' }, this.pick ? (TOUCH ? L('장착한 장비를 누르면 소켓에 끼웁니다', 'Tap worn gear to socket it') : L('장착한 장비를 클릭하면 소켓에 끼웁니다', 'Click worn gear to socket it')) : TOUCH ? L('길게 누르기: 소켓에 끼울 돌로 고르기', 'Long press: pick a stone to socket') : L('우클릭: 소켓에 끼울 돌로 고르기', 'Right click: pick a stone to socket'))));
    const pouch = h('div', { class: 'pouch slab' });
    for (const st of d.stones) {
      const c = h('div', { class: 'cell stone' + (this.pick && this.pick[0] === st.fam && this.pick[1] === st.rank ? ' on' : ''), style: { width: '34px', height: '34px', opacity: st.n ? 1 : 0.3 } });
      c.appendChild(gem(st.icon, st.color, 28, st.numeral));
      if (st.n) c.appendChild(h('div', { class: 'n' }, String(st.n)));
      c.addEventListener('click', () => {
        const used = pot.stones.filter((s) => s[0] === st.fam && s[1] === st.rank).length;
        if (st.n - used > 0 && pot.stones.length < d.maxStones) { pot.stones.push([st.fam, st.rank]); this.forgeResult = null; this.render('forge'); }
        else this.game.audio.play('deny');
      });
      c.addEventListener('contextmenu', (e) => { e.preventDefault(); if (st.n) { this.pick = [st.fam, st.rank]; this.render('forge'); } });
      withTip(c, () => st.tip.concat([[L('클릭: 도가니에 넣기', 'Click: put in the crucible'), '#66ff66'], [L('우클릭: 소켓에 끼울 돌로 고르기', 'Right click: pick to socket'), '#66ff66']]));
      pouch.appendChild(c);
    }
    el.appendChild(pouch);
    el.appendChild(h('div', { class: 'sub' }, L('착용 장비  ', 'Worn gear  '), h('span', { class: 'dim' }, L('고른 돌을 빈 소켓에 끼웁니다', 'The picked stone goes in an empty socket'))));
    const worn = h('div', { class: 'enh slab' });
    for (const w of d.worn) {
      worn.appendChild(itemCell(w.item, { size: 34, ghost: w.item ? null : GHOST[w.slot], onClick: () => {
        if (!w.item || !this.pick) return;
        if (!this.call('SocketStone', 'equip', w.slot, this.pick[0], this.pick[1])) this.game.audio.play('deny');
        this.pick = null;
        this.refresh(['forge', 'inv', 'char']);
      }, tipFn: () => w.item && this.J(this.web.ItemTip('equip', w.slot, false)) }));
    }
    el.appendChild(worn);
    return { title: L('도가니', 'Crucible'), el };
  }

  // Bag clicks while the crucible is open put items into the pot.
  forgeTake(idx) {
    this.pot = this.pot || { items: [], stones: [] };
    if (this.pot.items.includes(idx)) return;
    if (this.pot.items.length < 4) { this.pot.items.push(idx); this.forgeResult = null; this.render('forge'); }
  }

  auto() {
    const d = this.J(this.web.Options());
    const el = h('div', { style: { width: '320px' } });
    const opts = L([['fight', '전투'], ['loot', '줍기'], ['equip', '장비 교체·수리'], ['sell', '잡템 자동 판매 (가방이 차면 귀환)'], ['potion', '물약·두루마리 구매'],
      ['quest', '퀘스트'], ['progress', '막과 난이도 진행'], ['enhance', '강화·용병'], ['gamble', '도박']],
    [['fight', 'Fight'], ['loot', 'Pick up loot'], ['equip', 'Change and repair gear'], ['sell', 'Sell junk (go to town when the bag is full)'], ['potion', 'Buy potions and scrolls'],
      ['quest', 'Quests'], ['progress', 'Advance acts and difficulty'], ['enhance', 'Enhance, hireling'], ['gamble', 'Gamble']]);
    for (const [k, n] of opts) {
      if (d.bot[k] === undefined) continue;
      const cb = h('input', { type: 'checkbox' });
      cb.checked = !!d.bot[k];
      cb.addEventListener('change', () => this.web.SetOption(k, cb.checked));
      el.appendChild(h('label', { class: 'opt' }, cb, ' ' + n));
    }
    el.appendChild(h('div', { class: 'btnrow' }, button(keyed(d.enabled ? L('자동사냥 끄기', 'Stop auto-hunt') : L('자동사냥 켜기', 'Start auto-hunt'), 'F'), () => { this.web.Bot(); this.render('auto'); })));
    return { title: L('자동사냥', 'Auto-hunt'), el };
  }

  // The game menu (Esc): back to the game, sound and picture, save and leave.
  menu() {
    const a = this.game.audio;
    const el = h('div', { class: 'gamemenu', style: { width: '340px' } });
    // (as Diablo II's: the way out stands at the top, with the way back, not under the settings
    // where a short screen had it scrolled out of sight)
    el.appendChild(h('div', { class: 'btnrow col' }, button(L('게임으로 돌아가기', 'Return to game'), () => this.close('menu')),
      button(L('저장하고 영웅 선택으로', 'Save and return to heroes'), () => { this.close('menu'); this.game.toTitle(); })));
    // (what has no button on the bottom panel)
    const go = (name) => () => { this.close('menu'); this.show(name); };
    el.appendChild(h('div', { class: 'grid2b' }, button(L('자동사냥 설정', 'Auto-hunt'), go('auto')), button(keyed(L('도가니', 'Crucible'), 'U'), go('forge')),
      button(keyed(L('도움말', 'Help'), 'H'), go('help')), button(keyed(L('용병', 'Hireling'), 'O'), go('merc'))));
    if (!TOUCH) el.appendChild(h('div', { class: 'btnrow col' }, button(L('조작 키 바꾸기', 'Configure controls'), go('keys'))));
    el.append(...settingsBlock(this.game, true));
    return { title: L('게임 메뉴', 'Game Menu'), el };
  }

  // The keys, as Diablo II's "configure controls": each action and its key; a click on the key,
  // then the key wanted. A key already in use changes places with it. The world stands still.
  keys() {
    const el = h('div', { class: 'keymap', style: { width: '400px' } });
    const grid = h('div', { class: 'kgrid' });
    for (const [def, ko, en] of KEY_ACTIONS) {
      const waiting = this.keyWait === def;
      const b = h('button', { class: 'kbtn' + (waiting ? ' wait' : '') }, waiting ? '…' : keyLabel(boundKey(def)));
      b.addEventListener('click', () => this.waitKey(def));
      grid.append(h('span', { class: 'a' }, L(ko, en)), b);
    }
    el.appendChild(grid);
    el.appendChild(h('p', { class: 'dim' }, this.keyWait ? L('쓸 키를 누르세요. Esc: 그만두기', 'Press the key to use. Esc: cancel')
      : L('키를 누른 다음 쓸 키를 누르면 바뀝니다. 이미 쓰는 키는 서로 자리를 바꿉니다.', 'Click a key, then press the one to use. A key already in use changes places with it.')));
    el.appendChild(h('div', { class: 'btnrow' }, button(L('처음대로', 'Defaults'), () => { this.stopWaiting(); resetKeys(); this.keysMoved(); }),
      button(L('닫기', 'Close'), () => this.close('keys'))));
    return { title: L('조작 키', 'Controls'), el };
  }

  waitKey(def) {
    this.stopWaiting();
    this.keyWait = def;
    this.render('keys');
    this.keyTake = (e) => {
      e.preventDefault();
      e.stopImmediatePropagation();
      const k = e.key.toLowerCase();
      // (a modifier alone is half a key: wait for the rest)
      if (/^(shift|control|alt|meta|os|fn|altgraph|capslock|contextmenu|dead|process|unidentified)$/.test(k)) return;
      this.stopWaiting();
      if (k !== 'escape') bindKey(def, k);
      this.keysMoved();
    };
    window.addEventListener('keydown', this.keyTake, true);
  }

  stopWaiting() {
    if (this.keyTake) window.removeEventListener('keydown', this.keyTake, true);
    this.keyTake = null;
    this.keyWait = null;
  }

  keysMoved() { this.game.hud.relabelKeys(); this.refresh(['keys', 'help']); }

  // The controls as a table of keys and what they do (each key on the belt's dark well), then
  // the town and death in a few lines each.
  help() {
    const el = h('div', { class: 'scroll help', style: { width: '520px', maxHeight: '62vh' } });
    const T = HELP[L('ko', 'en')];
    const keys = (spec) => h('span', { class: 'k' }, ...spec.split(' + ').flatMap((part, i) => [
      i ? h('span', { class: 'plus' }, '+') : null,
      ...(/^[A-Z0-9](?: [A-Z0-9])+$/.test(part) ? part.split(' ') : [part]).map((k) => h('span', { class: 'kc' }, capOf(k))),
    ]));
    const table = (rows, cls) => h('div', { class: 'keys ' + (cls || '') }, ...rows.flatMap(([k, a]) => [keys(k), h('span', { class: 'a', html: rich(a) })]));
    // (on a phone the finger's ways come first: the mouse and the keys after, for one plugged in)
    const touch = [h('div', { class: 'sub' }, T.touch), table(T.touches)];
    if (TOUCH) el.append(...touch);
    el.appendChild(h('div', { class: 'sub' }, T.controls));
    el.appendChild(table(T.keys));
    el.appendChild(h('div', { class: 'sub' }, T.windows));
    el.appendChild(table(T.wins, 'two'));
    if (!TOUCH) el.append(...touch);
    for (const [head, lines] of T.notes) {
      el.appendChild(h('div', { class: 'sub' }, head));
      for (const line of lines) el.appendChild(h('p', {}, line));
    }
    return { title: L('도움말', 'Help'), el };
  }
}

// The sound, display and quality settings: the lower part of the game menu, and the title's own
// settings window (there with no hero to save before the page reloads for a new quality).
export function settingsBlock(game, inGame) {
  const a = game.audio;
  const out = [];
  out.push(h('div', { class: 'sub' }, L('소리', 'Sound')));
  const slider = (label, key, val) => {
    const r = h('input', { type: 'range', min: '0', max: '100', step: '5' });
    r.value = String(Math.round(val * 100));
    const num = h('span', { class: 'v' }, r.value);
    r.style.setProperty('--p', r.value + '%');
    r.addEventListener('input', () => { num.textContent = r.value; r.style.setProperty('--p', r.value + '%'); a.set(key, Number(r.value) / 100); });
    return h('label', { class: 'slider' }, h('span', { class: 'cap' }, label), r, num);
  };
  out.push(slider(L('효과음', 'Effects'), 'fx', a.volume), slider(L('환경음', 'Ambience'), 'amb', a.ambienceVolume), slider(L('음악', 'Music'), 'music', a.musicVolume));
  const mute = h('input', { type: 'checkbox' });
  mute.checked = a.muted;
  mute.addEventListener('change', () => a.set('muted', mute.checked));
  out.push(h('label', { class: 'opt' }, mute, L(' 모든 소리 끄기', ' Mute all sound')));
  out.push(h('div', { class: 'sub' }, L('화면', 'Display')));
  const nums = h('input', { type: 'checkbox' });
  nums.checked = Labels.numbers;
  nums.addEventListener('change', () => { Labels.numbers = nums.checked; });
  out.push(h('label', { class: 'opt' }, nums, L(' 피해 숫자 표시', ' Show damage numbers')));
  const orbs = h('input', { type: 'checkbox' });
  orbs.checked = game.hud.orbNumbers;
  orbs.addEventListener('change', () => { game.hud.orbNumbers = orbs.checked; });
  out.push(h('label', { class: 'opt' }, orbs, L(' 생명·마나 수치 항상 표시', ' Always show life and mana')));
  {
    const w = game.world;
    const r = h('input', { type: 'range', min: '70', max: '180', step: '5' });
    const show = () => { num.textContent = r.value; r.style.setProperty('--p', ((r.value - 70) / 110 * 100) + '%'); };
    const num = h('span', { class: 'v' });
    r.value = String(Math.round(w.brightness * 100));
    show();
    r.addEventListener('input', () => { w.brightness = Number(r.value) / 100; show(); });
    out.push(h('label', { class: 'slider' }, h('span', { class: 'cap' }, L('밝기', 'Brightness')), r, num));
  }
  // (quality and language both take a reload: kept, saved, and the page asked for again without
  // the address's own choice of either)
  const reload = (key, val, param) => {
    try { localStorage.setItem(key, val); } catch (e) { /* storage unavailable */ }
    if (inGame) game.save();
    const u = new URL(location.href);
    u.searchParams.delete(param);
    location.href = u.toString();
  };
  out.push(h('div', { class: 'sub' }, L('화질  ', 'Quality  '), h('span', { class: 'dim' }, L('바꾸면 다시 불러옵니다', 'Changing it reloads the game'))));
  const q = game.world.q;
  out.push(h('div', { class: 'tabs' }, ...[['low', L('낮음', 'Low')], ['medium', L('보통', 'Medium')], ['high', L('높음', 'High')]].map(([k, n]) =>
    button(n, () => reload('ashen-abyss-quality', k, 'q'), { sel: q === k }))));
  out.push(h('div', { class: 'sub' }, L('언어 · Language', 'Language · 언어')));
  out.push(h('div', { class: 'tabs' }, ...[['ko', '한국어', 0], ['en', 'English', 1]].map(([k, n, i]) =>
    button(n, () => reload('ashen-abyss-lang', k, 'lang'), { sel: game.lang === i }))));
  out.push(...saveFileBlock(game, inGame));
  return out;
}

// The save taken to a file and brought back: a browser may clear a site's storage unasked (Safari
// after a week away from it), and a hero may move to another browser or device. Brought back only
// at the title, with no hero in play to be written over it.
function saveFileBlock(game, inGame) {
  const said = h('p', { class: 'savenote' });
  const say = (text, bad, name) => {
    said.className = 'savenote' + (bad ? ' bad' : '');
    said.replaceChildren(text, ...(name ? [h('span', { class: 'fname' }, name)] : []));
  };
  const exp = button(L('내보내기', 'Export'), () => {
    const text = inGame ? game.saveText() : game.web.Save();
    const d = new Date(), two = (n) => String(n).padStart(2, '0');
    const name = `ashen-abyss-${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}.txt`;
    const file = new File([text], name, { type: 'text/plain' });
    // (on a phone the share sheet, which can put it in Files or a drive: a link there may only
    // open the text as a page)
    if (TOUCH && navigator.canShare && navigator.canShare({ files: [file] })) {
      navigator.share({ files: [file] }).catch(() => {});
    } else {
      const a = h('a', { href: URL.createObjectURL(file), download: name });
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(a.href), 10000);
    }
    say(L('저장 파일을 만들었습니다: ', 'Save file made: '), false, name);
  });
  const row = [exp];
  if (!inGame) {
    const pick = h('input', { type: 'file', accept: '.txt,text/plain', style: 'display:none' });
    pick.addEventListener('change', () => {
      const f = pick.files && pick.files[0];
      pick.value = '';
      if (!f) return;
      f.text().then((text) => {
        const n = game.web.CheckSave(text);
        if (n < 0) { say(L('잿빛 심연의 저장 파일이 아닙니다.', 'That is not an Ashen Abyss save file.'), true); return; }
        const have = JSON.parse(game.web.Heroes()).heroes.length;
        const load = () => { if (!game.loadText(text)) say(L('브라우저 저장 공간에 쓸 수 없습니다.', 'Browser storage cannot be written.'), true); };
        if (!have) { load(); return; }
        say(L(`지금 영웅 ${have}명 대신 파일의 영웅 ${n}명을 불러올까요? 지금 영웅들은 사라집니다.`,
          `Load the file's ${n} heroes in place of the ${have} here? The heroes here will be gone.`), true);
        said.append(h('span', { class: 'btnrow' }, button(L('불러오기', 'Load'), load), button(L('취소', 'Cancel'), () => say(''))));
      }).catch(() => say(L('파일을 읽지 못했습니다.', 'The file could not be read.'), true));
    });
    row.push(button(L('불러오기', 'Import'), () => pick.click()), pick);
  }
  return [
    h('div', { class: 'sub' }, L('저장 파일  ', 'Save file  '), h('span', { class: 'dim' }, L('브라우저가 지워도 잃지 않게', 'so a browser clearing it loses nothing'))),
    h('div', { class: 'btnrow save' }, ...row),
    said,
  ];
}

const HELP = {
  ko: {
    controls: '조작', windows: '창', touch: '터치 화면',
    keys: [
      ['왼쪽 클릭', '이동, 공격, 줍기, 말 걸기 |cff877e6e(누르고 있으면 계속)|r'],
      ['오른쪽 클릭', '두 번째 기술'],
      ['Shift + 왼쪽 클릭', '제자리에서 공격'],
      ['Q W E R', '기술'],
      ['1 2 3', '생명 물약, 마나 물약, 활력 물약'],
      ['T', '마을로 귀환'],
      ['X', '무기 세트 바꾸기'],
      ['스페이스', '멈춤'],
      ['Alt', '바닥의 모든 물건 이름 |cff877e6e(평범한 장비는 평소 이름을 숨깁니다)|r'],
      ['마우스 휠', '시야 당기기, 넓히기'],
    ],
    wins: [['C', '캐릭터'], ['I', '가방'], ['K', '기술'], ['J', '퀘스트'], ['O', '용병'], ['U', '도가니'], ['Tab', '지도'], ['H', '도움말'], ['F', '자동사냥'],
      ['Esc', '창 닫기 |cff877e6e(열린 창이 없으면 게임 메뉴)|r']],
    touches: [
      ['누르고 있기', '이동하며 공격'],
      ['기술 칸 누르기', '싸우는 적에게 시전'],
      ['기술 칸 길게 누르기', '기술 창'],
      ['아이템·기술 누르기', '설명 보기 |cff877e6e(한 번 더 누르면 착용·구매·배우기)|r'],
      ['아이템 길게 누르기', '오른쪽 클릭 |cff877e6e(상점·보관함이 닫혀 있으면 버리기)|r'],
      ['되돌리기 단추 길게 누르기', '능력치·기술 되돌리기 |cff877e6e(마을에서)|r'],
      ['두 손가락 벌리기·오므리기', '시야 당기기, 넓히기'],
    ],
    notes: [
      ['마을', ['퀘스트 주는 이, 상인(매매, 물약, 두루마리, 도박), 대장장이(수리, 강화), 용병 대장(고용, 되살리기), 보관함, 차원문이 있습니다. 가까이 가서 클릭하면 창이 열립니다.']],
      ['금화', ['떨어진 금화는 가까이 지나가기만 해도 줍습니다.']],
      ['일시정지', ['게임 메뉴나 도움말을 열어 둔 동안에는 게임이 멈춥니다.']],
      ['죽음', ['죽으면 입고 있던 장비와 잃은 금화, 경험치가 시체에 남고, 마을에서 맨몸으로 일어납니다. 그 지역으로 돌아가 시체를 클릭하거나 밟고 지나가면 모두 되찾습니다.',
        '맨몸으로 돌아가기 어려우면 게임 메뉴에서 저장하고 나갔다 들어오세요. 시체가 그 막의 마을 모닥불 옆으로 옮겨집니다.']],
    ],
  },
  en: {
    controls: 'Controls', windows: 'Windows', touch: 'Touch screen',
    keys: [
      ['Left click', 'Move, attack, pick up, talk |cff877e6e(hold to keep going)|r'],
      ['Right click', 'Second skill'],
      ['Shift + Left click', 'Attack in place'],
      ['Q W E R', 'Skills'],
      ['1 2 3', 'Life, mana and rejuvenation potions'],
      ['T', 'Back to town'],
      ['X', 'Swap weapon sets'],
      ['Space', 'Stop'],
      ['Alt', 'Names of everything on the ground |cff877e6e(plain gear hides its name otherwise)|r'],
      ['Mouse wheel', 'Zoom the view in or out'],
    ],
    wins: [['C', 'Character'], ['I', 'Bag'], ['K', 'Skills'], ['J', 'Quests'], ['O', 'Hireling'], ['U', 'Crucible'], ['Tab', 'Map'], ['H', 'Help'], ['F', 'Auto-hunt'],
      ['Esc', 'Close windows |cff877e6e(with none open, the game menu)|r']],
    touches: [
      ['Hold', 'Move and attack'],
      ['Tap a skill slot', 'Cast at the foe you fight'],
      ['Hold a skill slot', 'The skills window'],
      ['Tap an item or skill', 'Read it |cff877e6e(tap again to wear, buy or learn it)|r'],
      ['Hold an item', 'Right click it |cff877e6e(drops it while no shop or stash is open)|r'],
      ['Hold a reset button', 'Reset stats or skills |cff877e6e(in town)|r'],
      ['Pinch', 'Zoom the view in or out'],
    ],
    notes: [
      ['Town', ['The quest giver, the merchant (trade, potions, scrolls, gambling), the smith (repair, enhance), the captain (hire, revive), the stash and the waygate. Walk up and click to open their window.']],
      ['Gold', ['Gold on the ground is taken just by passing over it.']],
      ['Pause', ['The game stands still while the game menu or this help is open.']],
      ['Death', ['When you die, the gear you wore and the gold and experience you lost stay on your corpse, and you rise bare in town. Go back and click the corpse, or walk over it, to take it all back.',
        'If going back bare is too hard, save and leave from the game menu, then come back: the corpse is moved beside the campfire of that act\'s town.']],
    ],
  },
};

export { KEYS };
