// Ashen Abyss (web): builds an area's ground, walls and scenery in 3D from the game's tile map.
// The map knows wall (0), floor (1), pit (2) and scenery (3); 1 tile = 1 world unit, x and y of the
// game are x and z here.
import * as THREE from 'three';
import { mergeVertices } from 'three/addons/utils/BufferGeometryUtils.js';
import { patchWorldMaterial, worldUniforms, capTexture } from './shaders.js';
import { Models } from './models.js';
import { dressWalls } from './dungeonwalls.js';
import { ROADS, ROAD_SCALE, ROAD_TONE } from './biomes.js';
import { track, touch, weigh, pictureBytes } from './residency.js';
import { inBlocks } from './blocks.js';

const WALL = 0, FLOOR = 1, PIT = 2, PROP = 3;
const PIT_DEPTH = 3.2;

// Small deterministic hash noise, so an area looks the same each time it is drawn.
function hash(x, y, s = 0) {
  let h = (x * 374761393 + y * 668265263 + s * 2147483647) | 0;
  h = (h ^ (h >>> 13)) * 1274126177 | 0;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
}
function smoothNoise(x, y, s) {
  const x0 = Math.floor(x), y0 = Math.floor(y), fx = x - x0, fy = y - y0;
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  const a = hash(x0, y0, s), b = hash(x0 + 1, y0, s), c = hash(x0, y0 + 1, s), d = hash(x0 + 1, y0 + 1, s);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
export function fbm(x, y, s = 0) {
  return smoothNoise(x, y, s) * 0.55 + smoothNoise(x * 2.1, y * 2.1, s + 7) * 0.3 + smoothNoise(x * 4.3, y * 4.3, s + 13) * 0.15;
}

const texCache = new Map();
// A ground picture laid over the whole area without its repeats showing: the picture is shifted
// by a different amount patch by patch (a slow noise picks the shift), the patches blended where
// they meet. (After Inigo Quilez's "texture repetition", technique 3.)
const UNTILE = `
float untileHash( vec2 p ) { return fract( sin( dot( p, vec2( 127.1, 311.7 ) ) ) * 43758.5453 ); }
float untileNoise( vec2 p ) {
  vec2 i = floor( p ), f = fract( p );
  f = f * f * ( 3.0 - 2.0 * f );
  return mix( mix( untileHash( i ), untileHash( i + vec2( 1.0, 0.0 ) ), f.x ),
              mix( untileHash( i + vec2( 0.0, 1.0 ) ), untileHash( i + vec2( 1.0, 1.0 ) ), f.x ), f.y );
}
vec4 untiled( sampler2D s, vec2 uv ) {
#if __VERSION__ < 300
  return texture2D( s, uv );  // (a WebGL 1 browser: the picture as it is)
#else
  float l = untileNoise( uv * 1.3 ) * 8.0;
  float i = floor( l ), f = fract( l );
  vec2 dx = dFdx( uv ), dy = dFdy( uv );
  vec4 a = textureGrad( s, uv + sin( vec2( 3.0, 7.0 ) * i ), dx, dy );
  vec4 b = textureGrad( s, uv + sin( vec2( 3.0, 7.0 ) * ( i + 1.0 ) ), dx, dy );
  return mix( a, b, smoothstep( 0.2, 0.8, f - 0.1 * dot( a.rgb - b.rgb, vec3( 1.0 ) ) ) );
#endif
}
`;

export function pbr(name, repeat = 1) {
  const key = name + '|' + repeat;
  if (texCache.has(key)) { touch('t:' + key); return texCache.get(key); }
  const loader = new THREE.TextureLoader();
  const base = `assets/tex/${name}`;
  const set = {};
  // (let go when no recent area has used it: residency.js; weighed as its pictures arrive)
  const weighSet = () => weigh('t:' + key, Object.values(set).reduce((n, t) => n + pictureBytes(t), 0));
  for (const [k, file, srgb] of [['map', '_diff.jpg', true], ['normalMap', '_nor.jpg', false], ['roughnessMap', '_rough.jpg', false]]) {
    const t = loader.load(base + file, (tx) => { capTexture(tx); weighSet(); });
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.repeat.set(repeat, repeat);
    t.anisotropy = 8;
    if (srgb) t.colorSpace = THREE.SRGBColorSpace;
    set[k] = t;
  }
  texCache.set(key, set);
  track('t:' + key, 0, () => {
    if (texCache.get(key) === set) texCache.delete(key);
    for (const t of Object.values(set)) t.dispose();
  });
  return set;
}

// A heap of earth: a sphere flattened into a dome a tile across, its surface pushed in and out
// (by position, so the faces stay joined) and sunk a little below the ground.
let mound = null;
function moundGeometry() {
  if (mound) return mound;
  // (its corners shared and its light smooth: a heap of drifted snow or earth, not a cut stone;
  // made bigger behind the boulders, a faceted lump showed every face)
  const g = mergeVertices(new THREE.IcosahedronGeometry(0.62, 2).deleteAttribute('normal').deleteAttribute('uv'));
  const p = g.attributes.position;
  const v = new THREE.Vector3();
  const n = (a, b, c) => Math.sin(a * 7.1 + b * 3.7) * Math.cos(b * 5.3 - c * 6.1) + 0.5 * Math.sin(c * 11.3 + a * 9.7);
  for (let i = 0; i < p.count; i++) {
    v.fromBufferAttribute(p, i);
    const x = +v.x.toFixed(4), y = +v.y.toFixed(4), z = +v.z.toFixed(4);
    v.multiplyScalar(1 + 0.16 * n(x, y, z));
    p.setXYZ(i, v.x, Math.max(-0.25, v.y) + 0.12, v.z);
  }
  const uv = new Float32Array(p.count * 2);
  for (let i = 0; i < p.count; i++) { uv[i * 2] = p.getX(i) * 0.35; uv[i * 2 + 1] = p.getZ(i) * 0.35; }
  g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  g.computeVertexNormals();
  mound = g;
  return g;
}

export class Terrain {
  constructor(map, look, renderer) {
    this.map = map;
    this.look = look;
    this.group = new THREE.Group();
    this.w = map.w; this.h = map.h;
    this.tiles = new Uint8Array(map.w * map.h);
    for (let i = 0; i < this.tiles.length; i++) this.tiles[i] = map.tiles.charCodeAt(i) - 48;
    this.belt = map.belt ? map.belt : null;
    this.road = map.road || null;
    this.lights = [];     // fixed light sources (fires, braziers) for the light pool
    // Water, swamp, ice and lava lie in hollows of the ground with shelving banks (see shoreF);
    // the void at the bottom of a deep, steep-sided sink.
    this.soft = { water: 1.05, swamp: 0.85, ice: 0.6, lava: 0.8, void: 2.8 }[look.liquid] || 0;
    if (this.soft) this.prepareShore();
    this.buildGround();
    this.buildPitSides();
    this.buildLiquid();
    this.buildWalls();
    this.buildRuins();
    this.buildScenery();
  }

  // Corners where a pit meets ground are moved a little, so that banks wander instead of running
  // straight along the tiles.
  bankShift(x, y) {
    if (this.soft) return [0, 0];
    let pit = false, ground = false;
    for (const [dx, dy] of [[-1, -1], [0, -1], [-1, 0], [0, 0]]) {
      const t = this.t(x + dx, y + dy);
      if (t === PIT) pit = true; else if (t !== WALL) ground = true;
    }
    if (!pit || !ground) return [0, 0];
    const k = (v) => Math.max(-0.42, Math.min(0.42, (v - 0.5) * 2.4));
    return [k(fbm(x * 0.7 + 3, y * 0.7 + 1, 41)), k(fbm(x * 0.7 + 8, y * 0.7 + 5, 43))];
  }

  // Where the pits are, smoothed: 1 deep in one, 0 on open ground, 0.5 on the bank, which a
  // noise pushes in and out so that shores wander in curves instead of following the tiles. It
  // reaches no further than 1.7 tiles from a pit's middle (bent aside by up to 0.65), so ground three tiles off stays flat.
  prepareShore() {
    const { w, h } = this;
    this.near = new Uint8Array(w * h);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      if (this.t(x, y) !== PIT) continue;
      for (let dy = -3; dy <= 3; dy++) for (let dx = -3; dx <= 3; dx++) {
        const X = x + dx, Y = y + dy;
        if (X >= 0 && Y >= 0 && X < w && Y < h) this.near[Y * w + X] = 1;
      }
    }
    // (the void's glow lies at the very bottom; the others fill to the bank's middle)
    this.waterLevel = this.look.liquid === 'void' ? -this.soft + 0.04 : this.shoreH(0.5);
    // (a frozen pool's banks are snow, not wet mud)
    this.bankDark = { void: 0.94, ice: 0.12 }[this.look.liquid] ?? 0.42;
  }

  shoreF(x0, y0) {
    // (the shore is looked up a little aside, by a slow noise, so that a pool laid out in tiles as
    // a diamond or a box bends into curves instead of showing its long straight sides)
    // (and a quicker, smaller one on top: a trench laid as a straight run of tiles kept edges as
    // if cut with a rule)
    const x = x0 + (fbm(x0 * 0.21 + 7, y0 * 0.21 + 3, 57) - 0.5) * 1.1 + (fbm(x0 * 0.62 + 1, y0 * 0.62 + 5, 61) - 0.5) * 0.55;
    const y = y0 + (fbm(x0 * 0.21 + 2, y0 * 0.21 + 9, 59) - 0.5) * 1.1 + (fbm(x0 * 0.62 + 8, y0 * 0.62 + 4, 63) - 0.5) * 0.55;
    const R = 1.7;
    let sw = 0, sp = 0, bump = 0;
    for (let ty = Math.floor(y - R - 0.5); ty <= Math.floor(y + R - 0.5) + 1; ty++) {
      for (let tx = Math.floor(x - R - 0.5); tx <= Math.floor(x + R - 0.5) + 1; tx++) {
        const dd = (tx + 0.5 - x) ** 2 + (ty + 0.5 - y) ** 2;
        const d2 = dd / (R * R);
        if (d2 >= 1) continue;
        const k = (1 - d2) * (1 - d2);
        sw += k;
        if (this.t(tx, ty) === PIT) { sp += k; bump = Math.max(bump, 1 - dd / 0.7225); }
      }
    }
    // (a pit of a tile or two would be smoothed away: each pit is at least a round pool of its own)
    let f = Math.max(sw ? sp / sw : 0, bump);
    if (f > 0 && f < 1) f = Math.max(0, Math.min(1, f + (fbm(x * 0.9 + 4, y * 0.9 + 2, 53) - 0.5) * 0.5 * 4 * f * (1 - f)));
    return f;
  }

  shoreH(f) {
    const t = Math.max(0, Math.min(1, (f - 0.28) / 0.62));
    return -this.soft * t * t * (3 - 2 * t);
  }

  roadAt(x, y) { return !!this.road && x >= 0 && y >= 0 && x < this.w && y < this.h && this.road.charCodeAt(y * this.w + x) === 49; }

  t(x, y) { return (x < 0 || y < 0 || x >= this.w || y >= this.h) ? WALL : this.tiles[y * this.w + x]; }
  open(x, y) { const t = this.t(x, y); return t !== WALL; }

  tintColor() { const c = this.look.tint || [1, 1, 1]; return new THREE.Color(c[0], c[1], c[2]); }

  material(name, { repeat = 0.25, cut = false, color, glow = 0, whole = false } = {}) {
    const set = pbr(name, 1);
    const m = new THREE.MeshStandardMaterial({
      map: set.map, normalMap: set.normalMap, roughnessMap: set.roughnessMap, roughness: 1, metalness: 0,
      color: color || this.tintColor(), vertexColors: false,
    });
    m.normalScale.set(1, 1);
    // (no stone of these halls polished: some sets' roughness, the slate's above all, gave the
    // lantern a mirror's white glare on the floor between the hero and the eye)
    m.onBeforeCompile = (shader) => {
      shader.fragmentShader = shader.fragmentShader.replace('#include <roughnessmap_fragment>',
        '#include <roughnessmap_fragment>\n  roughnessFactor = max(roughnessFactor, 0.62);');
    };
    patchWorldMaterial(m, { cut, glow, whole });
    return m;
  }

  // The walkable ground: one quad per open tile at height 0 (pits sit lower), with a second
  // material blended in by noise where the look has one, and darker near walls.
  buildGround() {
    const { w, h } = this;
    const pos = [], uv = [], col = [], idx = [], idx2 = [], rd = [];
    const blend = !!this.look.ground2;
    const roadTex = this.road ? (ROADS[this.look.mood] || 'dirt') : null;
    const seed = (this.map.seed || 7) % 997;
    // The ground's corners are all at height 0 (a pit's floor has its own, below).
    const cornerH = () => 0;
    const cornerAO = (x, y) => {
      let walls = 0;
      for (let dy = -2; dy <= 1; dy++) for (let dx = -2; dx <= 1; dx++) if (this.t(x + dx, y + dy) === WALL) walls++;
      return 1 - Math.min(0.55, walls * 0.05);
    };
    // The road's share at a corner: of the four tiles round it, with a ragged edge.
    const roadShare = (x, y) => {
      if (!roadTex) return 0;
      let n = 0;
      for (const [dx, dy] of [[-1, -1], [0, -1], [-1, 0], [0, 0]]) if (this.roadAt(x + dx, y + dy)) n++;
      return n ? Math.max(0, Math.min(1, (n / 4) * 1.6 - 0.3 + (fbm(x * 0.4 + 5, y * 0.4 + 9, seed + 11) - 0.5) * 0.9)) : 0;
    };
    // The ground fades into the dark toward the map's edge, raggedly (where open ground ran near
    // it, the world ended in a straight line against the black).
    const edgeFade = (x, y) => {
      const e = Math.min(x, y, w - x, h - y) + (fbm(x * 0.17 + 3, y * 0.17 + 8, seed + 21) - 0.5) * 3;
      const t = Math.max(0, Math.min(1, (e - 0.5) / 4.5));
      return t * t * (3 - 2 * t);
    };
    const vmap = new Map();
    const vert = (x, y) => {
      const k = y * (w + 1) + x;
      let i = vmap.get(k);
      if (i !== undefined) return i;
      i = pos.length / 3;
      const hh = cornerH(x, y);
      const [bx, bz] = this.bankShift(x, y);
      pos.push(x + bx, hh, y + bz);
      uv.push(x / 4, y / 4);
      const n = fbm(x * 0.08, y * 0.08, seed);
      // Darker down in a pit, and wet along its bank.
      const ao = cornerAO(x, y) * (hh < 0 ? 0.35 : 1) * (bx || bz ? 0.72 : 1);
      const v = (0.82 + 0.3 * n) * ao * edgeFade(x, y);
      // Vertex alpha carries the second ground's share.
      const mix = blend ? Math.max(0, Math.min(1, (fbm(x * 0.05 + 31, y * 0.05 + 17, seed + 3) - 0.45) * 4)) : 0;
      col.push(v, v, v, mix);
      rd.push(hh < 0 ? 0 : roadShare(x, y));
      vmap.set(k, i);
      return i;
    };
    // A pit's floor has corners of its own, all at the bottom, so its sides drop straight down
    // from the bank (buildPitSides) and whatever fills it meets them in the bank's own outline
    // (a sloping floor met the water in straight lines across the tiles).
    const pmap = new Map();
    const pitVert = (x, y) => {
      const k = y * (w + 1) + x;
      let i = pmap.get(k);
      if (i !== undefined) return i;
      i = pos.length / 3;
      const [bx, bz] = this.bankShift(x, y);
      pos.push(x + bx, -PIT_DEPTH, y + bz);
      uv.push(x / 4, y / 4);
      const v = 0.3 * cornerAO(x, y);
      col.push(v, v, v, 0);
      rd.push(0);
      pmap.set(k, i);
      return i;
    };
    // Near water, swamp or ice: four by four little quads to a tile, following the hollow.
    const S = 4;
    const smap = new Map();
    const shoreVert = (X, Y) => {
      const k = Y * (w * S + 1) + X;
      let i = smap.get(k);
      if (i !== undefined) return i;
      i = pos.length / 3;
      const fx = X / S, fy = Y / S;
      const hh = this.shoreH(this.shoreF(fx, fy));
      pos.push(fx, hh, fy);
      uv.push(fx / 4, fy / 4);
      const n = fbm(fx * 0.08, fy * 0.08, seed);
      // Dark and wet down the bank, darker still under the water.
      const deep = Math.max(0, Math.min(1, -hh / Math.max(0.05, -this.waterLevel)));
      const v = (0.82 + 0.3 * n) * cornerAO(Math.round(fx), Math.round(fy)) * (1 - this.bankDark * deep * deep) * edgeFade(fx, fy);
      const mix = blend ? Math.max(0, Math.min(1, (fbm(fx * 0.05 + 31, fy * 0.05 + 17, seed + 3) - 0.45) * 4)) : 0;
      col.push(v, v, v, mix * (1 - deep));
      // (the road between its corners' shares, gone where the bank drops)
      let r = 0;
      if (roadTex) {
        const x0 = Math.floor(fx), y0 = Math.floor(fy), u = fx - x0, q = fy - y0;
        r = (roadShare(x0, y0) * (1 - u) + roadShare(x0 + 1, y0) * u) * (1 - q) + (roadShare(x0, y0 + 1) * (1 - u) + roadShare(x0 + 1, y0 + 1) * u) * q;
      }
      rd.push(r * Math.max(0, 1 - deep * 3));
      smap.set(k, i);
      return i;
    };
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const t = this.t(x, y);
        // (under the walls along open ground too: a wall in front of the hero fades whole, and
        // through it the black under the dungeon showed as a dark glass box)
        if (t === WALL) {
          let open = false;
          for (let dy = -3; dy <= 3 && !open; dy++) for (let dx = -3; dx <= 3; dx++) if (this.open(x + dx, y + dy)) { open = true; break; }
          if (!open) continue;
          const a = vert(x, y), b = vert(x + 1, y), c = vert(x, y + 1), d = vert(x + 1, y + 1);
          idx.push(a, c, b, b, c, d);
          continue;
        }
        if (this.soft && this.near[y * w + x]) {
          for (let j = 0; j < S; j++) for (let i = 0; i < S; i++) {
            const X = x * S + i, Y = y * S + j;
            const a = shoreVert(X, Y), b = shoreVert(X + 1, Y), c = shoreVert(X, Y + 1), d = shoreVert(X + 1, Y + 1);
            idx.push(a, c, b, b, c, d);
          }
          continue;
        }
        const vf = t === PIT ? pitVert : vert;
        const a = vf(x, y), b = vf(x + 1, y), c = vf(x, y + 1), d = vf(x + 1, y + 1);
        idx.push(a, c, b, b, c, d);
      }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setAttribute('color', new THREE.Float32BufferAttribute(col, 4));
    g.setAttribute('road', new THREE.Float32BufferAttribute(rd, 1));
    g.setIndex(idx);
    g.computeVertexNormals();
    const base = this.material(this.look.ground);
    base.vertexColors = true;
    {
      // Second ground and the road: sampled in the same shader, mixed by the vertex alpha and the
      // road's share. (Every ground goes through it: the pictures are laid unrepeated, below.)
      const s2 = pbr(this.look.ground2 || this.look.ground, 1);
      const s3 = pbr(roadTex || this.look.ground, 1);
      base.onBeforeCompile = ((prev) => (shader, r) => {
        shader.uniforms.uMap2 = { value: s2.map };
        shader.uniforms.uNor2 = { value: s2.normalMap };
        shader.uniforms.uMap3 = { value: s3.map };
        shader.uniforms.uRoadK = { value: ROAD_SCALE[roadTex] || 1.7 };
        shader.uniforms.uRoadT = { value: ROAD_TONE[roadTex] || 0.92 };
        shader.vertexShader = 'attribute float road;\nvarying float vRoad;\n' + shader.vertexShader
          .replace('#include <begin_vertex>', '#include <begin_vertex>\n  vRoad = road;');
        shader.fragmentShader = 'uniform sampler2D uMap2;\nuniform sampler2D uNor2;\nuniform sampler2D uMap3;\nuniform float uRoadK;\nuniform float uRoadT;\nvarying float vRoad;\n' + UNTILE + shader.fragmentShader
          .replace('#include <map_fragment>', `
  #ifdef USE_MAP
    vec4 sampledDiffuseColor = untiled( map, vMapUv );
    vec4 second = untiled( uMap2, vMapUv * 0.9 );
    sampledDiffuseColor = mix( sampledDiffuseColor, second, vColor.a );
    vec4 trail = texture2D( uMap3, vMapUv * uRoadK );
    sampledDiffuseColor = mix( sampledDiffuseColor, trail * uRoadT, vRoad );
    diffuseColor *= sampledDiffuseColor;
  #endif`)
          .replace('#include <normal_fragment_maps>', THREE.ShaderChunk.normal_fragment_maps
            .replaceAll('texture2D( normalMap, vNormalMapUv )', 'untiled( normalMap, vNormalMapUv )'))
          .replace('#include <color_fragment>', `
  #if defined( USE_COLOR_ALPHA )
    diffuseColor.rgb *= vColor.rgb;
  #elif defined( USE_COLOR )
    diffuseColor.rgb *= vColor;
  #endif`);
        if (prev) prev(shader, r);
      })(base.onBeforeCompile);
      base.customProgramCacheKey = () => 'ground2fow';
    }
    const mesh = new THREE.Mesh(g, base);
    mesh.receiveShadow = true;
    mesh.name = 'ground';
    this.group.add(mesh);
    this.ground = mesh;
  }

  // Rock faces down into the pits.
  buildPitSides() {
    if (this.soft) return;
    const pos = [], uv = [], idx = [];
    const quad = (x0, z0, x1, z1) => {
      const i = pos.length / 3;
      const [ax, az] = this.bankShift(x0, z0), [bx, bz] = this.bankShift(x1, z1);
      pos.push(x0 + ax, 0, z0 + az, x1 + bx, 0, z1 + bz, x0 + ax, -PIT_DEPTH, z0 + az, x1 + bx, -PIT_DEPTH, z1 + bz);
      const L = Math.hypot(x1 - x0, z1 - z0) / 3;
      uv.push(0, 1, L, 1, 0, 0, L, 0);
      idx.push(i, i + 2, i + 1, i + 1, i + 2, i + 3);
    };
    const { w, h } = this;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      if (this.t(x, y) !== PIT) continue;
      // Each edge shared with ground that is not a pit gets a face looking into the pit.
      const n = (tx, ty) => { const t = this.t(tx, ty); return t === FLOOR || t === PROP; };
      if (n(x, y - 1)) quad(x, y, x + 1, y);
      if (n(x, y + 1)) quad(x + 1, y + 1, x, y + 1);
      if (n(x - 1, y)) quad(x, y + 1, x, y);
      if (n(x + 1, y)) quad(x + 1, y, x + 1, y + 1);
    }
    if (!idx.length) return;
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setIndex(idx);
    g.computeVertexNormals();
    const m = this.material(this.look.wall);
    m.side = THREE.DoubleSide;
    m.color.multiplyScalar(0.6);
    this.group.add(new THREE.Mesh(g, m));
  }

  // What fills the pits: a surface of water, swamp, ice or lava over them, or the void's glow
  // far below.
  buildLiquid() {
    const kind = this.look.liquid;
    if (!kind) return;
    const level = this.soft ? this.waterLevel : { lava: -0.8, void: -PIT_DEPTH + 0.03 }[kind];
    const pos = [], idx = [], uv = [], shore = [];
    const { w, h } = this;
    const blocks = new Set();
    // How far each corner lies into the pool (0.5 on the shore line, 1 well out on it): snow
    // lies along a frozen pool's shore.
    const pits = (cx, cz) => [[-1, -1], [0, -1], [-1, 0], [0, 0]].reduce((n, [dx, dy]) => n + (this.t(cx + dx, cz + dy) === PIT ? 0.25 : 0), 0);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      // (over a soft hollow the surface spans its banks too: the ground above it hides the rest)
      if (this.soft ? !this.near[y * w + x] : this.t(x, y) !== PIT) continue;
      const i = pos.length / 3;
      for (const [cx, cz] of [[x, y], [x + 1, y], [x, y + 1], [x + 1, y + 1]]) {
        const [bx, bz] = this.bankShift(cx, cz);
        pos.push(cx + bx, level, cz + bz);
        uv.push((cx + bx) * 0.25, (cz + bz) * 0.25);
        shore.push(kind === 'ice' ? (this.soft ? this.shoreF(cx, cz) : pits(cx, cz)) : 1);
      }
      idx.push(i, i + 2, i + 1, i + 1, i + 2, i + 3);
      // Lava and the void light the ground about them (one light to a stretch of six tiles).
      if ((kind === 'lava' || kind === 'void') && this.t(x, y) === PIT) {
        const b = Math.floor(x / 6) + ',' + Math.floor(y / 6);
        if (!blocks.has(b) && hash(x, y, 71) < 0.5) {
          blocks.add(b);
          this.lights.push(kind === 'lava'
            ? { x: x + 0.5, y: y + 0.5, h: 0.2, color: 0xff5a1e, power: 1.0, flame: 0 }
            : { x: x + 0.5, y: y + 0.5, h: -1.2, color: 0x5a34c8, power: 0.35, flame: 0 });
        }
      }
    }
    if (!idx.length) return;
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setAttribute('aShore', new THREE.Float32BufferAttribute(shore, 1));
    g.setIndex(idx);
    g.computeVertexNormals();
    const mesh = new THREE.Mesh(g, liquidMaterial(kind));
    mesh.name = 'liquid';
    mesh.receiveShadow = kind !== 'lava' && kind !== 'void';
    this.group.add(mesh);
  }

  // Broken walls of old masonry (the landmarks' ruins): a course of stone along each wall tile,
  // its top knocked about, a block or two fallen at its foot.
  buildRuins() {
    const props = this.map.townProps || [];
    const at = new Set(), whole = new Set();
    for (const tp of props) {
      if (tp[2] === 'ruinwall') at.add(tp[1] * this.w + tp[0]);
      else if (tp[2] === 'stonewall') whole.add(tp[1] * this.w + tp[0]);
    }
    if (!at.size && !whole.size) return;
    // (the broken walls from the model of one, when it has loaded; blocks laid here otherwise)
    const kit = Models.parts('ruin_kit');
    if (at.size && kit && kit.length >= 5) { this.buildRuinKit(at, kit); at.clear(); }
    // (a town's wall clad in a castle's curtain wall, when the kit has loaded)
    if (whole.size && this.buildTownWall(whole)) whole.clear();
    if (!at.size && !whole.size) return;
    const isWall = (x, y) => at.has(y * this.w + x);
    const texName = { town_snow: 'rock_face_04', town_ash: 'rock_face_03', town_peak: 'rock_face_04' }[this.look.key]
      || { peak: 'rock_face_04', snow: 'rock_face_04', ash: 'rock_face_03' }[this.look.mood] || 'rock_06';
    const mat = this.material(texName, { cut: true });
    const list = [];
    // A town's wall: whole, a tile thick and higher than a man, on a wider footing, with
    // battlements along its top.
    for (const i of whole) {
      const x = i % this.w, y = Math.floor(i / this.w);
      const H = 2.5 + 0.2 * hash(x, y, 71);
      list.push([x + 0.5, 0, y + 0.5, 1.12, 0.45, 1.12, 0]);
      list.push([x + 0.5, 0.45, y + 0.5, 1.0, H - 0.45, 1.0, 0]);
      if ((x + y) % 2 === 0) list.push([x + 0.5, H, y + 0.5, 0.62, 0.55, 0.62, 0]);
    }
    for (const i of at) {
      const x = i % this.w, y = Math.floor(i / this.w);
      const ex = isWall(x - 1, y) || isWall(x + 1, y), ey = isWall(x, y - 1) || isWall(x, y + 1);
      let sx = 0.75, sz = 0.75;
      if (ex && !ey) { sx = 1.04; sz = 0.55; } else if (ey && !ex) { sx = 0.55; sz = 1.04; } else if (ex && ey) { sx = 0.9; sz = 0.9; }
      const h1 = 0.7 + 1.5 * hash(x, y, 61);
      list.push([x + 0.5, 0, y + 0.5, sx, h1, sz, 0]);
      // The top course, broken off part of the way along.
      if (hash(x, y, 62) > 0.3) {
        const k = 0.35 + 0.4 * hash(x, y, 63), off = (hash(x, y, 64) - 0.5) * (1 - k);
        const h2 = 0.3 + 0.6 * hash(x, y, 65);
        if (sx > sz) list.push([x + 0.5 + off, h1, y + 0.5, sx * k, h2, sz * 0.9, 0]);
        else list.push([x + 0.5, h1, y + 0.5 + off, sx * 0.9, h2, sz * k, 0]);
      }
      // A block fallen at its foot.
      if (hash(x, y, 66) > 0.55) {
        const a = hash(x, y, 67) * Math.PI * 2, d = 0.55 + 0.2 * hash(x, y, 68);
        const b = 0.25 + 0.2 * hash(x, y, 69);
        list.push([x + 0.5 + Math.cos(a) * d, 0, y + 0.5 + Math.sin(a) * d, b * 1.4, b, b, a]);
      }
    }
    // One mesh of all the blocks, the masonry laid on in world space so the courses run on from
    // block to block.
    const pos = [], nor = [], uv = [], idx = [], col = [];
    const S = 1 / 1.7;
    // Each block is laid as dressed stones: courses of stones of uneven length, staggered, each a
    // little out of line and of its own shade, with dark joints between (a box read as a box).
    const stones = [];
    for (const [cx, y0, cz, sx, sy, sz, rot] of list) {
      let r = Math.abs(Math.sin(cx * 12.9898 + cz * 78.233 + y0 * 3.7) * 43758.5453) % 1;
      const rnd = () => { r = (r * 9301 + 49297) % 233280 / 233280; return r; };
      const alongX = sx >= sz, L = alongX ? sx : sz, D = alongX ? sz : sx;
      const n = Math.max(1, Math.round(sy / 0.42)), ch = sy / n;
      for (let k = 0; k < n; k++) {
        let a = -L / 2 - (k % 2 ? 0.18 + rnd() * 0.12 : 0);
        while (a < L / 2 - 0.08) {
          const len0 = 0.38 + rnd() * 0.38;
          const a0 = Math.max(a, -L / 2), a1 = Math.min(a + len0, L / 2);
          a += len0;
          if (a1 - a0 < 0.1) continue;
          // The top course is broken: now and then a stone is gone.
          if (k === n - 1 && n > 1 && rnd() < 0.18) continue;
          const mid = (a0 + a1) / 2, len = a1 - a0 - 0.035, out = (rnd() - 0.5) * 0.06;
          const ox = alongX ? mid : out, oz = alongX ? out : mid;
          stones.push([cx + ox * Math.cos(rot) + oz * Math.sin(rot), y0 + k * ch + 0.012, cz - ox * Math.sin(rot) + oz * Math.cos(rot),
            alongX ? len : D * (0.93 + rnd() * 0.07), ch - 0.028, alongX ? D * (0.93 + rnd() * 0.07) : len,
            rot + (rnd() - 0.5) * 0.06, 0.72 + rnd() * 0.36]);
        }
      }
    }
    for (const [cx, y0, cz, sx, sy, sz, rot, shade] of stones) {
      const c = Math.cos(rot), sn = Math.sin(rot);
      const corner = (lx, ly, lz) => [cx + lx * c + lz * sn, y0 + ly, cz - lx * sn + lz * c];
      const faces = [
        [[1, 0, 0], [[0.5, 0, -0.5], [0.5, 0, 0.5], [0.5, 1, 0.5], [0.5, 1, -0.5]]],
        [[-1, 0, 0], [[-0.5, 0, 0.5], [-0.5, 0, -0.5], [-0.5, 1, -0.5], [-0.5, 1, 0.5]]],
        [[0, 0, 1], [[0.5, 0, 0.5], [-0.5, 0, 0.5], [-0.5, 1, 0.5], [0.5, 1, 0.5]]],
        [[0, 0, -1], [[-0.5, 0, -0.5], [0.5, 0, -0.5], [0.5, 1, -0.5], [-0.5, 1, -0.5]]],
        [[0, 1, 0], [[-0.5, 1, 0.5], [-0.5, 1, -0.5], [0.5, 1, -0.5], [0.5, 1, 0.5]]],
      ];
      for (const [n, quad] of faces) {
        const i0 = pos.length / 3;
        const nx = n[0] * c + n[2] * sn, nz = -n[0] * sn + n[2] * c;
        for (const [lx, ly, lz] of quad) {
          const [wx, wy, wz] = corner(lx * sx, ly * sy, lz * sz);
          pos.push(wx, wy, wz);
          nor.push(nx, n[1], nz);
          // A little darker at the foot of each stone.
          const v = shade * (0.82 + 0.18 * ly);
          col.push(v, v, v);
          if (n[1]) uv.push(wx * S, wz * S);
          else if (Math.abs(nx) > Math.abs(nz)) uv.push(wz * S, wy * S);
          else uv.push(wx * S, wy * S);
        }
        // Wound to face outwards.
        const P = (k) => [pos[(i0 + k) * 3], pos[(i0 + k) * 3 + 1], pos[(i0 + k) * 3 + 2]];
        const [a, b, d] = [P(0), P(1), P(2)];
        const u1 = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], u2 = [d[0] - a[0], d[1] - a[1], d[2] - a[2]];
        const cr = [u1[1] * u2[2] - u1[2] * u2[1], u1[2] * u2[0] - u1[0] * u2[2], u1[0] * u2[1] - u1[1] * u2[0]];
        if (cr[0] * nx + cr[1] * n[1] + cr[2] * nz >= 0) idx.push(i0, i0 + 1, i0 + 2, i0, i0 + 2, i0 + 3);
        else idx.push(i0, i0 + 2, i0 + 1, i0, i0 + 3, i0 + 2);
      }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
    g.setIndex(idx);
    mat.vertexColors = true;
    const mesh = new THREE.Mesh(g, mat);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.name = 'ruins';
    this.group.add(mesh);
  }

  // A town's wall of the curtain wall of a castle (dungeon_kit_keep): a block on each wall tile,
  // dressed on the faces the camera sees with the curtain's courses, buttresses at its corners and
  // every third tile, its top laid in stone with a parapet of merlons along its outer edge (the side
  // away from the town's middle), an arch over a gate three tiles wide. False while the kit has not
  // loaded.
  buildTownWall(whole) {
    const W = this.w, H = 2.6;
    const has = (x, y) => whole.has(y * W + x);
    const list = [...whole].map((i) => [i % W, Math.floor(i / W)]);
    let cx = 0, cy = 0;
    for (const [x, y] of list) { cx += x; cy += y; }
    cx /= list.length; cy /= list.length;
    const parapet = (x, y) => {
      const alongX = has(x - 1, y) || has(x + 1, y), alongY = has(x, y - 1) || has(x, y + 1);
      const out = [];
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        if (has(x + dx, y + dy)) continue;
        if (dx && alongX && !alongY) continue;
        if (dy && alongY && !alongX) continue;
        if (dx * (x + 0.5 - cx) + dy * (y + 0.5 - cy) > 0) out.push([dx, dy]);
      }
      return out;
    };
    const masonry = dressWalls(this, list, (x, y) => (has(x, y) ? H : 0), H,
      { kit: 'dungeon_kit_keep', wallAt: has, parapet });
    if (!masonry) return false;
    this.group.add(masonry);
    // The blocks under the courses (dark: only their edges show between the pieces).
    const texName = { town_snow: 'rock_face_04', town_ash: 'rock_face_03', town_peak: 'rock_face_04' }[this.look.key] || 'rock_06';
    const coreGeo = new THREE.BoxGeometry(1, H, 1).translate(0, H / 2, 0);
    const coreMat = this.material(texName, { cut: true, color: this.tintColor().multiplyScalar(0.45) });
    const m4 = new THREE.Matrix4();
    for (const ix of inBlocks(list, ([x, y]) => [x, y])) {
      const core = new THREE.InstancedMesh(coreGeo, coreMat, ix.length);
      ix.forEach((j, i) => core.setMatrixAt(i, m4.makeTranslation(list[j][0] + 0.5, 0, list[j][1] + 0.5)));
      core.castShadow = true;
      core.receiveShadow = true;
      core.computeBoundingSphere();
      core.name = 'townwall';
      this.group.add(core);
    }
    return true;
  }

  // The landmarks' broken walls, from a model of a drystone wall knocked down to a ragged top
  // (ruin_kit): each straight run of wall tiles takes the whole wall stretched to its length (three
  // tiles or more; longer runs are cut into lengths of three to five), or short lengths of it, cut
  // between its stones, for one or two tiles; turned either way, of uneven height, with the blocks
  // fallen from it strewn along one side now and then.
  buildRuinKit(at, parts) {
    const P = {};
    for (const p of parts) { p.geometry.computeBoundingBox(); P[p.name] = p; }
    if (!P.wall || !P.rubble || !P.end_a || !P.end_b || !P.end_c) return;
    const W = this.w;
    const has = (x, y) => at.has(y * W + x);
    const used = new Set();
    const runs = [];
    // Runs along x, then along y, of two tiles or more (a corner goes with the first run through it).
    for (const axis of [0, 1]) {
      const [dx, dy] = axis ? [0, 1] : [1, 0];
      const free = (x, y) => has(x, y) && !used.has(y * W + x);
      for (const i of at) {
        const x = i % W, y = Math.floor(i / W);
        if (!free(x, y) || free(x - dx, y - dy)) continue;
        let n = 0;
        while (free(x + dx * n, y + dy * n)) n++;
        if (n < 2) continue;
        for (let k = 0; k < n; k++) used.add((y + dy * k) * W + x + dx * k);
        runs.push([x, y, axis, n]);
      }
    }
    // The tiles left alone, turned along the wall they stood in (the way more of it lies within two).
    for (const i of at) {
      if (used.has(i)) continue;
      const x = i % W, y = Math.floor(i / W);
      const along = (dx, dy) => [1, 2].reduce((sum, d) => sum + has(x + dx * d, y + dy * d) + has(x - dx * d, y - dy * d), 0);
      runs.push([x, y, along(0, 1) > along(1, 0) ? 1 : 0, 1]);
    }
    const lists = new Map();
    const add = (name, x, z, sl, sh, sd, rot) => {
      const key = name + '|' + Math.floor(x / 12) + ',' + Math.floor(z / 12);
      if (!lists.has(key)) lists.set(key, []);
      lists.get(key).push([x, z, sl, sh, sd, rot]);
    };
    const len = (name) => { const b = P[name].geometry.boundingBox; return b.max.x - b.min.x; };
    const ENDS = ['end_a', 'end_b', 'end_c'];
    const DEPTH = 1.2;
    for (const [x, y, axis, n] of runs) {
      const lens = [];
      let left = n;
      while (left > 5) { const l = left === 6 ? 3 : 4; lens.push(l); left -= l; }
      lens.push(left);
      let o = 0;
      for (const L of lens) {
        const cx = x + 0.5 + (axis ? 0 : o + (L - 1) / 2), cz = y + 0.5 + (axis ? o + (L - 1) / 2 : 0);
        const turn = (axis ? Math.PI / 2 : 0) + (hash(cx, cz, 82) < 0.5 ? Math.PI : 0);
        if (L >= 3) {
          add('wall', cx, cz, (L + 0.1) / len('wall'), 0.72 + 0.3 * hash(cx, cz, 81), DEPTH, turn);
        } else {
          for (let k = 0; k < L; k++) {
            const px = x + 0.5 + (axis ? 0 : o + k), pz = y + 0.5 + (axis ? o + k : 0);
            const name = ENDS[Math.floor(hash(px, pz, 83) * 3) % 3];
            // (a stub standing alone is lower than a length of wall: a tall one reads as a pillar)
            add(name, px, pz, 1.12 / len(name), (L > 1 ? 0.62 : 0.5) + 0.3 * hash(px, pz, 84), DEPTH, turn + (hash(px, pz, 85) < 0.5 ? Math.PI : 0));
          }
        }
        // Blocks fallen from it, along one side.
        if (hash(cx, cz, 86) < (L >= 3 ? 0.7 : 0.3)) {
          const side = hash(cx, cz, 87) < 0.5 ? -1 : 1, off = 0.62 * side;
          add('rubble', cx + (axis ? off : 0), cz + (axis ? 0 : off), Math.min(1.1, (L + 0.4) / len('rubble')), 1, 0.55,
            turn + (hash(cx, cz, 88) < 0.5 ? Math.PI : 0));
        }
        o += L;
      }
    }
    const tint = this.tintColor();
    const mats = new Map();
    const matFor = (part) => {
      if (!mats.has(part.name)) {
        // (darker than its picture: the sculpt's stone is pale and warm, and by torchlight read as sacking)
        const m = part.material.clone();
        m.userData.kept = false;
        m.color.multiply(tint).multiplyScalar(0.72);
        m.userData.patched = false;
        patchWorldMaterial(m, { cut: true, cutFrom: 1 });
        mats.set(part.name, m);
      }
      return mats.get(part.name);
    };
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sv = new THREE.Vector3(), pv = new THREE.Vector3();
    const up = new THREE.Vector3(0, 1, 0);
    for (const [key, all] of lists) {
      const part = P[key.split('|')[0]];
      for (const ix of inBlocks(all, (it) => [it[0], it[1]])) {
        const mesh = new THREE.InstancedMesh(part.geometry, matFor(part), ix.length);
        ix.forEach((j, i) => {
          const [x, z, sl, sh, sd, rot] = all[j];
          m4.compose(pv.set(x, 0, z), q.setFromAxisAngle(up, rot), sv.set(sl, sh, sd));
          mesh.setMatrixAt(i, m4);
        });
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        mesh.computeBoundingSphere();
        mesh.name = 'ruins';
        this.group.add(mesh);
      }
    }
  }

  // Walls on every wall tile next to open ground. Dungeons: straight masonry; caves and cliffs:
  // rough rock of uneven height.
  buildWalls() {
    const kind = this.look.kind;
    const list = [];
    const { w, h } = this;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      if (this.t(x, y) !== WALL) continue;
      let open = false;
      for (let dy = -1; dy <= 1 && !open; dy++) for (let dx = -1; dx <= 1; dx++) if (this.open(x + dx, y + dy)) { open = true; break; }
      if (open) list.push([x, y]);
    }
    if (!list.length) return;
    // Caves and open ground: heaped boulders (3D models) over a low dark core that closes the gaps.
    if (kind !== 'dungeon') {
      const rocks = Models.rockWall(this, list, this.look);
      this.group.add(rocks);
      // (dark earth and stone, lit only a little: the filler between the boulders reads as the
      // ground heaped under them, neither a black hole nor a box catching the light)
      // A rough mound on each tile, turned and sized at random, overlapping the next: no straight
      // edge or flat slab shows between two boulders (a box per tile read as paving under them).
      const coreGeo = moundGeometry();
      // (on the snowfields the heap is drifted snow, a little shaded: dark earth there showed as
      // black slabs under every boulder of a white field)
      const drift = this.look.mood === 'snow' || this.look.mood === 'peak';
      const coreMat = this.material(this.look.ground, { cut: true, color: this.tintColor().multiplyScalar(drift ? 0.62 : 0.24) });
      const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sv = new THREE.Vector3(), pv = new THREE.Vector3();
      const yAxis = new THREE.Vector3(0, 1, 0);
      // Behind the boulders, a second row of broader, higher heaps: the ground rises into the rock
      // there, and the wall reads as a mass and not a single file of stones on the black (on the
      // snowfields, white boulders stood along the dark as a garden's border). Out of doors only: a
      // cave's rock goes on into its own dark, and banks of sand there read as dunes.
      const all = list.map(([x, y]) => [x, y, 0]);
      if (kind === 'outdoor') for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (this.t(x, y) !== WALL) continue;
        let near = false, two = false;
        for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) {
          if (!this.open(x + dx, y + dy)) continue;
          if (Math.abs(dx) <= 1 && Math.abs(dy) <= 1) near = true; else two = true;
        }
        if (two && !near) all.push([x, y, 1]);
      }
      for (const ix of inBlocks(all, ([x, y]) => [x, y])) {
        const core = new THREE.InstancedMesh(coreGeo, coreMat, ix.length);
        // (kept below the boulders' crowns, so that no flat black top shows over a low stone)
        ix.forEach((j, i) => {
          const [x, y, row] = all[j];
          const r = Math.abs(Math.sin(x * 12.9898 + y * 78.233) * 43758.5453) % 1;
          const r2 = Math.abs(Math.sin(x * 39.346 + y * 11.135) * 24634.6345) % 1;
          q.setFromAxisAngle(yAxis, r * 37.7);
          if (row) {
            // (broad and low, overlapping into one bank: rounder and higher, each stood alone, a row
            // of pillows)
            const k = 1.9 + r * 0.6;
            m4.compose(pv.set(x + 0.5 + (r2 - 0.5) * 0.5, -0.08, y + 0.5 + (r - 0.5) * 0.5), q, sv.set(k, 0.7 + 0.45 * r2, k * (0.85 + 0.3 * r2)));
          } else {
            const k = 1.05 + r * 0.3;
            m4.compose(pv.set(x + 0.5, 0, y + 0.5), q, sv.set(k, 0.26 + 0.12 * r, k));
          }
          core.setMatrixAt(i, m4);
        });
        core.receiveShadow = true;
        core.computeBoundingSphere();
        core.name = 'mounds';
        this.group.add(core);
      }
      return;
    }
    const outdoor = kind === 'outdoor';
    const H = kind === 'dungeon' ? 3.2 : (outdoor ? 2.4 : 3.0);
    // One box per height, its side faces repeating the texture once per two units of height.
    const geos = new Map();
    const boxOf = (hh) => {
      let g = geos.get(hh);
      if (g) return g;
      g = new THREE.BoxGeometry(1, 1, 1, 1, 1, 1).translate(0, 0.5, 0);
      const uvs = g.attributes.uv;
      for (let i = 0; i < uvs.count; i++) uvs.setXY(i, uvs.getX(i), uvs.getY(i) * Math.max(0.5, hh) / 2);
      geos.set(hh, g);
      return g;
    };
    const side = this.material(this.look.wall, { cut: true, whole: true });
    // (the wall's crown in its own stone, darker: the low front walls show theirs whole)
    const top = this.material(this.look.wall, { cut: true, whole: true, color: this.tintColor().multiplyScalar(0.38) });
    // Pillars standing free in a room (a small knot of wall, clear of the map's edge) rise whole:
    // the cutaway thins them out when the hero passes behind.
    const pillar = new Set();
    {
      const seen = new Set();
      for (const [x0, y0] of list) {
        if (seen.has(y0 * w + x0)) continue;
        const knot = [], todo = [[x0, y0]];
        seen.add(y0 * w + x0);
        let edge = false;
        while (todo.length) {
          const [x, y] = todo.pop();
          knot.push(y * w + x);
          if (x <= 0 || y <= 0 || x >= w - 1 || y >= h - 1) { edge = true; continue; }
          for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
            const k = (y + dy) * w + x + dx;
            if (this.t(x + dx, y + dy) === WALL && !seen.has(k)) { seen.add(k); todo.push([x + dx, y + dy]); }
          }
        }
        if (!edge && knot.length <= 16) knot.forEach((k) => pillar.add(k));
      }
    }
    // Masonry between the camera and a room (the room lies beyond it, away from the camera) is
    // built only as high as leaves the room in sight, as the cutaway views of Diablo's dungeons:
    // waist high right at the room's edge, rising row by row further out (the far wall of the next
    // passage stands in front of this room as well). Far walls stand at full height.
    // (a wall rising hh over the ground hides the floor up to hh * 1.11 tiles behind it)
    const heightAt = (x, y) => {
      if (kind !== 'dungeon' || pillar.has(y * w + x)) return H;
      let d = 99;
      for (let dy = 0; dy <= 4; dy++) for (let dx = 0; dx <= 4; dx++) {
        if ((dx || dy) && dx + dy < d && this.open(x - dx, y - dy)) d = dx + dy;
      }
      return d <= 2 ? 0.85 : d === 3 ? 1.5 : d === 4 ? 2.2 : H;
    };
    // A front wall's outer face looks at the camera and away from every torch in the room: lit by
    // the hero's light radius alone, else it would read as a black hole along the room's edge.
    // (they hide no more than the hero's knees: never cut away, as an opening in them would show
    // the black under the dungeon instead of the hero)
    const face = this.material(this.look.wall, { glow: 7.5 });
    face.emissive.copy(this.tintColor()).multiplyScalar(0.42);
    face.emissiveMap = face.map;
    const lowSide = this.material(this.look.wall);
    const lowTop = this.material(this.look.wall, { color: this.tintColor().multiplyScalar(0.38) });
    const groups = new Map();
    const heights = new Map();
    for (const [x, y] of list) {
      const hh = heightAt(x, y);
      heights.set(y * w + x, hh);
      if (!groups.has(hh)) groups.set(hh, []);
      groups.get(hh).push([x, y]);
    }
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), s = new THREE.Vector3(), p = new THREE.Vector3();
    const up = new THREE.Vector3(0, 1, 0);
    for (const [hh0, tiles] of groups) {
      const front = hh0 < H;
      const mats = front ? [face, lowSide, lowTop, lowSide, face, lowSide] : [side, side, top, side, side, side];
      for (const ix of inBlocks(tiles, ([x, y]) => [x, y])) {
        const mesh = new THREE.InstancedMesh(boxOf(hh0), mats, ix.length);
        ix.forEach((j, i) => {
          const [x, y] = tiles[j];
          const r = hash(x, y, 5);
          let hh = hh0, sx = 1, sz = 1, rot = 0, ox = 0, oz = 0;
          if (kind !== 'dungeon') {
            hh = H * (0.75 + 0.6 * fbm(x * 0.3, y * 0.3, 9));
            sx = 1.05 + r * 0.35; sz = 1.05 + hash(x, y, 6) * 0.35;
            rot = (r - 0.5) * 0.5;
            ox = (hash(x, y, 7) - 0.5) * 0.25; oz = (hash(x, y, 8) - 0.5) * 0.25;
          }
          p.set(x + 0.5 + ox, 0, y + 0.5 + oz);
          q.setFromAxisAngle(up, rot);
          s.set(sx, hh / hh0, sz);
          m4.compose(p, q, s);
          mesh.setMatrixAt(i, m4);
        });
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        mesh.name = 'walls';
        this.group.add(mesh);
      }
      // (the box is built at its height, so the instances keep a unit scale up)
      boxOf(hh0).scale(1, hh0, 1);
    }
    // Over the blocks, the masonry of a dungeon's kit: stone courses, pilasters, crowns, arches.
    const masonry = dressWalls(this, list, (x, y) => heights.get(y * w + x) || 0, H);
    if (masonry) { this.group.add(masonry); this.masonry = masonry; }
  }

  // Scenery tiles (trees, rocks, ruins) and the town's furniture, as 3D models where the area has
  // them (see models.js), each cluster of one kind.
  buildScenery() {
    const { w, h } = this;
    const kind = this.look.kind;
    const spots = [];
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      if (this.t(x, y) !== PROP) continue;
      const b = this.belt ? this.belt.charCodeAt(y * w + x) - 48 : 0;
      // Deep in the forest beyond the tree line there is only the dark.
      if (b > 7) continue;
      if (b > 2 && hash(x, y, 11) < 0.35) continue;
      spots.push({ x, y, belt: b });
    }
    this.scenery = Models.dress(this, spots, kind, this.look);
    if (this.scenery) this.group.add(this.scenery);
    if (!this.map.isTown && !(this.map.info && this.map.info.town)) {
      const near = (this.map.objects || []).map((o) => [o.x, o.y]);
      const clear = (x, y) => near.some(([ox, oy]) => Math.abs(ox - x - 0.5) < 2.5 && Math.abs(oy - y - 0.5) < 2.5);
      this.group.add(Models.scatter(this, this.look, clear));
    }
  }

  dispose() {
    const mats = new Set();
    this.group.traverse((o) => {
      if (o.geometry) o.geometry.dispose();
      for (const m of o.material ? [].concat(o.material) : []) if (!m.userData.kept) mats.add(m);
    });
    // (the materials made for this area alone: left undisposed, every area's shaders stayed on
    // the card for the rest of the session)
    for (const m of mats) m.dispose();
  }
}

// ---------------------------------------------------------------- liquids
const NOISE = `
float lqHash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float lqNoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(lqHash(i), lqHash(i + vec2(1.0, 0.0)), u.x), mix(lqHash(i + vec2(0.0, 1.0)), lqHash(i + vec2(1.0, 1.0)), u.x), u.y);
}
// Gradient noise (about -0.7..0.7): its slope never flattens along the lattice, so light caught on
// it shows no squares.
vec2 lqDir(vec2 i) { float a = lqHash(i) * 6.2831853; return vec2(cos(a), sin(a)); }
float lqGrad(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float a = dot(lqDir(i), f), b = dot(lqDir(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
  float c = dot(lqDir(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0)), d = dot(lqDir(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
// Wind ripples: three octaves turned against each other and drifting apart.
float lqWave(vec2 p, float t) {
  const mat2 R1 = mat2(0.80, 0.60, -0.60, 0.80), R2 = mat2(0.28, -0.96, 0.96, 0.28);
  return lqGrad(p * 1.3 + vec2(t * 0.33, t * 0.19)) * 0.6
       + lqGrad(R1 * p * 2.9 + vec2(-t * 0.29, t * 0.27)) * 0.3
       + lqGrad(R2 * p * 6.1 + vec2(t * 0.41, -t * 0.23)) * 0.15;
}
`;
const liquidCache = new Map();
function liquidMaterial(kind) {
  if (liquidCache.has(kind)) return liquidCache.get(kind);
  let m, hook;
  if (kind === 'water' || kind === 'swamp') {
    const swamp = kind === 'swamp';
    // (a swamp's murk is duller than open water: glossy, the lights near it turned its ripples to foil)
    m = new THREE.MeshStandardMaterial({ color: swamp ? 0x24361a : 0x0e2230, roughness: swamp ? 0.52 : 0.27, metalness: swamp ? 0.08 : 0,
      emissive: swamp ? 0x0a1306 : 0x040b12, transparent: true, opacity: swamp ? 0.93 : 0.84, depthWrite: false });
    // Ripples: the surface's normal moves with two drifting noises; scum floats on the swamp.
    hook = [['#include <normal_fragment_maps>', `#include <normal_fragment_maps>
  {
    vec2 p = vFowWorld.xz; float t = uTime;
    const float E = 0.04;
    float w = lqWave(p, t);
    float dx = (lqWave(p + vec2(E, 0.0), t) - lqWave(p - vec2(E, 0.0), t)) / (2.0 * E);
    float dz = (lqWave(p + vec2(0.0, E), t) - lqWave(p - vec2(0.0, E), t)) / (2.0 * E);
    float scum = 0.0;
    ${swamp ? `// Scum and duckweed drifting in soft rafts over black water (three octaves: one octave
    // with a hard edge read as a soldier's camouflage), matte and still where it lies.
    float sn = lqNoise(p * 0.45 + vec2(t * 0.015, 0.0)) * 0.55 + lqNoise(p * 1.6 - vec2(0.0, t * 0.012)) * 0.3
             + lqNoise(p * 5.3) * 0.15;
    scum = smoothstep(0.5, 0.7, sn);
    float fleck = smoothstep(0.6, 0.85, lqNoise(p * 13.0 + vec2(t * 0.01))) * smoothstep(0.42, 0.6, sn);
    diffuseColor.rgb = mix(diffuseColor.rgb * 0.5, vec3(0.13, 0.17, 0.06), scum * 0.85) + vec3(0.05, 0.06, 0.012) * fleck;
    roughnessFactor = mix(roughnessFactor, 0.9, scum);` : ''}
    // (low ripples: steep ones each caught a lamp's glint and the pool glittered with sparks, a
    // field of stars, never water)
    float rip = ${swamp ? '0.18' : '0.07'} * (1.0 - scum * 0.85);
    vec3 nW = normalize(vec3(-dx * rip, 1.0, -dz * rip));
    normal = normalize((viewMatrix * vec4(nW, 0.0)).xyz);

    float a = w * 0.7 + 0.5, b = a;
    // The night sky caught on the crests of the ripples.
    totalEmissiveRadiance += ${swamp ? 'vec3(0.05, 0.08, 0.03)' : 'vec3(0.06, 0.1, 0.14)'} * smoothstep(0.5, 0.85, a * 0.65 + b * 0.35) * (1.0 - scum);
  }`], ['#include <lights_fragment_end>', `#include <lights_fragment_end>
  // (the hero's lantern held right over a pool: its glint, full strength, lay on the water as a
  // white sheet; a dark pool at night gives back a dim, broken gleam)
  reflectedLight.directSpecular *= ${swamp ? '0.6' : '0.3'};`]];
  } else if (kind === 'ice') {
    // A frozen lake: scratched, frosted ice (photo texture), dark and cold under the snow, glossy
    // where it is clear.
    const set = pbr('lake_ice', 1);
    m = new THREE.MeshStandardMaterial({ map: set.map, normalMap: set.normalMap, roughnessMap: set.roughnessMap,
      color: 0x86a0b8, roughness: 0.62, metalness: 0, transparent: true, opacity: 0.96 });
    // (a faint cold light of its own: unlit ice read as a hole in the snow)
    m.emissive = new THREE.Color(0x0b121a);
    m.normalScale.set(0.55, 0.55);
    // Snow: banked thick along the shore, blown across the ice in tongues and drifts, a dust of
    // frost on the clear ice between (bare ice wall to wall read as a slab of asphalt).
    hook = [['#include <roughnessmap_fragment>', `#include <roughnessmap_fragment>
  float iceSnow;
  {
    vec2 p = vFowWorld.xz;
    float n = lqNoise(p * 0.5 + 3.0) * 0.55 + lqNoise(p * 1.7 + 11.0) * 0.3 + lqNoise(p * 6.1) * 0.15;
    float s = (0.74 - vShore) * 4.0 + (n - 0.5) * 2.4;
    iceSnow = max(smoothstep(0.0, 0.6, s), smoothstep(0.52, 0.85, n) * 0.45);
    diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.44, 0.47, 0.52) * (0.9 + 0.2 * lqNoise(p * 9.0)), iceSnow);
    diffuseColor.a = mix(diffuseColor.a, 1.0, iceSnow);
    // (at the very shore the ice thins away over the snowy bank beneath: no cut edge)
    diffuseColor.a *= smoothstep(0.5, 0.68, vShore + (n - 0.5) * 0.22);
    roughnessFactor = mix(roughnessFactor, 0.95, iceSnow);
  }`], ['#include <normal_fragment_maps>', `#include <normal_fragment_maps>
  normal = normalize(mix(normal, nonPerturbedNormal, iceSnow * 0.8));`]];
  } else if (kind === 'lava') {
    // Molten rock under a crust of black basalt (photo texture) that drifts and breaks: the fire
    // shows in the cracks between its plates, hottest at their cores, and in a few small open
    // pools. (Wide pools of bright orange washed out to a flat salmon, a painted pond.)
    const set = pbr('rock_06', 1);
    m = new THREE.MeshStandardMaterial({ map: set.map, normalMap: set.normalMap, color: 0x2c2624,
      roughness: 0.88, metalness: 0, emissive: 0xffffff });
    hook = [['#include <roughnessmap_fragment>', `#include <roughnessmap_fragment>
  float lavaHeat; vec3 lavaGlow;
  {
    vec2 p = vFowWorld.xz; float t = uTime;
    // (the ground's place bent by a slow noise of its own: the cracks, lines where a noise crosses
    // its middle, closed on themselves in rounds and loops that read as letters, O and S)
    p += (vec2(lqNoise(p * 0.42 + vec2(1.7, 9.2)), lqNoise(p * 0.42 + vec2(8.3, 2.8))) - 0.5) * 3.4
      + (vec2(lqNoise(p * 1.3 + vec2(4.1, 0.6)), lqNoise(p * 1.3 + vec2(0.9, 6.7))) - 0.5) * 0.9;
    float n = lqNoise(p * 0.55 + vec2(t * 0.02, -t * 0.015)) * 0.6 + lqNoise(p * 1.7 - vec2(t * 0.035, t * 0.025)) * 0.4;
    float n2 = lqNoise(p * 2.3 + vec2(-t * 0.03, t * 0.02));
    // How open a crack runs here: along its length it widens, narrows and crusts over (one even
    // glowing line read as a neon tube).
    float open = smoothstep(0.28, 0.72, lqNoise(p * 0.9 + vec2(5.0, -t * 0.01)) * 0.7 + lqNoise(p * 3.3 + 2.0) * 0.3);
    float d = abs(n - 0.5) / (0.35 + 0.9 * open), d2 = abs(n2 - 0.5);
    // A crack: a thin white-hot core in a wider halo of dull red (black body: red, orange, yellow).
    float core = (1.0 - smoothstep(0.0, 0.02, d)) * smoothstep(0.35, 0.8, open);
    float halo = (1.0 - smoothstep(0.0, 0.07, d)) * (0.35 + 0.65 * open);
    // (lesser cracks, wide and dull: thin ones broke into dots at a distance)
    float fine = (1.0 - smoothstep(0.0, 0.06, d2)) * smoothstep(0.45, 0.62, n) * 0.38;
    // (an open pool runs from dull red at its rim to its hottest at the middle: flat bright
    // blobs read as paint)
    float pool = 1.0 - smoothstep(0.1, 0.27, n);
    // (a pool's own skin of cooler crust, floating in rafts on it)
    float skin = smoothstep(0.55, 0.7, lqNoise(p * 2.6 + vec2(t * 0.05, t * 0.03)));
    pool *= 1.0 - skin * 0.75;
    lavaHeat = clamp(max(max(halo * 0.42 + core * 0.62, fine), pool * (0.78 + 0.22 * lqNoise(p * 2.1 - t * 0.12))), 0.0, 1.0);
    vec3 c = mix(vec3(0.22, 0.015, 0.0), vec3(0.92, 0.2, 0.015), smoothstep(0.05, 0.55, lavaHeat));
    c = mix(c, vec3(1.18, 0.52, 0.08), smoothstep(0.66, 1.0, lavaHeat));
    float flick = 0.88 + 0.12 * sin(t * 1.4 + p.x * 0.6 + p.y * 0.4);
    // (and under the crust a dull glow, the rock still hot through)
    lavaGlow = c * smoothstep(0.03, 0.3, lavaHeat) * flick + vec3(0.035, 0.004, 0.0) * (1.0 - lavaHeat);
    diffuseColor.rgb *= 1.0 - smoothstep(0.25, 0.6, lavaHeat);
  }`], ['#include <normal_fragment_maps>', `#include <normal_fragment_maps>
  normal = normalize(mix(normal, nonPerturbedNormal, smoothstep(0.25, 0.6, lavaHeat)));`],
    ['#include <emissivemap_fragment>', `#include <emissivemap_fragment>
  totalEmissiveRadiance = lavaGlow;`]];
  } else {
    m = new THREE.MeshStandardMaterial({ color: 0x000000, roughness: 1, emissive: 0xffffff });
    // The void: slow violet swirls and far stars.
    hook = ['#include <emissivemap_fragment>', `#include <emissivemap_fragment>
  {
    vec2 p = vFowWorld.xz; float t = uTime;
    float sw = lqNoise(p * 0.45 + vec2(sin(t * 0.1), cos(t * 0.13)) * 2.0) * 0.7 + lqNoise(p * 1.3 - t * 0.05) * 0.3;
    vec2 cell = floor(p * 5.0);
    float star = step(0.975, lqHash(cell)) * (0.55 + 0.45 * sin(t * 2.5 + lqHash(cell + 7.0) * 40.0));
    // Deep and dark: a faint indigo haze with brighter violet only where the swirls gather.
    float deep = pow(sw, 3.2);
    totalEmissiveRadiance = mix(vec3(0.03, 0.02, 0.08), vec3(0.2, 0.06, 0.36), deep) * (0.35 + 1.1 * deep)
      + vec3(0.85, 0.8, 1.1) * star * 1.2;
  }`];
  }
  m.onBeforeCompile = (shader) => {
    shader.uniforms.uTime = worldUniforms.uTime;
    let frag = shader.fragmentShader;
    for (const [from, to] of hook ? (Array.isArray(hook[0]) ? hook : [hook]) : []) frag = frag.replace(from, to);
    shader.fragmentShader = 'uniform float uTime;\nvarying float vShore;\n' + NOISE + frag;
    shader.vertexShader = 'attribute float aShore;\nvarying float vShore;\n'
      + shader.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\n  vShore = aShore;');
  };
  patchWorldMaterial(m);
  m.customProgramCacheKey = () => 'liquid-' + kind;
  m.userData.kept = true;
  liquidCache.set(kind, m);
  return m;
}
