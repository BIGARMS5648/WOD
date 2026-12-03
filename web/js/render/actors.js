// Ashen Abyss (web): creatures in the world. Monsters, companions and townsfolk drawn from the
// game's eight-facing sprite sheets as upright cards turned to the camera; the hero (and any
// creature with a 3D model, see heroes.js) as a rigged model.
import * as THREE from 'three';

const texLoader = new THREE.TextureLoader();
const sheetTex = new Map();
const waiting = new Map();      // file -> clones made before the picture arrived
export function sheetTexture(file) {
  let t = sheetTex.get(file);
  if (!t) {
    waiting.set(file, []);
    t = texLoader.load(`assets/img/${file}.webp`, () => {
      for (const c of waiting.get(file) || []) c.needsUpdate = true;
      waiting.delete(file);
    });
    t.colorSpace = THREE.SRGBColorSpace;
    t.magFilter = THREE.LinearFilter;
    t.minFilter = THREE.LinearMipmapLinearFilter;
    t.anisotropy = 4;
    sheetTex.set(file, t);
  }
  return t;
}

// A copy of a sheet's texture with its own frame window (sharing the picture).
export function cloneSheet(file) {
  const base = sheetTexture(file);
  const t = base.clone();
  // (a copy made before the picture arrives is not marked for drawing until it has: it draws
  // nothing meanwhile, without the renderer warning of a picture it cannot find)
  if (waiting.has(file)) { t.version = 0; waiting.get(file).push(t); } else t.needsUpdate = true;
  return t;
}

// The facing row of a sheet for a world direction, as the game picks it (Game.lua G.FaceRow).
export function faceRow(fx, fy) {
  const dx = fx - fy, dy = (fx + fy) * 0.5;
  const a = Math.atan2(dy, dx);
  let i = Math.floor(a / (Math.PI / 4) + 0.5) % 8;
  if (i < 0) i += 8;
  return (i + 4) % 8;
}

// The frame of a sheet for an entity's animation (UI.lua animFrame).
export function animFrame(A, seqDefault, e, attackK) {
  const Q = A.seq || (A.nf === 32 ? seqDefault : null);
  const t = e.animT || 0;
  if (Q) {
    if (e.dead || e.anim === 'die') {
      const n = Q.die[1];
      return Q.die[0] + Math.min(n - 1, Math.floor((e.deadT || t) * n * 1.25));
    }
    if (e.anim === 'attack') {
      const n = Q.attack[1];
      return Q.attack[0] + Math.min(n - 1, Math.floor((attackK ?? Math.min(0.999, t / 0.45)) * n));
    }
    if (e.flinch) {
      const n = Q.hit[1];
      return Q.hit[0] + Math.min(n - 1, Math.floor(e.flinch * n));
    }
    if (e.anim === 'run') return Q.run[0] + Math.floor(t * Q.run[1] * 1.375) % Q.run[1];
    const fps = A.seq ? Q.stance[1] / 2.4 : 5;
    return Q.stance[0] + Math.floor(t * fps) % Q.stance[1];
  }
  if (e.anim === 'run') return 2 + Math.floor(t * 9) % 4;
  if (e.anim === 'attack') return 6 + Math.min(3, Math.floor((attackK ?? Math.min(0.999, t / 0.45)) * 4));
  if (e.dead || e.anim === 'die') return 10 + Math.min(3, Math.floor((e.deadT || t) * 7));
  return Math.floor(t * 1.6) % 2;
}

const plane = new THREE.PlaneGeometry(1, 1);

// One sheet-drawn creature: a card whose bottom edge is the ground line.
export class SheetCard {
  constructor(sheet, seqDefault) {
    this.A = sheet;
    this.seq = seqDefault;
    this.pivot = new THREE.Group();
    this.mat = new THREE.MeshLambertMaterial({ transparent: false, alphaTest: 0.42, side: THREE.DoubleSide });
    const file = sheet.packed ? sheet.files[0] : sheet.file;
    this.file = null;
    this.setFile(file);
    this.mesh = new THREE.Mesh(plane, this.mat);
    this.mesh.castShadow = true;
    this.mesh.customDepthMaterial = undefined;
    this.pivot.add(this.mesh);
    this.size = [1, 1];
  }

  setFile(file) {
    if (this.file === file) return;
    this.file = file;
    this.mat.map = cloneSheet(file);
    this.mat.needsUpdate = true;
  }

  // row, frame; scale; camera quaternion (the card faces the camera).
  show(row, frame, scale, camQ) {
    const A = this.A;
    const idx = row * (A.nf || 14) + frame;
    const tex = this.mat.map;
    let w, h, footX, footY;
    if (A.packed) {
      const f = A.frames[idx] || A.frames[0];
      this.setFile(A.files[(f[6] || 1) - 1] || A.files[0]);
      const k = A.k * scale;
      w = f[2] * k; h = f[3] * k;
      footX = f[4] * k; footY = f[5] * k;
      this.mat.map.repeat.set(f[2] / A.W, f[3] / A.H);
      this.mat.map.offset.set(f[0] / A.W, 1 - (f[1] + f[3]) / A.H);
    } else {
      const col = idx % A.cols, rw = Math.floor(idx / A.cols);
      w = A.tw * scale; h = A.th * scale;
      footX = A.ax * w; footY = A.ay * h;
      tex.repeat.set(A.sw / A.W, A.sh / A.H);
      tex.offset.set((col * A.cw + 1) / A.W, 1 - (rw * A.ch + 1 + A.sh) / A.H);
    }
    this.mesh.scale.set(w, h, 1);
    // Plane centre relative to the foot point, in the card's own (camera-facing) frame.
    this.mesh.position.set(w / 2 - footX, footY - h / 2, 0);
    this.pivot.quaternion.copy(camQ);
    this.height = footY;
  }

  setColor(r, g, b, a = 1) {
    this.mat.color.setRGB(r, g, b);
    this.mat.opacity = a;
    const fade = a < 0.99;
    if (this.mat.transparent !== fade) { this.mat.transparent = fade; this.mat.needsUpdate = true; }
  }

  dispose() { this.mat.dispose(); }
}

// A light-weight stand-in for the hero until the rigged model has loaded.
export class StandIn {
  constructor(color = 0x8a7a60) {
    this.pivot = new THREE.Group();
    const body = new THREE.Mesh(new THREE.CapsuleGeometry(0.28, 1.0, 4, 10), new THREE.MeshStandardMaterial({ color, roughness: 0.7, metalness: 0.3 }));
    body.position.y = 0.8;
    body.castShadow = true;
    this.pivot.add(body);
    this.height = 1.8;
  }
}
