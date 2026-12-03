// Ashen Abyss (web): boot, the game loop and input.
import { startLua } from './engine/lua.js';
import { World } from './render/world.js';
import { Hud } from './ui/hud.js';
import { Title } from './ui/title.js';
import { Panels } from './ui/panels.js';
import { iconStyle } from './ui/icons.js';
import { initIcons } from './ui/icons.js';
import { Audio } from './audio.js';
import { Automap } from './ui/automap.js';
import { Cinema } from './ui/cinema.js';

const STEP = 1 / 30;
const SAVE_KEY = 'ashen-abyss-save';
const KEY_SLOT = { q: 3, w: 4, e: 5, r: 6 };

class Game {
  constructor() {
    this.lang = 0;
    this.acc = 0;
    this.last = performance.now();
    this.snap = null;
    this.zoneSerial = -1;
    this.playing = false;
    this.mouse = { x: 0, y: 0, down: null, heldT: 0 };
    this.hover = null;
  }

  progress(f, msg) {
    const l = document.getElementById('loading');
    if (!l) return;
    l.querySelector('.bar > i').style.width = (f * 100).toFixed(0) + '%';
    if (msg) l.querySelector('.msg').textContent = msg;
  }

  async boot() {
    // Korean unless asked otherwise (?lang=en).
    const lang = new URLSearchParams(location.search).get('lang') === 'en' ? 'en' : 'ko';
    this.lang = lang === 'ko' ? 0 : 1;
    this.progress(0.1, '규칙을 불러오는 중…');
    const { lua, Web } = await startLua(lang);
    this.lua = lua;
    this.web = Web;
    let saved = '';
    try { saved = localStorage.getItem(SAVE_KEY) || ''; } catch (e) { saved = ''; }
    Web.Boot(saved, lang);
    this.progress(0.4, '세계를 짓는 중…');
    this.data = JSON.parse(Web.Static());
    initIcons(this.data.art);
    this.audio = new Audio(this.data.sounds, this.data.music);
    this.world = new World(document.getElementById('view'), this.data);
    this.world.onBanner = (e) => this.hud.setBanner(e.text, e.sub);
    this.hud = new Hud(this);
    this.hud.show(false);
    this.title = new Title(this);
    this.panels = new Panels(this);
    this.cinema = new Cinema(this);
    this.automap = new Automap(this);
    this.buildMenu();
    this.bindInput();
    this.progress(1, '');
    document.getElementById('loading').remove();
    this.title.show();
    setInterval(() => this.save(), 30000);
    window.addEventListener('beforeunload', () => this.save());
    requestAnimationFrame((t) => this.tick(t));
  }

  save() {
    if (!this.web) return;
    try { localStorage.setItem(SAVE_KEY, this.web.Save()); } catch (e) { /* storage unavailable */ }
  }

  newHero(classId, name, oneLife) {
    if (!this.web.NewHero(classId, name || '', !!oneLife)) return;
    this.begin();
  }

  startHero(index) {
    if (!this.web.StartHero(index)) { this.title.show(); return; }
    this.begin();
  }

  begin() {
    this.playing = true;
    this.zoneSerial = -1;
    this.hud.show(true);
    document.getElementById('topmenu').classList.remove('hidden');
    this.save();
  }

  toTitle() {
    this.save();
    this.web.Bot(false);
    this.playing = false;
    this.audio.ambience({});
    this.panels.closeTop();
    this.hud.show(false);
    document.getElementById('topmenu').classList.add('hidden');
    const dead = document.getElementById('death');
    if (dead) dead.classList.add('hidden');
    this.cinema.close();
    this.title.show();
  }

  // Picture buttons along the top, as in the addon's title bar.
  buildMenu() {
    const bar = document.createElement('div');
    bar.id = 'topmenu';
    bar.className = 'hidden';
    const items = [['m_char', '캐릭터 (C)', 'char'], ['m_inv', '가방과 장비 (I)', 'inv'], ['m_skills', '기술 (K)', 'skills'],
      ['m_quests', '퀘스트 (J)', 'quests'], ['m_forge', '도가니 (U)', 'forge'], ['m_map', '지도: 구석 / 전체 화면 / 끄기 (M, Tab)', 'map'],
      ['m_auto', '자동사냥 (F)', 'auto'], ['m_setup', '자동사냥 설정', 'auto'],
      ['m_help', '도움말 (H)', 'help']];
    for (const [icon, tip, panel] of items) {
      const b = document.createElement('button');
      const i = document.createElement('i');
      Object.assign(i.style, iconStyle(icon, 26));
      b.appendChild(i);
      b.title = tip;
      b.addEventListener('mousedown', (e) => e.stopPropagation());
      b.addEventListener('click', () => {
        if (icon === 'm_auto') this.web.Bot();
        else if (icon === 'm_map') this.automap.cycle();
        else this.panels.toggle(panel);
      });
      bar.appendChild(b);
    }
    // In the bottom panel with the belt (scaled with it on a small window).
    document.getElementById('hud').appendChild(bar);
  }

  // ------------------------------------------------------------ loop
  tick(now) {
    requestAnimationFrame((t) => this.tick(t));
    let dt = (now - this.last) / 1000;
    this.last = now;
    if (dt > 0.25) dt = 0.25;
    if (!this.playing || this.loadingArea) return;
    this.acc += dt;
    let steps = 0;
    while (this.acc >= STEP && steps < 8) {
      this.held(STEP);
      this.web.Step(STEP);
      this.acc -= STEP;
      steps++;
      this.stepped = true;
    }
    if (this.stepped || !this.snap) {
      this.stepped = false;
      const s = this.web.Snap();
      if (s === 'null') return;
      this.snap = JSON.parse(s);
      this.consume(this.snap);
    }
    const snap = this.snap;
    if (snap.zone !== this.zoneSerial) {
      // (the new area's name, announced in the snapshot that moved there, waits for it to load)
      const b = (snap.fx || []).filter((e) => e.type === 'banner');
      if (b.length) this.world.heldBanners = (this.world.heldBanners || []).concat(b);
      this.enterArea(snap.zone);
      return;
    }
    const alpha = Math.min(1, this.acc / STEP);
    this.world.frame(snap, alpha, dt, this.web);
    if (!this.loadingArea) {
      this.audio.ambience(this.world.ambience());
      // A footstep every stride the hero runs.
      const p = snap.p;
      if (this.stepAt && p.anim === 'run' && !p.dead) {
        this.stride = (this.stride || 0) + Math.min(1, Math.hypot(p.x - this.stepAt[0], p.y - this.stepAt[1]));
        if (this.stride > 1.6) { this.stride = 0; this.audio.step(this.world.footSurface()); }
      } else this.stride = 0.8;
      this.stepAt = [p.x, p.y];
    }
    this.automap.update(dt);
    this.updateHover();
    this.hud.update(snap, dt, this.hover && this.hover.monster);
  }

  consume(snap) {
    if (snap.log) this.hud.addLog(snap.log);
    this.panels.update(snap);
    if (snap.snd) {
      const p = snap.p;
      // A sound may carry where it happens ("key|x|y"): heard from there, panned and softened.
      for (const key of snap.snd) {
        const k = key.split('|');
        if (k.length === 3 && p) this.audio.play(k[0], +k[1], +k[2], p.x, p.y);
        else this.audio.play(k[0]);
      }
    }
    // (drops are heard as they land, after their flight out of the kill: see render/loot.js)
    if (snap.sndLate) for (const key of snap.sndLate) setTimeout(() => this.audio.play(key.split('|')[0]), 480);
    if (snap.dirty && snap.dirty.includes('death') && snap.p.dead) {
      // The hero has fallen: the bot or the player brings them back in town.
    }
  }

  async enterArea(serial) {
    this.loadingArea = true;
    // The screen goes dark while the next area is made, and comes up on it.
    const veil = document.getElementById('veil');
    if (this.zoneSerial >= 0) {
      veil.classList.add('on');
      await new Promise((r) => setTimeout(r, 220));
    }
    const map = JSON.parse(this.web.Map());
    this.zoneInfo = map.info;
    await this.world.setMap(map, this.snap && this.snap.p && this.snap.p.sprite);
    this.world.applyFog(JSON.parse(this.web.Fog()));
    this.automap.setMap(map, this.world.look);
    this.zoneSerial = serial;
    this.loadingArea = false;
    requestAnimationFrame(() => veil.classList.remove('on'));
    const info = map.info;
    this.audio.music(info.town ? 'town' : (info.boss ? 'boss' : (info.gen === 'cave' ? 'cave' : (info.gen === 'rooms' ? 'dungeon' : 'wild'))));
  }

  // ------------------------------------------------------------ input
  bindInput() {
    const view = document.getElementById('view');
    view.addEventListener('contextmenu', (e) => e.preventDefault());
    view.addEventListener('mousemove', (e) => { this.mouse.x = e.clientX; this.mouse.y = e.clientY; });
    view.addEventListener('mousedown', (e) => {
      this.audio.unlock();
      if (!this.playing || !this.snap || this.snap.p.dead) return;
      this.mouse.down = e.button === 2 ? 'right' : 'left';
      this.mouse.heldT = 0;
      this.mouse.target = null;
      this.web.UserActed();
      this.act(true);
    });
    window.addEventListener('mouseup', () => { this.mouse.down = null; });
    document.getElementById('labels').addEventListener('mousedown', (e) => {
      const uid = e.target && e.target.dataset && e.target.dataset.uid;
      if (uid) { e.stopPropagation(); this.audio.unlock(); this.web.UserActed(); this.web.Pickup(Number(uid)); }
    });
    window.addEventListener('keydown', (e) => this.key(e));
  }

  updateHover() {
    this.hover = this.world.pick(this.mouse.x, this.mouse.y);
    this.world.hoverDrop = this.hover.monster ? null : this.hover.drop;
    this.world.showAll = !!this.altDown;
  }

  // A click (fresh) or a held button: attack what is under the cursor, pick up, use, or walk.
  act(fresh) {
    const h = this.world.pick(this.mouse.x, this.mouse.y);
    this.hover = h;
    if (!h.ground) return;
    const shift = this.shiftDown;
    if (this.mouse.down === 'right') {
      const id = this.snap.hud.slots[1][0] ? 2 : 1;
      this.web.Skill(id, h.monster ? h.monster.uid : null, h.ground.x, h.ground.y);
      return;
    }
    if (fresh) this.mouse.target = h.monster ? h.monster.uid : null;
    const tgt = this.mouse.target;
    if (tgt) { this.web.Skill(1, tgt, null, null); return; }
    if (shift) { this.web.Skill(1, null, h.ground.x, h.ground.y); return; }
    if (fresh && h.drop && !h.monster) { this.web.Pickup(h.drop); return; }
    if (fresh && h.object) { this.web.Interact(h.object); return; }
    this.web.Move(h.ground.x, h.ground.y);
  }

  held(dt) {
    if (!this.mouse.down) return;
    this.mouse.heldT += dt;
    if (this.mouse.heldT < 0.12) return;
    this.mouse.heldT = 0;
    this.act(false);
  }

  key(e) {
    this.shiftDown = e.shiftKey;
    // Alt shows every name on the ground (and must not open the browser's menu).
    this.altDown = e.altKey;
    if (e.key === 'Alt') { e.preventDefault(); return; }
    if (!this.playing) return;
    const k = e.key.toLowerCase();
    this.audio.unlock();
    if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) return;
    if (this.cinema.open) { this.cinema.key(k); e.preventDefault(); return; }
    if (k === 'tab' || (k === 'm' && !e.ctrlKey && !e.metaKey)) { e.preventDefault(); this.automap.cycle(); return; }
    if (this.panels.key(k)) { e.preventDefault(); return; }
    if (KEY_SLOT[k]) {
      const h = this.world.pick(this.mouse.x, this.mouse.y);
      this.web.UserActed();
      this.web.Skill(KEY_SLOT[k], h.monster ? h.monster.uid : null, h.ground ? h.ground.x : null, h.ground ? h.ground.y : null);
    } else if (k === '1') this.usePotion('life');
    else if (k === '2') this.usePotion('mana');
    else if (k === '3') this.usePotion('rejuv');
    else if (k === 't') { this.web.UserActed(); this.web.Recall(); }
    else if (k === 'x') this.web.Swap();
    else if (k === 'f') this.web.Bot();
    else if (k === ' ') { this.web.UserActed(); this.web.Stop(); }
    else return;
    e.preventDefault();
  }

  usePotion(kind) { if (kind === 'recall') { this.web.UserActed(); this.web.Recall(); } else this.web.Potion(kind); }
}

window.addEventListener('keyup', (e) => { if (window.game) { window.game.shiftDown = e.shiftKey; window.game.altDown = e.altKey; } });
window.addEventListener('blur', () => { if (window.game) window.game.altDown = false; });
const game = new Game();
window.game = game;
game.boot().catch((err) => {
  console.error(err);
  const l = document.getElementById('loading');
  if (l) l.querySelector('.msg').textContent = '오류: ' + (err && err.message || err);
});
