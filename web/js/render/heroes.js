// Ashen Abyss (web): the hero as a rigged, animated 3D model (assets/models/hero_<class>.glb, made
// by tools/web_models_blender.py from Sketchfab models, as tools/render_actors.py rigs them,
// with stance, run, attack, die and hit clips). Nothing shows until it has loaded.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { RGBELoader } from 'three/addons/loaders/RGBELoader.js';
import { patchWorldMaterial, capTextures } from './shaders.js';
import { track, touch, sceneBytes, freeScene } from './residency.js';
import { StandIn } from './actors.js';
import { retire } from './keep.js';

const loader = new GLTFLoader();
const cache = new Map();
// (told when a figure is let go, so that what holds it beside this cache lets go too)
const freedHooks = [];
export function onFigureFreed(fn) { freedHooks.push(fn); }

// A body turning to where it now faces, as a body turns: it gathers speed and eases in, never
// faster than maxSpeed (radians a second). (Each frame closed a fixed share of the gap: a new way
// at a turn of the path was swung into in the first frames, at seven turns a second, a snap.)
// s: { yaw, vel } kept per body; smooth: about the time it takes (seconds). Returns the yaw.
export function turnToward(s, want, dt, smooth = 0.09, maxSpeed = 14) {
  if (s.yaw === undefined || s.yaw === null) { s.yaw = want; s.vel = 0; return want; }
  const cur = s.yaw;
  let gap = cur - want;
  while (gap > Math.PI) gap -= Math.PI * 2;
  while (gap < -Math.PI) gap += Math.PI * 2;
  const to = cur - gap;                       // (the way it wants, on the near side of a turn)
  const lim = maxSpeed * smooth;
  const change = Math.max(-lim, Math.min(lim, gap));
  const target = cur - change;
  const omega = 2 / smooth, x = omega * dt;
  const ex = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x);
  const temp = ((s.vel || 0) + omega * change) * dt;
  s.vel = ((s.vel || 0) - omega * temp) * ex;
  let yaw = target + (change + temp) * ex;
  // (no swinging past it)
  if ((to - cur > 0) === (yaw > to)) { yaw = to; s.vel = 0; }
  if (yaw > Math.PI) yaw -= Math.PI * 2; else if (yaw < -Math.PI) yaw += Math.PI * 2;
  s.yaw = yaw;
  return yaw;
}

// Each idle at its own pace. The builder samples every clip into a set count of frames
// (tools/web_models_blender.py, CLIP_FRAMES: a stance in 48, 1.6 seconds), which pressed a knight's
// 2.7-second breath into 1.6, panting at rest, and a bear's slow 6.7-second sway into a fidget.
// The seconds each model's idle lasts in its source (read off the sources in Blender); the
// townsfolk's are built at their own length already, and the few idles shorter than 1.6 seconds
// (a spider's twitch, the eagle's wingbeat) are left slowed as they were chosen.
const IDLE_SECONDS = {
  hero_vanguard: 2.67, hero_oath: 2.67, hero_wild: 2.67, hero_night: 2.67, hero_ember: 2.83, hero_grave: 2.83,
  hero_stalker: 2.46, merc_guard: 2.67, merc_archer: 2.46, merc_mystic: 3.37,
  mon_skeleton: 2.67, mon_mummy: 2.67, mon_zombie: 2.67, mon_legion: 2.67, mon_warlord: 2.67, mon_revenant: 2.67,
  mon_captain: 2.67, mon_caster: 2.83, mon_caster2: 2.67, mon_archer: 2.46, mon_ghoul: 3.33, mon_troll: 2.97,
  mon_minotaur: 2.97, mon_crab: 2.0, mon_hound: 2.03, mon_scorpion: 2.0, mon_scorpion2: 2.63,
  npc_oldwizard: 3.37, npc_plague: 3.33, npc_witch: 3.33,
  pet_bear: 6.67, pet_boar: 3.33, pet_gorilla: 4.0, pet_wolf: 3.3,
};
function idleAtOwnPace(key, clip) {
  const want = IDLE_SECONDS[key];
  if (!want || want <= clip.duration * 1.05) return;
  const k = want / clip.duration;
  for (const t of clip.tracks) t.times = t.times.map((x) => x * k);
  clip.duration = want;
}

export function loadHero(key) {
  if (cache.has(key)) { touch('h:' + key); return cache.get(key); }
  const pr = new Promise((resolve) => {
    loader.load(`assets/models/${key}.glb`, (gltf) => {
      capTextures(gltf.scene);
      const idle = gltf.animations.find((c) => c.name === 'stance');
      if (idle) idleAtOwnPace(key, idle);
      for (const c of gltf.animations) if (c.name === 'run' || c.name === 'stance') mendLoop(c, gltf.scene);
      const die = gltf.animations.find((c) => c.name === 'die');
      const stance = gltf.animations.find((c) => c.name === 'stance');
      if (die) groundFall(die, gltf.scene, stance, topple(key, die, gltf.scene, stance, gltf.animations.find((c) => c.name === 'attack')) === 'air');
      for (const c of gltf.animations) if (c !== die && c !== stance) groundStand(c, gltf.scene, stance);
      const tame = TAME[key];
      if (tame) gltf.scene.traverse((o) => {
        if (!o.isMesh) return;
        const n = o.material.name;
        if (tame.blue && tame.blue.test(n)) o.material.userData.tameBlue = true;
        if (tame.pale && tame.pale.test(n)) o.material.userData.tamePale = true;
        if (tame.dim && tame.dim[0].test(n) && !o.material.userData.dimmed) {
          o.material.userData.dimmed = true;
          o.material.color.multiplyScalar(tame.dim[1]);
          // (most of its glare was the room's light given back, not the lantern's)
          o.material.userData.envK = tame.dim[2] ?? 1;
        }
      });
      // (let go when no recent area has used it: residency.js; the figures already standing keep
      // their own copies of its bones, and its pictures are sent to the card again if one still shows)
      track('h:' + key, sceneBytes(gltf.scene), () => {
        if (cache.get(key) === pr) cache.delete(key);
        allyCache.delete(key);
        for (const fn of freedHooks) fn(key, gltf);
        freeScene(gltf.scene);
      });
      resolve(gltf);
    }, undefined, () => resolve(null));
  });
  cache.set(key, pr);
  return pr;
}

// Parts whose picture is dyed a bright modern blue (the Hunter's trousers, which read as jeans):
// that blue alone is drawn to a dull, dark brown, the rest of the picture left as it is.
// (pale: parts in near-white cloth or hair, the Hunter's silver hair and grey sleeves, which under
// the lantern held over the hero's head burned to a white cap and white shoulders: their pale
// greys alone are dimmed, skin and dyed cloth left as they are)
// (dim: a part drawn darker all over, the Vanguard's shield of pale leather and wood, which under the
// lantern was a blank peach board)
const TAME = { hero_stalker: { blue: /^Tunic/, pale: /^(Tunic|Sleeves|Scabbard)/ }, hero_vanguard: { dim: [/^(Leather|Wood)$/, 0.62, 0.45] },
  // (the Templar's white plate under the lantern and the room's light was a glowing white figure)
  hero_oath: { dim: [/^(Body|Legs|Arms|Head)$/, 0.74, 0.4] },
  // (the hired templar's white surcoat and shield, one picture with his red cross and skin)
  merc_guard: { pale: /^templar(\.00[12])?$/, dim: [/^templar(\.002)?$/, 0.78, 0.5] },
  // (the townsfolk under the lantern: the peasant woman's white cap and petticoat, the smith's white
  // beard, the old villager's white hair, each a glowing white patch beside the hero)
  npc_woman: { pale: /^Object_10_baked$/ }, npc_smith: { pale: /^Hair_texture$/ }, npc_villager: { pale: /^Material_0$/ },
  // (the bare-chested acolytes' chalk-white skin: white mannequins in the dark of act 4's halls)
  mon_caster2: { pale: /^Skorn_Material$/ } };
// (for a copy of such a part's material: the world's shader additions chain after it)
export function tameMaterial(mat) {
  const blue = !!mat.userData.tameBlue, pale = !!mat.userData.tamePale;
  if (!blue && !pale) return;
  mat.onBeforeCompile = TAMERS[(blue ? 'B' : '') + (pale ? 'P' : '')];
}
// (one function to each kind, each of its own text: the world's materials tell their programs apart
// by the text of what they chain after)
const TAMERS = {
  B: function tameB(shader) { tame(shader, true, false); },
  P: function tameP(shader) { tame(shader, false, true); },
  BP: function tameBP(shader) { tame(shader, true, true); },
};
function tame(shader, blue, pale) {
  shader.fragmentShader = shader.fragmentShader.replace('#include <map_fragment>', `#ifdef USE_MAP
    vec4 sampledDiffuseColor = texture2D( map, vMapUv );
    float lum = dot( sampledDiffuseColor.rgb, vec3( 0.299, 0.587, 0.114 ) );
    ${blue ? `// (how far blue stands above the other two, of the blue: a muted teal reads as blue, a grey
    // with a cold cast does not)
    float blueness = smoothstep( 0.05, 0.14, ( sampledDiffuseColor.b - max( sampledDiffuseColor.r, sampledDiffuseColor.g ) ) / max( sampledDiffuseColor.b, 0.05 ) );
    sampledDiffuseColor.rgb = mix( sampledDiffuseColor.rgb, vec3( 1.0, 0.78, 0.56 ) * lum * 0.55, blueness );` : ''}
    ${pale ? `{
      float hi = max( max( sampledDiffuseColor.r, sampledDiffuseColor.g ), sampledDiffuseColor.b );
      float sat = ( hi - min( min( sampledDiffuseColor.r, sampledDiffuseColor.g ), sampledDiffuseColor.b ) ) / max( hi, 0.02 );
      float paleness = smoothstep( 0.22, 0.5, lum ) * ( 1.0 - smoothstep( 0.14, 0.32, sat ) );
      sampledDiffuseColor.rgb *= mix( 1.0, 0.5, paleness );
    }` : ''}
    diffuseColor *= sampledDiffuseColor;
  #endif`);
}

// Stands a model's bones in its stance's first frame. A mixer, when it first takes a bone, keeps the
// bone's own values to fall back on wherever its clips' weights add up to less than one (the first
// frames of a cross-fade): from this, a standing pose rather than the skeleton's rest, which may be
// a T-pose or, for a skeleton made lying down, a body lying far off on its back.
// A looping clip whose last pose is not its first jumps at every turn of the loop: a run cut a
// little past one stride (the casters' jog), a beast's that carried it forward over the ground and
// snapped it back (the bear's), an idle that went on into another motion (the wolf's sitting down).
// Each is mended once as it loads: whatever moves steadily away over the clip (a body carried
// forward) is taken off; one that has come round to its first pose well before its end is cut
// there; and what little is left between the last pose and the first is eased away over the last
// part of the loop.
const mended = new WeakSet();
function mendLoop(clip, scene) {
  if (mended.has(clip) || !clip.tracks.length) return;
  mended.add(clip);
  try {
    unDrift(clip);
    const cut = loopCut(clip, scene);
    if (cut) {
      for (const t of clip.tracks) {
        const at = t.createInterpolant().evaluate(cut).slice();
        const n = t.getValueSize();
        let keep = 0;
        while (keep < t.times.length && t.times[keep] < cut - 1e-4) keep++;
        const times = new Float32Array(keep + 1), values = new Float32Array((keep + 1) * n);
        times.set(t.times.subarray(0, keep));
        values.set(t.values.subarray(0, keep * n));
        times[keep] = cut;
        values.set(at, keep * n);
        t.times = times; t.values = values;
      }
      clip.duration = cut;
      unDrift(clip);
    }
    easeSeam(clip);
  } catch (e) { /* left as it came */ }
}
function unDrift(clip) {
  const D = clip.duration;
  for (const t of clip.tracks) {
    if (!/\.(position|scale)$/.test(t.name) || t.times.length < 2) continue;
    const n = t.times.length, t0 = t.times[0], t1 = t.times[n - 1];
    if (t1 - t0 < D * 0.5) continue;
    const a = t.values.slice(0, 3), b = t.values.slice((n - 1) * 3, n * 3);
    for (let i = 0; i < n; i++) {
      // (from its first key to its last: a clip whose keys start a frame in holds the first)
      const f = (t.times[i] - t0) / (t1 - t0);
      for (let k = 0; k < 3; k++) t.values[i * 3 + k] -= (b[k] - a[k]) * f;
    }
  }
}
function easeSeam(clip) {
  const D = clip.duration, from = D * 0.7;
  const q0 = new THREE.Quaternion(), q1 = new THREE.Quaternion(), d = new THREE.Quaternion(), w = new THREE.Quaternion(), I = new THREE.Quaternion();
  for (const t of clip.tracks) {
    if (!/\.quaternion$/.test(t.name) || t.times.length < 2) continue;
    const it = t.createInterpolant();
    q0.fromArray(it.evaluate(0)); q1.fromArray(it.evaluate(D));
    if (q0.dot(q1) < 0) q0.set(-q0.x, -q0.y, -q0.z, -q0.w);
    d.copy(q1).invert().multiply(q0);
    for (let i = 0; i < t.times.length; i++) {
      if (t.times[i] < from) continue;
      const f = Math.min(1, (t.times[i] - from) / (D - from));
      w.copy(I).slerp(d, f * f * (3 - 2 * f));
      q1.fromArray(t.values, i * 4).multiply(w).normalize();
      q1.toArray(t.values, i * 4);
    }
  }
}
// The time, well after its start, where the clip's pose comes back nearest its first, if the
// clip runs on far past it; else null.
function loopCut(clip, scene) {
  const root = SkeletonUtils.clone(scene);
  const bones = [];
  root.traverse((o) => { if (o.isBone) bones.push(o); });
  if (!bones.length) return null;
  const mixer = new THREE.AnimationMixer(root);
  mixer.clipAction(clip).play();
  const N = 96, D = clip.duration, P = [];
  for (let i = 0; i <= N; i++) {
    mixer.setTime(Math.min(D - 1e-4, (i * D) / N));
    root.updateMatrixWorld(true);
    P.push(bones.map((b) => new THREE.Vector3().setFromMatrixPosition(b.matrixWorld)));
  }
  mixer.uncacheRoot(root);
  let lo = Infinity, hi = -Infinity;
  for (const q of P[0]) { lo = Math.min(lo, q.y); hi = Math.max(hi, q.y); }
  const H = hi - lo || 1;
  const dist = (A, B) => A.reduce((s, q, j) => s + q.distanceTo(B[j]), 0) / A.length / H;
  let step = 0;
  for (let i = 1; i <= N; i++) step += dist(P[i - 1], P[i]);
  step = step / N || 1e-6;
  const seam = dist(P[N], P[0]) / step;
  if (seam <= 3) return null;
  let best = null;
  for (let i = Math.round(N * 0.45); i < N; i++) {
    const e = dist(P[i], P[0]) / step;
    if (!best || e < best.e) best = { i, e };
  }
  return best && best.e < Math.min(2.5, seam / 2) ? (best.i * D) / N : null;
}

// A fall that ends above the ground or under it (the hired archer dropped to her knees a hand's
// breadth in the air, the horned brute sank to the chest through the floor: their clips had lost or
// gained the drop of the body): the body is let down or lifted over the fall so that, lying, it
// rests on the ground the figure stood on.
// A sampler of a clone of the model: where its body rests at a moment of a clip.
function poser(scene) {
  const root = SkeletonUtils.clone(scene);
  const skinned = [];
  root.traverse((o) => { if (o.isSkinnedMesh) skinned.push(o); });
  if (!skinned.length) return null;
  const mixer = new THREE.AnimationMixer(root);
  // (how low the body lies: the lowest few in a hundred of its points, so that a blade or a
  // horn through the floor does not count for the body; and how high its top stands)
  // (its points at that moment, a few thousand of them, as x, y, z in the model's space)
  const cloud = (c, t) => {
    mixer.stopAllAction();
    const a = mixer.clipAction(c);
    a.reset(); a.setLoop(THREE.LoopOnce, 1); a.clampWhenFinished = true; a.play();
    mixer.setTime(t);
    root.updateMatrixWorld(true);
    const out = [];
    const v = new THREE.Vector3();
    for (const m of skinned) {
      const pos = m.geometry.attributes.position;
      const k = Math.max(1, Math.floor(pos.count / 3000));
      for (let i = 0; i < pos.count; i += k) { v.fromBufferAttribute(pos, i); m.applyBoneTransform(i, v); v.applyMatrix4(m.matrixWorld); out.push(v.x, v.y, v.z); }
    }
    return out;
  };
  const pose = (c, t) => {
    const p = cloud(c, t);
    const ys = [];
    for (let i = 1; i < p.length; i += 3) ys.push(p[i]);
    ys.sort((x, y) => x - y);
    // (what rests on the ground: the lowest height with a dozen of its points within a few
    // centimetres above it, a sole, a knee, a back; a blade's or a horn's tip has but a few)
    let rest = ys[0];
    for (let i = 0; i + 12 < ys.length; i++) if (ys[i + 11] - ys[i] <= 0.03) { rest = ys[i]; break; }
    return { rest, min: ys[0], foot: ys[Math.min(3, ys.length - 1)], low: ys[Math.floor(0.03 * (ys.length - 1))], top: ys[ys.length - 1] };
  };
  const done = () => { mixer.stopAllAction(); mixer.uncacheRoot(root); };
  return { root, pose, cloud, done };
}

// Lays the clip's topmost moved bone (else the topmost bone) down again as a smooth track, raised
// by lift(t) along the world's up: a root's own track is often two keys held as steps.
function liftClip(clip, root, n, lift, still = false) {
  const moved = new Set(clip.tracks.filter((t) => t.name.endsWith('.position')).map((t) => t.name.slice(0, -9)));
  let bone = null;
  root.traverse((o) => { if (!bone && o.isBone && moved.has(o.name)) bone = o; });
  if (!bone) root.traverse((o) => { if (!bone && o.isBone) bone = o; });
  if (!bone || !bone.parent) return;
  root.updateMatrixWorld(true);
  const inv = new THREE.Matrix3().setFromMatrix4(bone.parent.matrixWorld.clone().invert());
  const d = new THREE.Vector3(0, 1, 0).applyMatrix3(inv);
  const old = clip.tracks.find((t) => t.name === bone.name + '.position');
  const it = old ? old.createInterpolant() : null;
  // (raised by a constant, a moving track keeps its own keys; else, or held as steps, it is laid
  // out anew over the clip)
  const keyed = still && old && old.times.length > 2 && old.getInterpolation() !== THREE.InterpolateDiscrete;
  const D = clip.duration;
  const times = keyed ? Float32Array.from(old.times) : Float32Array.from({ length: n }, (_, i) => (i / (n - 1)) * D);
  const values = new Float32Array(times.length * 3);
  for (let i = 0; i < times.length; i++) {
    const t = times[i];
    const base = it ? it.evaluate(t) : bone.position.toArray();
    const up = lift(t);
    for (let k = 0; k < 3; k++) values[i * 3 + k] = base[k] + d.getComponent(k) * up;
  }
  const track = new THREE.VectorKeyframeTrack(bone.name + '.position', times, values);
  if (old) clip.tracks[clip.tracks.indexOf(old)] = track; else clip.tracks.push(track);
}

// Applies a turn of the whole figure in the model's space, T(k) at each moment k (0..1) of the
// clip, to every topmost bone of its skeleton, laid out anew over the clip.
function turnClip(clip, root, T) {
  const bones = new Set();
  root.traverse((o) => { if (o.isSkinnedMesh) o.skeleton.bones.forEach((b) => bones.add(b)); });
  const tops = [...bones].filter((b) => !(b.parent && b.parent.isBone));
  if (!tops.length) return;
  root.updateMatrixWorld(true);
  const D = clip.duration, n = 41;
  const times = Float32Array.from({ length: n }, (_, i) => (i / (n - 1)) * D);
  const m = new THREE.Matrix4(), q = new THREE.Quaternion(), p = new THREE.Vector3(), sc = new THREE.Vector3();
  for (const b of tops) {
    const P = b.parent.matrixWorld.clone(), Pi = P.clone().invert();
    const find = (k) => clip.tracks.find((t) => t.name === b.name + '.' + k);
    const pt = find('position'), qt = find('quaternion'), stt = find('scale');
    const pi = pt && pt.createInterpolant(), qi = qt && qt.createInterpolant(), si = stt && stt.createInterpolant();
    const pv = new Float32Array(n * 3), qv = new Float32Array(n * 4);
    for (let i = 0; i < n; i++) {
      const t = times[i];
      p.fromArray(pi ? pi.evaluate(t) : b.position.toArray());
      q.fromArray(qi ? qi.evaluate(t) : b.quaternion.toArray()).normalize();
      sc.fromArray(si ? si.evaluate(t) : b.scale.toArray());
      m.compose(p, q, sc).premultiply(P).premultiply(T(t / D)).premultiply(Pi);
      m.decompose(p, q, sc);
      p.toArray(pv, i * 3); q.toArray(qv, i * 4);
    }
    const put = (old, track) => { if (old) clip.tracks[clip.tracks.indexOf(old)] = track; else clip.tracks.push(track); };
    put(pt, new THREE.VectorKeyframeTrack(b.name + '.position', times, pv));
    put(qt, new THREE.QuaternionKeyframeTrack(b.name + '.quaternion', times, qv));
  }
}

// Lays the clip anew as the way from its own moving pose into the pose another clip of the same
// figure holds at its middle, over the first part of it, held after: every bone either moves.
function foldInto(clip, other, root) {
  const D = clip.duration, at = other.duration * 0.5, n = 41;
  const times = Float32Array.from({ length: n }, (_, i) => (i / (n - 1)) * D);
  const mine = new Map(clip.tracks.map((t) => [t.name, t]));
  const theirs = new Map(other.tracks.map((t) => [t.name, t]));
  const names = new Set([...mine.keys(), ...theirs.keys()]);
  const out = [];
  const qa = new THREE.Quaternion(), qb = new THREE.Quaternion();
  for (const name of names) {
    const i = name.lastIndexOf('.');
    const node = root.getObjectByName(name.slice(0, i)), prop = name.slice(i + 1);
    if (!node || !['position', 'quaternion', 'scale'].includes(prop)) { if (mine.has(name)) out.push(mine.get(name)); continue; }
    const rest = node[prop].toArray();
    const a = mine.get(name), b = theirs.get(name);
    const ia = a && a.createInterpolant(), target = b ? Array.from(b.createInterpolant().evaluate(at)) : rest;
    const size = rest.length, values = new Float32Array(n * size);
    for (let j = 0; j < n; j++) {
      const k = j / (n - 1), w = Math.min(1, k / 0.4), f = w * w * (3 - 2 * w);
      const from = ia ? Array.from(ia.evaluate(times[j])) : rest;
      if (prop === 'quaternion') {
        qa.fromArray(from).normalize(); qb.fromArray(target).normalize();
        qa.slerp(qb, f).toArray(values, j * 4);
      } else for (let c = 0; c < size; c++) values[j * size + c] = from[c] + (target[c] - from[c]) * f;
    }
    out.push(prop === 'quaternion' ? new THREE.QuaternionKeyframeTrack(name, times, values) : new THREE.VectorKeyframeTrack(name, times, values));
  }
  clip.tracks = out;
  return true;
}

// (a turn about a point, by an angle about an axis, then a drop)
function turnAbout(pivot, axis, angle, drop = 0) {
  return new THREE.Matrix4().makeTranslation(pivot.x, pivot.y - drop, pivot.z)
    .multiply(new THREE.Matrix4().makeRotationAxis(axis, angle))
    .multiply(new THREE.Matrix4().makeTranslation(-pivot.x, -pivot.y, -pivot.z));
}

// Deaths that end with the figure standing as it stood: the beasts' deaths are a held pose, the
// mystic's ends upright with its arms out, the eagle's is a glide held in the air. A standing
// body is tipped over about the edge of what it stands on, faster as it goes, as a felled body
// does, over the middle of the death: onto its side for a long body (a beast rolls onto its
// flank), else the way it leans, as far as lays it flattest. A flier drops out of the air,
// rolling onto a wing. groundFall then lays either on the ground. Says which ground that is.
const KEEP_DEATH = new Set(['mon_blob']);   // (the ooze sac's death is flattened where it is drawn)
function topple(key, clip, scene, stance, attack) {
  try {
    if (KEEP_DEATH.has(key)) return null;
    const P0 = poser(scene);
    if (!P0) return null;
    const { root, pose, cloud } = P0;
    const D = clip.duration;
    const st = stance ? pose(stance, 0) : null;
    const end = cloud(clip, Math.max(0, D - 1e-3));
    P0.done();
    if (!st) return null;
    const H = st.top - st.foot;
    const N = end.length / 3;
    let top = -Infinity, lo = Infinity, gx = 0, gy = 0, gz = 0;
    for (let i = 0; i < N; i++) {
      const y = end[i * 3 + 1];
      top = Math.max(top, y); lo = Math.min(lo, y);
      gx += end[i * 3]; gy += y; gz += end[i * 3 + 2];
    }
    gx /= N; gy /= N; gz /= N;
    const flier = st.foot > 0.25 * H;
    // (a flier that ends near the ground fell already; a body that ends a good deal lower than it
    // stood, or taller (a spider on its back holds its legs up), lies as it is)
    if (flier ? lo < 0.25 * H : !((top - lo) / H > 0.75 && (top - lo) / H < 1.06)) return flier ? 'air' : null;
    const sample = (T) => {
      const w = new THREE.Vector3();
      let a = Infinity, b = -Infinity;
      for (let i = 0; i < N; i++) { w.set(end[i * 3], end[i * 3 + 1], end[i * 3 + 2]).applyMatrix4(T); a = Math.min(a, w.y); b = Math.max(b, w.y); }
      return [a, b];
    };
    // (gathering speed as it goes, with a small rebound as it lands)
    const s0 = 0.12, s1 = 0.62, s2 = 0.78;
    const ease = (k) => (k <= s0 ? 0 : k < s1 ? ((k - s0) / (s1 - s0)) ** 2 : 1);
    const rebound = (k) => (k > s1 && k < s2 ? Math.sin(Math.PI * (k - s1) / (s2 - s1)) : 0);
    if (flier) {
      // Folds its wings as they are folded in its stoop (the middle of its attack) on the way down,
      // and drops onto its breast, nose down and tipped a little onto a wing (the ground is 0 here).
      const stoop = attack && foldInto(clip, attack, root);
      const P1 = poser(scene);
      const now = P1 ? P1.cloud(clip, Math.max(0, D - 1e-3)) : end;
      if (P1) P1.done();
      let hx = 0, hy = 0, hz = 0;
      const M = now.length / 3;
      for (let i = 0; i < M; i++) { hx += now[i * 3]; hy += now[i * 3 + 1]; hz += now[i * 3 + 2]; }
      const c = new THREE.Vector3(hx / M, hy / M, hz / M);
      const tip = (a) => turnAbout(c, new THREE.Vector3(0, 0, 1), 0.22 * a).multiply(turnAbout(c, new THREE.Vector3(1, 0, 0), 0.16 * a));
      let low = Infinity;
      const w = new THREE.Vector3(), T1 = tip(1);
      for (let i = 0; i < M; i++) { w.set(now[i * 3], now[i * 3 + 1], now[i * 3 + 2]).applyMatrix4(T1); low = Math.min(low, w.y); }
      const fall = (k) => Math.min(1, Math.max(0, (k - 0.05) / (stoop ? 0.55 : 0.6)) ** 2);
      turnClip(clip, root, (k) => new THREE.Matrix4().makeTranslation(0, -low * fall(k), 0).multiply(tip(fall(k))));
      return 'air';
    }
    let cx = 0, cz = 0, cn = 0;
    for (let i = 0; i < N; i++) if (end[i * 3 + 1] < lo + 0.05 * H) { cx += end[i * 3]; cz += end[i * 3 + 2]; cn++; }
    cx /= cn; cz /= cn;
    let sxx = 0, szz = 0, sxz = 0;
    for (let i = 0; i < N; i++) { const x = end[i * 3] - gx, z = end[i * 3 + 2] - gz; sxx += x * x; szz += z * z; sxz += x * z; }
    const ang = 0.5 * Math.atan2(2 * sxz, sxx - szz);
    const lx = Math.cos(ang), lz = Math.sin(ang);
    const along = (sxx * lx * lx + 2 * sxz * lx * lz + szz * lz * lz) / N;
    const across = (sxx * lz * lz - 2 * sxz * lx * lz + szz * lx * lx) / N;
    let ux, uz;
    const ox = gx - cx, oz = gz - cz;
    if (along > 2.5 * across) {
      ux = -lz; uz = lx;
      if (ox * ux + oz * uz < 0) { ux = -ux; uz = -uz; }
    } else if (Math.hypot(ox, oz) > 0.03 * H) {
      const l = Math.hypot(ox, oz); ux = ox / l; uz = oz / l;
    } else { ux = 0; uz = -1; }
    // (the edge it turns about: the farthest of its footing that way)
    let e = 0;
    for (let i = 0; i < N; i++) if (end[i * 3 + 1] < lo + 0.05 * H) e = Math.max(e, (end[i * 3] - cx) * ux + (end[i * 3 + 2] - cz) * uz);
    const pivot = new THREE.Vector3(cx + ux * e, lo, cz + uz * e);
    const axis = new THREE.Vector3(0, 1, 0).cross(new THREE.Vector3(ux, 0, uz)).normalize();
    let full = Math.PI * 0.45, flat = Infinity;
    for (let deg = 30; deg <= 100; deg += 5) {
      const [a, b] = sample(turnAbout(pivot, axis, (deg * Math.PI) / 180));
      if (b - a < flat - 0.01 * H) { flat = b - a; full = (deg * Math.PI) / 180; }
    }
    turnClip(clip, root, (k) => turnAbout(pivot, axis, full * ease(k) - 0.06 * rebound(k)));
    return 'tip';
  } catch (e) { return null; }
}

function groundFall(clip, scene, stance, air = false) {
  if (mended.has(clip)) return;
  mended.add(clip);
  try {
    const P0 = poser(scene);
    if (!P0) return;
    const { root, pose } = P0;
    const D = clip.duration, n = 31;
    // (a flier's ground is the model's own floor, not the air its stance hangs in)
    const st = stance && !air ? pose(stance, 0) : { rest: 0, min: 0 };
    const P = [];
    for (let i = 0; i < n; i++) P.push(pose(clip, Math.min(D - 1e-3, (i / (n - 1)) * D)));
    P0.done();
    // How far the body lying at the end is to be moved (its lowest few points to the ground the
    // feet stood on); on the way, as far as it rests above or under the ground then, within that
    // (kneeling, the archer's knees touch it, not a while after), smoothed, from nothing at the start.
    const dy = st.min - P[n - 1].low;
    if (Math.abs(dy) < 0.06) return;
    const raw = P.map((q, i) => (i === n - 1 ? dy : Math.min(Math.max(dy, 0), Math.max(Math.min(dy, 0), st.rest - q.rest))));
    const lift = raw.map((_, i) => (i === n - 1 ? dy : (raw[Math.max(0, i - 1)] + raw[i] + raw[i + 1]) / 3));
    const at0 = lift[0];
    for (let i = 0; i < n; i++) lift[i] -= at0 * (1 - i / (n - 1));
    // (laid over the whole fall, so the body is let down on the way, not at the very last moment)
    liftClip(clip, root, n, (t) => {
      const f = Math.min(n - 1, Math.max(0, (t / D) * (n - 1))), i = Math.min(n - 2, Math.floor(f));
      return lift[i] + (lift[i + 1] - lift[i]) * (f - i);
    });
  } catch (e) { /* left as it came */ }
}

// A clip played standing (a swing, a flinch, a run) whose body never touches the ground the
// stance stands on, or is sunk under it the whole while, is moved by that much: the gorilla's
// swing hung a hand's breadth in the air, the wolf's flinch stood knee-deep in the floor.
const grounded = new WeakSet();
function groundStand(clip, scene, stance) {
  if (grounded.has(clip)) return;
  grounded.add(clip);
  try {
    const P0 = poser(scene);
    if (!P0) return;
    const { root, pose } = P0;
    const D = clip.duration, n = 13;
    // (a standing body's lowest few points: a sole has but a few dozen of them, too few to rest as
    // a lying body does; a blade dipping through the floor at a moment only keeps it from moving)
    const s0 = stance ? pose(stance, 0) : null;
    const st = s0 ? s0.foot : 0, H = s0 ? Math.max(0.2, s0.top - st) : 1;
    const ps = [];
    for (let i = 0; i < n; i++) ps.push(pose(clip, Math.min(D - 1e-3, (i / (n - 1)) * D)));
    P0.done();
    const rs = ps.map((p) => p.foot - st);
    const lo = Math.min(...rs), hi = Math.max(...rs);
    const dy = lo > 0.04 ? -lo : hi < -0.04 ? -hi : 0;
    // (and a body sinking at some moment, a good part of it under the ground and not a tip - a
    // spider rearing on its hind legs drove its abdomen into the floor - raised then by as much)
    const sink = ps.map((p) => Math.max(0, st - (p.low + dy) - 0.03 * H));
    if (Math.max(...sink) > 0.01 * H) {
      liftClip(clip, root, 31, (t) => {
        const f = Math.min(n - 1, Math.max(0, (t / D) * (n - 1))), i = Math.min(n - 2, Math.floor(f)), k = f - i;
        return dy + sink[i] * (1 - k) + sink[i + 1] * k;
      });
    } else if (dy) liftClip(clip, root, 31, () => dy, true);
  } catch (e) { /* left as it came */ }
}

export function standInStance(root, clips) {
  const clip = clips.find((c) => c.name === 'stance') || clips[0];
  if (!clip) return;
  for (const t of clip.tracks) {
    const i = t.name.lastIndexOf('.');
    const o = root.getObjectByName(t.name.slice(0, i));
    const v = o && o[t.name.slice(i + 1)];
    if (v && v.fromArray) v.fromArray(t.values, 0);
  }
  root.updateMatrixWorld(true);
}

// A castle cellar's light (Poly Haven's "Castle Zavelstein Cellar", CC0) for the characters alone to
// mirror: with nothing to reflect, a standard material's steel shows black. Made once per renderer
// (the prefiltered picture belongs to the renderer that made it); the world's is the one every Rig
// takes, set when the world's renderer is made.
let hdr = null;
const envs = new WeakMap();
let worldEnv = null;
export function characterEnv(renderer) {
  if (envs.has(renderer)) return envs.get(renderer);
  hdr = hdr || new Promise((resolve) => {
    new RGBELoader().load('assets/tex/castle_zavelstein_cellar_1k.hdr', resolve, undefined, () => resolve(null));
  });
  const pr = hdr.then((t) => {
    if (!t) return null;
    t.mapping = THREE.EquirectangularReflectionMapping;
    const pm = new THREE.PMREMGenerator(renderer);
    const rt = pm.fromEquirectangular(t);
    pm.dispose();
    return rt.texture;
  });
  envs.set(renderer, pr);
  return pr;
}
export function setWorldEnv(renderer) { worldEnv = characterEnv(renderer); }
// (once it has come, and every Rig made before has taken it: see World.warmShaders)
export function worldEnvReady() { return worldEnv || Promise.resolve(null); }
export function mirrorEnv(root, env, k = 0.7) {
  if (!env) return;
  root.traverse((o) => {
    if (!o.isMesh) return;
    for (const m of [].concat(o.material)) {
      if (!m.isMeshStandardMaterial) continue;
      m.envMap = env;
      m.envMapIntensity = k * (m.userData.envK ?? 1);
      m.needsUpdate = true;
    }
  });
}

// Where in its attack clip (0..1) each figure's blow lands: the sword come down, the claw home,
// the arrow loosed, the spell flung, read off its swing frame by frame. Figures that share a clip
// share the moment (the sword-and-shield swing, the cast, the bow, the troll's club, the great
// blade's sweep).
const IMPACT = {
  hero_vanguard: 0.26, hero_oath: 0.68, hero_night: 0.76, hero_stalker: 0.68,
  hero_ember: 0.64, hero_grave: 0.64, hero_wild: 0.64,
  mon_skeleton: 0.27, mon_mummy: 0.27, mon_captain: 0.27, merc_guard: 0.27,
  mon_archer: 0.68, merc_archer: 0.68, mon_caster: 0.64, mon_caster2: 0.64, mon_revenant: 0.64,
  mon_troll: 0.8, mon_minotaur: 0.8, mon_legion: 0.4, mon_warlord: 0.4,
  mon_zombie: 0.55, mon_ghoul: 0.6, mon_hound: 0.55, mon_spider: 0.6,
  // (the crab's claws thrust home, the scorpions' stings come down)
  mon_crab: 0.6, mon_scorpion: 0.55, mon_scorpion2: 0.45,
  // (the hedge wizard's staff brought down; the bear's slam from rearing up, the boar's tusks and
  // the ape's fists come home late; the tiger's pounce is its first move. The wolf's snap and the
  // eagle's stoop hardly move: as they come)
  merc_mystic: 0.5, pet_bear: 0.5, pet_boar: 0.68, pet_gorilla: 0.68, pet_tiger: 0.08,
};

// The point of its attack clip to show at k (0..1) of a swing whose blow the game deals at "hit"
// (0..1): played faster or slower either side of the clip's own moment of impact so that it comes
// just as the blow is dealt (the clips run 0.8 s; a blow dealt before the sword came down, or
// after, read as a hit from nowhere). As it is for a figure whose moment is not known.
export function impactK(key, k, hit) {
  const at = IMPACT[key];
  if (at === undefined || !(hit > 0.05 && hit < 0.95)) return k;
  return k <= hit ? k * at / hit : at + (k - hit) * (1 - at) / (1 - hit);
}

const strides = new WeakMap();
// How long a block is shown (seconds; the guard is faded into and out of)
const BLOCK_HOLD = 0.4;

// One animated model: a mixer and its clips by the game's animation names.
export class Rig {
  constructor(gltf) {
    this.root = SkeletonUtils.clone(gltf.scene);
    this.root.traverse((o) => {
      if (o.isMesh) {
        o.castShadow = true;
        o.receiveShadow = true;
        o.frustumCulled = false;
        o.material = o.material.clone();
        // No mirror-smooth armour: under a fireball's light a glossy helm burns to a white square.
        if (o.material.roughness !== undefined) o.material.roughness = Math.max(o.material.roughness, 0.48);
        // A part left wholly metal with no map of where (the oath's plate and the spider's shell:
        // exports that lost their metalness) mirrored the room evenly and stood as a flat white figure
        // under the hero's light: part metal and a shade darker, it shows its form.
        if (o.material.metalness >= 0.99 && !o.material.metalnessMap) { o.material.metalness = 0.55; o.material.color.multiplyScalar(0.72); }
        tameMaterial(o.material);
        patchWorldMaterial(o.material);
      }
    });
    if (worldEnv) worldEnv.then((e) => mirrorEnv(this.root, e));
    standInStance(this.root, gltf.animations);
    this.mixer = new THREE.AnimationMixer(this.root);
    this.clips = {};
    for (const c of gltf.animations) this.clips[c.name] = c;
    this.actions = {};
    this.current = null;
    this.height = 1.85;
    // (each its own pace and place in its idle: a pack come into view together breathed and swayed
    // as one, like a drilled squad)
    this.idleRate = 0.9 + Math.random() * 0.2;
    this.idleFresh = true;
  }

  action(name) {
    if (this.actions[name]) return this.actions[name];
    const clip = this.clips[name];
    if (!clip) return null;
    const a = this.mixer.clipAction(clip);
    if (name === 'attack' || name === 'die' || name === 'hit' || name === 'block') { a.setLoop(THREE.LoopOnce, 1); a.clampWhenFinished = true; }
    this.actions[name] = a;
    return a;
  }

  // Plays a clip; one-shots (attack, die) run at a time of the game's choosing (k from 0 to 1).
  play(name, k, speed = 1) {
    const a = this.action(name) || this.action('stance');
    if (!a) return;
    if (this.current !== a) {
      const prev = this.current;
      a.reset();
      if (name === 'stance' && this.idleFresh) { a.time = Math.random() * a.getClip().duration; this.idleFresh = false; }
      a.enabled = true;
      a.setEffectiveWeight(1);
      a.play();
      if (prev) a.crossFadeFrom(prev, name === 'attack' || name === 'block' ? 0.08 : 0.18, false);
      this.current = a;
      this.currentName = name;
    }
    a.timeScale = name === 'stance' ? speed * this.idleRate : speed;
    if (k !== undefined) {
      a.paused = true;
      a.time = Math.min(0.999, Math.max(0, k)) * a.getClip().duration;
    } else {
      a.paused = false;
    }
  }

  update(dt) { this.mixer.update(dt); }

  // The speed its run plays at for one moving over the ground at that speed (world units a
  // second), so its planted feet hold still; the fallback where its stride cannot be told, or is
  // too short to go by (a bird's, a scuttler's); at most "most" (a small creature's legs may
  // blur, as a spider's do, where a man's would churn).
  runRate(speed, fallback, most = 2.2, name = 'run') {
    const s = this.stride(name);
    const world = s ? s * this.root.scale.x : 0;
    if (world < 0.35) return fallback;
    return Math.max(0.5, Math.min(most, speed / world));
  }

  // How fast the ground goes by under its feet when its run plays at speed 1, in its own units a
  // second (times its scale for the world's): the speed of a foot while it is planted, from bones
  // that touch the ground. A run played at the speed the figure really moves over this keeps its
  // feet where they land instead of sliding. Null where it cannot be told. (Of its walk, the same.)
  stride(name = 'run') { return this.gait(name).speed; }

  // Where in its run (0..1) each foot comes down, for the sound of the step (or in its walk).
  footfalls(name = 'run') { return this.gait(name).plants; }

  gait(name = 'run') {
    const clip = this.clips[name];
    if (!clip) return { speed: null, plants: null };
    if (strides.has(clip)) return strides.get(clip);
    let out = null;
    const downs = [];
    try {
      const bones = [];
      this.root.traverse((o) => { if (o.isBone) bones.push(o); });
      const mixer = new THREE.AnimationMixer(this.root);
      const a = mixer.clipAction(clip);
      a.play();
      const N = 48, dt = clip.duration / N, p = new THREE.Vector3();
      const tracks = bones.map(() => []);
      this.root.updateMatrixWorld(true);
      const inv = this.root.matrixWorld.clone().invert();
      for (let i = 0; i <= N; i++) {
        mixer.setTime(i * dt);
        this.root.updateMatrixWorld(true);
        bones.forEach((b, j) => { p.setFromMatrixPosition(b.matrixWorld).applyMatrix4(inv); tracks[j].push(p.clone()); });
      }
      a.stop();
      mixer.uncacheRoot(this.root);
      // (from the bones that move: a still root joint left below the ground by the export, as the
      // legionnaire's and the warlord's are, stood for the floor and left no foot near it)
      let lo = Infinity, hi = -Infinity;
      for (const t of tracks) {
        if (t.every((q) => q.distanceToSquared(t[0]) < 1e-8)) continue;
        for (const q of t) { lo = Math.min(lo, q.y); hi = Math.max(hi, q.y); }
      }
      const H = hi - lo;
      const v = [], feet = [];
      if (H > 0) {
        tracks.forEach((t, j) => {
          // (no skeleton's root is a foot: the tiger's bobs with its body, standing still under it,
          // and drew the measure to nothing)
          if (!bones[j].parent || !bones[j].parent.isBone) return;
          const m = Math.min(...t.map((q) => q.y));
          if (m > lo + 0.06 * H) return;
          // (only a foot that lifts and swings: a still root or a helper bone on the ground at its
          // origin stands at no speed at all and drew the measure toward nothing)
          if (Math.max(...t.map((q) => q.y)) - m < 0.03 * H) return;
          feet.push(t);
          for (let i = 1; i < t.length; i++) {
            if (t[i].y > m + 0.025 * H || t[i - 1].y > m + 0.025 * H) continue;
            v.push(Math.hypot(t[i].x - t[i - 1].x, t[i].z - t[i - 1].z) / dt);
          }
        });
      }
      if (v.length >= 4) { v.sort((x, y) => x - y); out = v[v.length >> 1] || null; }
      // A step falls where the weight goes over from one side's foot to the other's: at each
      // moment the lowest of the feet bears it (its side from where that foot stands on average).
      if (feet.length >= 2) {
        const mx = feet.map((t) => t.slice(0, N).reduce((acc, q) => acc + q.x, 0) / N);
        const mid = mx.reduce((acc, x) => acc + x, 0) / mx.length;
        const side = mx.map((x) => (x >= mid ? 1 : -1));
        // (one foot a side, the one that comes lowest: a hem or a sash that sweeps the ground is
        // no foot)
        const lowOf = (t) => Math.min(...t.map((q) => q.y));
        const pick = [1, -1].map((sd) => {
          let best = -1;
          feet.forEach((t, j) => { if (side[j] === sd && (best < 0 || lowOf(t) < lowOf(feet[best]))) best = j; });
          return best;
        }).filter((j) => j >= 0);
        // A foot comes down when it drops to near its lowest after it has been well up (round
        // the loop twice, so one that lands at the seam is counted).
        // (one landing a foot: the one after its longest time in the air, a stumble or a toe
        // tapping down mid-swing being none)
        for (const j of pick) {
          const t = feet[j], m = lowOf(t);
          let upAt = -1, best = null;
          for (let i = 0; i < 2 * N; i++) {
            const y = t[i % N].y;
            if (y > m + 0.08 * H) { if (upAt < 0) upAt = i; } else if (upAt >= 0 && y <= m + 0.03 * H) {
              if (i >= N && (!best || i - upAt > best.len)) best = { at: (i % N) / N, len: i - upAt };
              upAt = -1;
            }
          }
          if (best) downs.push(best.at);
        }
      }
    } catch (e) { out = null; }
    // (the toes and heel of one foot come down together: one step for those close in time)
    downs.sort((x, y) => x - y);
    const plants = [];
    for (const d of downs) if (!plants.length || d - plants[plants.length - 1] > 0.15) plants.push(d);
    if (plants.length > 1 && plants[0] + 1 - plants[plants.length - 1] <= 0.15) plants.pop();
    // (two feet in turn land half a stride apart: one read far off that is set there from the other)
    if (plants.length === 2 && Math.abs(plants[1] - plants[0] - 0.5) > 0.15) plants[1] = (plants[0] + 0.5) % 1;
    const g = { speed: out, plants: out && plants.length ? plants : null };
    strides.set(clip, g);
    return g;
  }

  // True once each time the run (or the walk), as it plays, brings a foot down.
  stepped() {
    const a = this.current, name = this.currentName;
    if (!a || (name !== 'run' && name !== 'walk') || !this.footfalls(name)) { this.lastPhase = null; return false; }
    const ph = (a.time / a.getClip().duration) % 1;
    const was = this.lastPhase;
    this.lastPhase = ph;
    if (was == null) return false;
    return this.footfalls(name).some((p) => (ph >= was ? p > was && p <= ph : p > was || p <= ph));
  }

  // Gives back what this figure alone holds once it leaves the scene: its own copies of the
  // materials (the pictures are the model's, shared) and the little picture of its bones. Without
  // this each monster slain left both behind, and the materials kept their shaders on the card.
  // (lasting: its shaders kept past the area too, as a companion's, who goes along: keep.js)
  dispose(lasting = false) {
    this.mixer.stopAllAction();
    this.mixer.uncacheRoot(this.root);
    this.root.traverse((o) => {
      if (o.isSkinnedMesh && o.skeleton) o.skeleton.dispose();
      if (o.isMesh) for (const m of Array.isArray(o.material) ? o.material : [o.material]) retire(m, false, lasting);
    });
  }
}

export class Heroes {
  constructor(scene) {
    this.scene = scene;
    this.key = null;
    this.avatar = null;
    this.rig = null;
  }

  async setClass(sprite) {
    if (this.key === sprite) return;
    this.key = sprite;
    if (this.avatar) this.scene.remove(this.avatar.pivot || this.avatar.root);
    if (this.rig) this.rig.dispose();
    this.avatar = new StandIn();
    this.scene.add(this.avatar.pivot);
    this.rig = null;
    const gltf = await loadHero(sprite);
    if (!gltf || this.key !== sprite) return;
    this.scene.remove(this.avatar.pivot);
    this.rig = new Rig(gltf);
    this.avatar = this.rig;
    this.scene.add(this.rig.root);
  }

  update(p, pos, dt) {
    if (this.key !== p.sprite) this.setClass(p.sprite);
    const obj = this.rig ? this.rig.root : this.avatar && this.avatar.pivot;
    if (!obj) return;
    obj.position.set(pos.x, 0, pos.y);
    // The model faces +z in its own space; the game's facing is (fx, fy) on the ground.
    // (quicker into a blow, which must land where it is aimed)
    const want = Math.atan2(p.fx, p.fy);
    const striking = p.act && p.act.dur > 0 && !p.act.recall;
    if (!this.turn || this.turnObj !== obj) { this.turn = { yaw: obj.rotation.y, vel: 0 }; this.turnObj = obj; }
    if (!p.dead) obj.rotation.y = turnToward(this.turn, want, Math.min(dt, 0.1), striking ? 0.05 : 0.085, striking ? 22 : 14);
    if (this.rig) {
      const act = p.act;
      // (a heavy blow staggers the hero, held still by the rules for a third of a second: it reels
      // back, where it stood frozen in the middle of its swing)
      this.reelK = p.reel ? (this.reelK === undefined ? 0 : this.reelK + dt / 0.3) : undefined;
      // (a blow taken on the shield: the shield thrown up before the body for a moment, as Diablo
      // II's block - over the stance, or the end of a swing already dealt; a swing still coming
      // down is the rules' and goes on)
      const blk = typeof p.block === 'number' ? p.block : null;
      if (blk !== null && (this.blockSeen === null || this.blockSeen === undefined || blk < this.blockSeen)) this.blockT = 0;
      this.blockSeen = blk;
      if (this.blockT !== undefined) { this.blockT += dt; if (this.blockT > BLOCK_HOLD) this.blockT = undefined; }
      const swinging = act && act.dur > 0 && !act.recall;
      const blocking = this.blockT !== undefined && this.rig.clips.block && p.anim !== 'run' && (!swinging || act.t >= act.hitAt);
      if (p.dead) this.rig.play('die', Math.min(1, p.deadT / 1.2));
      else if (p.reel && this.rig.clips.hit) this.rig.play('hit', Math.min(1, this.reelK));
      else if (blocking) this.rig.play('block');
      else if (swinging) this.rig.play('attack', impactK(this.key, act.t / act.dur, act.hitAt / act.dur));
      // (at the speed its feet go over the ground: played slower, the hero slid along on them; out of
      // breath or set to walk, its walk, not its run in slow motion)
      else if (p.anim === 'run' && p.walk && this.rig.clips.walk) this.rig.play('walk', undefined, this.rig.runRate(p.speed || 3, (p.speed || 3) / 1.6, 2.2, 'walk'));
      else if (p.anim === 'run') this.rig.play('run', undefined, this.rig.runRate(p.speed || 5, (p.speed || 5) / 5.6));
      else this.rig.play('stance');
      this.rig.update(dt);
    }
  }
}

// Companions with a model of their own (the Wildcaller's beasts, the Gravecaller's dead, the hireling): rigs keyed by the
// sprite the game names. Returns null when there is no model for it.
const allyCache = new Map();
export function allyModel(key) {
  if (!/^(pet_|hero_|npc_|mon_|merc_)/.test(key)) return null;
  if (!allyCache.has(key)) {
    allyCache.set(key, null);
    loadHero(key).then((g) => allyCache.set(key, g || false));
  } else touch('h:' + key);
  return allyCache.get(key) || null;
}
