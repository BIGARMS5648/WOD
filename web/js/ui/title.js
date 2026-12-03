// Ashen Abyss (web): the title screen, the roll of heroes and making a new one.
import { stripCodes } from './hud.js';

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
    if (cur) btn('이어하기', () => this.start(cur.index));
    btn('영웅 선택', () => this.showRoll(roll));
    btn('새 영웅', () => this.showNew());
    this.game.audio.music('title');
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
    const p = this.panel('영웅 선택');
    const list = document.createElement('div');
    list.className = 'roll';
    p.appendChild(list);
    if (!roll.heroes.length) {
      const none = document.createElement('div');
      none.className = 'dim';
      none.textContent = '아직 영웅이 없습니다.';
      list.appendChild(none);
    }
    for (const h of roll.heroes) {
      const row = document.createElement('div');
      row.className = 'row';
      const cls = this.game.data.classes[h.class];
      row.innerHTML = `<span></span><span class="del" title="삭제">✕</span>`;
      row.firstChild.textContent = h.fallen
        ? `[전사] ${this.T(cls.name)}  레벨 ${h.level}  ·  ${h.name}`
        : `${h.hardcore ? '[단명] ' : ''}${this.T(cls.name)}  레벨 ${h.level}${h.rank ? '  초월 ' + h.rank : ''}  ·  ${h.diff}  ·  ${h.name}`;
      if (h.fallen) row.style.color = '#909090';
      row.onclick = (ev) => {
        if (ev.target.classList.contains('del')) {
          // Asked in the row itself (not the browser's own dialog).
          row.className = 'row ask';
          row.innerHTML = '<span>이 영웅을 삭제할까요? 되돌릴 수 없습니다.</span>';
          const yes = document.createElement('button'); yes.className = 'btn'; yes.textContent = '삭제';
          const no = document.createElement('button'); no.className = 'btn'; no.textContent = '취소';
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
    const mk = document.createElement('button'); mk.className = 'btn'; mk.textContent = '새 영웅 만들기';
    mk.onclick = () => this.showNew();
    const back = document.createElement('button'); back.className = 'btn'; back.textContent = '뒤로';
    back.onclick = () => this.show();
    foot.append(back, mk);
    p.appendChild(foot);
  }

  // As Diablo II's new-character screen: the classes stand in a row; one is picked (it steps into
  // the light), named, and begun.
  showNew() {
    const p = this.panel('새 영웅');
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
      card.onmouseenter = () => { show(id); if (this.lineup) this.lineup.setFocus(i); };
      card.onmouseleave = () => {
        const j = picked ? data.classOrder.indexOf(picked) : -1;
        if (picked) show(picked);
        if (this.lineup) this.lineup.setFocus(j);
      };
      card.onclick = () => pick(i);
      card.ondblclick = () => { pick(i); begin(); };
      cards.push(card);
      grid.appendChild(card);
    });
    p.appendChild(grid);
    p.appendChild(desc);
    const foot = document.createElement('div');
    foot.className = 'newfoot';
    foot.innerHTML = '<input class="name" maxlength="12" spellcheck="false" placeholder="이름 (비우면 직업 이름)">'
      + '<label class="hc"><input type="checkbox" id="oneLife"> 단 하나의 목숨</label><span class="sp"></span>';
    const back = document.createElement('button'); back.className = 'btn'; back.textContent = '뒤로';
    back.onclick = () => this.show();
    const go = document.createElement('button'); go.className = 'btn'; go.textContent = '시작'; go.disabled = true;
    foot.append(back, go);
    p.appendChild(foot);
    if (full) {
      const note = document.createElement('div');
      note.className = 'dim';
      note.textContent = '영웅은 8명까지 둘 수 있습니다. 영웅 선택에서 하나를 지우십시오.';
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
    desc.textContent = '직업을 고르십시오.';
    import('./lineup.js').then(({ Lineup }) => {
      if (!grid.isConnected) return;
      this.lineup = new Lineup(grid, cards, data.classOrder.map((id) => data.classes[id].sprite));
      if (picked) this.lineup.setFocus(data.classOrder.indexOf(picked));
    }).catch(() => {});
  }
}
