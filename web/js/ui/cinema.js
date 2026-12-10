// Ashen Abyss (web): the story told as Diablo II opens its acts: the screen letterboxed and darkened
// over the world, the act's name above, the narration fading in a page at a time. The pages turn by
// themselves; a click, a touch, Space or Enter turns one sooner; Esc or a long touch lets the rest go.
import { rich, L } from './kit.js';

export class Cinema {
  constructor(game) {
    this.game = game;
    this.open = false;
    const el = this.el = document.createElement('div');
    el.id = 'cine';
    el.className = 'hidden';
    el.innerHTML = '<div class="lb top"></div><div class="lb bot"></div>'
      + '<div class="title"></div><div class="page"></div><div class="hint"></div>';
    document.getElementById('game').appendChild(el);
    // (a finger: a touch turns the page, a long one lets the rest go)
    const touchOnly = window.matchMedia && matchMedia('(pointer: coarse)').matches && !matchMedia('(pointer: fine)').matches;
    // (the keys on the belt's dark wells, as the help window shows them, not written out as words)
    const hint = el.querySelector('.hint');
    if (touchOnly) hint.textContent = L('누르기: 계속   ·   길게 누르기: 건너뛰기', 'Tap: continue   ·   Hold: skip');
    else hint.innerHTML = L('<span class="kc">스페이스</span> 계속 <b>·</b> <span class="kc">Esc</span> 건너뛰기', '<span class="kc">Space</span> continue <b>·</b> <span class="kc">Esc</span> skip');
    el.addEventListener('pointerdown', (e) => {
      e.preventDefault(); e.stopPropagation();
      if (e.pointerType === 'mouse') { this.next(); return; }
      clearTimeout(this.hold);
      this.hold = setTimeout(() => { this.hold = null; this.close(); }, 650);
    });
    el.addEventListener('pointerup', () => { if (this.hold) { clearTimeout(this.hold); this.hold = null; this.next(); } });
    el.addEventListener('pointercancel', () => { clearTimeout(this.hold); this.hold = null; });
    el.addEventListener('contextmenu', (e) => e.preventDefault());
  }

  play(story) {
    if (!story || !story.pages || !story.pages.length) return;
    this.story = story;
    this.i = -1;
    this.open = true;
    this.el.classList.remove('hidden', 'out');
    document.getElementById('game').classList.add('cine');
    if (this.game.world) this.game.world.startCine();
    // (an act's name as the genre's title cards set it: the act's number small over its name - spaced
    // out on one line, "제 1 막 :   소 금" left its colon standing apart from the word it belongs to)
    const t = this.el.querySelector('.title');
    const m = /^(.+?):\s*(.+)$/.exec(story.title || '');
    t.textContent = '';
    if (m) {
      const over = document.createElement('div'), nm = document.createElement('div');
      over.className = 'over'; over.textContent = m[1];
      nm.className = 'nm'; nm.textContent = m[2];
      t.append(over, nm);
    } else t.textContent = story.title || '';
    // (the bars close in, then the first page)
    requestAnimationFrame(() => this.el.classList.add('in'));
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.next(), 700);
  }

  next() {
    if (!this.open) return;
    clearTimeout(this.timer);
    const pages = this.story.pages;
    if (this.i >= pages.length - 1) { this.close(); return; }
    this.i++;
    const page = this.el.querySelector('.page');
    page.classList.remove('show');
    // Let the last page fade before the next one rises.
    this.timer = setTimeout(() => {
      page.innerHTML = rich(pages[this.i]);
      page.classList.add('show');
      if (this.i > 0) this.game.audio.play('page');
      // As Diablo II's narration, the pages also turn by themselves, after the time it takes to
      // read one (a click or a key turns it sooner); after the last the story closes.
      const len = page.textContent.length;
      this.timer = setTimeout(() => this.next(), Math.min(12000, Math.max(4500, 2600 + len * 62)));
    }, this.i === 0 ? 0 : 450);
  }

  close() {
    if (!this.open) return;
    clearTimeout(this.timer);
    this.open = false;
    this.el.classList.add('out');
    this.el.classList.remove('in');
    document.getElementById('game').classList.remove('cine');
    if (this.game.world) this.game.world.endCine();
    setTimeout(() => { if (!this.open) this.el.classList.add('hidden'); this.el.querySelector('.page').classList.remove('show'); }, 900);
  }

  // Keys while the story is told: none reach the game.
  key(k) {
    if (k === 'escape') this.close();
    else if (k === ' ' || k === 'enter') this.next();
    return true;
  }
}
