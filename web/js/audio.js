// Ashen Abyss (web): sound. Effects through Web Audio, panned and softened by where they happen
// relative to the hero; music crossfades between places.
const GAP = { hit: 0.08, swing: 0.12, shoot: 0.1, coins: 0.15, pick: 0.15, hurt: 0.3, block: 0.2, click: 0.05,
  die_beast: 0.12, die_undead: 0.12, die_slime: 0.12, die_goblin: 0.12, die_brute: 0.15, die_bug: 0.12,
  boom: 0.12, quake: 0.15, fire: 0.12, frost: 0.12, shock: 0.12, roar: 1.5, boss: 4, level: 1, quest: 1 };

export class Audio {
  constructor(sounds, music) {
    this.counts = sounds || {};
    this.musicFiles = music || {};
    this.ctx = null;
    this.buffers = new Map();
    this.last = {};
    this.muted = false;
    this.musicOn = true;
    this.volume = 0.8;
    this.musicVolume = 0.45;
    this.track = null;
    this.trackKey = null;
  }

  // Browsers start sound only after the player has done something.
  unlock() {
    if (this.ctx) { if (this.ctx.state === 'suspended') this.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    this.ctx = new AC();
    this.master = this.ctx.createGain();
    this.master.gain.value = this.volume;
    this.master.connect(this.ctx.destination);
    this.musicGain = this.ctx.createGain();
    this.musicGain.gain.value = this.musicVolume;
    this.musicGain.connect(this.ctx.destination);
    if (this.wantMusic) this.music(this.wantMusic);
  }

  async buffer(url) {
    if (this.buffers.has(url)) return this.buffers.get(url);
    const pr = fetch(url).then((r) => r.arrayBuffer()).then((b) => this.ctx.decodeAudioData(b)).catch(() => null);
    this.buffers.set(url, pr);
    return pr;
  }

  // A sound at a world point (x, y) heard from (hx, hy); without a point, as if beside the hero.
  async play(key, x, y, hx, hy) {
    if (this.muted || !this.ctx) return;
    const n = this.counts[key];
    if (!n) return;
    const now = this.ctx.currentTime;
    if ((this.last[key] ?? -10) + (GAP[key] ?? 0.1) > now) return;
    this.last[key] = now;
    const i = n > 1 ? 1 + Math.floor(Math.random() * n) : 1;
    const buf = await this.buffer(`assets/sound/${key}${i}.ogg`);
    if (!buf) return;
    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    src.playbackRate.value = 0.94 + Math.random() * 0.12;
    const gain = this.ctx.createGain();
    let g = 1;
    let node = gain;
    if (x !== undefined && hx !== undefined) {
      const dx = x - hx, dy = y - hy;
      const d = Math.hypot(dx, dy);
      g = Math.max(0.12, 1 - d / 26);
      if (this.ctx.createStereoPanner) {
        const pan = this.ctx.createStereoPanner();
        // Screen right is the game's +x -y.
        pan.pan.value = Math.max(-0.8, Math.min(0.8, (dx - dy) / 18));
        gain.connect(pan);
        pan.connect(this.master);
        node = null;
      }
    }
    gain.gain.value = g;
    src.connect(gain);
    if (node) gain.connect(this.master);
    src.start();
  }

  async music(key) {
    this.wantMusic = key;
    if (!this.ctx || !this.musicOn || this.muted) return;
    if (key === this.trackKey) return;
    this.trackKey = key;
    const old = this.track;
    if (old) {
      old.gain.gain.setTargetAtTime(0, this.ctx.currentTime, 0.8);
      setTimeout(() => { try { old.src.stop(); } catch (e) { /* already stopped */ } }, 4000);
      this.track = null;
    }
    const file = this.musicFiles[key];
    if (!file) return;
    const buf = await this.buffer(`assets/music/${key}.ogg`);
    if (!buf || this.trackKey !== key) return;
    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    src.loop = true;
    const gain = this.ctx.createGain();
    gain.gain.value = 0;
    gain.gain.setTargetAtTime(1, this.ctx.currentTime, 1.2);
    src.connect(gain);
    gain.connect(this.musicGain);
    src.start();
    this.track = { src, gain };
  }
}
