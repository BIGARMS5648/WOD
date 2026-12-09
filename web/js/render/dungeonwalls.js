// Ashen Abyss (web): the dungeons' masonry. Over the wall blocks (terrain.js) stand pieces of a
// modular stone kit (assets/models/dungeon_kit.glb, or the kit the look names; see
// tools/web_models_blender.py): courses of sculpted blocks on every face the camera sees, a
// pilaster of quoins at the corners and every
// third tile along a wall, capstones on the pilasters, the crowns of the walls laid in stone, and
// an arch over each door and each mouth of a passage three tiles wide in a wall standing high.
// The camera looks from +x, +z: only faces towards +x and +z are ever seen.
import * as THREE from 'three';
import { inBlocks } from './blocks.js';
import { patchWorldMaterial } from './shaders.js';
import { Models } from './models.js';

const WALL = 0;
const SLICES = ['a', 'b', 'c'];     // the three tiles of a block's face, in order along it
const PROUD = 0.05;                 // the courses stand this far out of the block's face
const PIER = 0.28;                  // and a pilaster this far
const CHUNK = 8;                    // instances are grouped by blocks of tiles, to be culled apart

// The kit's pieces by name: geometry, material, and the box they fill.
function kitPieces(name) {
  const parts = Models.parts(name);
  if (!parts || !parts.length) return null;
  const out = {};
  for (const p of parts) {
    p.geometry.computeBoundingBox();
    out[p.name] = { geometry: p.geometry, material: p.material, box: p.geometry.boundingBox };
  }
  for (const n of ['wall_a', 'wall_b', 'wall_c', 'low_a', 'low_b', 'low_c', 'pilaster', 'pilaster_low', 'cap', 'crown']) {
    if (!out[n]) return null;
  }
  return out;
}

// terrain: the area's Terrain; list: the wall tiles drawn ([x, y]); heightOf(x, y): a drawn wall's
// height (0 for one not drawn); H: the full height. Returns a group of instanced meshes, or null
// when the kit has not loaded (the blocks alone stand then).
// opts: kit (a kit other than the look's), wallAt(x, y) (the tiles that count as wall, when not the
// map's wall tiles: a town's wall), parapet(x, y) (the sides, [dx, dy], along whose edges a wall's
// top carries the kit's merlons).
export function dressWalls(terrain, list, heightOf, H, opts = {}) {
  const kit = kitPieces(opts.kit || terrain.look.kit || 'dungeon_kit');
  if (!kit) return null;
  const tint = terrain.tintColor();
  const wallAt = opts.wallAt || ((x, y) => terrain.t(x, y) === WALL);
  // Materials: far walls thin out in front of the hero (the cutaway); the outer faces of the walls
  // cut down in front of a room are lit by their own picture near the hero, as the blocks' are;
  // the crowns are darker.
  const make = (src, { cut = false, glow = 0, shade = 1 } = {}) => {
    const m = new THREE.MeshStandardMaterial({
      map: src.map, color: tint.clone().multiplyScalar(shade), roughness: 0.92, metalness: 0,
      normalMap: src.normalMap || null,
    });
    if (glow) { m.emissive.copy(tint).multiplyScalar(0.42); m.emissiveMap = src.map; }
    patchWorldMaterial(m, { cut, glow, whole: cut });
    return m;
  };
  const mats = new Map();
  const matFor = (piece, role) => {
    const key = piece + '|' + role;
    if (!mats.has(key)) {
      const src = kit[piece].material;
      mats.set(key, role === 'far' ? make(src, { cut: true })
        : role === 'face' ? make(src, { glow: 7.5 })
          : role === 'crown' ? make(src, { cut: true, shade: 0.55 })
            : make(src, { shade: 0.55 }));
    }
    return mats.get(key);
  };

  // Instances, gathered by piece, role and block of tiles.
  const batches = new Map();
  const put = (piece, role, m4, x, z) => {
    const key = piece + '|' + role + '|' + Math.floor(x / CHUNK) + ',' + Math.floor(z / CHUNK);
    let b = batches.get(key);
    if (!b) { b = { piece, role, list: [] }; batches.set(key, b); }
    b.list.push(m4.clone());
    return [b, b.list.length - 1];
  };
  const m4 = new THREE.Matrix4(), r4 = new THREE.Matrix4(), s4 = new THREE.Matrix4(), t4 = new THREE.Matrix4();
  const c4 = new THREE.Matrix4();
  // A piece stood upright at (x, y0, z), turned rot about the vertical, scaled (sx, sy, sz).
  const stand = (piece, role, x, y0, z, rot, sx, sy, sz) => {
    m4.makeRotationY(rot).multiply(s4.makeScale(sx, sy, sz));
    m4.setPosition(x, y0, z);
    return put(piece, role, m4, x, z);
  };
  // A piece laid on its back (its face up), centred at (x, y, z): w across, l along, its face
  // standing up to y.
  const lay = (piece, role, x, y, z, rot, w, l, sz = 1) => {
    const b = kit[piece].box;
    const hgt = b.max.y - b.min.y;
    m4.makeTranslation(x, y - b.max.z * sz, z)
      .multiply(r4.makeRotationY(rot))
      .multiply(t4.makeRotationX(-Math.PI / 2))
      .multiply(s4.makeScale(w / (b.max.x - b.min.x), l / hgt, sz))
      .multiply(c4.makeTranslation(0, -(b.min.y + hgt / 2), 0));
    put(piece, role, m4, x, z);
  };
  // Courses up to a height: the full block's face, or its lowest courses (stacked, for the walls of
  // middle height).
  const courses = (full, low, h) => {
    const fh = kit[full].box.max.y, lh = kit[low].box.max.y;
    if (h > 2.6) return [[full, 0, h / fh]];
    const n = Math.max(1, Math.round(h / lh));
    const out = [];
    for (let i = 0; i < n; i++) out.push([low, (h / n) * i, h / n / lh]);
    return out;
  };

  const hOf = (x, y) => (wallAt(x, y) ? heightOf(x, y) : -1);
  // A face is seen unless a wall at least as high stands against it (an undrawn wall is rock, dark).
  const faceSeen = (x, y, dx, dy) => {
    const hn = hOf(x + dx, y + dy);
    return hn <= 0 || hn < heightOf(x, y);
  };
  const faces = [];     // { x, y, n: 'z' | 'x', h }
  for (const [x, y] of list) {
    const h = heightOf(x, y);
    if (!h) continue;
    if (faceSeen(x, y, 0, 1)) faces.push({ x, y, n: 'z', h });
    if (faceSeen(x, y, 1, 0)) faces.push({ x, y, n: 'x', h });
  }
  const faceAt = new Map(faces.map((f) => [f.n + (f.y * terrain.w + f.x), f]));
  const face = (n, x, y) => faceAt.get(n + (y * terrain.w + x));

  // Arches over the passages three tiles wide that leave a room through a far wall: the opening's
  // three tiles open on the room's side and beyond, a wall on either hand, one of them standing
  // high. (The other is mostly cut down, to show the passage beyond: the arch's jamb stands on it.)
  const arches = [];
  const archInst = [];
  const nearArch = (px, pz) => arches.some((a) => Math.abs(px - a.x) < a.halfX && Math.abs(pz - a.z) < a.halfZ);
  if (kit.arch) {
    for (const [x, y] of list) {
      // across x (a wall along x, open towards +z) and across z (a wall along z, open towards +x);
      // a jamb's face looks into the room (not along a passage, whose walls run on beside it)
      let ok = wallAt(x + 4, y) && Math.max(heightOf(x, y), heightOf(x + 4, y)) >= 2.2 && !wallAt(x + 2, y - 1)
        && (!wallAt(x, y + 1) || !wallAt(x + 4, y + 1));
      for (let i = 1; ok && i <= 3; i++) ok = !wallAt(x + i, y) && !wallAt(x + i, y + 1);
      if (ok) arches.push({ x: x + 2.5, z: y + 1, rot: 0, halfX: 2.6, halfZ: 0.6 });
      ok = wallAt(x, y + 4) && Math.max(heightOf(x, y), heightOf(x, y + 4)) >= 2.2 && !wallAt(x - 1, y + 2)
        && (!wallAt(x + 1, y) || !wallAt(x + 1, y + 4));
      for (let i = 1; ok && i <= 3; i++) ok = !wallAt(x, y + i) && !wallAt(x + 1, y + i);
      if (ok) arches.push({ x: x + 1, z: y + 2.5, rot: Math.PI / 2, halfX: 0.6, halfZ: 2.6 });
    }
    // and over every door three tiles wide in a wall standing high on one hand at least
    for (const o of terrain.map.objects || []) {
      if (o.kind !== 'door' || (o.span || 3) !== 3) continue;
      const across = o.axis === 'x';
      const x = Math.floor(o.x - (across ? 1.5 : 0.5)), y = Math.floor(o.y - (across ? 0.5 : 1.5));
      const [ax, ay, bx, by] = across ? [x - 1, y, x + 3, y] : [x, y - 1, x, y + 3];
      if (!wallAt(ax, ay) || !wallAt(bx, by) || Math.max(heightOf(ax, ay), heightOf(bx, by)) < 2.2) continue;
      const a = across ? { x: o.x, z: y + 1, rot: 0, halfX: 2.6, halfZ: 0.6 } : { x: x + 1, z: o.y, rot: Math.PI / 2, halfX: 0.6, halfZ: 2.6 };
      if (!arches.some((b) => Math.abs(b.x - a.x) < 1 && Math.abs(b.z - a.z) < 1)) arches.push(a);
    }
    const b = kit.arch.box;
    const open = 0.65 * (b.max.x - b.min.x);      // the doorway's clear width, of the piece's whole
    for (const a of arches) {
      const sx = 3.02 / open, sy = (H + 0.1) / b.max.y;
      const out = PIER + 0.04 - b.max.z;
      const [bt, i] = stand('arch', 'far', a.x + (a.rot ? out : 0), 0, a.z + (a.rot ? 0 : out), a.rot, sx, sy, 1);
      archInst.push({ bt, i, x: a.x, z: a.z, rot: a.rot, h: H + 0.1, k: 1 });
    }
  }

  // The courses on each face, its slice by where it stands along the wall, so that the blocks'
  // joints run on from tile to tile.
  const mod3 = (v) => ((v % 3) + 3) % 3;
  for (const f of faces) {
    const front = f.h < H;
    const role = front ? 'face' : 'far';
    const i = f.n === 'z' ? mod3(f.x) : mod3(-f.y);
    for (const [piece, y0, sy] of courses('wall_' + SLICES[i], 'low_' + SLICES[i], f.h)) {
      const b = kit[piece].box;
      const sx = 1.02 / (b.max.x - b.min.x);
      const out = PROUD - b.max.z;
      if (f.n === 'z') stand(piece, role, f.x + 0.5, y0, f.y + 1 + out, 0, sx, sy, 1);
      else stand(piece, role, f.x + 1 + out, y0, f.y + 0.5, Math.PI / 2, sx, sy, 1);
    }
  }

  // The crowns of the walls, laid in the same stone.
  for (const [x, y] of list) {
    const h = heightOf(x, y);
    if (!h) continue;
    lay('crown', h < H ? 'top' : 'crown', x + 0.5, h + 0.06, y + 0.5, ((x * 7 + y * 13) % 4) * Math.PI / 2, 1.02, 1.02, 0.6);
  }

  // A parapet along the outer edges of a wall's top: the kit's merlons, a tile's length each.
  if (opts.parapet && kit.merlon) {
    const b = kit.merlon.box;
    const sx = 1.02 / (b.max.x - b.min.x), d = (b.max.z - b.min.z) / 2 + 0.03;
    for (const [x, y] of list) {
      const h = heightOf(x, y);
      if (!h) continue;
      for (const [dx, dy] of opts.parapet(x, y)) {
        const rot = dx ? Math.sign(dx) * Math.PI / 2 : (dy > 0 ? 0 : Math.PI);
        const px = x + 0.5 + dx * (0.5 - d), pz = y + 0.5 + dy * (0.5 - d);
        stand('merlon', 'far', px, h + 0.03, pz, rot, sx, 1, 1);
      }
    }
  }

  // Pilasters: at the ends of every run of faces (the corners), where the slices start over (every
  // third tile), and where a wall steps up or down. At an outer corner one pilaster wraps it.
  const piers = new Map();
  const pier = (px, pz, h, rot) => {
    const key = px + ',' + pz;
    const p = piers.get(key);
    if (!p) piers.set(key, { px, pz, h, rot });
    else p.h = Math.max(p.h, h);
  };
  for (const f of faces) {
    const { x, y, h } = f;
    if (f.n === 'z') {
      // its ends: (x, y + 1) and (x + 1, y + 1); the run goes on through the face beside
      const l = face('z', x - 1, y), r = face('z', x + 1, y);
      if (!l || l.h !== h || mod3(x) === 0) pier(x, y + 1, Math.max(h, l ? l.h : 0), 0);
      if (!r || r.h !== h) pier(x + 1, y + 1, Math.max(h, r ? r.h : 0), 0);
    } else {
      // its ends: (x + 1, y + 1) and (x + 1, y); along it the slices run towards -z
      const a = face('x', x, y + 1), b = face('x', x, y - 1);
      if (!a || a.h !== h) pier(x + 1, y + 1, Math.max(h, a ? a.h : 0), Math.PI / 2);
      if (!b || b.h !== h || mod3(-y) === 2) pier(x + 1, y, Math.max(h, b ? b.h : 0), Math.PI / 2);
    }
  }
  for (const p of piers.values()) {
    if (nearArch(p.px, p.pz)) continue;
    const front = p.h < H;
    let { px, pz } = p;
    const rot = p.rot;
    const kb = kit.pilaster.box;
    const half = (kb.max.x - kb.min.x) / 2;
    const out = PIER - kb.max.z;
    // An outer corner (the tile behind the point stands, those on both hands are open): wrap it.
    const outer = wallAt(px - 1, pz - 1) && !wallAt(px, pz - 1) && !wallAt(px - 1, pz);
    // An inner corner (the tiles on both hands of the point stand, the one before it is open): in
    // the angle.
    const inner = wallAt(px, pz - 1) && wallAt(px - 1, pz) && !wallAt(px, pz);
    if (outer) { px += PIER / 2 - half; pz += PIER / 2 - half; }
    else if (inner) { px += PIER - half; pz += PIER - half; }
    else if (rot) px += out;
    else pz += out;
    const top = p.h + 0.1;
    for (const [piece, y0, sy] of courses('pilaster', 'pilaster_low', top)) {
      stand(piece, front ? 'face' : 'far', px, y0, pz, rot, 1, sy, 1);
    }
    lay('cap', front ? 'top' : 'crown', px, top + 0.12, pz, rot, 0.7, 0.62, 0.9);
  }

  // The instanced meshes.
  const group = new THREE.Group();
  group.name = 'masonry';
  for (const b of batches.values()) {
    // (in blocks of the area, so that what is off screen is left out: blocks.js; where each piece
    // went is kept for the arches that sink out of the way)
    b.at = [];
    for (const ix of inBlocks(b.list, (m) => [m.elements[12], m.elements[14]])) {
      const mesh = new THREE.InstancedMesh(kit[b.piece].geometry, matFor(b.piece, b.role), ix.length);
      ix.forEach((j, i) => { mesh.setMatrixAt(i, b.list[j]); b.at[j] = [mesh, i]; });
      // (the blocks under the courses cast the walls' shadows; what stands out of them casts its own)
      // (but not the piers of the walls kept low before a room: the hero's lantern threw them out
      // over the floor beyond as loose dark blocks, apart from the low wall's own short shadow)
      mesh.castShadow = /^(pilaster|arch|merlon)/.test(b.piece) && b.role !== 'face';
      mesh.receiveShadow = true;
      mesh.computeBoundingSphere();
      group.add(mesh);
    }
  }
  group.userData.arches = archInst.map((a) => ({ ...a, mesh: a.bt.at[a.i][0], i: a.bt.at[a.i][1], m: a.bt.list[a.i], bt: undefined }));
  return group;
}

// An arch over a passage, seen from behind (the hero in the passage beyond it): the cutaway took
// its lintel and left one jamb standing alone on the low wall, a stray post. The whole arch sinks
// out of the way instead, and rises again as the hero comes out. (hx, hz: the hero; the camera
// looks down the diagonal from +x, +z)
const sunk = new THREE.Matrix4();
export function updateArches(group, hx, hz, dt) {
  const list = group && group.userData.arches;
  if (!list) return;
  for (const a of list) {
    const t = a.rot ? a.x - hx : a.z - hz;
    const across = a.rot ? hz + t - a.z : hx + t - a.x;
    const behind = t > 0 && t < 7 && Math.abs(across) < 2.6;
    const k = Math.max(0, Math.min(1, a.k + (behind ? -dt : dt) * 3));
    if (k === a.k) continue;
    a.k = k;
    sunk.copy(a.m);
    sunk.elements[13] -= (1 - k) * a.h;
    a.mesh.setMatrixAt(a.i, sunk);
    a.mesh.instanceMatrix.needsUpdate = true;
  }
}
