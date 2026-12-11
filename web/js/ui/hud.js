// Ashen Abyss (web): the heads-up display: the bottom console (life and mana orbs held by angels,
// stamina, the menu buttons, six skill slots, the weapon sets, the belt and experience), the
// message log, the area line, banners and the target bar.
import { iconStyle } from './icons.js';
import { withTip, hideTip, L, keyed, TOUCH, safe, capOf } from './kit.js';
import { portraitInto } from './portrait.js';

const el = (tag, cls, parent, html) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (html !== undefined) e.innerHTML = html;
  if (parent) parent.appendChild(e);
  return e;
};

// The console is laid out in the pixels of vault13dweller's Dark ARPG UI, as the pack's own mock-up
// lays it out (with a fourth group, mirroring the first, for experience and the other buttons), and
// is scaled as one piece to the window.
const CON_W = 1977, CON_H = 237;
const at = (e, x, y, w, hh) => {
  e.style.left = x + 'px'; e.style.top = y + 'px';
  if (w) e.style.width = w + 'px';
  if (hh) e.style.height = hh + 'px';
  return e;
};
const GOLD = '#e8c070';

export class Hud {
  constructor(game) {
    this.game = game;
    const root = this.root = document.getElementById('hud');
    root.innerHTML = '';
    const con = this.con = el('div', 'con', root);
    at(el('div', 'slab', con), 377, 109, CON_W - 754, 128);
    for (const [x, w] of [[375, 200], [588, 586], [1185, 200], [1399, 200]]) at(el('div', 'frame', con), x, 117, w, 111);
    for (const x of [577, 1172, 1386]) at(el('div', 'divider', con), x, 115);
    const button = (kind, x, y, glyph, tip, fn) => {
      const b = at(el('button', 'cb ' + kind, con), x, y);
      if (glyph) el('i', 'g-' + glyph, b);
      b.addEventListener('mousedown', (e) => e.stopPropagation());
      b.addEventListener('click', fn);
      withTip(b, typeof tip === 'function' ? tip : () => [[tip, GOLD]]);
      return b;
    };
    const pips = (x, y, cls) => {
      at(el('div', 'frame', con), x, y, 158, 38);
      const list = [];
      for (let i = 0; i < 10; i++) {
        const p = at(el('div', 'pip ' + cls, con), x + 4 + 15 * i, y + 9);
        el('i', 'dim', p);
        list.push(el('i', 'lit', p));
      }
      return list;
    };
    const P = () => this.game.panels;
    // First group: walk or run, stamina; the hero, the quests, the skills.
    this.run = button('b1', 381, 123, 'run', () => [[this.walk ? L('걷기', 'Walk') : L('달리기', 'Run'), GOLD], L('누르면 걷기와 달리기를 바꿉니다', 'Click to switch between walking and running'), L('(자동사냥은 언제나 달립니다)', '(auto-hunt always runs)')],
      () => this.game.web.ToggleWalk());
    this.stamPips = pips(414, 120, 'stam');
    withTip(at(el('div', 'hot', con), 414, 120, 158, 38), () => [[L('기력', 'Stamina'), GOLD], `${this.stamNow} / ${this.stamMax}`, L('야외에서 달리면 줄고, 다 쓰면 잠시 걷습니다', 'Running outdoors drains it; when it runs out you walk for a while')]);
    // (each glows while it has points to give, as Diablo II's "new stats" and "new skill" buttons)
    this.charBtn = button('b0', 381, 159, 'char', () => [[L('캐릭터 {{C}}', 'Character {{C}}'), GOLD],
      ...(this.statPts ? [[L(`나눠 줄 능력치 점수 ${this.statPts}`, `${this.statPts} stat points to spend`), '#60e060']] : [])], () => P().toggle('char'));
    button('b0', 445, 159, 'quests', L('퀘스트 {{J}}', 'Quests {{J}}'), () => P().toggle('quests'));
    this.skillBtn = button('b0', 509, 159, 'skills', () => [[L('기술 {{K}}', 'Skills {{K}}'), GOLD],
      ...(this.skillPts ? [[L(`나눠 줄 기술 점수 ${this.skillPts}`, `${this.skillPts} skill points to spend`), '#60e060']] : [])], () => P().toggle('skills'));
    // The six skills.
    this.slots = [];
    const keys = [L('좌', 'LMB'), L('우', 'RMB'), 'Q', 'W', 'E', 'R'];
    // (the keys' caps on the slots and the belt, moved with their actions: see relabelKeys)
    this.keyCaps = [];
    for (let i = 0; i < 6; i++) {
      const c = at(el('div', 'sk', con), 593 + 96 * i, 125);
      const ic = el('div', 'ic', c);
      const cd = el('div', 'ic cd', c);
      const kl = el('div', 'key', c, i < 2 ? keys[i] : capOf(keys[i]));
      if (i < 2) { if (keys[i].length > 1) kl.style.fontSize = 'max(14px, calc(7.5px / var(--hud-s, 1)))'; } else this.keyCaps.push([kl, keys[i]]);
      // (a mouse opens the skills; a finger casts, and a long press opens them)
      c.addEventListener('pointerdown', (e) => {
        e.stopPropagation();
        if (e.pointerType === 'mouse') { P().toggle('skills'); return; }
        e.preventDefault();
        clearTimeout(this.longPress);
        this.longPress = setTimeout(() => { this.longPress = null; P().toggle('skills'); }, 550);
        const drop = () => { c.removeEventListener('pointerup', lift); c.removeEventListener('pointercancel', drop); clearTimeout(this.longPress); this.longPress = null; };
        const lift = () => { c.removeEventListener('pointerup', lift); c.removeEventListener('pointercancel', drop); if (this.longPress) { clearTimeout(this.longPress); this.longPress = null; if (slot.id && i > 0) this.game.touchSkill(i); else P().toggle('skills'); } };
        c.addEventListener('pointerup', lift);
        c.addEventListener('pointercancel', drop);
      });
      c.addEventListener('contextmenu', (e) => e.preventDefault());
      const slot = { c, ic, cd, id: null };
      withTip(c, () => {
        const sk = slot.id && this.game.data.skills[slot.id];
        const name = sk && (Array.isArray(sk.name) ? sk.name[(this.game.data.lang || 1) - 1] || sk.name[0] : sk.name);
        // (a finger uses the slot itself, and holds it for the skills: the mouse's words and the keys
        // named what a phone has not)
        if (TOUCH) {
          return sk ? (i ? [[name, GOLD], L('누르기: 싸우는 적에게 시전', 'Tap: use it on the foe at hand'), L('길게 누르기: 기술 창', 'Long press: the skills')]
            : [[name, GOLD], L('화면을 누르고 있으면 이 기술로 싸웁니다', 'Holding the screen fights with this'), L('누르기: 기술 창', 'Tap: the skills')])
            : [[L('빈 칸', 'Empty slot'), GOLD], L('기술 창에서 기술을 길게 눌러 놓습니다', 'Long-press a skill in the skills window to place it here')];
        }
        return sk ? [[name, GOLD], `${i < 2 ? (i ? L('오른쪽 클릭', 'Right click') : L('왼쪽 클릭', 'Left click')) : L(capOf(keys[i]) + ' 키', capOf(keys[i]) + ' key')}`, L('누르면 기술 창이 열립니다', 'Click to open the skills')]
          : [[L('빈 칸', 'Empty slot'), GOLD], L('기술 창 {{K}}에서 기술을 놓습니다', 'Place a skill here from the skills window {{K}}')];
      });
      this.slots.push(slot);
    }
    // The weapon sets (the marker over the one in hand) and the belt.
    this.sets = [1189, 1285].map((x, i) => button('b2', x, 123, i ? 'bow' : 'sword',
      () => [[L('무기 세트 ', 'Weapon set ') + (i ? 'II' : 'I'), GOLD], this.weapons && this.weapons[i] ? this.weapons[i] : L('(비어 있음)', '(empty)'), L('누르면 바꿉니다 {{X}}', 'Click to swap {{X}}')],
      () => this.game.web.Swap()));
    this.marker = at(el('div', 'marker', con), 1189, 112);
    this.pots = [];
    const potKeys = [['1', 'potion_life', 'life', L('생명 물약', 'Life potion')], ['2', 'potion_mana', 'mana', L('마나 물약', 'Mana potion')],
      ['3', 'potion_rejuv', 'rejuv', L('활력 물약', 'Rejuvenation potion')], ['T', 'recall', 'recall', L('귀환 두루마리', 'Town portal scroll')]];
    potKeys.forEach(([k, icon, kind, name], i) => {
      const c = at(el('div', 'belt', con), 1189 + 48 * i, 173);
      const ic = el('div', 'ic', c);
      Object.assign(ic.style, iconStyle(icon, 40));
      this.keyCaps.push([el('div', 'key', c, capOf(k)), k]);
      const n = el('div', 'n', c);
      c.addEventListener('pointerdown', (ev) => { ev.stopPropagation(); this.game.usePotion(kind); });
      withTip(c, () => [[name, GOLD], L(`${n.textContent}개  ·  ${capOf(k)} 키`, `${n.textContent} left  ·  key ${capOf(k)}`)]);
      this.pots.push({ c, ic, n, kind });
    });
    // Last group (the first mirrored): experience, the auto-hunt; the bag, the map, the game menu.
    this.xpPips = pips(1402, 120, 'xp');
    withTip(at(el('div', 'hot', con), 1402, 120, 158, 38), () => [[L('경험치', 'Experience'), GOLD], this.xpLine || '']);
    this.auto = button('b1', 1561, 123, 'auto', () => [[this.botOn ? L('자동사냥: 켜짐', 'Auto-hunt: on') : L('자동사냥: 꺼짐', 'Auto-hunt: off'), GOLD], L('누르면 켜고 끕니다 {{F}}', 'Click to turn it on or off {{F}}')],
      () => this.game.web.Bot());
    button('b0', 1401, 159, 'inv', L('가방과 장비 {{I}}', 'Inventory {{I}}'), () => P().toggle('inv'));
    button('b0', 1465, 159, 'map', L('지도: 구석 / 전체 화면 / 끄기 {{Tab}}', 'Map: corner / full screen / off {{Tab}}'), () => this.game.automap.cycle());
    button('b0', 1529, 159, 'menu', L('게임 메뉴 {{Esc}}', 'Game menu {{Esc}}'), () => P().toggle('menu'));
    // The orbs at the ends, each in its carved joint and an angel's arms.
    const orb = (cls, flip) => {
      at(el('div', 'joint' + (flip ? ' flip' : ''), con), flip ? CON_W - 131 - 246 : 131, 21);
      const o = at(el('div', 'orb ' + cls, con), flip ? CON_W - 130 - 206 + 1 : 130, 21);
      const fill = el('div', 'fill', o);
      el('div', 'glass', o);
      at(el('div', 'angel' + (flip ? ' flip' : ''), con), flip ? CON_W - 1 - 254 : 1, 9);
      const num = el('div', 'stat' + (flip ? ' r' : ''), con);
      if (flip) { num.style.right = '347px'; num.style.top = '70px'; } else at(num, 347, 70);
      // (the numbers show while the pointer rests on the orb, as in Diablo II, unless the menu
      // asks for them always)
      o.addEventListener('pointerenter', () => num.classList.add('on'));
      o.addEventListener('pointerleave', () => num.classList.remove('on'));
      return { o, fill, num };
    };
    this.life = orb('life', false);
    this.mana = orb('mana', true);
    this.orbNumbers = Hud.orbNumbers;
    const g = document.getElementById('game');
    this.log = document.getElementById('log') || el('div', '', g); this.log.id = 'log';
    this.zone = document.getElementById('zoneline') || el('div', '', g); this.zone.id = 'zoneline';
    window.addEventListener('resize', () => { this.zone._t = null; });
    this.banner = document.getElementById('banner') || el('div', '', g); this.banner.id = 'banner';
    this.target = document.getElementById('target') || el('div', '', g); this.target.id = 'target';
    // (as Diablo II's: the name inside an iron-framed bar; a pale trail shows the life just lost)
    this.target.innerHTML = '<div class="tb"><b></b><i></i><div class="nm"></div></div><div class="info"></div>';
    // (put away until something is pointed at: while an area loaded it stood as an empty frame)
    this.target.style.display = 'none';
    this.trail = 1; this.lastLife = 1; this.trailHold = 0; this.targetUid = null;
    this.vig = document.getElementById('vignette') || el('div', '', g); this.vig.id = 'vignette';
    this.lines = [];
    this.bannerT = 0;
    this.lastSlots = '';
    // As large as the window allows (no larger than the pack's own pixels, and no taller than a
    // quarter of the view); on a wide window the world shows on either side of it, as in Diablo II
    // Resurrected. The scale and place are left on the page for the names over the world and the windows.
    // (on a phone, inside the edges its notch, rounded corners and home bar take: the world runs on
    // under them)
    const fit = () => {
      const S = safe(), W = window.innerWidth - S.l - S.r, H = window.innerHeight - S.b;
      const s = Math.min(1, W / CON_W, H * 0.24 / CON_H);
      con.style.transform = `translateX(-50%) scale(${s})`;
      con.style.left = (S.l + W / 2).toFixed(1) + 'px';
      const st = document.documentElement.style;
      st.setProperty('--hud-s', s.toFixed(4));
      st.setProperty('--hud-ox', (S.l + (W - CON_W * s) / 2).toFixed(1));
    };
    window.addEventListener('resize', fit);
    fit();
  }

  // Whether the orbs' numbers stand always (the menu's choice, kept in this browser).
  static get orbNumbers() { try { return localStorage.getItem('ashen-abyss-orbnums') === '1'; } catch (e) { return false; } }
  get orbNumbers() { return this.root.classList.contains('nums'); }
  set orbNumbers(on) {
    this.root.classList.toggle('nums', !!on);
    try { localStorage.setItem('ashen-abyss-orbnums', on ? '1' : '0'); } catch (e) { /* storage unavailable */ }
  }

  show(on) {
    this.root.classList.toggle('hidden', !on);
    for (const e of [this.log, this.zone, this.banner, this.target]) e.classList.toggle('hidden', !on);
    if (on && this.game.panels) this.game.panels.placeTop();
  }

  // (hold: how long the lines stay before they fade, if longer than a passing message's)
  relabelKeys() { for (const [e, k] of this.keyCaps) e.textContent = capOf(k); }

  addLog(msgs, hold = 9000) {
    for (const [text, r, g, b] of msgs) {
      const d = el('div', '', this.log);
      // (a key named in a line, written {{H}}, as a keycap: the keys are shown as keys everywhere)
      d.append(...keyed(stripCodes(text)));
      d.style.color = `rgb(${(r * 255) | 0},${(g * 255) | 0},${(b * 255) | 0})`;
      this.lines.push({ d, t: performance.now(), hold });
    }
    while (this.lines.length > 7) this.lines.shift().d.remove();
  }

  // brief: an area's name on entering, which gives way as soon as a creature is targeted (it hung
  // for three seconds over the top of the view, where the first pack often stands).
  setBanner(text, sub, brief) {
    this.bannerBrief = !!brief;
    this.banner.innerHTML = `<div class="b1"></div><div class="b2"></div>`;
    this.banner.firstChild.textContent = stripCodes(text || '');
    this.banner.lastChild.textContent = stripCodes(sub || '');
    this.banner.style.opacity = 1;
    this.banner.style.translate = ''; this.bannerShift = 0;
    this.bannerT = 2.8;
    if (this.game.panels) this.game.panels.placeTop();
  }

  clearBanner() { this.bannerT = 0; this.banner.style.opacity = 0; }

  // Fallen: the screen darkens to red, the words stand in the middle, and a button brings the
  // hero back in town (the auto-hunt does it by itself after a moment). A hero sworn to one life
  // goes back to the roll of heroes instead.
  deathScreen(p, h) {
    if (!this.dead) {
      const d = this.dead = document.createElement('div');
      d.id = 'death';
      d.className = 'hidden';
      d.innerHTML = `<div class="t">${L('쓰러졌습니다', 'You have fallen')}</div><div class="s"></div><button class="btn"></button>`;
      document.getElementById('game').appendChild(d);
      d.querySelector('.btn').onclick = () => {
        if (this.deadFallen) this.game.toTitle();
        else this.game.web.Call('Respawn');
      };
    }
    const d = this.dead;
    const game = document.getElementById('game');
    if (!p.dead) {
      if (!d.classList.contains('hidden')) { d.classList.add('hidden'); game.classList.remove('dead'); }
      return;
    }
    if (d.classList.contains('hidden')) {
      d.classList.remove('hidden');
      game.classList.add('dead');
      this.deadFallen = p.fallen;
      d.querySelector('.s').textContent = p.fallen ? L('단 하나의 목숨을 건 영웅은 되살아나지 않습니다.', 'A hero with only one life does not rise again.')
        : (this.game.zoneInfo && this.game.zoneInfo.town ? '' : L('시체와 장비는 쓰러진 자리에 남습니다.', 'Your corpse and gear stay where you fell.'));
      // (Esc answers it, as Diablo II's "Press ESC to continue"; the cap says so)
      d.querySelector('.btn').replaceChildren(...keyed(p.fallen ? L('영웅 선택으로 {{Esc}}', 'To the heroes {{Esc}}') : L('마을에서 부활 {{Esc}}', 'Rise in town {{Esc}}')));
    }
    d.style.setProperty('--k', Math.min(1, p.deadT / 1.2).toFixed(2));
    this.deadReady = p.deadT >= 1.2;
    // (a window opened over it - the game menu, the bags - is not written through by the words)
    d.classList.toggle('veil', this.game.panels.open.size > 0);
  }

  // Esc or Enter while fallen: the button, once the screen has come up (a key still held from the
  // fight does not send the hero to town unseen). Whether the key was taken.
  rise() {
    const d = this.dead;
    if (!d || d.classList.contains('hidden')) return false;
    if (this.deadReady) d.querySelector('.btn').click();
    return true;
  }

  // The hireling's portrait at the top left, as Diablo II's: its picture in a belt slot over its life
  // (the bar of the foe's at the top, turned green); grey once fallen. A click opens its window (O).
  mercBox(m) {
    if (!this.mercEl) {
      const d = this.mercEl = el('div', 'hidden', document.getElementById('game'));
      d.id = 'merc';
      const c = el('div', 'cell', d);
      this.mercIc = el('div', 'ic', c);
      this.mercLife = el('i', '', el('div', 'lb', d));
      d.addEventListener('pointerdown', (e) => { e.stopPropagation(); this.game.panels.toggle('merc'); });
      withTip(d, () => {
        const v = this.mercNow;
        if (!v) return null;
        return [[v.name, GOLD], L(`레벨 ${v.level}  ·  `, `Level ${v.level}  ·  `) + (v.dead ? L('쓰러짐 - 마을의 용병 대장이 되살려 줍니다', 'Fallen - the captain in town revives it')
          : L(`생명 ${Math.round(v.life * 100)}%`, `Life ${Math.round(v.life * 100)}%`)), L('클릭: 용병 창 {{O}}', 'Click: the hireling {{O}}')];
      });
    }
    this.mercNow = m || null;
    const d = this.mercEl;
    if (!m) { if (!d.classList.contains('hidden')) d.classList.add('hidden'); return; }
    d.classList.remove('hidden');
    // (its own face, taken from its model, once drawn: the painted class icon till then)
    if (this.mercIc._icon !== m.icon) { Object.assign(this.mercIc.style, iconStyle(m.icon, 36)); this.mercIc._icon = m.icon; this.mercIc._portrait = null; }
    portraitInto(this.mercIc, m.sprite);
    d.classList.toggle('dead', !!m.dead);
    const w = (m.life * 100).toFixed(1) + '%';
    if (this.mercLife._w !== w) { this.mercLife.style.width = w; this.mercLife._w = w; }
  }

  // What the hero has on, in a row at the top left beside the hireling (as Diablo II's state icons):
  // each its picture in a belt slot, darkened from the top as its time runs out.
  buffRow(list) {
    if (!this.buffEl) {
      this.buffEl = el('div', '', document.getElementById('game'));
      this.buffEl.id = 'buffs';
      this.buffCells = [];
    }
    const box = this.buffEl;
    box.classList.toggle('withmerc', !!this.mercNow);
    while (this.buffCells.length < list.length) {
      const c = el('div', 'cell', box);
      const b = { c, ic: el('div', 'ic', c), sw: el('div', 'sw', c), icon: null, data: null };
      withTip(c, () => {
        const v = b.data;
        if (!v) return null;
        const lines = [[v[5], GOLD]];
        if (v[6]) lines.push([v[6], '#80ccff']);
        if (v[1] > 0) lines.push(L(`보호막 ${Math.round(v[1])}`, `Barrier ${Math.round(v[1])}`));
        lines.push(L(`남은 시간 ${Math.ceil(v[2])}초`, `${Math.ceil(v[2])}s left`));
        return lines;
      });
      this.buffCells.push(b);
    }
    this.buffCells.forEach((b, i) => {
      const v = list[i];
      b.data = v || null;
      b.c.style.display = v ? '' : 'none';
      if (!v) return;
      if (b.icon !== v[4]) { Object.assign(b.ic.style, iconStyle(v[4], 26)); b.icon = v[4]; }
      const gone = Math.max(0, Math.min(1, 1 - v[2] / Math.max(0.1, v[3])));
      const cp = `inset(0 0 ${((1 - gone) * 100).toFixed(1)}% 0)`;
      if (b.sw._cp !== cp) { b.sw.style.clipPath = cp; b.sw._cp = cp; }
      // (the last few seconds, it flickers as Diablo II's do before they lapse)
      b.c.classList.toggle('ending', v[2] < 4);
    });
  }

  update(snap, dt, hover) {
    const p = snap.p, h = snap.hud;
    this.deathScreen(p, h);
    const lf = p.life / Math.max(1, p.maxLife), mf = p.mana / Math.max(1, p.maxMana);
    // An orb drains at once when struck but fills as a draught is drunk, the liquid rising over a
    // third of a second or so (it had leapt to the new level in one frame).
    const rise = (shown, to) => (shown === undefined || to <= shown) ? to : to - (to - shown) * Math.exp(-dt * 9);
    this.lfShown = rise(this.lfShown, lf); this.mfShown = rise(this.mfShown, mf);
    this.life.fill.style.setProperty('--empty', ((1 - this.lfShown) * 100).toFixed(1) + '%');
    this.mana.fill.style.setProperty('--empty', ((1 - this.mfShown) * 100).toFixed(1) + '%');
    const lt = `${L('생명', 'Life')}: ${p.life} / ${p.maxLife}`, mt = `${L('마나', 'Mana')}: ${p.mana} / ${p.maxMana}`;
    if (this.life.num.textContent !== lt) this.life.num.textContent = lt;
    if (this.mana.num.textContent !== mt) this.mana.num.textContent = mt;
    // Ten pips each: the last one lit only as far as it goes.
    const fillPips = (list, f) => list.forEach((e, i) => e.style.setProperty('--cut', ((1 - Math.max(0, Math.min(1, f * 10 - i))) * 100).toFixed(1) + '%'));
    this.stamNow = p.stamina; this.stamMax = p.maxStamina;
    fillPips(this.stamPips, p.stamina / Math.max(1, p.maxStamina));
    this.con.classList.toggle('tired', !!p.exhausted);
    const xf = Math.min(1, h.xp / Math.max(1, h.xpNeed));
    fillPips(this.xpPips, xf);
    this.xpLine = `${L('레벨', 'Level')} ${h.level}  ·  ${h.xp.toLocaleString()} / ${h.xpNeed.toLocaleString()} (${Math.floor(xf * 100)}%)`;
    this.walk = h.walk; this.botOn = h.bot; this.weapons = h.weapons;
    this.run.classList.toggle('on', !!h.walk);
    this.auto.classList.toggle('on', !!h.bot);
    const set = (h.weaponSet || 1) - 1;
    this.sets.forEach((b, i) => b.classList.toggle('on', i === set));
    this.marker.style.left = (1189 + 96 * set) + 'px';
    const sig = h.slots.map((s) => s[0]).join(',');
    if (sig !== this.lastSlots) {
      this.lastSlots = sig;
      h.slots.forEach((s, i) => {
        const id = s[0];
        const sk = id && this.game.data.skills[id];
        const slot = this.slots[i];
        slot.id = sk ? id : null;
        const st = sk ? iconStyle(sk.icon || id, 64) : { backgroundImage: 'none' };
        Object.assign(slot.ic.style, st);
        Object.assign(slot.cd.style, st);
      });
    }
    // (a skill waiting to be used again shows dimmed from the bottom up for the time left)
    h.slots.forEach((s, i) => {
      this.slots[i].cd.style.clipPath = `inset(${((1 - Math.min(1, s[1] / 3)) * 100).toFixed(1)}% 0 0 0)`;
      // (too little mana for it: the icon red and dark, as Diablo II's)
      this.slots[i].ic.classList.toggle('nomana', !!s[2]);
    });
    const counts = [h.potions[0], h.potions[1], h.potions[2] + h.potions[3], h.scrolls[0]];
    this.pots.forEach((pt, i) => {
      if (pt.n.textContent !== String(counts[i])) pt.n.textContent = counts[i];
      pt.ic.style.opacity = counts[i] > 0 ? 1 : 0.3;
    });
    this.mercBox(h.merc);
    if (this.statPts !== h.statPts) { this.statPts = h.statPts; this.charBtn.classList.toggle('pts', h.statPts > 0); this.charBtn.dataset.pts = h.statPts; }
    if (this.skillPts !== h.skillPts) { this.skillPts = h.skillPts; this.skillBtn.classList.toggle('pts', h.skillPts > 0); this.skillBtn.dataset.pts = h.skillPts; }
    this.buffRow(p.buffs || []);
    const info = this.game.zoneInfo;
    if (info) {
      // (a plate hung under the corner map, as the map's own caption: the area's name, its level and
      // the difficulty under it, and what the auto-hunt is about behind the console's own triskele -
      // "자동사냥: 전투: …" stacked two colons as bare words in the corner of the view)
      const sub = [info.town ? '' : `${L('레벨', 'Level')} ${info.level}`, h.diff, info.blight ? L('재앙', 'Blight') : '']
        .filter(Boolean).join('  ·  ');
      const bot = h.bot ? (h.botStatus || L('자동사냥', 'Auto-hunt')) : '';
      const line = `${info.name}\n${sub}\n${bot}`;
      if (this.zone._t !== line) {
        this.zone._t = line;
        const nm = el('div', 'zn'); nm.textContent = info.name;
        const sb = el('div', 'zs'); sb.textContent = sub;
        const parts = [nm, sb];
        if (bot) { const b = el('div', 'zb'); el('i', '', b); b.append(bot); parts.push(b); }
        this.zone.replaceChildren(...parts);
        // (a long name - "The Barrow Under the Ice" - ran out of the plate as "The Barrow Under…" on a
        // small screen: it is set a little smaller till it fits, ellipsis only past that)
        const base = parseFloat(getComputedStyle(nm).fontSize) || 14;
        for (let f = base; nm.scrollWidth > nm.clientWidth + 1 && f > base * 0.72; ) { f -= 0.5; nm.style.fontSize = f + 'px'; }
        // (the banner set below the plate while it was empty, or a line shorter, would stand over it now)
        if (this.game.panels) this.game.panels.placeTop();
      }
    }
    // Fade old log lines.
    const now = performance.now();
    for (const l of this.lines) l.d.style.opacity = Math.max(0, Math.min(1, 1 - (now - l.t - l.hold) / 1500));
    if (this.bannerT > 0) { this.bannerT -= dt; if (this.bannerT < 0.6) this.banner.style.opacity = Math.max(0, this.bannerT / 0.6); }
    // Target.
    if (hover && hover.info) {
      const i = hover.info;
      if (this.bannerBrief && this.bannerT > 0.6) this.bannerT = 0.6;
      this.target.style.display = '';
      const tb = this.target.firstChild, nm = tb.lastChild;
      if (nm.textContent !== i.name) nm.textContent = i.name;
      nm.style.color = ['#f0e8dc', '#8fb4ff', '#f0c870', '#ff9a40'][i.rarity] || '#fff';
      if (this.targetUid !== hover.uid) { this.targetUid = hover.uid; this.trail = hover.life; this.lastLife = hover.life; }
      // The trail waits a moment after each blow, then slides down to the life that is left.
      if (hover.life < this.lastLife - 1e-4) this.trailHold = 0.35;
      this.lastLife = hover.life;
      if (hover.life >= this.trail) this.trail = hover.life;
      else if ((this.trailHold -= dt) <= 0) this.trail = Math.max(hover.life, this.trail - dt * Math.max(0.2, (this.trail - hover.life) * 1.8));
      // (a title still up - a level gained in the fight - steps down below the plate, and stays
      // there till it fades: it stood a few pixels under the creature's name and kind, crowded)
      if (this.bannerT > 0) {
        // (its own place read before any step, as the step slides in over a quarter second)
        if (!this.bannerShift && this.banner.firstChild) this.bannerTop = this.banner.firstChild.getBoundingClientRect().top;
        const gap = this.target.getBoundingClientRect().bottom + 14 - (this.bannerTop || 0);
        if (this.bannerTop && gap > this.bannerShift + 0.5) { this.bannerShift = gap; this.banner.style.translate = `0 ${gap.toFixed(0)}px`; }
      }
      tb.children[1].style.width = (hover.life * 100).toFixed(1) + '%';
      tb.children[0].style.width = (this.trail * 100).toFixed(1) + '%';
      // (each resistance in its element's colour, an immunity brighter, as Diablo II names them)
      const res = [];
      if (i.physRes >= 1) res.push(['phys imm', L('물리 면역', 'Physical immune')]); else if (i.physRes > 0) res.push(['phys', `${L('물리', 'Physical')} ${Math.round(i.physRes * 100)}%`]);
      const names = L({ fire: '화염', cold: '냉기', light: '번개', poison: '독' }, { fire: 'Fire', cold: 'Cold', light: 'Lightning', poison: 'Poison' });
      const els = ['fire', 'cold', 'light', 'poison'], rs = els.map((k) => (i.res && i.res[k]) || 0);
      // (four alike - a boss's - as one: four coloured words ran the plate onto a second line)
      if (rs[0] && rs.every((r) => r === rs[0])) res.push([rs[0] >= 100 ? 'all imm' : 'all', rs[0] >= 100 ? L('모든 원소 면역', 'Immune to all elements') : `${L('모든 원소 저항', 'All elements')} ${rs[0]}%`]);
      else els.forEach((k, n) => { const r = rs[n]; if (r) res.push([r >= 100 ? k + ' imm' : k, `${names[k]} ${r >= 100 ? L('면역', 'immune') : r + '%'}`]); });
      const KIND = L({ dead: '망자', fiend: '악마', beast: '짐승', folk: '약탈자' }, { dead: 'Undead', fiend: 'Demon', beast: 'Beast', folk: 'Raider' });
      const parts = [['', KIND[i.kind]], ['', `${L('레벨', 'Level')} ${i.level}`], ...res].filter((p) => p[1]);
      const key = parts.map((p) => p.join(':')).join('|');
      const box = this.target.lastChild;
      if (box._key !== key) {
        box._key = key;
        // (each dot kept with the part after it, so that a line broken between parts never ends on one)
        box.replaceChildren(...parts.flatMap(([c, t], n) => {
          const e = document.createElement('span');
          if (c) e.className = c;
          e.textContent = t;
          if (!n) return [e];
          const w = document.createElement('span');
          w.append('·\u2002', e);
          return [document.createTextNode('\u2002'), w];
        }));
      }
    } else {
      // (the same creature hovered again keeps its trail: the pick drops out for a frame now and then)
      this.target.style.display = 'none';
    }
  }
}

export function stripCodes(s) {
  return String(s).replace(/\|c[0-9a-fA-F]{8}/g, '').replace(/\|r/g, '');
}
