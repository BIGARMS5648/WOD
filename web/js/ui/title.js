// Ashen Abyss (web): the title screen, the roll of heroes and making a new one.
import { stripCodes } from './hud.js';
import { L, TOUCH, withTip, hideTip } from './kit.js';
import { loadHero } from '../render/heroes.js';
import { heroPortrait } from './portrait.js';
import { settingsBlock } from './panels.js';

const CLASS_PORTRAIT = {};

// The two braziers before the gate in the backdrop (title_bg, 2048 x 1024): where the rim of each
// bowl stands in the picture, and how wide a fire it holds.
const BRAZIERS = [[780, 712, 104], [1267, 712, 104]];

export class Title {
  constructor(game) {
    this.game = game;
    this.root = document.getElementById('title');
  }

  T(t) { return Array.isArray(t) ? (t[this.game.lang] ?? t[0]) : t; }

  // Fire in the braziers: Flare-style flame flipbooks (two to a bowl, out of step) laid over the
  // backdrop where it is drawn (it covers the window, keeping its shape), and a warm flicker of
  // light about them.
  fires() {
    const box = document.createElement('div');
    box.className = 'fires';
    this.root.appendChild(box);
    const parts = [];
    for (const [ix, iy, iw] of BRAZIERS) {
      const glow = document.createElement('div');
      glow.className = 'glow';
      box.appendChild(glow);
      const flames = [0, 1, 2].map((k) => {
        const f = document.createElement('div');
        f.className = 'flame' + (k === 1 ? ' flip' : '');
        box.appendChild(f);
        return f;
      });
      parts.push({ ix, iy, iw, glow, flames, seed: Math.random() * 16 });
    }
    this.firePlace = () => {
      const W = this.root.clientWidth, H = this.root.clientHeight;
      const k = Math.max(W / 2048, H / 1024), ox = (W - 2048 * k) / 2, oy = (H - 1024 * k) / 2;
      for (const p of parts) {
        const cx = ox + p.ix * k, cy = oy + p.iy * k, w = p.iw * k;
        p.w = w;
        p.flames.forEach((f, i) => {
          const fw = w * (i === 2 ? 0.7 : 0.95), fh = fw * 1.25;
          f.style.width = fw + 'px'; f.style.height = fh + 'px';
          f.style.left = (cx - fw / 2 + (i - 1) * w * 0.12) + 'px'; f.style.top = (cy - fh * 0.92) + 'px';
          f.style.backgroundSize = `${fw * 4}px ${fh * 4}px`;
          f._w = fw; f._h = fh;
        });
        const gw = w * 4.2;
        Object.assign(p.glow.style, { width: gw + 'px', height: gw + 'px', left: (cx - gw / 2) + 'px', top: (cy - gw * 0.62) + 'px' });
      }
    };
    this.firePlace();
    if (!this.fireResize) { this.fireResize = () => this.firePlace && this.firePlace(); window.addEventListener('resize', this.fireResize); }
    const t0 = performance.now();
    const tick = (now) => {
      if (!box.isConnected) return;
      const t = (now - t0) / 1000;
      for (const p of parts) {
        p.flames.forEach((f, i) => {
          const fr = Math.floor(t * 15 + p.seed + i * 5.3) % 16;
          f.style.backgroundPosition = `${-(fr % 4) * f._w}px ${-Math.floor(fr / 4) * f._h}px`;
        });
        const fl = 0.75 + 0.12 * Math.sin(t * 9.1 + p.seed) + 0.08 * Math.sin(t * 23.7 + p.seed * 2);
        p.glow.style.opacity = fl.toFixed(3);
      }
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  }

  show() {
    const g = this.game;
    const roll = JSON.parse(g.web.Heroes());
    this.root.classList.remove('hidden');
    this.root.innerHTML = '';
    this.fires();
    const logo = document.createElement('div');
    logo.className = 'logo';
    this.root.appendChild(logo);
    const menu = document.createElement('div');
    menu.className = 'menu';
    this.root.appendChild(menu);
    const btn = (label, fn) => {
      const b = document.createElement('button');
      b.className = 'btn';
      b.textContent = label;
      b.onclick = fn;
      menu.appendChild(b);
      return b;
    };
    const cur = roll.current && roll.heroes.find((h) => h.index === roll.current && !h.fallen);
    if (cur) btn(L('이어하기', 'Continue'), () => this.start(cur.index));
    // (with no hero yet, a list of none is a step for nothing: the new hero is the first choice)
    if (roll.heroes.length) btn(L('영웅 선택', 'Heroes'), () => this.showRoll(roll));
    btn(L('새 영웅', 'New Hero'), () => this.showNew());
    btn(L('설정', 'Options'), () => this.showOptions());
    btn(L('제작진', 'Credits'), () => this.showCredits());
    this.game.audio.music('title');
    // (with no hero yet the next screen is the row of seven: on a first visit their cards stood
    // empty for seconds while the models came down, so they are fetched, one after another,
    // while the title stands)
    if (!roll.heroes.length) setTimeout(() => this.warmHeroes(), 700);
  }

  // Sound, display and quality, as in the game menu, before a hero is chosen.
  showOptions() {
    const p = this.panel(L('설정', 'Options'));
    p.classList.add('options');
    const body = document.createElement('div');
    body.className = 'gamemenu scroll';
    body.style.width = '340px';
    body.append(...settingsBlock(this.game, false));
    p.appendChild(body);
  }

  // Who made what the game is drawn and played with (CREDITS.md, as tools/build_web.py lays it out).
  async showCredits() {
    const { CREDITS } = await import('../../gen/credits.js');
    const p = this.panel(L('제작진', 'Credits'));
    p.classList.add('credits');
    const body = document.createElement('div');
    body.className = 'scroll cbody';
    const add = (tag, cls, text) => {
      const e = document.createElement(tag);
      if (cls) e.className = cls;
      if (text !== undefined) e.textContent = text;
      return e;
    };
    body.appendChild(add('p', 'thanks', L('이 게임의 그림, 모델, 소리와 음악은 모두 아래의 작가들이 자유 이용 허락으로 나눠 준 것입니다. 고맙습니다.',
      'Every picture, model, sound and tune in this game was shared under a free licence by the people below. Thank you.')));
    const TITLES = { Credits: ['그림과 화면', 'Pictures and interface'], Fonts: ['글꼴', 'Fonts'], 'Sound effects': ['효과음', 'Sound effects'],
      Music: ['음악', 'Music'], 'Ambient sound and footsteps': ['주변 소리와 발소리', 'Ambient sound and footsteps'],
      'Pre-rendered creatures': ['그려 둔 괴물', 'Pre-rendered creatures'], 'Title screen': ['타이틀 화면', 'Title screen'],
      'Heroes and companions (3D models from Sketchfab)': ['영웅과 동료 (Sketchfab의 3D 모델)', 'Heroes and companions (3D models from Sketchfab)'],
      '3D models, textures and the world': ['3D 모델, 질감과 세계', '3D models, textures and the world'] };
    for (const sec of CREDITS) {
      const t = TITLES[sec.title];
      body.appendChild(add('h3', '', t ? L(t[0], t[1]) : sec.title));
      for (const b of sec.blocks) {
        if (b.p) { body.appendChild(add('p', 'note', b.p)); continue; }
        for (const row of b.rows) {
          const r = add('div', 'crow');
          const line = add('div', 'who');
          const [pack, url] = row[1] || ['', null];
          const name = url ? add('a', 'pack', pack) : add('span', 'pack', pack);
          if (url) { name.href = url; name.target = '_blank'; name.rel = 'noopener'; }
          line.appendChild(name);
          if (row[2]) line.appendChild(add('span', 'by', ' · ' + row[2][0]));
          if (row[3]) line.appendChild(add('span', 'lic', ' · ' + row[3][0]));
          r.appendChild(line);
          if (row[0] && row[0][0]) r.appendChild(add('div', 'use', row[0][0]));
          body.appendChild(r);
        }
      }
    }
    p.appendChild(body);
  }

  warmHeroes() {
    if (this.warmed) return;
    this.warmed = true;
    const d = this.game.data;
    let p = Promise.resolve();
    for (const id of d.classOrder) p = p.then(() => loadHero(d.classes[id].sprite));
  }

  hide() { this.root.classList.add('hidden'); this.root.innerHTML = ''; }

  start(index) {
    this.hide();
    this.game.startHero(index);
  }

  panel(title) {
    this.root.innerHTML = '';
    this.fires();
    const logo = document.createElement('div');
    logo.className = 'logo small';
    logo.style.height = '18vh';
    logo.style.marginTop = '3vh';
    this.root.appendChild(logo);
    const p = document.createElement('div');
    p.className = 'panel';
    p.style.position = 'relative';
    p.innerHTML = `<div class="head"><h2></h2><button class="x"></button></div>`;
    p.querySelector('h2').textContent = title;
    p.querySelector('.x').onclick = () => this.show();
    this.root.appendChild(p);
    return p;
  }

  showRoll(roll) {
    const p = this.panel(L('영웅 선택', 'Heroes'));
    const list = document.createElement('div');
    list.className = 'roll';
    p.appendChild(list);
    if (!roll.heroes.length) {
      const none = document.createElement('div');
      none.className = 'dim';
      none.textContent = L('아직 영웅이 없습니다.', 'No heroes yet.');
      list.appendChild(none);
    }
    for (const h of roll.heroes) {
      // As Diablo II's character slots: the hero's likeness, its name, its level and class, and
      // where it stands (difficulty, one life, fallen) under them.
      const row = document.createElement('div');
      row.className = 'row hslot' + (h.fallen ? ' fallen' : '');
      const cls = this.game.data.classes[h.class];
      row.innerHTML = `<div class="pt"><img alt=""></div><div class="tx"><div class="nm"></div><div class="ln"></div><div class="sb"></div></div>`
        + `<button class="x del" aria-label="${L('삭제', 'Delete')}"></button>`;
      // (named in the game's own tooltip, not the browser's yellow one)
      if (!TOUCH) withTip(row.querySelector('.del'), () => [[L('영웅 삭제', 'Delete hero'), '#ff7359']]);
      row.querySelector('.nm').textContent = h.name;
      row.querySelector('.ln').textContent = `${L('레벨', 'Level')} ${h.level}  ${this.T(cls.name)}`;
      const sb = row.querySelector('.sb');
      sb.textContent = [h.fallen ? L('전사함', 'Fallen') : h.diff, h.rank ? L('초월 ', 'Paragon ') + h.rank : null].filter(Boolean).join('  ·  ');
      if (h.hardcore && !h.fallen) { const hc = document.createElement('span'); hc.className = 'hc'; hc.textContent = '  ·  ' + L('단 하나의 목숨', 'One life'); sb.appendChild(hc); }
      const img = row.querySelector('img');
      heroPortrait(cls.sprite).then((url) => { if (url) { img.src = url; img.classList.add('in'); } });
      row.onclick = (ev) => {
        if (ev.target.classList.contains('del')) {
          // Asked in the row itself (not the browser's own dialog).
          hideTip();
          row.className = 'row ask';
          row.innerHTML = `<span>${L('이 영웅을 삭제할까요? 되돌릴 수 없습니다.', 'Delete this hero? It cannot be undone.')}</span>`;
          const yes = document.createElement('button'); yes.className = 'btn'; yes.textContent = L('삭제', 'Delete');
          const no = document.createElement('button'); no.className = 'btn'; no.textContent = L('취소', 'Cancel');
          yes.onclick = (e) => { e.stopPropagation(); this.game.web.DeleteHero(h.index); this.game.save(); this.showRoll(JSON.parse(this.game.web.Heroes())); };
          no.onclick = (e) => { e.stopPropagation(); this.showRoll(roll); };
          row.append(yes, no);
          return;
        }
        if (row.classList.contains('ask')) return;
        if (!h.fallen) this.start(h.index);
      };
      list.appendChild(row);
    }
    // As Diablo II's character screen: a new hero can be made from here too.
    const foot = document.createElement('div');
    foot.className = 'btnrow';
    const mk = document.createElement('button'); mk.className = 'btn'; mk.textContent = L('새 영웅 만들기', 'Create New Hero');
    mk.onclick = () => this.showNew();
    const back = document.createElement('button'); back.className = 'btn'; back.textContent = L('뒤로', 'Back');
    back.onclick = () => this.show();
    foot.append(back, mk);
    p.appendChild(foot);
  }

  // As Diablo II's new-character screen: the classes stand in a row; one is picked (it steps into
  // the light), named, and begun.
  showNew() {
    const p = this.panel(L('새 영웅', 'New Hero'));
    p.classList.add('newhero');
    const data = this.game.data;
    const roll = JSON.parse(this.game.web.Heroes());
    const full = roll.heroes.length >= 8;
    const grid = document.createElement('div');
    grid.className = 'heroes';
    const desc = document.createElement('div');
    desc.className = 'slab desc';
    let picked = null;
    const cards = [];
    const show = (id) => {
      const c = data.classes[id];
      desc.innerHTML = '<b></b><span></span>';
      desc.firstChild.textContent = this.T(c.name);
      desc.lastChild.textContent = stripCodes(this.T(c.desc) || '');
    };
    const pick = (i) => {
      picked = data.classOrder[i];
      cards.forEach((c, j) => c.classList.toggle('on', j === i));
      show(picked);
      go.disabled = full;
      if (this.lineup) this.lineup.setFocus(i);
    };
    data.classOrder.forEach((id, i) => {
      const c = data.classes[id];
      const card = document.createElement('div');
      card.className = 'hero-card';
      card.innerHTML = '<div class="nm"></div>';
      card.firstChild.textContent = this.T(c.name);
      // (on a touch screen the tap picks the class outright: a description changed on hover makes
      // iOS take the first tap for the hover alone, and the card was not picked)
      if (!TOUCH) {
        card.onmouseenter = () => { show(id); if (this.lineup) this.lineup.setFocus(i); };
        card.onmouseleave = () => {
          const j = picked ? data.classOrder.indexOf(picked) : -1;
          if (picked) show(picked);
          if (this.lineup) this.lineup.setFocus(j);
        };
      }
      card.onclick = () => pick(i);
      card.ondblclick = () => { pick(i); begin(); };
      cards.push(card);
      grid.appendChild(card);
    });
    p.appendChild(grid);
    p.appendChild(desc);
    const foot = document.createElement('div');
    foot.className = 'newfoot';
    foot.innerHTML = `<input class="name" maxlength="12" spellcheck="false" placeholder="${L('이름 (비우면 직업 이름)', 'Name (optional)')}">`
      + `<label class="hc"><input type="checkbox" id="oneLife"> ${L('단 하나의 목숨', 'One life only')}</label><span class="sp"></span>`;
    const back = document.createElement('button'); back.className = 'btn'; back.textContent = L('뒤로', 'Back');
    back.onclick = () => this.show();
    const go = document.createElement('button'); go.className = 'btn'; go.textContent = L('시작', 'Begin'); go.disabled = true;
    foot.append(back, go);
    p.appendChild(foot);
    if (full) {
      const note = document.createElement('div');
      note.className = 'dim';
      note.textContent = L('영웅은 8명까지 둘 수 있습니다. 영웅 선택에서 하나를 지우십시오.', 'You can keep up to 8 heroes. Delete one under Heroes.');
      p.appendChild(note);
    }
    const name = foot.querySelector('.name');
    const begin = () => {
      if (!picked || full) return;
      const oneLife = foot.querySelector('#oneLife').checked;
      this.hide();
      this.game.newHero(picked, name.value.trim(), oneLife);
    };
    go.onclick = begin;
    name.onkeydown = (e) => { if (e.key === 'Enter') begin(); e.stopPropagation(); };
    desc.textContent = L('직업을 고르십시오.', 'Choose a class.');
    import('./lineup.js').then(({ Lineup }) => {
      if (!grid.isConnected) return;
      this.lineup = new Lineup(grid, cards, data.classOrder.map((id) => data.classes[id].sprite));
      if (picked) this.lineup.setFocus(data.classOrder.indexOf(picked));
    }).catch(() => {});
  }
}
