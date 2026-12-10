// Ashen Abyss (web): things lying on the ground, as Diablo II drops them. Each is its picture from the
// game's ground-loot atlas, on a card turned to the camera and lit like the creatures; a fresh one
// tumbles up out of the kill and lands flat. Magic and better gear gives off a soft pool of its
// colour on the ground; rare and better also a faint shaft of light and a glint, so it is found in
// the dark.
import * as THREE from 'three';
import { cloneSheet } from './actors.js';
import { retire } from './keep.js';

const plane = new THREE.PlaneGeometry(1, 1);
const FLIGHT = 0.55;     // seconds a fresh drop is in the air
const SIZE = 1.35;       // the atlas's sizes are in tiles; a little larger reads better in 3D
const FWD = new THREE.Vector3(), UP = new THREE.Vector3();
const YAXIS = new THREE.Vector3(0, 1, 0), FLATQ = new THREE.Quaternion();
const LIE = new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), -Math.PI / 2);

// Gear lies on the ground as its own picture from the bags (the ground-loot atlas has too few:
// gloves were a green tunic, a helm or a quiver a sack, a charm a scroll). The card's width in
// world units (metres), as big as the thing itself: sized by its room in the bags, a breastplate
// lay a metre and a half across, broader than the hero's shoulders.
const GEAR_SIZE = { sword: 0.95, axe2h: 1.0, bow: 1.0, staff: 1.1, wand: 0.6, dagger: 0.6, mace: 0.8, offblade: 0.6,
  shield: 0.72, tome: 0.5, quiver: 0.75, helm: 0.55, chest: 0.85, gloves: 0.45, boots: 0.55, belt: 0.55,
  amulet: 0.4, ring: 0.3, charm_s: 0.35, charm_l: 0.42, charm_g: 0.5, jewel: 0.3 };

function iconEntry(art, info) {
  // (a wand's picture trails red smoke, which on the ground reads as blood: it keeps the atlas's rod)
  const ic = info.kind === 'item' && info.base !== 'wand' && info.icon && art.icons && art.icons[info.icon];
  if (!ic) return null;
  const at = art.iconAtlas[ic[3] - 1] || art.iconAtlas[0];
  const t = (GEAR_SIZE[info.base] || 0.5) * 1.15;   // (its picture fills some 85% of its card)
  return Object.assign([ic[0], ic[1], ic[2], ic[2], 0.5, 0.7, t, t], { file: at[0], W: at[1], H: at[2], icon: true });
}

export class GroundLoot {
  constructor(art, info, scene) {
    const L = art.loot;
    let it = iconEntry(art, info) || L.items[info.loot] || L.items.scroll || Object.values(L.items)[0];
    // (an entry with its own atlas comes as an object keyed "1".."8")
    if (!Array.isArray(it)) it = Object.assign([1, 2, 3, 4, 5, 6, 7, 8].map((i) => it[i] ?? it[String(i)]), { file: it.file, W: it.W, H: it.H });
    const W = it.W || L.W, H = it.H || L.H;
    const map = cloneSheet(it.file || L.file);
    map.repeat.set(it[2] / W, it[3] / H);
    map.offset.set(it[0] / W, 1 - (it[1] + it[3]) / H);
    const tint = info.tint ? new THREE.Color(info.tint[0], info.tint[1], info.tint[2]) : new THREE.Color(1, 1, 1);
    // Lit by the world's lights, with a little of its own so it never sinks into the dark.
    this.mat = new THREE.MeshLambertMaterial({ map, color: tint, emissive: tint.clone().multiplyScalar(0.15),
      emissiveMap: map, transparent: !!it.icon, depthWrite: !it.icon, alphaTest: it.icon ? 0.04 : 0.4, side: THREE.DoubleSide });
    // (a picture from the bags fades at its rim: blended, not cut, or its small mipmaps fray it)
    // Rings, amulets and stones are tiny in the atlas: never smaller than a third of a tile.
    const grow = it.icon ? 1 : Math.max(SIZE, 0.34 / Math.max(it[6], it[7]));
    this.w = it[6] * grow; this.h = it[7] * grow;
    this.ax = it[4]; this.ay = it[5];
    // (a picture from the bags is painted face on: once down it lies flat, seen as the camera sees
    // the ground; the ground-loot atlas's pictures are already drawn lying, so they stand)
    this.flat = !!it.icon;
    this.mesh = new THREE.Mesh(plane, this.mat);
    if (it.icon) this.mesh.renderOrder = 1;
    this.mesh.scale.set(this.w, this.h, 1);
    this.spin = new THREE.Group();           // turns the card in its own plane while it tumbles
    this.spin.add(this.mesh);
    this.pivot = new THREE.Group();          // faces the camera
    this.pivot.add(this.spin);
    this.root = new THREE.Group();
    this.root.add(this.pivot);
    this.mats = [this.mat];
    this.age = info.age || 0;
    this.seed = (info.uid * 0.618) % 1;
    const rar = info.kind === 'item' ? (info.rarity || 0) : (info.glow ? 2 : 0);
    const glowC = info.glow || (rar >= 2 ? info.color : null);
    // A pool of light on the ground under it.
    if (glowC) {
      const gm = new THREE.MeshBasicMaterial({ map: cloneSheet('p_glow'), transparent: true, depthWrite: false,
        blending: THREE.AdditiveBlending, opacity: 0.36, fog: false });
      gm.color.setRGB(glowC[0], glowC[1], glowC[2]);
      this.pool = new THREE.Mesh(plane, gm);
      this.pool.rotation.x = -Math.PI / 2;
      const s = 0.7 + Math.min(rar, 5) * 0.1;
      this.pool.scale.set(s, s, 1);
      this.pool.position.y = 0.03;
      this.pool.renderOrder = 2;
      this.root.add(this.pool);
      this.mats.push(gm);
    }
    // Rare and better: a faint shaft standing over it and a turning glint.
    if (info.kind === 'item' && rar >= 3) {
      const c = new THREE.Color(info.color[0], info.color[1], info.color[2]);
      const bm = new THREE.SpriteMaterial({ map: cloneSheet('p_trace'), transparent: true, depthWrite: false,
        blending: THREE.AdditiveBlending, opacity: 0.4 });
      bm.color.copy(c);
      this.beam = new THREE.Sprite(bm);
      this.beam.center.set(0.5, 0.02);
      this.beam.scale.set(0.6, rar >= 5 ? 3.6 : 2.8, 1);
      this.root.add(this.beam);
      this.mats.push(bm);
    }
    if (info.kind === 'gold' || info.kind === 'stone' || (info.kind === 'item' && rar >= 3)) {
      const gl = new THREE.SpriteMaterial({ map: cloneSheet(info.kind === 'gold' ? 'p_glint' : 'p_glint2'), transparent: true,
        depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0.8 });
      const c = info.kind === 'gold' ? [1, 0.85, 0.3] : (info.kind === 'stone' ? [1, 1, 1] : info.color);
      gl.color.setRGB(c[0], c[1], c[2]);
      this.glint = new THREE.Sprite(gl);
      this.glint.position.y = 0.25;
      this.root.add(this.glint);
      this.mats.push(gl);
    }
    scene.add(this.root);
  }

  // Where it lies, the camera's turn, the frame's time step and the world clock.
  update(x, y, camQ, dt, clock, visible) {
    this.root.visible = visible;
    this.root.position.set(x, 0, y);
    if (!visible) return;
    this.age += dt;
    this.pivot.quaternion.copy(camQ);
    const k = Math.min(1, this.age / FLIGHT);
    // Up and down in an arc, tumbling two turns and a bit, and a small bounce as it lands.
    let lift = 0, turn = 0;
    if (k < 1) {
      lift = 1.9 * k * (1 - k) * (1 - 0.35 * this.seed);
      const e = 1 - k;
      turn = e * e * Math.PI * (4 + this.seed * 2);
    } else {
      const b = this.age - FLIGHT;
      if (b < 0.18) lift = 0.12 * Math.sin((b / 0.18) * Math.PI);
    }
    this.spin.rotation.z = turn;
    if (this.flat) {
      // Facing the camera in the air, it lies down as it lands, its top towards the far side.
      FWD.set(0, 0, -1).applyQuaternion(camQ);
      FLATQ.setFromAxisAngle(YAXIS, Math.atan2(-FWD.x, -FWD.z)).multiply(LIE);
      const down = k < 1 ? 0 : Math.min(1, (this.age - FLIGHT) / 0.12);
      this.pivot.quaternion.copy(camQ).slerp(FLATQ, down);
      this.spin.rotation.z = turn + (this.seed - 0.5) * 0.9;   // (each lies a little askew)
      this.mesh.position.set(0, 0, 0);
      this.pivot.position.set(0, lift + 0.03 + (1 - down) * this.h * 0.5, 0);
      this.tail(k, clock);
      return;
    }
    // In the air it turns about its middle; on the ground its anchor sits on the ground line.
    const land = Math.min(1, k * k);
    this.mesh.position.set((0.5 - this.ax) * this.w * land, (this.ay - 0.5) * this.h * land, 0);
    // The card leans back with the camera, so what hangs below the anchor would sink into the
    // ground: slide it towards the camera along the line of sight (it stays where it is on screen)
    // until its lower edge clears the ground.
    FWD.set(0, 0, -1).applyQuaternion(camQ);
    UP.set(0, 1, 0).applyQuaternion(camQ);
    const below = Math.max((1 - this.ay) * this.h * land, Math.max(this.w, this.h) * 0.5 * (1 - land));
    const d = (below * UP.y + 0.03) / Math.max(0.2, -FWD.y);
    this.pivot.position.set(-FWD.x * d, lift + 0.02 + (1 - land) * this.h * 0.5 - FWD.y * d, -FWD.z * d);
    this.tail(k, clock);
  }

  // The shaft, the glint and the pool, as it lies.
  tail(k, clock) {
    if (this.beam) {
      const bob = 0.5 + 0.5 * Math.sin(clock * 3 + this.seed * 9);
      this.beam.material.opacity = k < 1 ? 0 : 0.28 + 0.2 * bob;
    }
    if (this.glint) {
      this.glint.material.rotation = clock * 1.5;
      const tw = 0.5 + 0.5 * Math.sin(clock * 4 + this.seed * 7);
      const s = 0.35 + 0.3 * tw;
      this.glint.scale.set(s, s, 1);
      this.glint.material.opacity = k < 1 ? 0 : 0.5 + 0.4 * tw;
    }
    if (this.pool) this.pool.material.opacity = (0.36 * k) / (this.crowd || 1);
  }

  dispose() {
    this.root.parent && this.root.parent.remove(this.root);
    for (const m of this.mats) retire(m, true, true);
  }
}
