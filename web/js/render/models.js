// Ashen Abyss (web): the 3D scenery: which models dress which kind of area, loading them (glTF
// made by tools/build_web_assets.py from Poly Haven and Sketchfab packs) and placing them as
// instanced meshes. Until a model has loaded, a plain stand-in shape takes its place.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { patchWorldMaterial } from './shaders.js';

function hash(x, y, s = 0) {
  let h = (x * 374761393 + y * 668265263 + s * 2147483647) | 0;
  h = (h ^ (h >>> 13)) * 1274126177 | 0;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
}

// Model sets: [model name, scale range, sink below ground]. Names are files in assets/models.
const SETS = {
  trees_coast: [['pine_tree_01', 0.8, 1.15], ['tree_small_02', 0.9, 1.2], ['dead_tree_trunk', 0.9, 1.1], ['shrub_01', 0.9, 1.3]],
  trees_snow: [['fir_tree_01', 0.8, 1.2], ['dead_fir', 0.8, 1.1], ['pine_tree_01', 0.8, 1.0]],
  trees_moss: [['tree_small_02', 0.9, 1.3], ['oak_tree', 0.8, 1.1], ['shrub_02', 1.0, 1.4], ['root_cluster_01', 0.9, 1.2]],
  trees_ash: [['dead_tree_trunk', 0.9, 1.2], ['dead_tree_trunk_02', 0.9, 1.2], ['dead_quiver_trunk', 0.9, 1.1], ['dead_trees', 0.9, 1.1]],
  trees_peak: [['fir_tree_01', 0.7, 1.0], ['dead_fir', 0.8, 1.1]],
  rocks: [['namaqualand_boulder_02', 0.5, 0.8], ['namaqualand_boulder_04', 0.5, 0.8], ['rock_07', 0.7, 1.1], ['rock_09', 0.7, 1.1], ['stone_01', 0.8, 1.2]],
  ruins: [['gothic_statue', 0.8, 1.0], ['angel_statue', 0.8, 1.0], ['tombstone', 0.8, 1.1], ['marble_bust_01', 1.4, 1.8], ['horse_statue_01', 1.0, 1.2]],
  clutter: [['wooden_barrels_01', 0.9, 1.1], ['wooden_crate_01', 0.9, 1.1], ['wooden_crate_02', 0.9, 1.1], ['wine_barrel_01', 0.9, 1.1], ['GothicCabinet_01', 0.9, 1.0], ['brass_candleholders', 1.0, 1.2]],
};
const TOWN = {
  tent: ['wooden_barrels_01'], crate: ['wooden_crate_01', 'wooden_crate_02'], cart: ['wooden_picnic_table'], anvil: ['wine_barrel_01'],
  fire: ['stone_fire_pit'], logs: ['tree_stump_01'], tree: ['pine_tree_01'], rock: ['namaqualand_boulder_02'], stump: ['tree_stump_02'],
  sign: ['wooden_lantern_01'],
};

function treesFor(look) {
  switch (look.mood) {
    case 'snow': return SETS.trees_snow;
    case 'moss': return SETS.trees_moss;
    case 'ash': return SETS.trees_ash;
    case 'peak': return SETS.trees_peak;
    default: return SETS.trees_coast;
  }
}

const loader = new GLTFLoader();
const cache = new Map();      // name -> Promise<{parts:[{geometry, material}], height}> | null
const ready = new Map();      // name -> loaded entry (or null when missing)

function loadModel(name) {
  if (cache.has(name)) return cache.get(name);
  const pr = new Promise((resolve) => {
    loader.load(`assets/models/${name}.glb`, (gltf) => {
      const parts = [];
      gltf.scene.updateMatrixWorld(true);
      const box = new THREE.Box3().setFromObject(gltf.scene);
      gltf.scene.traverse((o) => {
        if (o.isMesh) {
          const g = o.geometry.clone();
          g.applyMatrix4(o.matrixWorld);
          const mat = o.material.clone();
          if (mat.map) mat.map.anisotropy = 4;
          // Leaves and the like: cut out, not blended.
          if (mat.transparent || mat.alphaMap || (mat.map && mat.alphaTest > 0)) {
            mat.transparent = false;
            mat.alphaTest = Math.max(mat.alphaTest || 0, 0.5);
            mat.side = THREE.DoubleSide;
          }
          patchWorldMaterial(mat, { cut: true });
          parts.push({ geometry: g, material: mat });
        }
      });
      const entry = { parts, height: box.max.y - box.min.y, minY: box.min.y };
      ready.set(name, entry);
      resolve(entry);
    }, undefined, () => { ready.set(name, null); resolve(null); });
  });
  cache.set(name, pr);
  return pr;
}

// Stand-ins: a dark cone of a tree, a lump of rock, a block.
const standGeo = {
  tree: (() => {
    const trunk = new THREE.CylinderGeometry(0.08, 0.14, 1.2, 6).translate(0, 0.6, 0);
    const crown = new THREE.ConeGeometry(0.9, 2.6, 7).translate(0, 2.3, 0);
    return [trunk, crown];
  })(),
  rock: [new THREE.IcosahedronGeometry(0.6, 1).scale(1, 0.7, 1).translate(0, 0.3, 0)],
  block: [new THREE.BoxGeometry(0.7, 0.8, 0.7).translate(0, 0.4, 0)],
};
const standMat = {
  tree: [new THREE.MeshStandardMaterial({ color: 0x2a2018, roughness: 1 }), new THREE.MeshStandardMaterial({ color: 0x18261a, roughness: 1 })],
  rock: [new THREE.MeshStandardMaterial({ color: 0x3a3631, roughness: 1 })],
  block: [new THREE.MeshStandardMaterial({ color: 0x3a2a1c, roughness: 1 })],
};
for (const k in standMat) standMat[k].forEach((m) => patchWorldMaterial(m, { cut: true }));

export const Models = {
  // Every model an area of this look may use, to load before it is built.
  namesFor(look) {
    const names = new Set();
    const add = (set) => set.forEach(([n]) => names.add(n));
    if (look.kind === 'outdoor') { add(treesFor(look)); add(SETS.rocks); }
    else if (look.kind === 'cave') { add(SETS.rocks); }
    else { add(SETS.ruins); add(SETS.clutter); }
    Object.values(TOWN).forEach((l) => l.forEach((n) => names.add(n)));
    return [...names];
  },

  async ensure(look) {
    await Promise.all(this.namesFor(look).map(loadModel));
  },

  // Places the scenery: spots are { x, y, belt } on scenery tiles. Returns a group.
  dress(terrain, spots, kind, look) {
    const group = new THREE.Group();
    const town = terrain.map.townProps || [];
    const townAt = new Map();
    for (const tp of town) townAt.set(tp[1] * terrain.w + tp[0], tp[2]);
    // Each connected cluster of scenery tiles takes one set (trees with trees, ruins with ruins).
    const clusterSet = new Map();
    const pickSet = (sx, sy) => {
      if (kind === 'outdoor') return hash(sx, sy, 3) < 0.78 ? treesFor(look) : SETS.rocks;
      if (kind === 'cave') return SETS.rocks;
      return hash(sx, sy, 4) < 0.5 ? SETS.ruins : SETS.clutter;
    };
    const seen = new Uint8Array(terrain.w * terrain.h);
    const spotAt = new Map(spots.map((s) => [s.y * terrain.w + s.x, s]));
    for (const s of spots) {
      const i0 = s.y * terrain.w + s.x;
      if (seen[i0]) continue;
      const set = s.belt ? treesFor(look) : pickSet(s.x, s.y);
      const stack = [s];
      seen[i0] = 1;
      while (stack.length) {
        const c = stack.pop();
        clusterSet.set(c.y * terrain.w + c.x, set);
        for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
          const j = (c.y + dy) * terrain.w + (c.x + dx);
          const n = spotAt.get(j);
          if (n && !seen[j] && !!n.belt === !!s.belt) { seen[j] = 1; stack.push(n); }
        }
      }
    }
    // Instances by model name.
    const byModel = new Map();
    const put = (name, x, z, scale, rot) => {
      if (!byModel.has(name)) byModel.set(name, []);
      byModel.get(name).push([x, z, scale, rot]);
    };
    for (const s of spots) {
      const i = s.y * terrain.w + s.x;
      const r = hash(s.x, s.y, 21);
      const townKind = townAt.get(i);
      if (townKind) {
        const list = TOWN[townKind] || TOWN.crate;
        put(list[Math.floor(r * list.length) % list.length], s.x + 0.5, s.y + 0.5, 1, r * Math.PI * 2);
        if (townKind === 'fire') terrain.lights.push({ x: s.x + 0.5, y: s.y + 0.5, h: 0.8, color: 0xff8a3a, power: 1, flicker: 1 });
        continue;
      }
      const set = clusterSet.get(i) || SETS.rocks;
      const [name, s0, s1] = set[Math.floor(hash(s.x, s.y, 22) * set.length) % set.length];
      const ox = (hash(s.x, s.y, 23) - 0.5) * 0.5, oz = (hash(s.x, s.y, 24) - 0.5) * 0.5;
      put(name, s.x + 0.5 + ox, s.y + 0.5 + oz, s0 + (s1 - s0) * r, hash(s.x, s.y, 25) * Math.PI * 2);
    }
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), p = new THREE.Vector3();
    const up = new THREE.Vector3(0, 1, 0);
    for (const [name, list] of byModel) {
      const entry = ready.get(name);
      let parts;
      if (entry && entry.parts.length) {
        parts = entry.parts;
      } else {
        const k = /tree|fir|pine|oak|shrub|root|dead/.test(name) ? 'tree' : (/rock|boulder|stone/.test(name) ? 'rock' : 'block');
        parts = standGeo[k].map((g, j) => ({ geometry: g, material: standMat[k][j] }));
      }
      for (const part of parts) {
        const mesh = new THREE.InstancedMesh(part.geometry, part.material, list.length);
        list.forEach(([x, z, s, rot], i) => {
          p.set(x, entry ? -entry.minY * s * 0 : 0, z);
          q.setFromAxisAngle(up, rot);
          sc.set(s, s, s);
          m4.compose(p, q, sc);
          mesh.setMatrixAt(i, m4);
        });
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        group.add(mesh);
      }
    }
    return group;
  },
};
