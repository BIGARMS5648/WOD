// Ashen Abyss (web): the title screen, the roll of heroes and making a new one.
import { stripCodes } from './hud.js';

const CLASS_PORTRAIT = {};

export class Title {
  constructor(game) {
    this.game = game;
    this.root = document.getElementById('title');
  }

  T(t) { return Array.isArray(t) ? (t[this.game.lang] ?? t[0]) : t; }

  show() {
    const g = this.game;
    const roll = JSON.parse(g.web.Heroes());
    this.root.classList.remove('hidden');
    this.root.innerHTML = '';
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
    const logo = document.createElement('div');
    logo.className = 'logo';
    logo.style.height = '18vh';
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
    if (!roll.heroes.length) list.textContent = '아직 영웅이 없습니다.';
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
          if (confirm('이 영웅을 삭제할까요? 되돌릴 수 없습니다.')) { this.game.web.DeleteHero(h.index); this.game.save(); this.showRoll(JSON.parse(this.game.web.Heroes())); }
          return;
        }
        if (!h.fallen) this.start(h.index);
      };
      list.appendChild(row);
    }
  }

  showNew() {
    const p = this.panel('새 영웅');
    const data = this.game.data;
    const grid = document.createElement('div');
    grid.className = 'heroes';
    const desc = document.createElement('div');
    desc.className = 'slab';
    desc.style.cssText = 'margin-top:10px;min-height:70px;max-width:946px;line-height:1.6';
    let picked = data.classOrder[0];
    const show = (id) => {
      const c = data.classes[id];
      desc.textContent = stripCodes(this.T(c.desc) || '');
    };
    for (const id of data.classOrder) {
      const c = data.classes[id];
      const card = document.createElement('div');
      card.className = 'hero-card';
      card.innerHTML = '<div class="nm"></div><button class="btn">시작</button>';
      card.querySelector('.nm').textContent = this.T(c.name);
      card.onmouseenter = () => show(id);
      card.querySelector('.btn').onclick = () => {
        const oneLife = p.querySelector('#oneLife').checked;
        this.hide();
        this.game.newHero(id, '', oneLife);
      };
      grid.appendChild(card);
    }
    p.appendChild(grid);
    p.appendChild(desc);
    const opt = document.createElement('label');
    opt.style.cssText = 'display:flex;gap:8px;align-items:center;margin-top:10px;color:#ff8070';
    opt.innerHTML = '<input type="checkbox" id="oneLife"> 단 하나의 목숨 (죽으면 끝)';
    p.appendChild(opt);
    show(picked);
  }
}
