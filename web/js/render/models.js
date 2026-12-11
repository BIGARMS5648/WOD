// Ashen Abyss (web): the 3D scenery: which models dress which kind of area, loading them (glTF
// made by tools/build_web_assets.py from Poly Haven and Sketchfab packs) and placing them as
// instanced meshes. Until a model has loaded, a plain stand-in shape takes its place.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { patchWorldMaterial, capTextures } from './shaders.js';
import { track, touch, sceneBytes, freeScene } from './residency.js';
import { inBlocks } from './blocks.js';

function hash(x, y, s = 0) {
  let h = (x * 374761393 + y * 668265263 + s * 2147483647) | 0;
  h = (h ^ (h >>> 13)) * 1274126177 | 0;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
}

// Model sets: [model name, scale range, sink below ground]. Names are files in assets/models.
const SETS = {
  // (no dead_trees or stalagmite_low: they came without any texture and showed as bare grey
  // shapes, the dead trees as pale white worms in the ash; no tree_small_02: its leaves,
  // thousands of loose cards, cost 42000 triangles a tree and, cut out, showed only as a few sticks)
  trees_coast: [['noble_fir', 0.7, 0.95], ['noble_fir', 0.8, 1.1], ['dead_conifer', 0.9, 1.1], ['conifer_shrub', 0.8, 1.1], ['shrub_01', 0.9, 1.3]],
  trees_snow: [['noble_fir', 0.85, 1.2], ['dead_fir', 0.85, 1.1], ['dead_fir_2', 0.8, 1.0], ['conifer_sapling', 0.9, 1.3], ['dead_conifer', 0.8, 1.0]],
  trees_moss: [['noble_fir', 0.7, 1.0], ['conifer_shrub', 0.9, 1.2], ['shrub_02', 1.0, 1.4], ['root_cluster_01', 0.9, 1.2], ['fern_02', 1.0, 1.6]],
  // (the fungal wood and fen of the third act: toadstools the height of trees, some faintly aglow
  // under their caps (GLOWS), ferns and roots in their shade)
  trees_fungal: [['amanita', 2.6, 3.6], ['boletus', 2.4, 3.4], ['amanita', 1.7, 2.5], ['boletus', 1.5, 2.2],
    ['boletus', 2.8, 3.6], ['fern_02', 1.0, 1.5], ['root_cluster_01', 0.9, 1.2], ['conifer_shrub', 0.8, 1.0]],
  // (standing snags and burnt stumps: two kinds of fallen log in five heaped the belt into
  // pick-up sticks, and the one fallen trunk left, fourteen metres long, still lay across a dozen
  // others wherever the belt was deep)
  trees_ash: [['dead_quiver_trunk', 0.9, 1.1], ['dead_fir_2', 0.8, 1.0], ['dead_conifer_2', 0.8, 1.0], ['dead_fir_2', 0.85, 1.05],
    ['dead_conifer', 0.8, 1.0], ['dead_conifer_2', 0.85, 1.05], ['tree_stump_01', 0.9, 1.2], ['root_cluster_01', 0.9, 1.2]],
  trees_peak: [['noble_fir', 0.75, 1.0], ['dead_fir', 0.8, 1.1], ['dead_conifer', 0.8, 1.0], ['conifer_sapling', 0.9, 1.2]],
  rocks: [['namaqualand_boulder_02', 0.7, 1.0], ['namaqualand_boulder_04', 0.7, 1.0], ['namaqualand_boulder_05', 0.7, 1.0], ['mossy_boulder', 0.6, 0.9],
    ['namaqualand_boulder_04', 0.6, 0.9], ['rock_07', 0.8, 1.2], ['rock_09', 0.8, 1.2]],
  ruins: [['gothic_statue', 0.85, 1.0], ['angel_statue', 0.9, 1.05], ['angel_statue_2', 0.9, 1.05], ['tombstone', 0.85, 1.1],
    ['marble_bust_01', 1.0, 1.3], ['horse_statue_01', 0.9, 1.1], ['lion_head', 0.9, 1.1]],
  // (no cave_pillar: its pale hourglass, a boulder balanced on a thin neck, stood in the brown caves
  // like a pair of bone goblets; the scanned rocks alone)
  cave_stone: [['rock_07', 0.7, 1.0], ['namaqualand_boulder_05', 0.7, 1.0], ['namaqualand_boulder_02', 0.6, 0.9], ['rock_09', 0.6, 0.9],
    ['namaqualand_boulder_04', 0.7, 1.0], ['rock_07', 0.9, 1.3]],
  cave_ice: [['ice_cluster', 1.0, 1.5], ['ice_cluster_4', 0.8, 1.1], ['ice_cluster_4', 0.65, 0.9], ['ice_cluster', 0.8, 1.1], ['rock_09', 0.6, 0.9]],
  // (no glow_mushroom: its spotted blue caps read as a cartoon among the scanned stone)
  cave_glow: [['boletus', 1.1, 1.8], ['amanita', 0.9, 1.5], ['rock_09', 0.6, 0.9], ['mossy_boulder_m', 0.6, 0.9], ['root_cluster_01', 0.9, 1.2]],
  cave_void: [['stalagmite', 0.7, 1.1], ['stalagmite', 0.5, 0.8], ['rock_07', 0.9, 1.3], ['rock_09', 0.6, 0.9]],
  clutter: [['wooden_barrels_01', 0.9, 1.1], ['wooden_crate_01', 0.9, 1.1], ['wooden_crate_02', 0.9, 1.1], ['wine_barrel_01', 0.9, 1.1],
    ['wooden_bucket_02', 0.8, 1.0], ['GothicCabinet_01', 0.9, 1.0], ['brass_candleholders', 0.9, 1.1], ['wooden_candlestick', 0.9, 1.1]],
};
// Scenery the maps place by name (the camp's furniture, the landmarks of Landmarks.lua): models to
// choose from, how much of the footprint to fill (fit) or how tall to stand (h, in metres), fire
// (height of the flame, its size) and glow (a coloured light).
const TOWN = {
  fire: { m: ['stone_fire_pit'], fit: 1.0, flame: [0.35, 1.6] },
  logs: { m: ['tree_stump_01', 'tree_stump_02'], fit: 1.0 },
  pavilion: { m: ['tent_big'], fit: 0.95 },
  // Houses, each its own model (the maps choose which stands where), filling their tiles.
  house_timber: { m: ['house_timber'], fit: 1.05 },
  house_stone: { m: ['house_stone'], fit: 1.05 },
  house_plaster: { m: ['house_plaster'], fit: 1.0 },
  house_balcony: { m: ['house_balcony'], fit: 1.05 },
  hut_log: { m: ['hut_log'], fit: 1.08 },
  hut_tall: { m: ['hut_tall'], fit: 1.1 },
  hut_shed: { m: ['hut_shed'], fit: 1.0 },
  // (the camp's canvas weathered: its new yellow cloth stood out of the dark as a beach tent)
  tent: { m: ['tent_closed'], fit: 0.95, tint: '0.74,0.68,0.6,0.4' },
  tent_arched: { m: ['tent_arched'], fit: 0.95, tint: '0.74,0.68,0.6,0.4' },
  canopy: { m: ['canopy'], fit: 0.95, tint: '0.74,0.68,0.6,0.4' },
  stall: { m: ['market_stall'], fit: 1.0 },
  wagon_covered: { m: ['merchant_cart'], fit: 1.0 },
  wagon: { m: ['wagon'], fit: 1.0 },
  cart: { m: ['cart'], fit: 1.0 },
  crate: { m: ['wooden_crate_01', 'wooden_crate_02'], fit: 0.9 },
  barrel: { m: ['wine_barrel_01'], fit: 0.8 },
  hay: { m: ['hay_bales'], fit: 1.1 },
  anvil: { m: ['anvil'], fit: 1.0 },
  forge: { m: ['brazier_iron'], fit: 1.0, flame: [1.05, 0.7] },
  trough: { m: ['smith_set'], fit: 1.0 },
  // (face: turned to the camera, the map's turn kept only within 35 degrees of it; a standard seen
  // edge-on is a black stick)
  banner: { m: ['banner_standard'], h: 3.0, tint: '0.74,0.64,0.6', face: true },
  // (sink: the part of its height driven into the ground, a spike's)
  torch: { m: ['torch_post'], h: 2.4, sink: 0.14, flame: [1.88, 0.35] },
  brazier: { m: ['brazier'], fit: 1.0, flame: [1.0, 0.8] },
  well: { m: ['well'], fit: 1.0 },
  tree: { m: ['noble_fir'], fit: 1.0 },
  rock: { m: ['mossy_boulder_m'], fit: 1.0 },
  stump: { m: ['tree_stump_02'], fit: 1.0 },
  sign: { m: ['wooden_lantern_01'], fit: 1.0 },
  tentA: { m: ['tent_closed'], fit: 1.6, tint: '0.74,0.68,0.6,0.4' }, tentB: { m: ['tent_arched'], fit: 1.6, tint: '0.74,0.68,0.6,0.4' },
  // Landmarks and the dressing of caves and dungeons.
  // (stone: dressed stone, toned by the area's own stone where it has one)
  column: { m: ['pillar_broken'], h: 2.8, stone: true },
  column_broken: { m: ['pillar_broken', 'column_broken_2'], h: 2.2, stone: true },
  menhir: { m: ['menhir_marz'], h: 2.6 },
  grave: { m: ['tombstone'], h: 1.15 },
  statue: { m: ['angel_statue', 'angel_statue_2', 'gothic_statue'], h: 2.3, stone: true },
  candles: { m: ['brass_candleholders', 'wooden_candlestick'], h: 1.15, flame: [1.2, 0.22] },
  mushroom: { m: ['amanita', 'boletus'], h: 1.3, glow: [0x6fb0ff, 0.35, 1.2] },
  mushroom_big: { m: ['amanita', 'boletus', 'amanita'], h: 4.6, glow: [0x6fb0ff, 0.6, 3.4] },
  // (in the void the same crystals grow violet: the bare stalagmite cones read as witches' hats)
  crystal: { m: ['ice_cluster', 'ice_cluster_4', 'ice_cluster_4'], h: 1.5, glow: [0x6fc0ff, 0.42, 2.1], void: ['ice_cluster', 'ice_cluster_4', 'ice_cluster_4'], voidTint: '0.78,0.5,1' },
  bones: { m: ['skeleton_remains', 'cow_skull'], life: true },
  rubble: { m: ['stone_01', 'rock_09'], fit: 0.6 },
  coffin: { m: ['sarcophagus'], fit: 0.95, tint: '0.7,0.66,0.6' },
  altar: { m: ['stone_altar'], fit: 1.0 },
  tower: { m: ['tower_damaged', 'tower_ruined'], fit: 1.3, tint: '0.66,0.6,0.56' },
  arch: { m: ['stone_arch'], fit: 1.0, tint: '0.6,0.56,0.52' },
  wreck: { m: ['shipwreck'], fit: 1.0 },
  boat: { m: ['old_boat'], fit: 1.0 },
  cabinet: { m: ['GothicCabinet_01'], h: 2.0 },
  sconce: { m: ['wall_torch'], h: 0.75 },
};
const PALISADE = ['palisade_a', 'palisade_b', 'palisade_c'];

// Models the game's objects are drawn with (world.js).
const OBJECT_MODELS = ['treasure_chest', 'ceramic_pot', 'antique_ceramic_vase_01', 'wicker_basket_01', 'gothic_statue', 'large_iron_gate', 'stone_01', 'tombstone', 'stone_arch', 'door_panel', 'lion_head', 'menhir_marz', 'waystone_dais', 'quest_mark', 'quest_done'];

// The widest a model may be, in tiles (models normalised by height can sprawl: a fallen trunk,
// a spreading shrub, a stack of barrels).
const CAP = {
  dead_tree_trunk_02: 4, shrub_01: 1.8, shrub_02: 1.5, shrub_03: 1.4, fern_02: 1.4,
  wooden_barrels_01: 1.8, root_cluster_01: 2.2, conifer_log: 2.6, wicker_basket_01: 0.6,
  wooden_crate_01: 1.0, wooden_crate_02: 1.0, rock_09: 1.2, rock_07: 1.1, namaqualand_boulder_02: 1.9, namaqualand_boulder_04: 1.8,
  namaqualand_boulder_05: 1.9, mossy_boulder: 1.9, mossy_boulder_m: 1.6, wooden_picnic_table: 1.8,
  GothicCabinet_01: 1.4, stone_fire_pit: 1.4, tree_stump_01: 1.0, tree_stump_02: 1.0, noble_fir: 3.6, conifer_shrub: 2.6,
  dead_fir: 3.2, dead_fir_2: 3.2, dead_conifer: 2.4, dead_conifer_2: 2.2, stone_01: 0.9,
  amanita: 2.7, boletus: 2.4,
};
function capScale(name) {
  const e = ready.get(name);
  const cap = CAP[name];
  return e && cap && e.width > cap ? cap / e.width : 1;
}

// Things that burn: a flame and a light where they stand (height of the flame).
const FLAMES = { brass_candleholders: 1.25, wooden_candlestick: 1.0 };

function caveSetFor(look) {
  switch (look.key) {
    case 'crystal': case 'rimecave': case 'windscar': return SETS.cave_ice;
    case 'glow': case 'heart': case 'garden': case 'burrow': return SETS.cave_glow;
    case 'rift': case 'hollows': return SETS.cave_void;
    default: return SETS.cave_stone;
  }
}
// Small things strewn over open ground, never in the way: pebbles, ferns, bones (model, scale range).
const SCATTER = {
  green: [['rock_09', 0.25, 0.45], ['stone_01', 0.3, 0.55], ['rock_07', 0.2, 0.4], ['fern_02', 0.5, 0.8], ['shrub_03', 0.3, 0.5], ['skeleton_remains', 0.85, 1.05]],
  bare: [['rock_09', 0.25, 0.45], ['stone_01', 0.3, 0.55], ['rock_07', 0.2, 0.4], ['skeleton_remains', 0.85, 1.05], ['cow_skull', 0.8, 1.1]],
  cave: [['rock_07', 0.2, 0.4], ['rock_09', 0.3, 0.5], ['stone_01', 0.3, 0.6], ['skeleton_remains', 0.85, 1.05], ['cow_skull', 0.8, 1.1]],
  dungeon: [['skeleton_remains', 0.85, 1.05], ['cow_skull', 0.8, 1.1], ['stone_01', 0.25, 0.45], ['wooden_bucket_02', 0.7, 0.9]],
  // (the snowfields: the pebbles lie under the drifts, the dead and the fallen wood on them; a
  // pebble's white top over its bare side read as a lump of sugar on the snow)
  snow: [['skeleton_remains', 0.85, 1.05], ['cow_skull', 0.8, 1.1], ['dry_branches_medium_01', 1.0, 1.3], ['conifer_log', 0.25, 0.35],
    ['skeleton_remains', 0.85, 1.05]],
  // (the fungal wood: little toadstools in rings and clumps, glowing caps, ferns)
  fungal: [['amanita', 0.28, 0.5], ['boletus', 0.3, 0.5], ['boletus', 0.22, 0.36], ['amanita', 0.2, 0.32], ['fern_02', 0.4, 0.7],
    ['shrub_03', 0.3, 0.5], ['rock_09', 0.25, 0.45], ['root_cluster_01', 0.25, 0.35], ['boletus', 0.18, 0.3]],
  // (the wreck's beach: driftwood and roots the sea threw up, the bones of the drowned; no crates
  // or casks, which would read as things to break open)
  shore: [['rock_09', 0.2, 0.4], ['stone_01', 0.25, 0.5], ['dead_tree_trunk_02', 0.12, 0.18], ['root_cluster_01', 0.26, 0.38],
    ['skeleton_remains', 0.85, 1.05], ['shrub_03', 0.3, 0.45], ['dead_tree_trunk_02', 0.08, 0.12], ['conifer_log', 0.25, 0.35],
    ['dry_branches_medium_01', 1.3, 1.9]],
};
const FUNGAL = new Set(['fungal', 'fen']);
function scatterFor(look) {
  if (look.key === 'shore') return SCATTER.shore;
  if (FUNGAL.has(look.key)) return SCATTER.fungal;
  if (look.kind === 'cave') return SCATTER.cave;
  if (look.kind === 'dungeon') return SCATTER.dungeon;
  if (look.mood === 'snow' || look.mood === 'peak') return SCATTER.snow;
  return (look.mood === 'coast' || look.mood === 'moss') ? SCATTER.green : SCATTER.bare;
}

// Scenery that glows: a coloured light where it stands (colour, power, height).
// (the light stands over a crystal, not inside it, where it would burn its faces white)
// (a toadstool's light hangs under its cap, the glow of its gills on the stem and the ground)
const GLOWS = { amanita: [0x7fe0c0, 0.34, 0.8], boletus: [0x7fe0c0, 0.3, 0.8], ice_cluster: [0x6fc0ff, 0.36, 1.9],
  ice_cluster_4: [0x6fc0ff, 0.4, 2.1], stalagmite: [0xa060ff, 0.45, 1.4] };

// The living conifers, whose needles take an area's treeTint.
const EVERGREEN = new Set(['noble_fir', 'conifer_sapling', 'conifer_shrub']);
function treesFor(look) {
  if (FUNGAL.has(look.key)) return SETS.trees_fungal;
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
  if (cache.has(name)) { touch('m:' + name); return cache.get(name); }
  const pr = new Promise((resolve) => {
    loader.load(`assets/models/${name}.glb`, (gltf) => {
      capTextures(gltf.scene);
      const parts = [];
      gltf.scene.updateMatrixWorld(true);
      const box = new THREE.Box3().setFromObject(gltf.scene);
      gltf.scene.traverse((o) => {
        if (o.isMesh) {
          const g = o.geometry.clone();
          g.applyMatrix4(o.matrixWorld);
          const mat = o.material.clone();
          if (mat.map) mat.map.anisotropy = 4;
          // Leaves and the like: cut out, not blended. (A JPEG picture has no transparency: a
          // stone whose material asks for cutting out would only fade through a screen of dots.)
          // (pictures stored as WebP carry the mark of having been JPEGs: tools/webp_glb.py)
          const opaquePic = mat.map && (mat.map.userData.mimeType === 'image/jpeg' || mat.userData.opaquePic) && !mat.alphaMap;
          if (opaquePic) { mat.transparent = false; mat.alphaTest = 0; }
          if (mat.transparent || mat.alphaMap || (mat.map && mat.alphaTest > 0)) {
            mat.transparent = false;
            mat.alphaTest = Math.max(mat.alphaTest || 0, 0.5);
            mat.side = THREE.DoubleSide;
          }
          patchWorldMaterial(mat, { cut: true, cutFrom: 1 });
          // (the model's own, kept while it is loaded; an area's copies of it go with the area)
          mat.userData.kept = true;
          parts.push({ geometry: g, material: mat, name: o.name });
        }
      });
      const entry = { parts, height: box.max.y - box.min.y, minY: box.min.y,
        width: Math.max(box.max.x - box.min.x, box.max.z - box.min.z) };
      ready.set(name, entry);
      // (let go when no recent area has used it: residency.js)
      const holder = new THREE.Group();
      for (const p of parts) holder.add(new THREE.Mesh(p.geometry, p.material));
      track('m:' + name, sceneBytes(holder), () => {
        if (ready.get(name) === entry) { ready.delete(name); cache.delete(name); }
        freeScene(holder);
        for (const p of parts) for (const k of Object.keys(p)) if (k.startsWith('whole')) p[k].dispose();
      });
      resolve(entry);
    }, undefined, () => { ready.set(name, null); resolve(null); });
  });
  cache.set(name, pr);
  return pr;
}


export const Models = {
  // Every model an area of this look may use, to load before it is built: of the named pieces,
  // only those this area sets out (every town's houses and stalls were fetched for every field).
  namesFor(look, townProps) {
    const names = new Set();
    const add = (set) => set.forEach(([n]) => names.add(n));
    if (look.kind === 'outdoor') { add(treesFor(look)); add(SETS.rocks); }
    else if (look.kind === 'cave') { add(SETS.rocks); add(caveSetFor(look)); }
    else { add(SETS.ruins); add(SETS.clutter); }
    for (const tp of townProps || []) {
      const k = tp[2];
      if (k === '_' || k === 'guard' || k === 'ruinwall' || k === 'stonewall') continue;
      if (k === 'palisade') { PALISADE.forEach((n) => names.add(n)); continue; }
      const def = TOWN[k] || TOWN.crate;
      (def.void && look.liquid === 'void' ? def.void : def.m).forEach((n) => names.add(n));
    }
    if (look.kind === 'dungeon') names.add(look.kit || 'dungeon_kit');
    if (look.kind !== 'dungeon') wallRocksFor(look).forEach(([n]) => names.add(n));
    OBJECT_MODELS.forEach((n) => names.add(n));
    // (what flies: arrows, thrown blades, bones, ice)
    names.add('missile_kit');
    // The ways down and up: a mine's mouth in a cave, a crypt's door elsewhere.
    names.add(look.kind === 'cave' ? 'mine_gate' : 'crypt_gate');
    add(scatterFor(look));
    return [...names];
  },

  // A single copy of a model (objects: chests, statues, gates), or null while it has not loaded.
  mesh(name, scale = 1) {
    const e = ready.get(name);
    if (!e) return null;
    touch('m:' + name);
    const g = new THREE.Group();
    for (const part of e.parts) {
      const m = new THREE.Mesh(part.geometry, part.material);
      m.castShadow = true;
      m.receiveShadow = true;
      g.add(m);
    }
    g.scale.setScalar(scale * capScale(name));
    return g;
  },

  // A loaded model's meshes, each named as its node ({ geometry, material, name }), or null.
  parts(name) {
    const e = ready.get(name);
    if (e) touch('m:' + name);
    return e ? e.parts : null;
  },

  // A loaded model's size (height, widest across), or null.
  size(name) {
    const e = ready.get(name);
    return e ? { height: e.height, width: e.width } : null;
  },

  // Loads one model by name (townsfolk who stand without a skeleton).
  load(name) {
    return loadModel(name);
  },

  async ensure(look, townProps) {
    await Promise.all(this.namesFor(look, townProps).map(loadModel));
  },

  // Places the scenery: spots are { x, y, belt } on scenery tiles. Returns a group.
  dress(terrain, spots, kind, look) {
    const group = new THREE.Group();
    const town = terrain.map.townProps || [];
    const townAt = new Map();
    townAt.entries = {};
    for (const tp of town) { townAt.set(tp[1] * terrain.w + tp[0], tp[2]); townAt.entries[tp[1] * terrain.w + tp[0]] = tp; }
    this.townAt = townAt;
    this.terrainW = terrain.w;
    // Each connected cluster of scenery tiles takes one set (trees with trees, ruins with ruins).
    const clusterSet = new Map();
    const pickSet = (sx, sy) => {
      if (kind === 'outdoor') return hash(sx, sy, 3) < 0.78 ? treesFor(look) : SETS.rocks;
      if (kind === 'cave') return hash(sx, sy, 5) < 0.7 ? caveSetFor(look) : SETS.rocks;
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
    // Instances by model name and by 12-tile block, so that each block is culled on its own (what
    // is off screen, or outside a light's shadow, is not drawn at all).
    const byModel = new Map();
    const put = (name, x, z, scale, rot, lift = 0) => {
      const key = name + '|' + Math.floor(x / 12) + ',' + Math.floor(z / 12);
      if (!byModel.has(key)) byModel.set(key, []);
      byModel.get(key).push([x, z, scale, rot, lift]);
    };
    // Named scenery, wherever it stands (on its own tiles, on open ground, on a wall).
    for (const tp of town) {
      if (tp[2] === '_' || tp[2] === 'guard' || tp[2] === 'ruinwall' || tp[2] === 'stonewall') continue;
      this.placeTown(terrain, tp, put, hash(tp[0], tp[1], 21), look);
    }
    // How high a tree of the forest's edge may stand before it hides the open ground behind it, as
    // the camera sees it (looking down at 42 degrees from +x, +y): a stretch of the edge between the
    // camera and the ground was a wall of crowns over the hero and whatever came at him there.
    // Like the dungeon's near walls, it grows low by the ground (shrubs, saplings) and rises row by
    // row further off. (d: the steps back to the nearest open ground; it lies hidden up to about
    // 0.64 m of height a step)
    const room = (x, y) => {
      let d = 99;
      for (let dy = 0; dy <= 12; dy++) for (let dx = 0; dx <= 12; dx++) {
        if ((dx || dy) && dx + dy < d && terrain.t(x - dx, y - dy) === 1) d = dx + dy;
      }
      return d > 12 ? Infinity : 0.4 + 0.62 * d;
    };
    const tall = (nm, k) => { const e = ready.get(nm); return e ? e.height * k * capScale(nm) : 0; };
    for (const s of spots) {
      const i = s.y * terrain.w + s.x;
      const r = hash(s.x, s.y, 21);
      if (townAt.get(i)) continue;
      const set = clusterSet.get(i) || SETS.rocks;
      let [name, s0, s1] = set[Math.floor(hash(s.x, s.y, 22) * set.length) % set.length];
      const ox = (hash(s.x, s.y, 23) - 0.5) * 0.5, oz = (hash(s.x, s.y, 24) - 0.5) * 0.5;
      let sc = (s0 + (s1 - s0) * r) * capScale(name);
      const top = s.belt ? room(s.x, s.y) : Infinity;
      if (tall(name, sc / capScale(name)) > top) {
        // One of the set that is low enough as it is (a shrub, a sapling), or else the lowest of
        // them, cut down to the room there is.
        const fits = set.filter(([nm, a]) => tall(nm, a) <= top);
        const pickFrom = fits.length ? fits : [set.reduce((lo, c) => (tall(c[0], c[1]) < tall(lo[0], lo[1]) ? c : lo))];
        [name, s0, s1] = pickFrom[Math.floor(hash(s.x, s.y, 27) * pickFrom.length) % pickFrom.length];
        sc = (s0 + (s1 - s0) * r) * capScale(name);
        const hgt = tall(name, sc / capScale(name));
        if (hgt > top) sc *= Math.max(0.35, top / hgt);
      }
      put(look && look.treeTint && EVERGREEN.has(name) ? name + '~' + look.treeTint : name,
        s.x + 0.5 + ox, s.y + 0.5 + oz, sc, hash(s.x, s.y, 25) * Math.PI * 2);
      if (FLAMES[name] !== undefined) terrain.lights.push({ x: s.x + 0.5 + ox, y: s.y + 0.5 + oz, h: FLAMES[name] * sc, color: 0xffa050, power: 0.6, flame: 0.3 });
      const gl = GLOWS[name];
      if (gl && hash(s.x, s.y, 26) < 0.35) terrain.lights.push({ x: s.x + 0.5 + ox, y: s.y + 0.5 + oz, h: gl[2] * sc, color: gl[0], power: gl[1], flame: 0 });
    }
    instance(group, byModel, look && look.rockOnlyTint);
    return group;
  },

  // Small things strewn over the open ground (not in town, not on the road, not by the ways out).
  scatter(terrain, look, keepClear) {
    const set = scatterFor(look);
    const density = look.kind === 'dungeon' ? 0.018 : (look.kind === 'cave' ? 0.03 : set === SCATTER.shore || set === SCATTER.fungal ? 0.065 : set === SCATTER.snow ? 0.022 : 0.04);
    const byModel = new Map();
    const { w, h } = terrain;
    for (let y = 1; y < h - 1; y++) for (let x = 1; x < w - 1; x++) {
      if (terrain.t(x, y) !== 1 || terrain.roadAt(x, y) || hash(x, y, 91) > density) continue;
      if (keepClear && keepClear(x, y)) continue;
      const [name, s0, s1] = set[Math.floor(hash(x, y, 92) * set.length) % set.length];
      const sc = s0 + (s1 - s0) * hash(x, y, 93);
      const px = x + 0.2 + 0.6 * hash(x, y, 94), pz = y + 0.2 + 0.6 * hash(x, y, 95);
      const key = name + '|' + Math.floor(x / 12) + ',' + Math.floor(y / 12);
      if (!byModel.has(key)) byModel.set(key, []);
      byModel.get(key).push([px, pz, sc, hash(x, y, 96) * Math.PI * 2, -0.02]);
    }
    const group = new THREE.Group();
    // (underground the pebbles take the walls' colour, but not the bones and buckets among them:
    // a soot-dark rock tint left the remains as black stick figures)
    instance(group, byModel, look.kind === 'outdoor' ? look.rockOnlyTint : { ...look.wallTint, rocksOnly: true });
    group.traverse((o) => { if (o.isMesh) o.castShadow = false; });
    return group;
  },

  // One piece of the camp: a model over its footprint (fitted to it), a stake of the palisade
  // turned along the wall, fire where it burns.
  placeTown(terrain, tp, put, r, look) {
    const [x, y, kind, fw = 1, fh = 1, rot = 0, lift = 0] = tp;
    if (kind === 'palisade') {
      // The wall's direction from the stakes beside this one.
      let tx = 0, tz = 0;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        if (!dx && !dy) continue;
        if (this.townAt.get((y + dy) * this.terrainW + (x + dx)) === 'palisade') {
          // Neighbours on either side point both ways along the wall: fold them into one half-plane.
          let ax = dx, az = dy;
          if (ax < 0 || (ax === 0 && az < 0)) { ax = -ax; az = -az; }
          tx += ax; tz += az;
        }
      }
      const ang = Math.atan2(tz, tx);
      const name = PALISADE[Math.floor(hash(x, y, 41) * PALISADE.length) % PALISADE.length];
      const e = ready.get(name);
      const len = Math.hypot(tx, tz) > 0 && (Math.abs(Math.cos(ang)) > 0.3 && Math.abs(Math.sin(ang)) > 0.3) ? 1.55 : 1.15;
      const sx = e ? len / Math.max(0.5, e.width) : 0.45;
      put(name, x + 0.5, y + 0.5, [sx, 0.95 + hash(x, y, 42) * 0.15, 0.8], -ang);
      return;
    }
    const def = TOWN[kind] || TOWN.crate;
    const inVoid = !!(def.void && look && look.liquid === 'void');
    const list = inVoid ? def.void : def.m;
    let tint = inVoid && def.voidTint ? def.voidTint : def.tint;
    // (pale sandstone columns in the black glass halls stood as bleached bones in the dark)
    if (def.stone && look && look.stoneTint) {
      const a = tint ? tint.split(',').map(Number) : [1, 1, 1];
      tint = a.map((v, i) => (i < 3 ? v * look.stoneTint[i] : v).toFixed(2)).join(',');
    }
    const name = list[Math.floor(r * list.length) % list.length];
    // (a fir the map sets down by hand takes the area's needles too, or it stood summer-green
    // among the frosted ones)
    if (!tint && look && look.treeTint && EVERGREEN.has(name)) tint = look.treeTint;
    const e = ready.get(name);
    if (kind === 'sconce') {
      // A torch on the face of a wall, turned out from it (0: south, 90: east, -90: west).
      const a = (rot * Math.PI) / 180;
      const fx = Math.sin(a), fz = Math.cos(a);
      const px = x + 0.5 + fx * 0.56, pz = y + 0.5 + fz * 0.56;
      const sc = e ? def.h / Math.max(0.2, e.height) : 1;
      put(name, px, pz, sc, a, 1.35);
      terrain.lights.push({ x: px + fx * 0.12, y: pz + fz * 0.12, h: 1.35 + 0.62 * sc * (e ? e.height : 0.75), color: 0xff9040, power: 0.75, flame: 0.28 });
      return;
    }
    const cx = x + fw / 2, cz = y + fh / 2;
    let sc = 1;
    if (e && def.life) {
      // Built at their own size: remains (a skeleton squeezed into its tile was a child's).
      sc = 0.92 + 0.16 * r;
    } else if (e && def.h) {
      // Sized by height: columns, statues, stones, candles.
      sc = def.h * (0.9 + 0.2 * r) / Math.max(0.2, e.height);
    } else if (e) {
      // Fit the model's footprint to the tiles it stands on.
      sc = Math.min(1.6, (Math.max(fw, fh) * def.fit) / Math.max(0.3, e.width));
      if (fw === 1 && fh === 1) sc = Math.min(sc, def.fit * 1.0 / Math.max(0.3, Math.min(e.width, 1.4)));
    }
    // (A tint rides on the name: "model~r,g,b"; its instances are drawn with a darkened copy.)
    const turn = def.face ? Math.PI / 4 + (Math.max(-35, Math.min(35, ((rot % 360) + 540) % 360 - 180)) * Math.PI) / 180
      : (rot * Math.PI) / 180 + (fw === 1 && fh === 1 ? (r - 0.5) * 0.6 : 0);
    put(tint ? name + '~' + tint : name, cx, cz, sc, turn,
      lift - (def.sink && e ? def.sink * e.height * sc : 0));
    if (def.flame) {
      const [hgt, size] = def.flame;
      terrain.lights.push({ x: cx, y: cz, h: hgt * (kind === 'fire' ? 1 : sc), color: 0xff8a3a, power: size > 1 ? 1.8 : (size > 0.5 ? 1.1 : 0.7), flame: size });
    }
    const gl = inVoid ? GLOWS.stalagmite : def.glow;
    if (gl) terrain.lights.push({ x: cx, y: cz, h: gl[2], color: gl[0], power: gl[1], flame: 0 });
  },

  // Rock walls for caves and the edges of open ground: boulders heaped along every wall tile that
  // faces open ground, overlapping into a natural cliff.
  rockWall(terrain, tiles, look) {
    const group = new THREE.Group();
    const set = wallRocksFor(look);
    const byModel = new Map();
    for (const [x, y] of tiles) {
      const r = hash(x, y, 31);
      const [name, s0, s1] = set[Math.floor(hash(x, y, 32) * set.length) % set.length];
      // The ranges are footprints in tiles: a boulder covers its tile and a little of the next.
      const entry = ready.get(name);
      const key = name + '|' + Math.floor(x / 12) + ',' + Math.floor(y / 12);
      if (!byModel.has(key)) byModel.set(key, []);
      // A boulder leans back from the open ground it faces (wider than its tile, it spilled into a
      // narrow way and the hero walked through stone); a thin spur of wall, open on most sides,
      // takes a smaller one.
      let ox = 0, oy = 0, open = 0;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        if ((dx || dy) && terrain.open(x + dx, y + dy)) { ox += dx; oy += dy; open++; }
      }
      // (one boulder in seven a big one, set further back, where the wall is a wall and not a spur;
      // and each its own height and lean: the same stone at the same size, upright, one to a tile,
      // stood along the shore as a garden's border)
      const big = open <= 3 && hash(x, y, 36) < 0.14 ? 1.3 : 1;
      const foot = big * (s0 + (s1 - s0) * r);
      const sc = foot / Math.max(0.5, entry ? entry.width : 1.5);
      const tall = 0.72 + hash(x, y, 37) * 0.56, deep = 0.88 + hash(x, y, 38) * 0.24;
      const tilt = [(hash(x, y, 39) - 0.5) * 0.36, (hash(x, y, 40) - 0.5) * 0.36];
      // (sunk by as much as the lean lifts its low edge, so no gap opens under it)
      const sink = -0.12 - (Math.abs(tilt[0]) + Math.abs(tilt[1])) * foot * 0.4;
      const len = Math.hypot(ox, oy), back = len > 0.1 ? (big > 1 ? 0.62 : 0.32) / len : 0;
      const jx = (hash(x, y, 33) - 0.5) * 0.5, jy = (hash(x, y, 34) - 0.5) * 0.5;
      // (the random shift keeps only its part along the wall, never toward the open side)
      const along = len > 0.1 ? Math.min(0, (jx * ox + jy * oy) / len) : 0;
      const px = x + 0.5 + jx - (len > 0.1 ? (ox / len) * ((jx * ox + jy * oy) / len - along) : 0) - ox * back;
      const py = y + 0.5 + jy - (len > 0.1 ? (oy / len) * ((jx * ox + jy * oy) / len - along) : 0) - oy * back;
      const k = sc * (open >= 5 ? 0.78 : 1);
      byModel.get(key).push([px, py, [k, k * tall, k * deep], hash(x, y, 35) * Math.PI * 2, sink, tilt]);
    }
    // (a ridge of boulders between the camera and the hero fades whole, foot and all, as a dungeon's
    // walls do: cut only above the hero's knees, the hero stood on top of the stones)
    instance(group, byModel, look.wallTint, true);
    return group;
  },
};

const WALL_ROCKS = {
  // (no plain_boulder: a heap of round lumps, it read as a cauliflower)
  coast: [['namaqualand_boulder_02', 1.5, 2.1], ['namaqualand_boulder_05', 1.5, 2.0], ['namaqualand_boulder_04', 1.5, 2.1]],
  snow: [['namaqualand_boulder_02', 1.5, 2.1], ['namaqualand_boulder_04', 1.5, 2.1], ['namaqualand_boulder_05', 1.5, 2.0]],
  moss: [['mossy_boulder', 1.5, 2.1], ['mossy_boulder_m', 1.4, 1.9], ['namaqualand_boulder_02', 1.5, 2.0]],
  ash: [['namaqualand_boulder_04', 1.5, 2.1], ['namaqualand_boulder_05', 1.5, 2.1]],
  peak: [['namaqualand_boulder_02', 1.5, 2.1], ['namaqualand_boulder_04', 1.5, 2.1]],
  town: [['namaqualand_boulder_04', 1.5, 2.0], ['mossy_boulder_m', 1.4, 1.9]],
  cave: [['namaqualand_boulder_02', 1.7, 2.3], ['namaqualand_boulder_04', 1.7, 2.3], ['namaqualand_boulder_05', 1.7, 2.2]],
  // (the fungal deeps under Act 3: moss-grown rock, not the coast's sandstone)
  cave_moss: [['mossy_boulder', 1.7, 2.3], ['mossy_boulder_m', 1.6, 2.1], ['mossy_boulder', 1.6, 2.2]],
};
function wallRocksFor(look) {
  if (look.rockSet && WALL_ROCKS[look.rockSet]) return WALL_ROCKS[look.rockSet];
  return look.kind === 'cave' ? WALL_ROCKS.cave : (WALL_ROCKS[look.mood] || WALL_ROCKS.coast);
}

// A picture's colours drawn toward grey by MAP_SAT (0..1) in the material's defines.
export function desaturateMap(shader) {
  shader.fragmentShader = shader.fragmentShader.replace('#include <map_fragment>', `#ifdef USE_MAP
    vec4 sampledDiffuseColor = texture2D( map, vMapUv );
    #ifdef MAP_SAT
    sampledDiffuseColor.rgb = mix( vec3( dot( sampledDiffuseColor.rgb, vec3( 0.299, 0.587, 0.114 ) ) ), sampledDiffuseColor.rgb, MAP_SAT );
    #endif
    diffuseColor *= sampledDiffuseColor;
  #endif`)
    // (SNOW_CAP: on the snowfields, what faces the sky lies under the snow the ground is made of;
    // bare dark stone on white ground stood out as if pasted on it)
    .replace('#include <normal_fragment_maps>', `#include <normal_fragment_maps>
  #ifdef SNOW_CAP
    float skyward = dot( normal, normalize( ( viewMatrix * vec4( 0.0, 1.0, 0.0, 0.0 ) ).xyz ) );
    // (the stone's grain shows through the snow, and a dusting lies on its sides: a flat white
    // top over a bare side read as a lump of sugar)
    // The snow lies by the stone's grain too: thick on its lighter, smoother faces, thin in its dark
    // cracks, so a capped boulder keeps its shape and not a smooth white lid like clay.
    float grain = dot( diffuseColor.rgb, vec3( 0.299, 0.587, 0.114 ) );
    // (only on what faces up: on a light boulder's sides the grain alone whitened it all over, a
    // snowball by the hero's lantern)
    float cover = smoothstep( 0.3, 0.85, skyward + ( grain - 0.22 ) * 1.6 * smoothstep( -0.1, 0.5, skyward ) );
    diffuseColor.rgb = mix( diffuseColor.rgb, SNOW_CAP * clamp( 0.7 + 1.4 * grain, 0.6, 1.15 ), 0.08 + cover * 0.8 );
  #endif`);
}

function instance(group, byModel, tint, whole = false) {
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), p = new THREE.Vector3();
    const up = new THREE.Vector3(0, 1, 0), qt = new THREE.Quaternion(), eu = new THREE.Euler();
    for (const [key, list] of byModel) {
      const [name, own] = key.split('|')[0].split('~');
      const entry = ready.get(name);
      // (a tint for the rocks alone leaves trees and ruins as they are)
      // (an own tint "r,g,b" may carry a fourth number, how much colour the picture keeps)
      const ownV = own ? own.split(',').map(Number) : null;
      const tone = own ? new THREE.Color(ownV[0], ownV[1], ownV[2])
        : (tint && (!tint.rocksOnly || /rock|boulder|stone_0/.test(name)) ? tint : null);
      if (ownV && ownV.length > 3) tone.sat = ownV[3];
      // (a model that failed to load is left out: no shapes stand in for it)
      if (!entry || !entry.parts.length) continue;
      const parts = entry.parts;
      // Tall things (a column, a statue, a tree, a house) fade whole in front of the hero, foot and
      // all: cut only above the hero's knees, a column's stump stood under the fight as a plinth.
      // (anything a little over knee high: a heap of rocks the hero stood just behind read as a
      // plinth under the hero's feet; how far in front it still hides the hero goes by its height)
      const heightOf = (l) => l.reduce((m, it) => Math.max(m, entry.height * (Array.isArray(it[2]) ? it[2][1] : it[2])), 0);
      const topH = heightOf(list);
      // (in blocks of the area, so that what is off screen is left out: blocks.js)
      const blocks = inBlocks(list, (it) => [it[0], it[1]]).map((ix) => ix.map((i) => list[i]));
      const tallM = whole || topH > 1.1;
      // (by the model's own height: the shader takes each copy's scale with it)
      const wholeH = whole ? 0 : Math.max(0.05, Math.round(entry.height * 20) / 20);
      for (const part of parts) {
        let mat = part.material;
        // (A clone keeps the mark of the shader additions but not the additions themselves.)
        if (tone) {
          mat = mat.clone(); mat.color.multiply(tone); mat.userData.kept = false;
          // (an area may also take the colour out of the picture first, so that any tint takes:
          // red sandstone stays warm under a cold tint)
          if ((tone.sat !== undefined && tone.sat < 1) || tone.snow) {
            const defs = {};
            if (tone.sat !== undefined && tone.sat < 1) defs.MAP_SAT = tone.sat.toFixed(2);
            if (tone.snow) defs.SNOW_CAP = `vec3(${tone.snow.map((v) => v.toFixed(3)).join(', ')})`;
            mat.defines = Object.assign({}, mat.defines, defs);
            mat.onBeforeCompile = desaturateMap;
          }
          // A glowing model's own light dims with it (the mushrooms' caps shine from an emissive map).
          if (own && mat.emissive) mat.emissive.multiply(tone).multiplyScalar(0.6);
          mat.userData.patched = false; patchWorldMaterial(mat, { cut: true, cutFrom: 1, whole: tallM, wholeH });
        } else if (tallM) {
          const k = 'whole' + wholeH;
          if (!part[k]) {
            part[k] = mat.clone();
            part[k].userData.patched = false; patchWorldMaterial(part[k], { cut: true, cutFrom: 1, whole: true, wholeH });
            part[k].userData.kept = true;
          }
          mat = part[k];
        }
        for (const block of blocks) {
          const mesh = new THREE.InstancedMesh(part.geometry, mat, block.length);
          block.forEach(([x, z, s, rot, sink, tilt], i) => {
            p.set(x, sink || 0, z);
            q.setFromAxisAngle(up, rot);
            // (a lean, about the ground's own axes, after the turn)
            if (tilt) q.premultiply(qt.setFromEuler(eu.set(tilt[0], 0, tilt[1])));
            if (Array.isArray(s)) sc.set(s[0], s[1], s[2]); else sc.set(s, s, s);
            m4.compose(p, q, sc);
            mesh.setMatrixAt(i, m4);
          });
          mesh.name = name;
          // (only what stands higher than a knee casts a shadow: the ground's litter of ferns, roots,
          // toadstools and fallen logs was drawn again for the lantern's and the moon's shadow views,
          // and its shadows lay hidden under itself; so by the block, a block of low roots casts none
          // for one tall root elsewhere in the area)
          mesh.castShadow = heightOf(block) > 0.9;
          mesh.receiveShadow = true;
          mesh.computeBoundingSphere();
          group.add(mesh);
        }
      }
    }
}
