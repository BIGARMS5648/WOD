// Ashen Abyss (web): boot, the game loop and input.
import * as THREE from 'three';
import { startLua } from './engine/lua.js';
import { World } from './render/world.js';
import { allyModel } from './render/heroes.js';
import { nextArea, trim, residents } from './render/residency.js';
import { Hud } from './ui/hud.js';
import { Title } from './ui/title.js';
import { Panels } from './ui/panels.js';
import { initIcons } from './ui/icons.js';
import { Audio } from './audio.js';
import { Automap } from './ui/automap.js';
import { Cinema } from './ui/cinema.js';
import { hideTip, setLang, L, TOUCH, pressedAs } from './ui/kit.js';

const STEP = 1 / 30;
const DYN = (() => { const v = new URLSearchParams(location.search).get('dyn'); return v ? v !== '0' : !navigator.webdriver; })();
const SAVE_KEY = 'ashen-abyss-save';
const KEY_SLOT = { q: 3, w: 4, e: 5, r: 6 };

// Kodia's zero is a slashed ring that reads as "⊘" ("생명: ⊘ / 158") and its one a capital I
// ("레벨 I", "I58"). When Kodia is present, those two figures come from the Myeongjo face instead,
// scaled to Kodia's others; without Kodia nothing changes.
async function mendKodiaFigures() {
  if (!document.fonts || typeof FontFace === 'undefined') return;
  try {
    await document.fonts.load('16px Kodia', '가0');
  } catch (e) { /* a missing file is told by the face's status below */ }
  let have = false;
  document.fonts.forEach((f) => { if (f.family.replace(/["']/g, '') === 'Kodia' && f.status === 'loaded') have = true; });
  if (!have) return;
  const zero = new FontFace('Kodia', 'url("assets/fonts/NanumMyeongjoBold.woff2") format("woff2")',
    { unicodeRange: 'U+0030-0031', weight: '400 700', sizeAdjust: '72%', display: 'swap' });
  try {
    await zero.load();
    document.fonts.add(zero);
  } catch (e) { /* Kodia's own figures stay */ }
}

// The service worker (sw.js) keeps the models, pictures and sounds once fetched: a second visit
// starts at once, and the game plays with no connection. (Not for a browser driven by the tests,
// which load the page afresh each time, unless the address asks for it with ?sw=1.)
function keepOffline() {
  if (!('serviceWorker' in navigator) || !window.isSecureContext) return;
  if (navigator.webdriver && new URLSearchParams(location.search).get('sw') !== '1') return;
  navigator.serviceWorker.register('sw.js').catch(() => { /* played from the network as before */ });
}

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
    // Korean unless asked otherwise: ?lang=en, or English chosen in the options.
    let kept = null;
    try { kept = localStorage.getItem('ashen-abyss-lang'); } catch (e) { /* storage unavailable */ }
    const lang = (new URLSearchParams(location.search).get('lang') || kept) === 'en' ? 'en' : 'ko';
    this.lang = lang === 'ko' ? 0 : 1;
    setLang(this.lang);
    mendKodiaFigures();
    keepOffline();
    if (this.lang) {
      document.documentElement.lang = 'en';
      document.title = 'Ashen Abyss';
      document.querySelectorAll('#rotate .logo, #loading .logo').forEach((e) => e.setAttribute('aria-label', 'Ashen Abyss'));
      document.querySelector('#rotate .msg').textContent = 'Please turn the screen sideways';
    }
    this.progress(0.1, L('규칙을 불러오는 중…', 'Loading the rules…'));
    const { lua, Web } = await startLua(lang);
    this.lua = lua;
    this.web = Web;
    let saved = '';
    try { saved = localStorage.getItem(SAVE_KEY) || ''; } catch (e) { saved = ''; }
    Web.Boot(saved, lang);
    this.progress(0.4, L('세계를 짓는 중…', 'Building the world…'));
    this.data = JSON.parse(Web.Static());
    initIcons(this.data.art);
    this.audio = new Audio(this.data.sounds, this.data.music);
    this.world = new World(document.getElementById('view'), this.data);
    this.world.onBanner = (e) => this.hud.setBanner(e.text, e.sub, e.brief);
    this.hud = new Hud(this);
    this.hud.show(false);
    this.title = new Title(this);
    this.panels = new Panels(this);
    this.cinema = new Cinema(this);
    this.automap = new Automap(this);
    this.bindInput();
    this.progress(1, '');
    document.getElementById('loading').remove();
    this.title.show();
    // (the windows' stone, frame, rule, close and tab art fetched while the title stands: asked for
    // only when a window first opened, they came after it, and it stood a moment bare, unframed)
    this.warmArt = ['con_win', 'con_slab', 'con_stone', 'con_rule', 'ui_close', 'con_btn2', 'con_btn2_down', 'con_btn1_down', 'con_divider']
      .map((f) => Object.assign(new Image(), { src: `assets/img/${f}.webp` }));
    setInterval(() => this.save(), 30000);
    window.addEventListener('beforeunload', () => this.save());
    // A phone puts a page away without closing it, and may end it later unasked (no beforeunload
    // then): saved as it goes out of sight, and its sound stilled until it comes back.
    window.addEventListener('pagehide', () => this.save());
    document.addEventListener('visibilitychange', () => {
      const ctx = this.audio.ctx;
      if (document.visibilityState === 'hidden') {
        this.save();
        if (ctx && ctx.state === 'running') ctx.suspend();
      } else if (ctx && ctx.state === 'suspended') ctx.resume();
    });
    requestAnimationFrame((t) => this.tick(t));
  }

  // Kept where the browser keeps a page's things. When it will not take them (private browsing, a
  // full disk, storage turned off) the log says so, now and then: the hero's last hours are at
  // stake, and a copy can still be taken to a file from the game menu.
  save() {
    if (!this.web || this.replaced) return true;
    try { localStorage.setItem(SAVE_KEY, this.web.Save()); return true; } catch (e) {
      const now = performance.now();
      if (this.playing && this.hud && !(now - this.saveWarned < 180000)) {
        this.saveWarned = now;
        this.hud.addLog([[L('진행을 저장하지 못했습니다. 브라우저 저장 공간이 꽉 찼거나 막혀 있습니다. 게임 메뉴에서 파일로 내보내 두세요.',
          'Progress could not be saved: browser storage is full or turned off. Export it to a file from the game menu.'), 1, 0.35, 0.3]], 15000);
      }
      return false;
    }
  }

  // The save as a file, and back: a browser may clear a site's storage unasked (Safari after a
  // week away from it), and a hero may move to another browser.
  saveText() { this.save(); return this.web.Save(); }

  loadText(text) {
    try { localStorage.setItem(SAVE_KEY, text); } catch (e) { return false; }
    // (and not written over again by the heroes in hand as the page goes)
    this.replaced = true;
    location.reload();
    return true;
  }

  newHero(classId, name, oneLife) {
    if (!this.web.NewHero(classId, name || '', !!oneLife)) return;
    this.begin();
    // (a new hero is told the few controls once, in the log, when the story has had its say)
    this.firstTips = true;
  }

  // The controls, said once to a new hero (the help window {{H}} has the rest).
  tellControls() {
    const grey = [0.82, 0.78, 0.7], gold = [0.85, 0.75, 0.5];
    const lines = TOUCH ? [
      [L('누르기: 이동 · 공격 · 줍기 · 말 걸기 (누르고 있으면 계속)', 'Tap: move, attack, pick up, talk (hold to keep going)'), ...grey],
      [L('기술 칸 누르기: 시전 · 두 손가락: 시야 당기기, 넓히기', 'Tap a skill slot: cast it · Pinch: zoom the view'), ...grey],
    ] : [
      [L('왼쪽 클릭: 이동 · 공격 · 줍기 · 말 걸기 (누르고 있으면 계속)', 'Left click: move, attack, pick up, talk (hold to keep going)'), ...grey],
      [L('오른쪽 클릭: 기술 · {{Q}}{{W}}{{E}}{{R}} 기술 칸 · {{1}}{{2}}{{3}} 물약', 'Right click: a skill · {{Q}}{{W}}{{E}}{{R}} skill slots · {{1}}{{2}}{{3}} potions'), ...grey],
      [L('{{H}} 도움말 · {{I}} 가방 · {{K}} 기술 · {{C}} 캐릭터 · {{Tab}} 지도', '{{H}} Help · {{I}} Inventory · {{K}} Skills · {{C}} Character · {{Tab}} Map'), ...gold],
    ];
    this.hud.addLog(lines, 20000);
  }

  startHero(index) {
    if (!this.web.StartHero(index)) { this.title.show(); return; }
    this.begin();
  }

  begin() {
    this.playing = true;
    this.zoneSerial = -1;
    this.hud.show(true);
    this.save();
    // (the browser asked to keep the save through its clearing of idle sites, where it answers
    // without a question; Firefox would put one to the player, unbidden, so not there)
    const st = navigator.storage;
    if (!this.askedKeep && st && st.persist && !/Firefox\//.test(navigator.userAgent)) {
      this.askedKeep = true;
      st.persisted().then((p) => p || st.persist()).catch(() => {});
    }
  }

  toTitle() {
    this.save();
    this.web.Bot(false);
    this.playing = false;
    this.audio.ambience({});
    this.panels.closeTop();
    this.hud.show(false);
    const dead = document.getElementById('death');
    if (dead) dead.classList.add('hidden');
    this.cinema.close();
    this.title.show();
  }

  // ------------------------------------------------------------ loop
  tick(now) {
    requestAnimationFrame((t) => this.tick(t));
    const gap = now - this.last;
    let dt = gap / 1000;
    this.last = now;
    if (dt > 0.25) dt = 0.25;
    if (!this.playing || this.loadingArea) return;
    // (the resolution follows how late the frames come, and how much of that the page itself spent:
    // see World.pace; ?dyn=0 keeps it fixed, and under a test's driven browser it is off unless ?dyn=1)
    if (DYN && this.busy !== undefined && !document.hidden) this.world.pace(gap, this.busy);
    const t0 = performance.now();
    this.tickInner(dt);
    this.busy = performance.now() - t0;
  }

  tickInner(dt) {
    // (the game menu or the help open: the world stands still - the rules, the creatures, the
    // spells in flight, the clock - as Diablo II's does alone; a pack went on striking a hero who
    // had stopped to turn the music down)
    if (this.panels.open.has('menu') || this.panels.open.has('help') || this.panels.open.has('keys')) { this.acc = 0; dt = 0; }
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
      // A footstep each time a foot comes down in the hero's run (without a model to tell, every
      // stride's length).
      const p = snap.p;
      const rig = this.world.heroes.rig;
      if (rig && rig.footfalls(rig.currentName === 'walk' ? 'walk' : 'run')) {
        if (rig.stepped() && p.anim === 'run' && !p.dead) this.audio.step(this.world.footSurface());
      } else if (this.stepAt && p.anim === 'run' && !p.dead) {
        this.stride = (this.stride || 0) + Math.min(1, Math.hypot(p.x - this.stepAt[0], p.y - this.stepAt[1]));
        if (this.stride > 1.6) { this.stride = 0; this.audio.step(this.world.footSurface()); }
      } else this.stride = 0.8;
      this.stepAt = [p.x, p.y];
    }
    if (this.firstTips && !this.loadingArea && !this.cinema.open) { this.firstTips = false; this.tellControls(); }
    this.automap.update(dt);
    this.updateHover();
    // (nothing pointed at: the creature the hero is going for, so that auto-play's fight reads)
    // (kept a moment between blows, so that the bar does not blink)
    let shown = this.hover && this.hover.monster;
    const at = performance.now();
    if (snap.p && snap.p.target) this.goingFor = { uid: snap.p.target, t: at };
    if (!shown && this.goingFor && at - this.goingFor.t < 1500 && !(snap.p && snap.p.dead)) {
      shown = (this.world.hoverCandidates || []).find((c) => c.uid === this.goingFor.uid) || null;
    }
    // (the world leaves that one's own plate off: its name and life at the top already, a boss's name
    // stood three times over at once - the bar, the banner and over its head)
    this.world.topUid = shown ? shown.uid : null;
    this.hud.update(snap, dt, shown);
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
    // (at the moment they land - render/loot.js's FLIGHT - from where they fall, heard from where the
    // hero then stands)
    if (snap.sndLate) {
      for (const key of snap.sndLate) {
        setTimeout(() => {
          const k = key.split('|'), p = this.snap && this.snap.p;
          if (k.length === 3 && p) this.audio.play(k[0], +k[1], +k[2], p.x, p.y);
          else this.audio.play(k[0]);
        }, 550);
      }
    }
    if (snap.dirty && snap.dirty.includes('death') && snap.p.dead) {
      // The hero has fallen: the bot or the player brings them back in town.
    }
  }

  async enterArea(serial) {
    this.loadingArea = true;
    // The screen goes dark while the next area is made, and comes up on it.
    const veil = document.getElementById('veil');
    veil.classList.add('on');
    // (the area's plate under the map goes dark with the view: the last place's name stood alone over
    // the black while the next was made)
    const gameEl = document.getElementById('game');
    gameEl.classList.add('loading');
    // (the name of the place left goes with it: it stood over the dark screen while the next was made)
    if (this.zoneSerial >= 0) this.hud.clearBanner();
    if (this.zoneSerial >= 0) await new Promise((r) => setTimeout(r, 220));
    const map = JSON.parse(this.web.Map());
    this.zoneInfo = map.info;
    // (what this area asks for from here on is marked as its own; the rest may be let go: residency.js)
    nextArea();
    // What is still on its way shows after a moment: the area's name over a bar of the files it waits for.
    const load = document.getElementById('areaload');
    const bar = load.querySelector('.bar > i');
    load.querySelector('.name').textContent = map.info.name || '';
    bar.style.width = '0%';
    const mgr = THREE.DefaultLoadingManager;
    const base = this.loadCount ? this.loadCount[0] : 0;
    mgr.onProgress = (url, loaded, total) => {
      this.loadCount = [loaded, total];
      if (total > base) bar.style.width = Math.min(100, ((loaded - base) / (total - base)) * 100).toFixed(0) + '%';
    };
    const slow = setTimeout(() => load.classList.add('on'), 600);
    // (and, in the background, the bodies of the companions the hero's class can call)
    const cls = this.snap && this.snap.p && this.snap.p.class;
    for (const s of Object.values(this.data.skills)) if (s.class === cls && s.model) allyModel(s.model);
    await this.world.setMap(map, this.snap && this.snap.p && this.snap.p.sprite);
    this.world.applyFog(JSON.parse(this.web.Fog()));
    this.automap.setMap(map, this.world.look);
    this.zoneSerial = serial;
    this.loadingArea = false;
    this.world.paceHold();
    clearTimeout(slow);
    bar.style.width = '100%';
    load.classList.remove('on');
    requestAnimationFrame(() => { veil.classList.remove('on'); gameEl.classList.remove('loading'); });
    // (once the area's own creatures and things have come into the scene)
    // (and what no recent area has used is let go from memory altogether)
    setTimeout(() => { if (this.zoneSerial === serial) { this.world.releaseTextures(); trim(); } }, 4000);
    const info = map.info;
    this.audio.music(info.town ? 'town' : (info.boss ? 'boss' : (info.gen === 'cave' ? 'cave' : (info.gen === 'rooms' ? 'dungeon' : 'wild'))));
  }

  // ------------------------------------------------------------ input
  bindInput() {
    const view = document.getElementById('view');
    view.addEventListener('contextmenu', (e) => e.preventDefault());
    // (pointer events: a mouse, a finger or a pen; one pointer steers at a time, the first)
    view.addEventListener('pointermove', (e) => {
      if (this.mouse.id != null && e.pointerId !== this.mouse.id) return;
      if (e.pointerType === 'mouse') this.mouse.away = false;
      this.mouse.x = e.clientX; this.mouse.y = e.clientY;
    });
    view.addEventListener('pointerdown', (e) => {
      this.audio.unlock();
      // (a finger leaves no pointer behind to move off a tooltip: a touch on the world closes it)
      if (e.pointerType !== 'mouse') { this.touch = true; hideTip(); }
      if (this.mouse.down && e.pointerType !== 'mouse') return;
      this.mouse.x = e.clientX; this.mouse.y = e.clientY; this.mouse.away = false;
      if (!this.playing || !this.snap || this.snap.p.dead) return;
      if (e.pointerType !== 'mouse') e.preventDefault();
      try { view.setPointerCapture(e.pointerId); } catch (err) { /* already gone */ }
      this.mouse.id = e.pointerId;
      this.mouse.down = e.pointerType === 'mouse' && e.button === 2 ? 'right' : 'left';
      this.mouse.heldT = 0;
      this.mouse.target = null;
      this.web.UserActed();
      this.act(true);
    });
    // (a lifted finger points at nothing: what lay under it is no longer hovered)
    const up = (e) => {
      if (this.mouse.id == null || e.pointerId === this.mouse.id) { this.mouse.down = null; this.mouse.id = null; }
      if (e.pointerType !== 'mouse') this.mouse.away = true;
    };
    window.addEventListener('pointerup', up);
    window.addEventListener('pointercancel', up);
    view.addEventListener('lostpointercapture', up);
    // The mouse wheel draws the camera in or out (a trackpad's pinch comes as a wheel with Ctrl
    // held, which would else zoom the whole page). Over a window or the console the wheel is left
    // to scroll it.
    const overWorld = (t) => t === view || view.contains(t) || (t && t.closest && t.closest('#labels'));
    window.addEventListener('wheel', (e) => {
      if (!this.playing || !overWorld(e.target)) return;
      e.preventDefault();
      const px = e.deltaMode === 1 ? e.deltaY * 33 : e.deltaMode === 2 ? e.deltaY * 600 : e.deltaY;
      this.world.zoomWant *= Math.exp(Math.max(-1, Math.min(1, px / 100)) * (e.ctrlKey ? 0.35 : 0.12));
    }, { passive: false });
    // Two fingers on the world pinch the camera in or out; the first finger then stops steering.
    const touches = new Map();
    let pinch = null;
    view.addEventListener('pointerdown', (e) => {
      if (e.pointerType !== 'touch') return;
      touches.set(e.pointerId, [e.clientX, e.clientY]);
      if (touches.size === 2) {
        const [a, b] = [...touches.values()];
        pinch = { d: Math.hypot(a[0] - b[0], a[1] - b[1]) || 1, z: this.world.zoomWant };
        this.mouse.down = null; this.mouse.id = null;
      }
    });
    view.addEventListener('pointermove', (e) => {
      if (!touches.has(e.pointerId)) return;
      touches.set(e.pointerId, [e.clientX, e.clientY]);
      if (pinch && touches.size === 2) {
        const [a, b] = [...touches.values()];
        this.world.zoomWant = pinch.z * pinch.d / (Math.hypot(a[0] - b[0], a[1] - b[1]) || 1);
      }
    });
    const lift = (e) => { touches.delete(e.pointerId); if (touches.size < 2) pinch = null; };
    window.addEventListener('pointerup', lift);
    window.addEventListener('pointercancel', lift);
    document.getElementById('labels').addEventListener('pointerdown', (e) => {
      const uid = e.target && e.target.dataset && e.target.dataset.uid;
      if (uid) { e.stopPropagation(); this.audio.unlock(); this.web.UserActed(); this.web.Pickup(Number(uid)); }
    });
    window.addEventListener('keydown', (e) => this.key(e));
    // Every button pressed answers with a click, as Diablo II's do (a window it opens makes no second
    // one: the same sound is not played twice within a twentieth of a second); a button that can
    // do nothing now, greyed or already chosen, stays silent.
    document.addEventListener('click', (e) => {
      const b = e.target && e.target.closest ? e.target.closest('button') : null;
      if (!b || b.disabled || b.classList.contains('off') || b.classList.contains('sel')) return;
      this.audio.unlock();
      this.audio.play('click');
    }, true);
    // A button, box or slider let go keeps no focus, as nothing in Diablo II does: the browser drew
    // its white ring round the weapon-set tab once a game key was pressed after a click on it, Space
    // or Enter could press the last button again, and with a volume slider touched Esc no longer
    // closed the menu (nor did any other key reach the game).
    const letGo = () => setTimeout(() => {
      const a = document.activeElement;
      if (a && a.matches && a.matches('button, input[type=checkbox], input[type=radio], input[type=range]')) a.blur();
    }, 0);
    window.addEventListener('pointerup', letGo, true);
    window.addEventListener('click', letGo, true);
    // (nor does the browser's own menu open on a right click anywhere in the game - a window's empty
    // part or its title, the console's rim and buttons, the title screen - save in the name box;
    // nor does a picture lift off to be dragged about)
    window.addEventListener('contextmenu', (e) => {
      const t = e.target;
      if (!(t && (t.tagName === 'TEXTAREA' || (t.tagName === 'INPUT' && t.type === 'text')))) e.preventDefault();
    });
    window.addEventListener('dragstart', (e) => e.preventDefault());
    // (on a phone, the first touch asks for the whole screen, held sideways; where the browser
    // will not, the page stays as it is)
    const whole = (e) => {
      if (e.pointerType === 'mouse') return;
      window.removeEventListener('pointerdown', whole, true);
      const d = document.documentElement;
      if (!document.fullscreenElement && d.requestFullscreen) {
        d.requestFullscreen({ navigationUI: 'hide' }).then(() => screen.orientation && screen.orientation.lock && screen.orientation.lock('landscape')).catch(() => {});
      }
    };
    window.addEventListener('pointerdown', whole, true);
  }

  // A skill slot tapped on a touch screen: cast it at what the hero is fighting, else the nearest
  // creature, else where the finger last was.
  touchSkill(slot) {
    if (!this.playing || !this.snap || this.snap.p.dead) return;
    const p = this.snap.p;
    const cands = this.world.hoverCandidates || [];
    let m = (p.target && cands.find((c) => c.uid === p.target)) || null;
    if (!m) { let bd = 14; for (const c of cands) { const d = Math.hypot(c.x - p.x, c.y - p.y); if (d < bd) { bd = d; m = c; } } }
    const g = m ? { x: m.x, y: m.y } : this.mouse.away ? null : this.world.pick(this.mouse.x, this.mouse.y).ground;
    this.audio.unlock();
    this.web.UserActed();
    this.web.Skill(slot + 1, m ? m.uid : null, g ? g.x : null, g ? g.y : null);
  }

  updateHover() {
    this.hover = this.mouse.away ? { ground: null, monster: null, object: null, drop: null } : this.world.pick(this.mouse.x, this.mouse.y);
    this.world.hoverDrop = this.hover.monster ? null : this.hover.drop;
    this.world.hoverObject = this.hover.monster ? null : this.hover.object;
    this.world.hoverMon = !this.touch && this.hover.monster ? this.hover.monster.uid : null;
    this.world.showAll = !!this.altDown;
  }

  // A click (fresh) or a held button: attack what is under the cursor, pick up, use, or walk.
  act(fresh) {
    const h = this.world.pick(this.mouse.x, this.mouse.y, this.touch ? 1.7 : 1);
    this.hover = h;
    if (!h.ground) return;
    const shift = this.shiftDown;
    // (Shift: the hero stands where it is and strikes or casts toward the pointer - at the creature
    // under it, if any - as in Diablo II; it used to walk up to that creature like a plain click)
    const at = h.monster ? { x: h.monster.x, y: h.monster.y } : h.ground;
    if (this.mouse.down === 'right') {
      const id = this.snap.hud.slots[1][0] ? 2 : 1;
      if (shift) this.web.Skill(id, null, at.x, at.y);
      else this.web.Skill(id, h.monster ? h.monster.uid : null, h.ground.x, h.ground.y);
      return;
    }
    if (shift) { this.mouse.target = null; this.web.Skill(1, null, at.x, at.y); return; }
    // (a press that went to pick something up or use something: held on, it no longer walks to
    // the ground there, which cancelled the going to it)
    if (fresh) this.mouse.using = false;
    else if (this.mouse.using) return;
    if (fresh && h.corpse) { this.mouse.target = null; this.mouse.using = true; this.web.Interact(h.corpse); return; }
    if (fresh) this.mouse.target = h.monster ? h.monster.uid : null;
    // (held on, once its creature has fallen: on to the one now under the pointer, if any; the hero
    // stood idle over the body while the next one struck it, until the button was pressed again)
    else if (this.mouse.target && h.monster && h.monster.uid !== this.mouse.target
      && !(this.world.hoverCandidates || []).some((c) => c.uid === this.mouse.target)) this.mouse.target = h.monster.uid;
    const tgt = this.mouse.target;
    if (tgt) { this.web.Skill(1, tgt, null, null); return; }
    if (fresh && h.drop && !h.monster) { this.mouse.using = true; this.web.Pickup(h.drop); return; }
    if (fresh && h.object) { this.mouse.using = true; this.web.Interact(h.object); return; }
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
    const raw = e.key.toLowerCase();
    this.audio.unlock();
    // (only a box written in keeps the keys: a hero's name)
    const t = e.target;
    if (t && (t.tagName === 'TEXTAREA' || (t.tagName === 'INPUT' && !/^(checkbox|radio|range|button)$/.test(t.type)))) return;
    if (this.cinema.open) { this.cinema.key(raw); e.preventDefault(); return; }
    // (the key as made of the action the player put on this one; none, if its own was moved away)
    const k = pressedAs(raw);
    if (k == null) return;
    if (k === 'tab' || (k === 'm' && !e.ctrlKey && !e.metaKey)) { e.preventDefault(); this.automap.cycle(); return; }
    // (fallen, with no window open, Esc and Enter rise in town rather than bring up the game menu)
    if ((k === 'escape' || k === 'enter') && !this.panels.open.size && this.hud.rise()) { e.preventDefault(); return; }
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
// (a button held as the window lost the focus, to another program or a dialog, is let go: its
// release went elsewhere, and the hero walked on after the cursor once the game came back)
window.addEventListener('blur', () => {
  const g = window.game;
  if (!g) return;
  g.altDown = false; g.shiftDown = false;
  if (g.mouse) { g.mouse.down = null; g.mouse.id = null; }
});
const game = new Game();
game.residents = residents;     // (what is kept in memory, for the tests)
window.game = game;
game.boot().catch((err) => {
  console.error(err);
  const l = document.getElementById('loading');
  if (l) l.querySelector('.msg').textContent = L('오류: ', 'Error: ') + (err && err.message || err);
});
