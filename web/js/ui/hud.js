// Ashen Abyss (web): the heads-up display: life and mana orbs, the belt of skills and potions,
// experience and stamina, the message log, the area line, banners and the target bar.
import { iconStyle } from './icons.js';

const el = (tag, cls, parent, html) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (html !== undefined) e.innerHTML = html;
  if (parent) parent.appendChild(e);
  return e;
};

export class Hud {
  constructor(game) {
    this.game = game;
    const HUD_WIDTH = 1250;
    const root = this.root = document.getElementById('hud');
    root.innerHTML = '';
    const orb = (cls) => {
      const o = el('div', 'orb ' + cls, root);
      el('div', 'back', o); const fill = el('div', 'fill', o); el('div', 'glass', o); el('div', 'ring', o);
      const num = el('div', 'num', o);
      return { o, fill, num };
    };
    this.life = orb('life');
    this.mana = orb('mana');
    this.xp = el('div', 'xp', root); this.xpFill = el('i', '', this.xp);
    this.stam = el('div', 'stam', root); this.stamFill = el('i', '', this.stam);
    this.belt = el('div', 'belt', root);
    this.slots = [];
    const keys = ['L', 'R', 'Q', 'W', 'E', 'R'];
    for (let i = 0; i < 6; i++) {
      const c = el('div', 'cell', this.belt);
      const ic = el('div', 'ic', c);
      const cd = el('div', 'cd', c);
      el('div', 'key', c, i === 0 ? '좌' : (i === 1 ? '우' : keys[i]));
      this.slots.push({ c, ic, cd });
    }
    el('div', '', this.belt).style.width = '16px';
    this.pots = [];
    const potKeys = [['1', 'potion_life', 'life'], ['2', 'potion_mana', 'mana'], ['3', 'potion_rejuv', 'rejuv'], ['T', 'recall', 'recall']];
    for (const [k, icon, kind] of potKeys) {
      const c = el('div', 'cell', this.belt);
      const ic = el('div', 'ic', c);
      Object.assign(ic.style, iconStyle(icon, 44));
      el('div', 'key', c, k);
      const n = el('div', 'n', c);
      c.addEventListener('mousedown', (ev) => { ev.stopPropagation(); this.game.usePotion(kind); });
      this.pots.push({ c, ic, n, kind });
    }
    const g = document.getElementById('game');
    this.log = document.getElementById('log') || el('div', '', g); this.log.id = 'log';
    this.zone = document.getElementById('zoneline') || el('div', '', g); this.zone.id = 'zoneline';
    this.banner = document.getElementById('banner') || el('div', '', g); this.banner.id = 'banner';
    this.target = document.getElementById('target') || el('div', '', g); this.target.id = 'target';
    // (as Diablo II's: the name inside an iron-framed bar; a pale trail shows the life just lost)
    this.target.innerHTML = '<div class="tb"><b></b><i></i><div class="nm"></div></div><div class="info"></div>';
    this.trail = 1; this.lastLife = 1; this.trailHold = 0; this.targetUid = null;
    this.vig = document.getElementById('vignette') || el('div', '', g); this.vig.id = 'vignette';
    this.lines = [];
    this.bannerT = 0;
    this.lastSlots = '';
    // On a window narrower than the bottom panel was laid out for, the whole of it is scaled down
    // together (orbs, belt, menu), as Diablo II's panel is at a low resolution.
    const fit = () => {
      const s = Math.min(1, window.innerWidth / HUD_WIDTH);
      root.style.transform = s < 1 ? `scale(${s})` : '';
      root.style.width = s < 1 ? (100 / s) + '%' : '';
      document.documentElement.style.setProperty('--hud-scale', s);
    };
    window.addEventListener('resize', fit);
    fit();
  }

  show(on) { this.root.classList.toggle('hidden', !on); for (const e of [this.log, this.zone, this.banner, this.target]) e.classList.toggle('hidden', !on); }

  addLog(msgs) {
    for (const [text, r, g, b] of msgs) {
      const d = el('div', '', this.log);
      d.textContent = stripCodes(text);
      d.style.color = `rgb(${(r * 255) | 0},${(g * 255) | 0},${(b * 255) | 0})`;
      this.lines.push({ d, t: performance.now() });
    }
    while (this.lines.length > 7) this.lines.shift().d.remove();
  }

  setBanner(text, sub) {
    this.banner.innerHTML = `<div class="b1"></div><div class="b2"></div>`;
    this.banner.firstChild.textContent = stripCodes(text || '');
    this.banner.lastChild.textContent = stripCodes(sub || '');
    this.banner.style.opacity = 1;
    this.bannerT = 2.8;
  }

  // Fallen: the screen darkens to red, the words stand in the middle, and a button brings the
  // hero back in town (the auto-hunt does it by itself after a moment). A hero sworn to one life
  // goes back to the roll of heroes instead.
  deathScreen(p, h) {
    if (!this.dead) {
      const d = this.dead = document.createElement('div');
      d.id = 'death';
      d.className = 'hidden';
      d.innerHTML = '<div class="t">쓰러졌습니다</div><div class="s"></div><button class="btn"></button>';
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
      d.querySelector('.s').textContent = p.fallen ? '단 하나의 목숨을 건 영웅은 되살아나지 않습니다.'
        : (this.game.zoneInfo && this.game.zoneInfo.town ? '' : '시체와 장비는 쓰러진 자리에 남습니다.');
      d.querySelector('.btn').textContent = p.fallen ? '영웅 선택으로' : '마을에서 부활';
    }
    d.style.setProperty('--k', Math.min(1, p.deadT / 1.2).toFixed(2));
  }

  update(snap, dt, hover) {
    const p = snap.p, h = snap.hud;
    this.deathScreen(p, h);
    const lf = p.life / Math.max(1, p.maxLife), mf = p.mana / Math.max(1, p.maxMana);
    this.life.fill.style.setProperty('--empty', ((1 - lf) * 100).toFixed(1) + '%');
    this.mana.fill.style.setProperty('--empty', ((1 - mf) * 100).toFixed(1) + '%');
    this.life.num.textContent = `${p.life} / ${p.maxLife}`;
    this.mana.num.textContent = `${p.mana} / ${p.maxMana}`;
    this.xpFill.style.width = (Math.min(1, h.xp / Math.max(1, h.xpNeed)) * 100).toFixed(2) + '%';
    this.stamFill.style.width = (Math.min(1, p.stamina / Math.max(1, p.maxStamina)) * 100).toFixed(1) + '%';
    this.stamFill.style.background = p.exhausted ? '#c04030' : '#c8b048';
    const sig = h.slots.map((s) => s[0]).join(',');
    if (sig !== this.lastSlots) {
      this.lastSlots = sig;
      h.slots.forEach((s, i) => {
        const id = s[0];
        const sk = id && this.game.data.skills[id];
        Object.assign(this.slots[i].ic.style, sk ? iconStyle(sk.icon || id, 44) : { backgroundImage: 'none' });
      });
    }
    h.slots.forEach((s, i) => { this.slots[i].cd.style.transform = `scaleY(${Math.min(1, s[1] / 3)})`; });
    const counts = [h.potions[0], h.potions[1], h.potions[2] + h.potions[3], h.scrolls[0]];
    this.pots.forEach((pt, i) => { pt.n.textContent = counts[i]; pt.ic.style.opacity = counts[i] > 0 ? 1 : 0.35; });
    const info = this.game.zoneInfo;
    if (info) {
      let line = `${info.name}${info.town ? '' : `  (레벨 ${info.level})`}  ·  ${h.diff}`;
      if (info.blight) line += '  ·  재앙';
      if (h.bot) line += `\n자동사냥: ${h.botStatus}`;
      if (this.zone._t !== line) { this.zone.textContent = line; this.zone.style.whiteSpace = 'pre'; this.zone._t = line; }
    }
    // Fade old log lines.
    const now = performance.now();
    for (const l of this.lines) l.d.style.opacity = Math.max(0, Math.min(1, 1 - (now - l.t - 9000) / 1500));
    if (this.bannerT > 0) { this.bannerT -= dt; if (this.bannerT < 0.6) this.banner.style.opacity = Math.max(0, this.bannerT / 0.6); }
    // Target.
    if (hover && hover.info) {
      const i = hover.info;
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
      tb.children[1].style.width = (hover.life * 100).toFixed(1) + '%';
      tb.children[0].style.width = (this.trail * 100).toFixed(1) + '%';
      const res = [];
      if (i.physRes >= 1) res.push('물리 면역'); else if (i.physRes > 0) res.push(`물리 ${Math.round(i.physRes * 100)}%`);
      const names = { fire: '화염', cold: '냉기', light: '번개', poison: '독' };
      for (const k of ['fire', 'cold', 'light', 'poison']) {
        const r = i.res && i.res[k];
        if (r) res.push(`${names[k]} ${r >= 100 ? '면역' : r + '%'}`);
      }
      const KIND = { dead: '망자', fiend: '악마', beast: '짐승', folk: '약탈자' };
      const info = [KIND[i.kind], `레벨 ${i.level}`, ...res].filter(Boolean).join('  ·  ');
      if (this.target.lastChild.textContent !== info) this.target.lastChild.textContent = info;
    } else {
      // (the same creature hovered again keeps its trail: the pick drops out for a frame now and then)
      this.target.style.display = 'none';
    }
  }
}

export function stripCodes(s) {
  return String(s).replace(/\|c[0-9a-fA-F]{8}/g, '').replace(/\|r/g, '');
}
