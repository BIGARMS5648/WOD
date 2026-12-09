// Ashen Abyss (web): effects. The game names what happened (Game.lua G:Fx); this draws it with
// what the browser allows: flipbooks of effect art (assets/img/fx_*), real particles (embers, frost,
// sparks, blood, dust), lights that come and go with the fire, rings and runes on the ground and
// beams between points. Text (damage, banners) goes to the labels layer.
import * as THREE from 'three';
import { cloneSheet, sheetTexture } from './actors.js';

const ELEMENT_RGB = {
  fire: [1, 0.55, 0.2], cold: [0.55, 0.8, 1], light: [0.75, 0.82, 1], poison: [0.5, 1, 0.35], phys: [1, 0.9, 0.75],
  holy: [1, 0.9, 0.55], shadow: [0.7, 0.5, 1],
};
const BURST_ELEMENT = {
  fire_burst: 'fire', explosion: 'fire', fire_big: 'fire', cold_burst: 'cold', ice_hit: 'cold', poison_burst: 'poison',
  void_burst: 'shadow', gold_burst: 'holy', hit: 'phys', blood: 'blood', leaf_hit: 'poison', sparkle: 'light',
};

// The particle and decal pictures the effects (and missiles.js) draw with.
const SHEETS = ['p_claw', 'p_elec', 'p_fireblob', 'p_flare', 'p_glint', 'p_glow', 'p_ring', 'p_rune', 'p_scorch', 'p_slash',
  'p_smoke', 'p_trace', 'p_twirl'];

function texFile(file) {
  return cloneSheet(file);
}

// ---------------------------------------------------------------- particles
const PCAP = 6000;
const particleVert = `
attribute float size;
attribute vec4 pcolor;
varying vec4 vColor;
void main() {
  vColor = pcolor;
  vec4 mv = modelViewMatrix * vec4(position, 1.0);
  gl_PointSize = size * (520.0 / -mv.z);
  gl_Position = projectionMatrix * mv;
}`;
const particleFrag = `
uniform sampler2D tex;
varying vec4 vColor;
void main() {
  vec4 t = texture2D(tex, gl_PointCoord);
  gl_FragColor = vec4(vColor.rgb * t.rgb, vColor.a * t.a);
  if (gl_FragColor.a < 0.003) discard;
}`;

class Particles {
  constructor(scene, texName, blending) {
    this.n = 0;
    this.pos = new Float32Array(PCAP * 3);
    this.col = new Float32Array(PCAP * 4);
    this.size = new Float32Array(PCAP);
    this.vel = new Float32Array(PCAP * 3);
    this.life = new Float32Array(PCAP);
    this.max = new Float32Array(PCAP);
    this.base = new Float32Array(PCAP * 4);
    this.grav = new Float32Array(PCAP);
    this.grow = new Float32Array(PCAP);
    this.size0 = new Float32Array(PCAP);
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('pcolor', new THREE.BufferAttribute(this.col, 4).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('size', new THREE.BufferAttribute(this.size, 1).setUsage(THREE.DynamicDrawUsage));
    g.setDrawRange(0, 0);
    const m = new THREE.ShaderMaterial({
      uniforms: { tex: { value: texFile(texName) } }, vertexShader: particleVert, fragmentShader: particleFrag,
      transparent: true, depthWrite: false, blending,
    });
    this.points = new THREE.Points(g, m);
    this.points.frustumCulled = false;
    scene.add(this.points);
  }

  spawn(x, y, z, vx, vy, vz, life, size, r, g, b, a, grav = 0, grow = 0) {
    if (this.n >= PCAP) return;
    const i = this.n++;
    this.pos.set([x, y, z], i * 3);
    this.vel.set([vx, vy, vz], i * 3);
    this.life[i] = life; this.max[i] = life;
    this.base.set([r, g, b, a], i * 4);
    this.size0[i] = size; this.grav[i] = grav; this.grow[i] = grow;
  }

  update(dt) {
    let j = 0;
    for (let i = 0; i < this.n; i++) {
      const l = this.life[i] - dt;
      if (l <= 0) continue;
      const k = 1 - l / this.max[i];
      if (j !== i) {
        this.vel.copyWithin(j * 3, i * 3, i * 3 + 3);
        this.pos.copyWithin(j * 3, i * 3, i * 3 + 3);
        this.base.copyWithin(j * 4, i * 4, i * 4 + 4);
        this.max[j] = this.max[i]; this.size0[j] = this.size0[i]; this.grav[j] = this.grav[i]; this.grow[j] = this.grow[i];
      }
      this.life[j] = l;
      const p = j * 3;
      this.vel[p + 1] -= this.grav[j] * dt;
      this.vel[p] *= 1 - dt * 0.9; this.vel[p + 2] *= 1 - dt * 0.9;
      this.pos[p] += this.vel[p] * dt; this.pos[p + 1] += this.vel[p + 1] * dt; this.pos[p + 2] += this.vel[p + 2] * dt;
      if (this.pos[p + 1] < 0.02) { this.pos[p + 1] = 0.02; this.vel[p + 1] *= -0.25; }
      const c = j * 4, fade = k < 0.15 ? k / 0.15 : 1 - (k - 0.15) / 0.85;
      this.col[c] = this.base[c]; this.col[c + 1] = this.base[c + 1]; this.col[c + 2] = this.base[c + 2];
      this.col[c + 3] = this.base[c + 3] * Math.max(0, fade);
      this.size[j] = this.size0[j] * (1 + this.grow[j] * k);
      j++;
    }
    this.n = j;
    const g = this.points.geometry;
    g.setDrawRange(0, j);
    g.attributes.position.needsUpdate = true;
    g.attributes.pcolor.needsUpdate = true;
    g.attributes.size.needsUpdate = true;
  }
}

// ---------------------------------------------------------------- flipbooks and decals
// (laid over what is behind it by the sheet's own alpha, not added to it: added, it was lost on
// snow and sand and burned white on the hero)
const GATE_TINT = [1.05, 0.88, 0.58];
class Flip {
  constructor(fx, def, x, y, z, size, color, dur, follow, add = true, loop = false) {
    this.def = def;
    const t = texFile(def.file);
    t.repeat.set(1 / (def.cols || 4), 1 / (def.rows || 4));
    this.mat = new THREE.SpriteMaterial({ map: t, blending: add ? THREE.AdditiveBlending : THREE.NormalBlending, depthWrite: false, transparent: true });
    if (color) this.mat.color.setRGB(color[0], color[1], color[2]);
    this.sprite = new THREE.Sprite(this.mat);
    this.sprite.scale.set(size, size, 1);
    this.sprite.position.set(x, z, y);
    this.sprite.renderOrder = 5;
    fx.scene.add(this.sprite);
    this.t = 0; this.dur = dur; this.follow = follow; this.z = z; this.loop = loop;
  }
  update(dt, fx) {
    this.t += dt;
    const k = this.t / this.dur;
    const frames = this.def.frames || 16;
    const f = this.loop ? Math.floor(this.t * 16) % frames : Math.min(frames - 1, Math.floor(k * frames));
    const cols = this.def.cols || 4;
    const rows = this.def.rows || 4;
    this.mat.map.offset.set((f % cols) / cols, 1 - (Math.floor(f / cols) + 1) / rows);
    if (this.follow) {
      const p = fx.resolve(this.follow);
      // (back: that far behind the one it follows, away from the camera)
      if (p) this.sprite.position.set(p.x - (this.back || 0), this.z, p.y - (this.back || 0));
    }
    // (gain: a sheet whose alpha never passes a half, laid over the scene, shown more solid)
    this.mat.opacity = (this.gain || 1) * (this.loop ? Math.min(1, (1 - k) * 3) : 1);
    return this.t < this.dur;
  }
  dispose(fx) { fx.scene.remove(this.sprite); this.mat.map.dispose(); this.mat.dispose(); }
}

const flatPlane = new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2);
class Decal {
  constructor(fx, tex, x, y, size, color, dur, { grow = 0, add = true, spin = 0, fade = true, lift = 0.04, follow } = {}) {
    this.mat = new THREE.MeshBasicMaterial({ map: texFile(tex), transparent: true, depthWrite: false,
      blending: add ? THREE.AdditiveBlending : THREE.NormalBlending, polygonOffset: true, polygonOffsetFactor: -2 });
    this.mat.color.setRGB(color[0], color[1], color[2]);
    this.mesh = new THREE.Mesh(flatPlane, this.mat);
    this.mesh.position.set(x, lift, y);
    this.mesh.renderOrder = 2;
    fx.scene.add(this.mesh);
    Object.assign(this, { t: 0, dur, size, grow, spin, fade, follow });
    this.update(0, fx);
  }
  update(dt, fx) {
    this.t += dt;
    const k = Math.min(1, this.t / this.dur);
    const s = this.size * (this.grow ? (0.25 + 0.75 * k) : 1);
    this.mesh.scale.set(s, 1, s);
    this.mesh.rotation.y += this.spin * dt;
    if (this.follow) { const p = fx.resolve(this.follow); if (p) this.mesh.position.set(p.x, 0.04, p.y); }
    this.mat.opacity = this.fade ? 1 - k : 1;
    return this.t < this.dur;
  }
  dispose(fx) { fx.scene.remove(this.mesh); this.mat.map.dispose(); this.mat.dispose(); }
}

class Beam {
  constructor(fx, x0, y0, x1, y1, lift, color, dur) {
    this.geo = new THREE.BufferGeometry();
    this.geo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(12), 3));
    this.geo.setAttribute('uv', new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 0, 1, 1, 1]), 2));
    this.geo.setIndex([0, 2, 1, 1, 2, 3]);
    this.mat = new THREE.MeshBasicMaterial({ map: texFile('p_elec'), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide });
    this.mat.color.setRGB(color[0] * 1.6, color[1] * 1.6, color[2] * 1.6);
    this.mesh = new THREE.Mesh(this.geo, this.mat);
    this.mesh.frustumCulled = false;
    this.mesh.renderOrder = 6;
    fx.scene.add(this.mesh);
    this.a = new THREE.Vector3(x0, lift, y0); this.b = new THREE.Vector3(x1, lift, y1);
    this.t = 0; this.dur = dur;
  }
  update(dt, fx) {
    this.t += dt;
    const k = this.t / this.dur;
    const dir = this.b.clone().sub(this.a);
    const side = dir.clone().cross(fx.camForward).normalize().multiplyScalar(0.45 * (1 - k * 0.5));
    const p = this.geo.attributes.position.array;
    const a0 = this.a.clone().add(side), a1 = this.a.clone().sub(side), b0 = this.b.clone().add(side), b1 = this.b.clone().sub(side);
    p.set([a0.x, a0.y, a0.z, b0.x, b0.y, b0.z, a1.x, a1.y, a1.z, b1.x, b1.y, b1.z]);
    this.geo.attributes.position.needsUpdate = true;
    this.mat.opacity = 1 - k;
    this.mat.map.offset.x = Math.random();
    return this.t < this.dur;
  }
  dispose(fx) { fx.scene.remove(this.mesh); this.geo.dispose(); this.mat.map.dispose(); this.mat.dispose(); }
}

// ---------------------------------------------------------------- lights that come and go
const POOL = 8;
const LIGHT_MIN_H = 1.9;
class LightPool {
  constructor(scene) {
    this.lights = [];
    for (let i = 0; i < POOL; i++) {
      const l = new THREE.PointLight(0xffffff, 0, 8, 2);
      l.position.set(0, -100, 0);
      scene.add(l);
      this.lights.push(l);
    }
    this.requests = [];
  }
  // A light wanted this frame (brightest and nearest win).
  want(x, y, z, color, power, radius) { this.requests.push({ x, y, z, color, power, radius }); }
  apply(hx, hy) {
    const r = this.requests;
    r.sort((a, b) => (b.power / (1 + Math.hypot(b.x - hx, b.y - hy) * 0.1)) - (a.power / (1 + Math.hypot(a.x - hx, a.y - hy) * 0.1)));
    for (let i = 0; i < POOL; i++) {
      const l = this.lights[i], q = r[i];
      if (q) {
        // (never lower than over a head: a blow's flash at a shield's height, a hand from its face,
        // burned the Templar's shield to a white board, the light falling off with the square of
        // that hand's breadth; from higher, a little stronger and reaching as far, the ground round
        // it is lit much as before)
        const h = Math.max(q.z, LIGHT_MIN_H);
        l.position.set(q.x, h, q.y);
        l.color.setHex(q.color);
        l.intensity = q.power * 18 * (h / Math.max(q.z, 0.3));
        l.distance = q.radius + (h - q.z);
      } else {
        l.intensity = 0;
      }
    }
    this.requests = [];
  }
}

// ---------------------------------------------------------------- the effects layer
export class Fx {
  constructor(scene, data, labels) {
    this.scene = scene;
    this.data = data;
    this.labels = labels;
    this.list = [];
    this.add = new Particles(scene, 'p_glow', THREE.AdditiveBlending);
    this.smoke = new Particles(scene, 'p_smoke', THREE.NormalBlending);
    this.lights = new LightPool(scene);
    this.flashes = [];
    this.camForward = new THREE.Vector3(0, 0, -1);
    this.resolve = () => null;
    this.fxDefs = data.art.fx || {};
    this.groundDefs = data.art.ground || {};
    // Every effect's picture is asked for now (some 2 MB in all): an area's first fireball shows its
    // flames at once, not an empty card for the frames its picture takes to arrive.
    for (const d of [...Object.values(this.fxDefs), ...Object.values(this.groundDefs)]) if (d && d.file) sheetTexture(d.file);
    for (const f of SHEETS) sheetTexture(f);
  }

  flash(x, y, z, color, power, radius, dur) { this.flashes.push({ x, y, z, color, power, radius, dur, t: 0 }); }

  burst(x, y, z, kind, size = 2, color) {
    const el = BURST_ELEMENT[kind] || 'phys';
    const blow = kind === 'hit';
    const n = Math.min(80, Math.round((10 + size * 10) * (blow ? 0.45 : 1)));
    if (el === 'blood') {
      for (let i = 0; i < n * 0.7; i++) {
        const a = Math.random() * Math.PI * 2, s = 1 + Math.random() * 3;
        this.smoke.spawn(x, z, y, Math.cos(a) * s, 1 + Math.random() * 3, Math.sin(a) * s, 0.5 + Math.random() * 0.4,
          0.12 + Math.random() * 0.12, 0.35, 0.02, 0.01, 0.95, 12);
      }
      return;
    }
    const c = color || ELEMENT_RGB[el] || [1, 1, 1];
    // Sparks thrown out (fewer and dimmer for a poison cloud, which is smoke more than light).
    const glow = el === 'poison' ? 0.45 : 0.85;
    for (let i = 0; i < n * (el === 'poison' ? 0.5 : 1); i++) {
      const a = Math.random() * Math.PI * 2, s = (0.5 + Math.random() * 2.5) * size * 0.8;
      const up = el === 'fire' ? 1.5 + Math.random() * 3 : 0.5 + Math.random() * 2;
      this.add.spawn(x, z, y, Math.cos(a) * s, up, Math.sin(a) * s, 0.35 + Math.random() * 0.6,
        0.1 + Math.random() * 0.18, c[0], c[1], c[2], glow, el === 'fire' ? -1.5 : (el === 'cold' ? 5 : 2), el === 'fire' ? -0.6 : 0);
    }
    if (el === 'fire' || el === 'shadow' || el === 'poison') {
      // (a spore's cloud stays low and thin: twenty broad puffs over the fight hid it in a pale fog)
      const pz = el === 'poison';
      for (let i = 0; i < n * (pz ? 0.14 : 0.3); i++) {
        const a = Math.random() * Math.PI * 2, s = Math.random() * size * 0.6;
        const g = pz ? [0.2, 0.32, 0.13] : [0.12, 0.1, 0.09];
        this.smoke.spawn(x, z + 0.3, y, Math.cos(a) * s, pz ? 0.3 + Math.random() * 0.5 : 0.6 + Math.random(), Math.sin(a) * s, 1 + Math.random() * 0.8,
          0.5 + Math.random() * 0.5 * (pz ? Math.min(size, 3) : size), g[0], g[1], g[2], pz ? 0.3 : 0.45, -0.3, 1.8);
      }
    }
    // The flash lights the ground round it, not the whole screen.
    const lc = new THREE.Color(c[0], c[1], c[2]).getHex();
    this.flash(x, y, z + 0.6, lc, Math.min(1.6, 0.6 + size * 0.2) * (el === 'poison' || blow ? 0.5 : 1), 3 + size * 1.2, 0.3);
  }

  // A flipbook that stays (a portal's swirl over its spot) until dropped.
  keep(key, x, y, z, size) {
    const def = this.fxDefs[key];
    if (!def) return null;
    const f = new Flip(this, def, x, y, z, size, GATE_TINT, Infinity, null, false, true);
    f.gain = 1.8;
    this.list.push(f);
    return f;
  }
  drop(f) { if (f) f.dur = 0; }

  // Everything still burning, drifting or lit is let go when the hero leaves an area: a poison cloud
  // or a dying blast must not hang for a breath at the old area's coordinates in the new one.
  clear() {
    for (const f of this.list) f.dispose(this);
    this.list = [];
    for (const p of [this.add, this.smoke]) { p.n = 0; p.points.geometry.setDrawRange(0, 0); }
    this.flashes = [];
  }

  // A queued game event.
  event(e) {
    const ty = e.type;
    const pos = e.follow ? this.resolve(e.follow) : null;
    const x = pos ? pos.x : e.x, y = pos ? pos.y : e.y;
    const lift = e.lift || 0;
    if (ty === 'burst') {
      const g = this.groundDefs[e.key];
      if (g) {
        this.list.push(new GroundFlip(this, g, x, y, e.size || g.size, e.color, e.dur || 0.5));
      } else {
        const def = this.fxDefs[e.key];
        if (def) {
          // A big blast is wide, not taller than a man and a half; its colour a little under white.
          // (a blow's spark is smaller and warmer: struck beside the hero, a white star a metre and
          // a half across burned the hero out of sight under the bloom at every swing)
          const blow = e.key === 'hit';
          const sz = Math.min(e.key === 'poison_burst' ? 3.2 : (blow ? 1 : 4.2), (e.size || 2) * (blow ? 0.6 : 0.9));
          const c = e.color || (blow ? [1, 0.8, 0.58] : [1, 1, 1]);
          const dim = e.key === 'poison_burst' ? 0.6 : (blow ? 0.5 : 0.85);
          this.list.push(new Flip(this, def, x, y, lift + Math.min(0.6, sz * 0.3), sz, [c[0] * dim, c[1] * dim, c[2] * dim],
            e.dur || 0.5, null, true));
        }
        this.burst(x, y, lift + 0.5, e.key, e.size || 2, e.color);
      }
    } else if (ty === 'loop') {
      const def = this.fxDefs[e.key];
      // (a portal's swirl opening behind the hero as the scroll is read, in its own dim gold: at full
      // white it burned into a pale ball over the hero)
      const gate = e.key === 'portal_gold' || e.key === 'portal';
      if (def) {
        const f = new Flip(this, def, x, y, gate ? 1.35 : 0.9, (e.size || 2) * (gate ? 1.2 : 1), e.color || (gate ? GATE_TINT : null), e.dur || 1, e.follow, !gate, true);
        if (gate) { f.back = 0.35; f.gain = 1.8; }
        this.list.push(f);
      }
    } else if (ty === 'shock') {
      const c = e.color || [1, 1, 1];
      this.list.push(new Decal(this, 'p_ring', x, y, e.size || 3, c, e.dur || 0.35, { grow: 1 }));
      this.list.push(new Decal(this, 'p_scorch', x, y, (e.size || 3) * 0.8, [0.25, 0.22, 0.2], 1.2, { add: false }));
      this.flash(x, y, 0.8, new THREE.Color(c[0], c[1], c[2]).getHex(), 1.5, (e.size || 3) * 1.5, 0.25);
      for (let i = 0; i < 24; i++) {
        const a = (i / 24) * Math.PI * 2, s = (e.size || 3) * 2.2;
        this.add.spawn(x, 0.2, y, Math.cos(a) * s, 0.5, Math.sin(a) * s, 0.35, 0.18, c[0], c[1], c[2], 0.8, 0);
      }
    } else if (ty === 'beam') {
      this.list.push(new Beam(this, e.x0, e.y0, e.x1, e.y1, lift, e.color || [1, 1, 1], 0.28));
      const c = e.color || [1, 1, 1];
      this.flash(e.x1, e.y1, lift, new THREE.Color(c[0], c[1], c[2]).getHex(), 1.6, 6, 0.2);
      for (let i = 0; i < 10; i++) this.add.spawn(e.x1, lift, e.y1, (Math.random() - 0.5) * 6, Math.random() * 3, (Math.random() - 0.5) * 6, 0.3, 0.1, c[0], c[1], c[2], 1, 6);
    } else if (ty === 'slash') {
      const d = new Decal(this, 'p_slash', x, y, (e.size || 2) * 1.1, [1, 0.95, 0.85], 0.22, { lift: lift + 0.6 });
      d.mesh.rotation.y = -Math.atan2(e.dy || 0, e.dx || 1);
      this.list.push(d);
    } else if (ty === 'spin') {
      this.list.push(new Decal(this, 'p_twirl', x, y, e.size || 4, [1, 0.9, 0.7], e.dur || 0.45, { spin: -26, follow: e.follow }));
      const def = this.fxDefs.tornado;
      if (def) this.list.push(new Flip(this, def, x, y, 1.2, (e.size || 4) * 0.8, null, e.dur || 0.45, e.follow, true));
    } else if (ty === 'claw') {
      const def = { file: 'p_claw', cols: 1, rows: 1, frames: 1 };
      this.list.push(new Flip(this, def, x, y, lift + 0.7, 1.4, [1, 0.3, 0.25], 0.25, null, false));
    } else if (ty === 'text') {
      this.labels.floatText(x, y, lift + 1.4, e.text, e.r ?? 1, e.g ?? 1, e.b ?? 1, e.big);
    } else if (ty === 'warn') {
      this.labels.floatText(x, y, 2.6, '!', 1, 0.3, 0.2, true);
    }
  }

  update(dt, hero) {
    for (let i = this.list.length - 1; i >= 0; i--) {
      if (!this.list[i].update(dt, this)) { this.list[i].dispose(this); this.list.splice(i, 1); }
    }
    this.add.update(dt);
    this.smoke.update(dt);
    for (let i = this.flashes.length - 1; i >= 0; i--) {
      const f = this.flashes[i];
      f.t += dt;
      if (f.t >= f.dur) { this.flashes.splice(i, 1); continue; }
      this.lights.want(f.x, f.y, f.z, f.color, f.power * (1 - f.t / f.dur), f.radius);
    }
    this.lights.apply(hero.x, hero.y);
  }
}

// A ground effect (frames in cells, laid flat or standing).
class GroundFlip {
  constructor(fx, def, x, y, size, color, dur) {
    this.def = def;
    const t = texFile(def.file);
    t.repeat.set(def.sw / def.W, def.sh / def.H);
    this.mat = new THREE.SpriteMaterial({ map: t, transparent: true, depthWrite: false,
      blending: def.add ? THREE.AdditiveBlending : THREE.NormalBlending });
    if (color) this.mat.color.setRGB(color[0], color[1], color[2]);
    this.sprite = new THREE.Sprite(this.mat);
    const s = size || def.size;
    this.sprite.scale.set(s, s * def.sh / def.sw, 1);
    this.sprite.center.set(def.ax, 1 - def.ay);
    this.sprite.position.set(x, 0.05, y);
    fx.scene.add(this.sprite);
    this.t = 0; this.dur = dur;
  }
  update(dt) {
    this.t += dt;
    const k = this.t / this.dur, d = this.def;
    const f = Math.min(d.frames - 1, Math.floor(k * d.frames));
    const col = f % d.cols, row = Math.floor(f / d.cols);
    this.mat.map.offset.set((col * d.cw) / d.W, 1 - (row * d.ch + d.sh) / d.H);
    this.mat.opacity = Math.min(1, (1 - k) * 4);
    return this.t < this.dur;
  }
  dispose(fx) { fx.scene.remove(this.sprite); this.mat.map.dispose(); this.mat.dispose(); }
}
