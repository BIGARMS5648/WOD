// Ashen Abyss (web): sound. Effects through Web Audio, panned and softened by where they happen
// relative to the hero; music crossfades between places.
const GAP = { hit: 0.08, swing: 0.12, shoot: 0.1, coins: 0.15, pick: 0.15, hurt: 0.5, block: 0.2, click: 0.05,
  die_beast: 0.12, die_undead: 0.12, die_slime: 0.12, die_goblin: 0.12, die_brute: 0.15, die_bug: 0.12,
  boom: 0.12, quake: 0.15, fire: 0.12, frost: 0.12, shock: 0.12, roar: 1.5, boss: 4, level: 1, quest: 1,
  effort: 0.8, shout: 1.5, grunt: 0.6, dying: 3,
  effort_f: 0.8, shout_f: 1.5, grunt_f: 0.6, hurt_f: 0.5, dying_f: 3,
  atk_beast: 0.25, atk_undead: 0.3, atk_slime: 0.25, atk_goblin: 0.25, atk_brute: 0.3, atk_bug: 0.2 };

// Each sound's own level, in dB, measured (loudest 400 ms, EBU R128) and set against the others of
// its kind and the mix: a slime's bite came 8 dB under any other creature's, a ring falling 6 dB
// under any other piece, and one of four coin sounds 11 dB under the rest. None is raised past a
// peak of -1 dBFS.
const TRIM = {
  atk_brute3: 3.2, atk_bug2: 3.9, atk_bug3: 5.5, atk_slime1: 9.6, atk_slime2: 10, atk_slime3: 4.6,
  atk_slime4: 6.6, atk_slime5: 4.5, atk_slime6: 4.8, block1: 5.3, boom1: -2.1, chest1: 5.0, chest2: 4.7,
  chest3: -4.5, coins4: 6.2, crit3: -3.7, die_beast3: 2.2, die_brute3: -2.6, die_bug2: -2.8, die_bug3: 2.5,
  die_goblin3: -4.0, die_slime3: -2.3, die_undead3: -2.1, drop_cloth3: 5.3, drop_metal1: 3.3,
  drop_metal2: 4.0, drop_metal4: -3.5, drop_ring1: 8.5, drop_ring2: 4.9, effort1: 2.6, effort7: 2.7,
  effort_f6: 2.9, fire2: -3.8, flesh3: 4.1, gem1: 2.9, gem2: 5.1, hit1: 2.0, hit3: -2.0, hurt_f6: -3.8,
  page1: 5.5, pick3: 2.1, portal1: 7.2, quake1: 2.2, roar1: -2.4, shock1: -2.9, shock2: 2.9, shoot3: 5.6,
  slam1: -4.2
};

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
    this.beds = {};
    this.ambienceVolume = 0.7;
    this.nextWave = 0;
    // The player's own levels, kept between visits.
    try {
      const o = JSON.parse(localStorage.getItem('ashen-abyss-audio') || 'null');
      if (o) {
        this.volume = o.fx ?? this.volume; this.musicVolume = o.music ?? this.musicVolume;
        this.ambienceVolume = o.amb ?? this.ambienceVolume; this.muted = !!o.muted;
      }
    } catch (e) { /* storage unavailable */ }
  }

  // Sets a level (fx, amb, music: 0..1) or muting, applies it at once and remembers it.
  set(what, v) {
    if (what === 'fx') this.volume = v;
    else if (what === 'amb') this.ambienceVolume = v;
    else if (what === 'music') this.musicVolume = v;
    else if (what === 'muted') this.muted = !!v;
    if (this.ctx) {
      const now = this.ctx.currentTime;
      this.master.gain.setTargetAtTime(this.muted ? 0 : this.volume, now, 0.05);
      this.ambGain.gain.setTargetAtTime(this.ambienceVolume, now, 0.05);
      this.musicGain.gain.setTargetAtTime(this.muted ? 0 : this.musicVolume, now, 0.05);
      if (!this.muted && this.wantMusic && !this.track) { this.trackKey = null; this.music(this.wantMusic); }
    }
    try {
      localStorage.setItem('ashen-abyss-audio', JSON.stringify({ fx: this.volume, music: this.musicVolume, amb: this.ambienceVolume, muted: this.muted }));
    } catch (e) { /* storage unavailable */ }
  }

  // Browsers start sound only after the player has done something.
  unlock() {
    if (this.ctx) { if (this.ctx.state === 'suspended') this.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    this.ctx = new AC();
    // Everything heard passes a limiter at the end: a fight's blows, cries and spells landing
    // together summed past full scale (sixteen of them within half a second: +2.9 dB, crackling).
    // Below its threshold it leaves the sound as it was - the gain after it takes back the
    // make-up gain a compressor adds of itself (1.85 dB at this setting).
    let out = this.ctx.destination;
    if (this.ctx.createDynamicsCompressor) {
      const lim = this.ctx.createDynamicsCompressor();
      lim.threshold.value = -4; lim.knee.value = 2; lim.ratio.value = 20;
      lim.attack.value = 0.001; lim.release.value = 0.12;
      const post = this.ctx.createGain();
      post.gain.value = 10 ** (-1.85 / 20);
      lim.connect(post);
      post.connect(this.ctx.destination);
      out = lim;
    }
    this.master = this.ctx.createGain();
    this.master.gain.value = this.muted ? 0 : this.volume;
    this.master.connect(out);
    this.musicGain = this.ctx.createGain();
    this.musicGain.gain.value = this.muted ? 0 : this.musicVolume;
    this.musicGain.connect(out);
    this.ambGain = this.ctx.createGain();
    this.ambGain.gain.value = this.ambienceVolume;
    this.ambGain.connect(this.master);
    if (this.wantMusic) this.music(this.wantMusic);
  }

  // A sound's samples, kept by its .ogg name. Safari on iPhones and iPads before iOS 17.4 decodes
  // no Ogg Vorbis, and up to 18.3 only some: there the game played in silence. Where the browser
  // says it cannot play Vorbis, the AAC copy written beside each one (tools/make_m4a.py) is fetched
  // instead; and whichever of the two fails to decode, the other is tried and kept to from then on
  // (a browser's own word on what it plays is not always right).
  async buffer(url) {
    if (this.buffers.has(url)) return this.buffers.get(url);
    const decode = (u) => fetch(u).then((r) => { if (!r.ok) throw new Error(String(r.status)); return r.arrayBuffer(); })
      .then((b) => new Promise((ok, no) => {
        // (the callbacks too: older Safari's decodeAudioData returns no promise)
        const p = this.ctx.decodeAudioData(b, ok, no);
        if (p && p.catch) p.catch(() => {});
      }));
    const alt = url.replace(/\.ogg$/, '.m4a');
    if (this.aac === undefined) {
      let ogg = '';
      try { ogg = document.createElement('audio').canPlayType('audio/ogg; codecs="vorbis"'); } catch (e) { /* no media element */ }
      this.aac = !ogg;
    }
    const first = this.aac ? alt : url, other = this.aac ? url : alt;
    const pr = decode(first).catch((e) => {
      if (first === other) throw e;
      return decode(other).then((b) => { this.aac = other === alt; return b; });
    }).catch(() => null);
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
    const trim = TRIM[key + i];
    gain.gain.value = trim ? g * 10 ** (trim / 20) : g;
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
    // (a piece no longer playing is let go once faded: the seven pieces, each kept decoded once
    // heard, came to half a gigabyte of memory by the fifth act; the next visit decodes it again)
    const drop = (url) => { if (url !== `assets/music/${this.trackKey}.ogg`) this.buffers.delete(url); };
    if (old) {
      old.gain.gain.setTargetAtTime(0, this.ctx.currentTime, 0.8);
      setTimeout(() => { try { old.src.stop(); } catch (e) { /* already stopped */ } drop(old.url); }, 4000);
      this.track = null;
    }
    const file = this.musicFiles[key];
    if (!file) return;
    const url = `assets/music/${key}.ogg`;
    const buf = await this.buffer(url);
    if (!buf || this.trackKey !== key) { drop(url); return; }
    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    src.loop = true;
    const gain = this.ctx.createGain();
    gain.gain.value = 0;
    // (the dungeons' piece came 3.4 dB under the others - measured, EBU R128 - and the music fell away
    // going down a stair)
    gain.gain.setTargetAtTime(key === 'dungeon' ? 1.45 : 1, this.ctx.currentTime, 1.2);
    src.connect(gain);
    gain.connect(this.musicGain);
    src.start();
    this.track = { src, gain, url };
  }

  // The air of the place under the music: loops of rain, wind or a cave's hum, and the crackle of
  // the nearest fire, each at the level the scene asks for (want: name -> 0..1, beds left out fall
  // silent); on the coast a wave breaks now and then.
  ambience(want) {
    if (!this.ctx) return;
    const now = this.ctx.currentTime;
    for (const name of ['rain', 'wind', 'cave', 'fire']) {
      const v = this.muted ? 0 : (want[name] || 0);
      let b = this.beds[name];
      if (!b) {
        if (v <= 0.01) continue;
        b = this.beds[name] = { gain: this.ctx.createGain(), src: null, level: 0 };
        b.gain.gain.value = 0;
        b.gain.connect(this.ambGain);
        this.buffer(`assets/ambience/${name}.ogg`).then((buf) => {
          if (!buf) return;
          const src = this.ctx.createBufferSource();
          src.buffer = buf;
          src.loop = true;
          src.connect(b.gain);
          // (each loop starts somewhere in its length, so two visits do not sound the same)
          src.start(0, Math.random() * buf.duration);
          b.src = src;
        });
      }
      if (Math.abs(b.level - v) > 0.01) {
        b.level = v;
        b.gain.gain.setTargetAtTime(v, now, name === 'fire' ? 0.25 : 1.2);
      }
    }
    if (want.waves && !this.muted && now > this.nextWave) {
      this.nextWave = now + 5 + Math.random() * 7;
      this.buffer(`assets/ambience/wave${1 + Math.floor(Math.random() * 2)}.ogg`).then((buf) => {
        if (!buf) return;
        const src = this.ctx.createBufferSource();
        src.buffer = buf;
        src.playbackRate.value = 0.85 + Math.random() * 0.25;
        const g = this.ctx.createGain();
        g.gain.value = 0.35 + Math.random() * 0.3;
        let node = g;
        if (this.ctx.createStereoPanner) {
          const pan = this.ctx.createStereoPanner();
          pan.pan.value = (Math.random() - 0.5) * 1.2;
          g.connect(pan);
          node = pan;
        }
        node.connect(this.ambGain);
        src.connect(g);
        src.start();
      });
    }
  }

  // One footstep on the given ground (stone, sand, snow, leaves), a little different each time.
  async step(surface, vol = 0.3) {
    if (this.muted || !this.ctx) return;
    const n = { stone: 6, sand: 6, snow: 6, leaves: 3 }[surface];
    if (!n) return;
    let i = 1 + Math.floor(Math.random() * n);
    if (i === this.lastStep && n > 1) i = (i % n) + 1;
    this.lastStep = i;
    const buf = await this.buffer(`assets/steps/${surface}${i}.ogg`);
    if (!buf) return;
    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    src.playbackRate.value = 0.92 + Math.random() * 0.16;
    const g = this.ctx.createGain();
    // (stone 4 dB over the soft grounds as recorded: a little over them still, as it rings)
    g.gain.value = vol * (surface === 'stone' ? 0.8 : 1) * (0.8 + Math.random() * 0.4);
    src.connect(g);
    g.connect(this.master);
    src.start();
  }
}
