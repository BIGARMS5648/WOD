// Ashen Abyss (web): monsters as rigged, animated 3D models (assets/models/mon_*.glb, made by
// tools/web_models_blender.py from Sketchfab models). As in the old games, several kinds of monster
// share a body and are told apart by colour and size: kind -> [model, size, colour or null].
import * as THREE from 'three';
import { loadHero, Rig, onFigureFreed, turnToward } from './heroes.js';
import { touch } from './residency.js';
import { desaturateMap } from './models.js';

export const MONSTER_MODEL = {
  // Act I: the Salt Coast
  drowned: ['mon_zombie', 1.0, [0.72, 0.92, 0.95]],
  crab: ['mon_crab', 0.85, [1, 0.82, 0.68]],
  reaver: ['mon_archer', 1.0, [1, 0.9, 0.78]],
  hexer: ['mon_caster', 1.0, [0.7, 0.88, 1.05]],
  husk: ['mon_blob', 0.95, [0.82, 1, 0.62]],
  hulk: ['mon_troll', 1.0, [0.72, 0.95, 0.88]],
  // Act II: the Rime Highlands
  wolf: ['mon_scorpion', 0.7, [0.78, 0.92, 1.1]],
  wight: ['mon_skeleton', 1.0, [0.75, 0.88, 1.1]],
  hunter: ['mon_archer', 1.0, [0.95, 0.9, 0.85]],
  caller: ['mon_caster2', 1.0, [0.8, 0.9, 1.1]],
  skitter: ['mon_spider', 0.6, [0.72, 0.92, 1.1]],
  mauler: ['mon_troll', 0.95, [0.85, 0.92, 1.05]],
  // Act III: the Mycelium Deep
  shambler: ['mon_zombie', 1.0, [0.78, 1, 0.6]],
  grub: ['mon_scorpion2', 0.65, [1, 0.95, 0.6]],
  spitter: ['mon_archer', 1.0, [0.9, 0.75, 1]],
  priest: ['mon_caster', 1.0, [0.85, 0.66, 0.95]],
  burstcap: ['mon_blob', 0.85, [1, 0.7, 0.42]],
  behemoth: ['mon_minotaur', 1.0, [0.8, 0.95, 0.66]],
  // Act IV: the Dead Sun
  legion: ['mon_legion', 1.0, [1, 0.8, 0.72]],
  cinderbat: ['mon_scorpion2', 0.75, [1, 0.62, 0.4]],
  voidarcher: ['mon_archer', 1.0, [0.8, 0.65, 1]],
  acolyte: ['mon_caster2', 1.0, [0.72, 0.68, 0.86]],
  voidhound: ['mon_spider', 0.7, [0.8, 0.62, 1]],
  colossus: ['mon_minotaur', 1.0, [0.62, 0.58, 0.72]],
  // Act V: the Starless Peak
  starwraith: ['mon_ghoul', 1.0, [0.8, 0.74, 1.1]],
  swarmling: ['mon_scorpion2', 0.62, [0.8, 0.65, 1]],
  marksman: ['mon_archer', 1.0, [0.75, 0.85, 1.05]],
  hierophant: ['mon_caster', 1.05, [0.75, 0.65, 1]],
  gloomcharger: ['mon_hound', 1.1, [0.62, 0.66, 0.95]],
  titan: ['mon_minotaur', 1.1, [0.75, 0.8, 1.05]],
  // The hidden field.
  forgotten: ['mon_mummy', 1.0, [0.82, 0.8, 0.95]],
  // The bosses of the acts.
  brine: ['mon_captain', 1.45, [0.74, 0.92, 0.88]],
  jorn: ['mon_troll', 1.35, [0.5, 0.64, 0.9]],
  mykarr: ['mon_spider', 1.5, [0.75, 1, 0.5]],
  umbrael: ['mon_revenant', 1.3, null],
  nocturne: ['mon_warlord', 1.5, [0.48, 0.5, 0.74]],
};

// Models whose pictures are near black (the undead archer's leathers): lifted so that they read
// as dark gear in the lantern's light, not as a cut-out silhouette.
const GAIN = { mon_archer: 3.2, mon_scorpion: 2.4 };
// Models whose pictures are too loud for the dark (the archer's raw flesh read as pink once lifted):
// their colours drawn toward grey, kept to this much of their own.
const SAT = { mon_archer: 0.3, mon_zombie: 0.45, mon_captain: 0.6 };

// Each model's standing height in metres, as tools/web_models_blender.py made it.
const HEIGHT = { mon_zombie: 1.8, mon_ghoul: 1.75, mon_skeleton: 1.8, mon_mummy: 1.85, mon_crab: 0.9, mon_scorpion: 0.9,
  mon_scorpion2: 0.75, mon_spider: 0.9, mon_archer: 1.8, mon_caster: 1.85, mon_caster2: 1.8, mon_blob: 1.1, mon_troll: 2.3,
  mon_legion: 2.0, mon_captain: 1.9, mon_hound: 1.1, mon_minotaur: 2.5, mon_warlord: 2.5, mon_revenant: 2.5 };

// Models whose death clip leaves them standing (the ooze sacs): flattened in code as they die.
const SLUMPS = new Set(['mon_blob']);

// Models that are not there are remembered as missing (the sprite card is drawn instead).
const ready = new Map();          // model key -> { gltf, height } | false
// (a figure let go from memory is loaded again the next time a monster of it is wanted)
onFigureFreed((key) => ready.delete(key));
export function preloadMonsters(kinds) {
  const keys = new Set();
  for (const k of kinds || []) if (MONSTER_MODEL[k]) keys.add(MONSTER_MODEL[k][0]);
  return Promise.all([...keys].map((key) => loadHero(key).then((g) => {
    ready.set(key, g ? { gltf: g, height: HEIGHT[key] || 1.8 } : false);
  })));
}
export function monsterModelState(kind) {
  const d = MONSTER_MODEL[kind];
  if (!d) return false;
  const r = ready.get(d[0]);
  if (r === undefined) { preloadMonsters([kind]); return null; }
  touch('h:' + d[0]);
  return r;
}

// A blow landing lights the body up for a moment: its own colours brightened and a little warmed,
// with a faint light of its own. (Reddened, the pale and grey flesh of the drowned and the dead
// turned salmon pink, mannequins in a crowd of them.)
const FLASH = new THREE.Color(0.045, 0.02, 0.008);
const FLASH_TINT = new THREE.Color(1.4, 1.18, 1.05);

// How bright a monster's own picture glows where the lantern lights only its back (the average
// light given off, linear), and each picture's own average brightness, measured once.
const LIFT_GLOW = 0.018;
const pictureLights = new WeakMap();
function pictureLight(map) {
  const img = map && map.image;
  if (!img) return 0.05;
  let v = pictureLights.get(img);
  if (v !== undefined) return v;
  v = 0.05;
  try {
    const cv = document.createElement('canvas');
    cv.width = cv.height = 32;
    const g = cv.getContext('2d', { willReadFrequently: true });
    g.drawImage(img, 0, 0, 32, 32);
    const d = g.getImageData(0, 0, 32, 32).data;
    let sum = 0, wsum = 0;
    for (let i = 0; i < d.length; i += 4) {
      const w = d[i + 3] / 255;
      const lin = (k) => Math.pow(d[i + k] / 255, 2.2);
      sum += (0.2126 * lin(0) + 0.7152 * lin(1) + 0.0722 * lin(2)) * w;
      wsum += w;
    }
    if (wsum > 0) v = sum / wsum;
  } catch (e) { /* (a picture that cannot be read keeps the middle value) */ }
  pictureLights.set(img, v);
  return v;
}

export class MonsterModel {
  constructor(kind, entry, info, shadows) {
    const def = MONSTER_MODEL[kind];
    this.rig = new Rig(entry.gltf);
    this.root = this.rig.root;
    // (a named giant of its kind drawn larger)
    const size = def[1] * (info.size || 1);
    this.root.scale.setScalar(size);
    this.size = size;
    this.key = def[0];
    this.slumps = SLUMPS.has(def[0]);
    this.height = entry.height * size;
    const tint = def[2] || GAIN[def[0]] ? new THREE.Color(...(def[2] || [1, 1, 1])).multiplyScalar(GAIN[def[0]] || 1) : null;
    this.mats = [];
    this.root.traverse((o) => {
      if (!o.isMesh) return;
      o.castShadow = shadows;
      const m = o.material;
      if (tint) m.color.multiply(tint);
      if (SAT[def[0]] !== undefined && m.map) {
        m.defines = Object.assign({}, m.defines, { MAP_SAT: SAT[def[0]].toFixed(2) });
        const prev = m.onBeforeCompile;
        m.onBeforeCompile = (shader, renderer) => { desaturateMap(shader); prev.call(m, shader, renderer); };
      }
      // (a glow picture that is the body's own picture, at full strength, is an export's mistake:
      // the Forgotten stood as white lamps in the dark of their field, lit by nothing)
      if (m.emissiveMap && m.map && m.emissiveMap.image === m.map.image) { m.emissiveMap = null; m.emissive.setRGB(0, 0, 0); }
      // (its own picture lights it a little where the lantern only lights its back: see lift)
      const lit = !!(m.emissive && m.map && !m.emissiveMap);
      if (lit) m.emissiveMap = m.map;
      // (as much as brings any picture to the same faint glow: the pictures differ thirtyfold)
      const c = m.color, own = lit ? pictureLight(m.map) * (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) : 0;
      const gain = lit ? Math.min(1.0, LIFT_GLOW / Math.max(own, 0.004)) : 0;
      // (under the pointer: a warm light along its outline, where its surfaces turn away from the
      // view, so that the one a click will strike stands out of its pack whatever its colours; a
      // brighter body alone hardly showed on a pale one already in the lantern's light)
      const rim = { value: 0 };
      m.defines = Object.assign({}, m.defines, { HOVER_RIM: '' });
      const prevR = m.onBeforeCompile;
      m.onBeforeCompile = (shader, renderer) => {
        if (prevR) prevR.call(m, shader, renderer);
        shader.uniforms.uRim = rim;
        shader.fragmentShader = 'uniform float uRim;\n' + shader.fragmentShader.replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
  totalEmissiveRadiance += vec3(1.0, 0.78, 0.5) * pow(1.0 - clamp(abs(dot(normalize(normal), normalize(vViewPosition))), 0.0, 1.0), 2.2) * uRim;`);
      };
      this.mats.push({ m, color: m.color.clone(), emissive: m.emissive ? m.emissive.clone() : null, lit, gain, rim });
    });
    this.lift = 0;
    this.hitT = 0;
    this.wasReel = false;
    this.yaw = null;
    this.status = '';
  }

  // e: { anim, k (attack progress), dead, deadT, flags, rate (run speed), fx, fy }
  update(e, dt) {
    const r = this.rig;
    const flags = e.flags;
    // Facing: turned smoothly toward where the monster looks.
    if (!e.dead) {
      if (!this.turn) this.turn = { yaw: this.yaw, vel: 0 };
      this.yaw = turnToward(this.turn, Math.atan2(e.fx, e.fy), Math.min(dt, 0.1), e.anim === 'attack' ? 0.06 : 0.1, 11);
      this.root.rotation.y = this.yaw;
    }
    // A heavy blow landing: it reels (the rules hold it still meanwhile: G:Hit's hit recovery). A
    // lesser one only flashes it red.
    const flash = (flags & 16) !== 0, reel = (flags & 512) !== 0;
    if (reel && !this.wasReel && !e.dead) this.hitT = 0.28;
    this.wasReel = reel;
    const frozen = (flags & 4) !== 0, stunned = (flags & 32) !== 0;
    if (e.dead) r.play('die', Math.min(1, e.deadT / 1.1));
    else if (frozen) { /* held where the cold caught it */ }
    else if (stunned) r.play('hit', 0.6);
    else if (e.anim === 'attack') r.play('attack', e.k);
    else if (this.hitT > 0) { this.hitT -= dt; r.play('hit', 1 - Math.max(0, this.hitT) / 0.28); }
    // (an idle amble plays its walk where it has one; a beast whose run is a walk walks that)
    else if (e.anim === 'run' || e.anim === 'walk') r.play(e.anim === 'walk' && r.clips.walk ? 'walk' : 'run', undefined, e.rate);
    else r.play('stance');
    if (!frozen) r.update(dt);
    // The body sinks away once it has lain a while.
    this.root.position.y = e.dead ? -Math.max(0, e.deadT - 26) * 0.35 : 0;
    // A sac that bursts (its own death clip hardly moves it) slumps flat and spreads, not standing
    // whole where it blew apart.
    if (this.slumps) {
      const k = e.dead ? Math.min(1, e.deadT / 0.35) : 0, s = this.size;
      const f = k * k * (3 - 2 * k);
      this.root.scale.set(s * (1 + 0.35 * f), s * (1 - 0.74 * f), s * (1 + 0.35 * f));
    }
    // Colour: frozen blue, chilled, flashing red when struck.
    const status = (frozen ? 'f' : (flags & 8) ? 'c' : '') + (flash ? 'h' : '');
    // Lift: within the hero's light, on the camera's side of him, a monster shows its own colours
    // faintly (the lantern behind it left it a black cut-out against the lit ground), as Diablo's
    // light radius shows every creature in it.
    const lift = Math.round((e.lift || 0) * 50) / 50;
    const rimTo = e.hover && !e.dead ? 1.1 : 0;
    this.rimV = (this.rimV || 0) + (rimTo - (this.rimV || 0)) * Math.min(1, dt * 14);
    if (Math.abs(this.rimV - (this.rimShown || 0)) > 0.01 || (rimTo === 0 && this.rimShown && this.rimV < 0.02)) {
      this.rimShown = this.rimV < 0.02 && rimTo === 0 ? 0 : this.rimV;
      for (const s of this.mats) s.rim.value = this.rimShown;
    }
    if (status !== this.status || lift !== this.lift) {
      this.status = status;
      this.lift = lift;
      for (const s of this.mats) {
        s.m.color.copy(s.color);
        if (frozen) s.m.color.multiply(new THREE.Color(0.55, 0.75, 1.3));
        else if (flags & 8) s.m.color.multiply(new THREE.Color(0.7, 0.85, 1.1));
        if (flash) s.m.color.multiply(FLASH_TINT);
        if (s.emissive) {
          s.m.emissive.copy(s.emissive);
          if (s.lit && lift > 0) s.m.emissive.add(s.m.color.clone().multiplyScalar(lift * s.gain));
          if (flash) s.m.emissive.add(FLASH);
          if (frozen) s.m.emissive.add(new THREE.Color(0.05, 0.12, 0.22));
        }
      }
    }
  }
}
