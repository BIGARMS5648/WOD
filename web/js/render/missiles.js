// Ashen Abyss (web): things in flight. Each kind of missile the game names (pr.fx: arrow, firebolt,
// ice, venom, spark, bone, knife, axe, hammer, twister) gets a body (a small 3D arrow, blade or
// crystal), a glowing core (a sprite of the effect art), a flipbook where the art has one (fire, void,
// the twister), a ribbon of light behind it and what it sheds on the way (flames, frost, drips,
// sparks). The game's own element picks the colour when the fx key says nothing of it.
import * as THREE from 'three';
import { cloneSheet } from './actors.js';

const RGB = {
  fire: [1, 0.5, 0.16], cold: [0.5, 0.8, 1], light: [0.72, 0.8, 1], poison: [0.42, 0.95, 0.28], phys: [0.95, 0.88, 0.72],
  holy: [1, 0.85, 0.45], shadow: [0.62, 0.42, 1],
};

// fx key -> look. body: a mesh; core: a sprite (texture, size); flip: an effect flipbook (key, size);
// trail: ribbon width and strength; emit: what it sheds; light: the light it carries; spin: turns
// a second (end over end).
const LOOK = {
  arrow: { body: 'arrow', trail: [0.05, 0.28] },
  bone: { body: 'bone', trail: [0.07, 0.3] },
  knife: { body: 'knife', scale: 1.7, spin: 22, trail: [0.06, 0.26] },
  axe: { body: 'axe', scale: 1.6, spin: 15, trail: [0.09, 0.26] },
  bola: { body: 'axe', scale: 1.5, spin: 18, trail: [0.07, 0.22] },
  hammer: { body: 'hammer', spin: 13, core: ['p_glow', 0.8], el: 'holy', trail: [0.14, 0.45], light: 0.8, emit: 'glint' },
  firebolt: { flip: ['fire_orb', 1.15], flipTint: [1, 0.55, 0.25], core: ['p_glow', 0.42], coreTint: [1, 0.72, 0.38],
    swirl: [['p_fireblob', 0.95, [1, 0.42, 0.08], 9], ['p_fireblob', 0.7, [1, 0.62, 0.18], -13]],
    el: 'fire', color: [1, 0.36, 0.08], trail: [0.3, 0.8], light: 1.3, emit: 'flame', rate: 2.6 },
  fire_orb: { flip: ['fire_orb', 0.95], flipTint: [1, 0.55, 0.25], core: ['p_glow', 0.36], coreTint: [1, 0.72, 0.38],
    swirl: [['p_fireblob', 0.8, [1, 0.42, 0.08], 9], ['p_fireblob', 0.6, [1, 0.62, 0.18], -13]],
    el: 'fire', color: [1, 0.36, 0.08], trail: [0.26, 0.75], light: 1.1, emit: 'flame', rate: 2.2 },
  ice: { body: 'shard', core: ['p_glint', 0.85], el: 'cold', trail: [0.16, 0.45], light: 0.7, emit: 'frost' },
  venom: { core: ['p_fireblob', 0.62], el: 'poison', trail: [0.18, 0.45], light: 0.5, emit: 'drip', blob: true },
  spark: { core: ['p_elec', 0.9], core2: ['p_flare', 0.45], el: 'light', color: [0.5, 0.56, 1], trail: [0.1, 0.5], light: 0.8, emit: 'spark', jitter: true },
  twister: { flip: ['tornado', 2.5], el: 'phys', light: 0, emit: 'dust', ground: true, flipTint: [0.8, 0.9, 1] },
  void: { flip: ['void_orb', 1.1], core: ['p_glow', 1.2], el: 'shadow', trail: [0.3, 0.7], light: 1.0, emit: 'mote' },
};
// An element's look when the fx key is a plain arrow (a fire arrow from the hireling, a trap's dart).
const BY_ELEMENT = { fire: 'fire_orb', cold: 'ice', light: 'spark', poison: 'venom', shadow: 'void' };

// ---------------------------------------------------------------- bodies (shared geometry)
let BODIES = null;
function bodies() {
  if (BODIES) return BODIES;
  const wood = new THREE.MeshStandardMaterial({ color: 0x5e4128, roughness: 0.8 });
  const iron = new THREE.MeshStandardMaterial({ color: 0x9aa0a8, roughness: 0.35, metalness: 0.75 });
  const dark = new THREE.MeshStandardMaterial({ color: 0x2a211b, roughness: 0.9 });
  const feather = new THREE.MeshStandardMaterial({ color: 0xcfc6b4, roughness: 0.9, side: THREE.DoubleSide });
  const bone = new THREE.MeshStandardMaterial({ color: 0xd8cfb8, roughness: 0.7 });
  const gold = new THREE.MeshStandardMaterial({ color: 0xffcf6a, emissive: 0xb07a20, emissiveIntensity: 1.4, roughness: 0.3, metalness: 0.8 });
  const ice = new THREE.MeshStandardMaterial({ color: 0xcdeeff, emissive: 0x3b8ec8, emissiveIntensity: 1.1, roughness: 0.08,
    metalness: 0.1, transparent: true, opacity: 0.88 });
  const part = (geo, mat) => new THREE.Mesh(geo, mat);
  // Everything points along +x.
  const arrow = () => {
    const g = new THREE.Group();
    g.add(part(new THREE.CylinderGeometry(0.016, 0.016, 0.82, 5).rotateZ(Math.PI / 2), wood));
    g.add(part(new THREE.ConeGeometry(0.045, 0.15, 6).rotateZ(-Math.PI / 2).translate(0.48, 0, 0), iron));
    const f = new THREE.PlaneGeometry(0.2, 0.07).translate(-0.32, 0.035, 0);
    g.add(part(f, feather));
    g.add(part(f.clone().rotateX(Math.PI * 2 / 3), feather));
    g.add(part(f.clone().rotateX(-Math.PI * 2 / 3), feather));
    return g;
  };
  const boneSpike = () => {
    const g = new THREE.Group();
    g.add(part(new THREE.CylinderGeometry(0.012, 0.055, 0.78, 6).rotateZ(-Math.PI / 2), bone));
    g.add(part(new THREE.SphereGeometry(0.06, 6, 5).translate(-0.4, 0, 0), bone));
    return g;
  };
  const knife = () => {
    const g = new THREE.Group();
    g.add(part(new THREE.BoxGeometry(0.3, 0.012, 0.06).translate(0.1, 0, 0), iron));
    g.add(part(new THREE.ConeGeometry(0.03, 0.08, 4).rotateZ(-Math.PI / 2).scale(1, 0.3, 1).translate(0.29, 0, 0), iron));
    g.add(part(new THREE.CylinderGeometry(0.02, 0.02, 0.13, 6).rotateZ(Math.PI / 2).translate(-0.11, 0, 0), dark));
    return g;
  };
  const axe = (head) => () => {
    const g = new THREE.Group();
    g.add(part(new THREE.CylinderGeometry(0.02, 0.022, 0.55, 6).rotateZ(Math.PI / 2), head === gold ? gold : wood));
    g.add(part(new THREE.BoxGeometry(0.1, 0.03, 0.22).translate(0.22, 0, 0.06), head));
    return g;
  };
  const shard = () => {
    const g = new THREE.Group();
    const m = part(new THREE.OctahedronGeometry(0.11, 0).scale(3.4, 0.9, 0.9), ice);
    g.add(m);
    const s = part(new THREE.OctahedronGeometry(0.06, 0).scale(2.4, 1, 1).translate(-0.16, 0.05, 0.03), ice);
    g.add(s);
    return g;
  };
  BODIES = { arrow, bone: boneSpike, knife, axe: axe(iron), hammer: axe(gold), shard };
  return BODIES;
}

// ---------------------------------------------------------------- the ribbon behind
const TRAIL_N = 12;
const trailVert = `
attribute float side;
attribute float along;
varying float vSide;
varying float vAlong;
void main() {
  vSide = side; vAlong = along;
  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
}`;
const trailFrag = `
uniform vec3 uColor;
uniform float uAlpha;
varying float vSide;
varying float vAlong;
void main() {
  float across = 1.0 - abs(vSide);
  float a = across * across * (1.0 - vAlong) * (1.0 - vAlong) * uAlpha;
  // A white-hot middle that takes the colour towards the edges.
  vec3 c = mix(uColor, vec3(1.0), across * across * across * 0.3 * (1.0 - vAlong));
  gl_FragColor = vec4(c * a, a);
}`;
// (the points it has passed are kept for this many frames; the ribbon is drawn through them at
// even spacing over no more than maxLen of its path, however fast or slow the frames come: at a few
// frames a second a ribbon of frames reached back to the caster like a drawn line)
const TRAIL_KEEP = 32;
class Trail {
  constructor(scene, color, width, alpha, maxLen) {
    const n = TRAIL_N;
    this.maxLen = maxLen;
    this.at = [];
    for (let i = 0; i < n; i++) this.at.push(new THREE.Vector3());
    this.pts = [];
    this.geo = new THREE.BufferGeometry();
    this.pos = new Float32Array(n * 2 * 3);
    const side = new Float32Array(n * 2), along = new Float32Array(n * 2);
    for (let i = 0; i < n; i++) { side[i * 2] = -1; side[i * 2 + 1] = 1; along[i * 2] = along[i * 2 + 1] = i / (n - 1); }
    this.geo.setAttribute('position', new THREE.BufferAttribute(this.pos, 3).setUsage(THREE.DynamicDrawUsage));
    this.geo.setAttribute('side', new THREE.BufferAttribute(side, 1));
    this.geo.setAttribute('along', new THREE.BufferAttribute(along, 1));
    const idx = [];
    for (let i = 0; i < n - 1; i++) { const a = i * 2; idx.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
    this.geo.setIndex(idx);
    this.mat = new THREE.ShaderMaterial({
      uniforms: { uColor: { value: new THREE.Vector3(color[0], color[1], color[2]) }, uAlpha: { value: alpha } },
      vertexShader: trailVert, fragmentShader: trailFrag, transparent: true, depthWrite: false,
      blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor, side: THREE.DoubleSide,
    });
    this.mesh = new THREE.Mesh(this.geo, this.mat);
    this.mesh.frustumCulled = false;
    this.mesh.renderOrder = 6;
    this.width = width;
    scene.add(this.mesh);
  }
  push(p) {
    const last = this.pts[0];
    if (last && last.distanceToSquared(p) < 0.0025) { last.copy(p); return; }
    this.pts.unshift(p.clone());
    if (this.pts.length > TRAIL_KEEP) this.pts.length = TRAIL_KEEP;
  }
  // The points of the ribbon: evenly along the path behind the head, as far back as maxLen.
  resample() {
    const pts = this.pts, n = TRAIL_N;
    let total = 0;
    for (let i = 0; i < pts.length - 1; i++) total += pts[i].distanceTo(pts[i + 1]);
    const len = Math.min(total, this.maxLen);
    let seg = 0, segStart = 0, segLen = pts.length > 1 ? pts[0].distanceTo(pts[1]) : 0;
    for (let i = 0; i < n; i++) {
      const want = len * i / (n - 1);
      while (seg < pts.length - 2 && segStart + segLen < want) {
        segStart += segLen; seg++;
        segLen = pts[seg].distanceTo(pts[seg + 1]);
      }
      const k = segLen > 1e-6 ? Math.min(1, (want - segStart) / segLen) : 0;
      this.at[i].lerpVectors(pts[seg], pts[Math.min(seg + 1, pts.length - 1)], k);
    }
  }
  update(camForward, visible) {
    const n = TRAIL_N;
    this.mesh.visible = visible && this.pts.length > 1;
    if (!this.mesh.visible) return;
    this.resample();
    const pts = this.at;
    const d = new THREE.Vector3(), s = new THREE.Vector3();
    for (let i = 0; i < n; i++) {
      const p = pts[i];
      const q = pts[Math.min(i + 1, n - 1)];
      const r = pts[Math.max(0, i - 1)];
      d.subVectors(r, q);
      if (d.lengthSq() < 1e-6) d.set(1, 0, 0);
      s.crossVectors(d, camForward).normalize().multiplyScalar(this.width * (1 - 0.6 * i / (n - 1)));
      this.pos.set([p.x - s.x, p.y - s.y, p.z - s.z], i * 6);
      this.pos.set([p.x + s.x, p.y + s.y, p.z + s.z], i * 6 + 3);
    }
    this.geo.attributes.position.needsUpdate = true;
  }
  dispose(scene) { scene.remove(this.mesh); this.geo.dispose(); this.mat.dispose(); }
}

// ---------------------------------------------------------------- one missile
function sprite(tex, size, color, additive = true) {
  const m = new THREE.SpriteMaterial({ map: cloneSheet(tex), transparent: true, depthWrite: false,
    blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending });
  const k = additive ? 0.72 : 1;
  m.color.setRGB(color[0] * k, color[1] * k, color[2] * k);
  const s = new THREE.Sprite(m);
  s.scale.set(size, size, 1);
  s.renderOrder = 7;
  return s;
}

export class Missile {
  constructor(fx, key, el) {
    let look = LOOK[key];
    if ((!look || key === 'arrow') && el && el !== 'phys' && BY_ELEMENT[el] && key === 'arrow') look = LOOK[BY_ELEMENT[el]];
    look = look || LOOK.arrow;
    this.look = look;
    this.fx = fx;
    const elem = (el && el !== 'phys') ? el : (look.el || 'phys');
    const c = look.color || RGB[elem] || RGB.phys;
    this.c = c;
    this.root = new THREE.Group();
    this.mats = [];
    this.lift = look.ground ? 0.05 : 1.0;
    if (look.body) {
      this.body = bodies()[look.body]();
      if (look.scale) this.body.scale.setScalar(look.scale);
      this.spinner = new THREE.Group();
      this.spinner.add(this.body);
      this.root.add(this.spinner);
    }
    if (look.core) {
      this.core = sprite(look.core[0], look.core[1], look.coreTint || (look.blob ? [c[0] * 0.8, c[1] * 0.8, c[2] * 0.6] : c), !look.blob);
      this.root.add(this.core);
      this.mats.push(this.core.material);
      if (look.blob) {
        // Venom: a dark body with a bright rim.
        this.core2 = sprite('p_glow', look.core[1] * 1.5, [c[0] * 0.6, c[1] * 0.6, c[2] * 0.4]);
        this.root.add(this.core2);
        this.mats.push(this.core2.material);
      }
    }
    // Tongues of flame turning round the core.
    this.swirls = (look.swirl || []).map(([tex, size, col, turn]) => {
      const sp = sprite(tex, size, col);
      this.root.add(sp);
      this.mats.push(sp.material);
      return { sp, turn };
    });
    if (look.core2) {
      this.core2 = sprite(look.core2[0], look.core2[1], c);
      this.root.add(this.core2);
      this.mats.push(this.core2.material);
    }
    if (look.flip) {
      const def = fx.fxDefs[look.flip[0]];
      if (def) {
        const t = cloneSheet(def.file);
        t.repeat.set(1 / (def.cols || 4), 1 / (def.rows || 4));
        this.flipDef = def;
        const m = new THREE.SpriteMaterial({ map: t, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
        if (look.flipTint) m.color.setRGB(look.flipTint[0], look.flipTint[1], look.flipTint[2]);
        this.flip = new THREE.Sprite(m);
        const sz = look.flip[1];
        this.flip.scale.set(sz, sz, 1);
        if (look.ground) { this.flip.center.set(0.5, 0.12); }
        this.flip.renderOrder = 7;
        this.root.add(this.flip);
        this.mats.push(m);
      }
    }
    // (a thrown blade's streak short, a spell's longer)
    if (look.trail) this.trail = new Trail(fx.scene, c, look.trail[0], look.trail[1], look.trail[2] || (look.trail[0] < 0.1 ? 1.3 : 2.4));
    this.t = Math.random() * 10;
    this.emitT = 0;
    this.lastPos = null;
    fx.scene.add(this.root);
  }

  // Each frame: where it is, which way it flies, whether it is seen.
  update(dt, x, y, vx, vy, visible) {
    const fx = this.fx, look = this.look, c = this.c;
    this.t += dt;
    this.root.position.set(x, this.lift, y);
    this.root.rotation.y = -Math.atan2(vy, vx);
    this.root.visible = visible;
    if (this.spinner && look.spin) this.spinner.rotation.z = -this.t * look.spin;
    if (this.flip) {
      const d = this.flipDef, frames = d.frames || 16, cols = d.cols || 4, rows = d.rows || 4;
      const f = Math.floor(this.t * 18) % frames;
      this.flip.material.map.offset.set((f % cols) / cols, 1 - (Math.floor(f / cols) + 1) / rows);
    }
    if (this.core) {
      const pulse = 1 + 0.12 * Math.sin(this.t * 23);
      const s = look.core[1] * pulse;
      this.core.scale.set(s, s, 1);
      if (look.jitter) this.core.material.rotation = Math.random() * Math.PI * 2;
    }
    for (const w of this.swirls) w.sp.material.rotation = this.t * w.turn;
    if (this.trail) {
      const p = new THREE.Vector3(x, this.lift, y);
      this.trail.push(p);
      this.trail.update(fx.camForward, visible);
    }
    if (!visible) return;
    if (look.light) fx.lights.want(x, y, this.lift + 0.4, new THREE.Color(c[0], c[1], c[2]).getHex(), look.light * 0.8, 5.5);
    // What it sheds on the way, by the distance flown (a fast bolt leaves as much as a slow one).
    const sp = Math.hypot(vx, vy);
    this.emitT += dt * Math.max(6, sp) * (look.rate || 1.6);
    while (this.emitT >= 1) {
      this.emitT -= 1;
      this.shed(x - (vx / Math.max(sp, 0.01)) * Math.random() * 0.3, y - (vy / Math.max(sp, 0.01)) * Math.random() * 0.3, c);
    }
  }

  shed(x, y, c) {
    const fx = this.fx, h = this.lift, r = () => Math.random() - 0.5;
    switch (this.look.emit) {
      case 'flame':
        fx.add.spawn(x + r() * 0.15, h + r() * 0.15, y + r() * 0.15, r() * 0.5, 0.6 + Math.random() * 0.8, r() * 0.5,
          0.28 + Math.random() * 0.2, 0.26 + Math.random() * 0.16, 1, 0.42 + Math.random() * 0.25, 0.12, 0.85, -1.2, -0.5);
        if (Math.random() < 0.25) fx.smoke.spawn(x, h + 0.1, y, r() * 0.3, 0.5 + Math.random() * 0.5, r() * 0.3, 0.9, 0.18, 0.1, 0.09, 0.08, 0.35, -0.2, 2.2);
        break;
      case 'frost':
        fx.add.spawn(x + r() * 0.2, h + r() * 0.2, y + r() * 0.2, r() * 0.4, -0.2 - Math.random() * 0.4, r() * 0.4,
          0.4 + Math.random() * 0.3, 0.08 + Math.random() * 0.08, 0.75, 0.92, 1, 0.9, 2.5, -0.3);
        break;
      case 'drip':
        if (Math.random() < 0.45) {
          fx.smoke.spawn(x, h - 0.05, y, r() * 0.3, -0.3, r() * 0.3, 0.55, 0.07 + Math.random() * 0.05, c[0] * 0.55, c[1] * 0.75, c[2] * 0.35, 0.9, 9, 0);
        }
        if (Math.random() < 0.3) fx.add.spawn(x, h, y, r() * 0.3, r() * 0.3, r() * 0.3, 0.35, 0.16, c[0] * 0.5, c[1] * 0.7, c[2] * 0.3, 0.6, 0, 0.6);
        break;
      case 'spark':
        fx.add.spawn(x, h, y, r() * 5, r() * 4, r() * 5, 0.12 + Math.random() * 0.12, 0.06 + Math.random() * 0.05, 0.85, 0.9, 1, 1, 6, -0.5);
        break;
      case 'glint':
        if (Math.random() < 0.5) fx.add.spawn(x, h, y, r() * 0.6, r() * 0.6, r() * 0.6, 0.35, 0.14, c[0], c[1], c[2], 0.8, 0, -0.6);
        break;
      case 'mote':
        fx.add.spawn(x + r() * 0.2, h + r() * 0.2, y + r() * 0.2, r() * 0.4, r() * 0.4, r() * 0.4, 0.5, 0.14, c[0], c[1], c[2], 0.8, 0, -0.4);
        break;
      case 'dust':
        if (Math.random() < 0.35) fx.smoke.spawn(x + r() * 0.8, 0.15, y + r() * 0.8, r() * 1.5, 0.4 + Math.random() * 0.6, r() * 1.5, 0.9, 0.35, 0.45, 0.42, 0.38, 0.4, -0.1, 1.5);
        break;
      default:
        break;
    }
  }

  dispose() {
    this.fx.scene.remove(this.root);
    for (const m of this.mats) { if (m.map) m.map.dispose(); m.dispose(); }
    if (this.trail) this.trail.dispose(this.fx.scene);
  }
}
