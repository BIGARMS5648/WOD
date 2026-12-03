// Ashen Abyss (web): the story told as Diablo II opens its acts: the screen letterboxed and darkened
// over the world, the act's name above, the narration fading in a page at a time. A click, Space or
// Enter turns the page; Esc lets the rest go.
import { rich } from './kit.js';

export class Cinema {
  constructor(game) {
    this.game = game;
    this.open = false;
    const el = this.el = document.createElement('div');
    el.id = 'cine';
    el.className = 'hidden';
    el.innerHTML = '<div class="lb top"></div><div class="lb bot"></div>'
      + '<div class="title"></div><div class="page"></div><div class="hint">클릭 · 스페이스: 계속   ·   Esc: 건너뛰기</div>';
    document.getElementById('game').appendChild(el);
    el.addEventListener('mousedown', (e) => { e.preventDefault(); e.stopPropagation(); this.next(); });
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
    this.el.querySelector('.title').textContent = story.title || '';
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
