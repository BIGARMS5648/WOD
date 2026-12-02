// Ashen Abyss (web): builds an area's ground, walls and scenery in 3D from the game's tile map.
// The map knows wall (0), floor (1), pit (2) and scenery (3); 1 tile = 1 world unit, x and y of the
// game are x and z here.
import * as THREE from 'three';
import { patchWorldMaterial } from './shaders.js';
import { Models } from './models.js';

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
export function pbr(name, repeat = 1) {
  const key = name + '|' + repeat;
  if (texCache.has(key)) return texCache.get(key);
  const loader = new THREE.TextureLoader();
  const base = `assets/tex/${name}`;
  const set = {};
  for (const [k, file, srgb] of [['map', '_diff.jpg', true], ['normalMap', '_nor.jpg', false], ['roughnessMap', '_rough.jpg', false]]) {
    const t = loader.load(base + file);
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.repeat.set(repeat, repeat);
    t.anisotropy = 8;
    if (srgb) t.colorSpace = THREE.SRGBColorSpace;
    set[k] = t;
  }
  texCache.set(key, set);
  return set;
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
    this.lights = [];     // fixed light sources (fires, braziers) for the light pool
    this.buildGround();
    this.buildPitSides();
    this.buildWalls();
    this.buildScenery();
  }

  t(x, y) { return (x < 0 || y < 0 || x >= this.w || y >= this.h) ? WALL : this.tiles[y * this.w + x]; }
  open(x, y) { const t = this.t(x, y); return t !== WALL; }

  tintColor() { const c = this.look.tint || [1, 1, 1]; return new THREE.Color(c[0], c[1], c[2]); }

  material(name, { repeat = 0.25, cut = false, color } = {}) {
    const set = pbr(name, 1);
    const m = new THREE.MeshStandardMaterial({
      map: set.map, normalMap: set.normalMap, roughnessMap: set.roughnessMap, roughness: 1, metalness: 0,
      color: color || this.tintColor(), vertexColors: false,
    });
    m.normalScale.set(1, 1);
    patchWorldMaterial(m, { cut });
    return m;
  }

  // The walkable ground: one quad per open tile at height 0 (pits sit lower), with a second
  // material blended in by noise where the look has one, and darker near walls.
  buildGround() {
    const { w, h } = this;
    const pos = [], uv = [], col = [], idx = [], idx2 = [];
    const blend = !!this.look.ground2;
    const seed = (this.map.seed || 7) % 997;
    const cornerH = (x, y) => {
      // A corner is low only if every tile touching it is a pit.
      let pit = true, any = false;
      for (const [dx, dy] of [[-1, -1], [0, -1], [-1, 0], [0, 0]]) {
        const t = this.t(x + dx, y + dy);
        if (t !== WALL) any = true;
        if (t !== PIT) pit = false;
      }
      return pit && any ? -PIT_DEPTH : 0;
    };
    const cornerAO = (x, y) => {
      let walls = 0;
      for (let dy = -2; dy <= 1; dy++) for (let dx = -2; dx <= 1; dx++) if (this.t(x + dx, y + dy) === WALL) walls++;
      return 1 - Math.min(0.55, walls * 0.05);
    };
    const vmap = new Map();
    const vert = (x, y) => {
      const k = y * (w + 1) + x;
      let i = vmap.get(k);
      if (i !== undefined) return i;
      i = pos.length / 3;
      const hh = cornerH(x, y);
      pos.push(x, hh, y);
      uv.push(x / 4, y / 4);
      const n = fbm(x * 0.08, y * 0.08, seed);
      const ao = cornerAO(x, y) * (hh < 0 ? 0.35 : 1);
      const v = (0.82 + 0.3 * n) * ao;
      // Vertex alpha carries the second ground's share.
      const mix = blend ? Math.max(0, Math.min(1, (fbm(x * 0.05 + 31, y * 0.05 + 17, seed + 3) - 0.45) * 4)) : 0;
      col.push(v, v, v, mix);
      vmap.set(k, i);
      return i;
    };
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        if (this.t(x, y) === WALL) continue;
        const a = vert(x, y), b = vert(x + 1, y), c = vert(x, y + 1), d = vert(x + 1, y + 1);
        idx.push(a, c, b, b, c, d);
      }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setAttribute('color', new THREE.Float32BufferAttribute(col, 4));
    g.setIndex(idx);
    g.computeVertexNormals();
    const base = this.material(this.look.ground);
    base.vertexColors = true;
    if (blend) {
      // Second ground: sampled in the same shader, mixed by the vertex alpha.
      const s2 = pbr(this.look.ground2, 1);
      base.onBeforeCompile = ((prev) => (shader, r) => {
        shader.uniforms.uMap2 = { value: s2.map };
        shader.uniforms.uNor2 = { value: s2.normalMap };
        shader.fragmentShader = 'uniform sampler2D uMap2;\nuniform sampler2D uNor2;\n' + shader.fragmentShader
          .replace('#include <map_fragment>', `
  #ifdef USE_MAP
    vec4 sampledDiffuseColor = texture2D( map, vMapUv );
    vec4 second = texture2D( uMap2, vMapUv * 0.9 );
    sampledDiffuseColor = mix( sampledDiffuseColor, second, vColor.a );
    diffuseColor *= sampledDiffuseColor;
  #endif`)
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
    const pos = [], uv = [], idx = [];
    const quad = (x0, z0, x1, z1) => {
      const i = pos.length / 3;
      pos.push(x0, 0, z0, x1, 0, z1, x0, -PIT_DEPTH, z0, x1, -PIT_DEPTH, z1);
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
      const core = new THREE.InstancedMesh(new THREE.BoxGeometry(1, 1, 1).translate(0, 0.5, 0),
        patchWorldMaterial(new THREE.MeshStandardMaterial({ color: 0x0c0a09, roughness: 1 }), { cut: true }), list.length);
      const m4 = new THREE.Matrix4();
      list.forEach(([x, y], i) => { m4.makeScale(1, 1.2, 1); m4.setPosition(x + 0.5, 0, y + 0.5); core.setMatrixAt(i, m4); });
      core.receiveShadow = true;
      this.group.add(core);
      this.walls = core;
      return;
    }
    const outdoor = kind === 'outdoor';
    const H = kind === 'dungeon' ? 3.2 : (outdoor ? 2.4 : 3.0);
    const geo = new THREE.BoxGeometry(1, 1, 1, 1, 1, 1);
    geo.translate(0, 0.5, 0);
    // Side faces repeat the texture once per unit of height.
    const uvs = geo.attributes.uv;
    for (let i = 0; i < uvs.count; i++) uvs.setXY(i, uvs.getX(i), uvs.getY(i) * H / 2);
    const side = this.material(this.look.wall, { cut: true });
    const top = new THREE.MeshStandardMaterial({ color: 0x050403, roughness: 1 });
    patchWorldMaterial(top, { cut: true });
    const mats = [side, side, top, side, side, side];
    const mesh = new THREE.InstancedMesh(geo, mats, list.length);
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), s = new THREE.Vector3(), p = new THREE.Vector3();
    const up = new THREE.Vector3(0, 1, 0);
    list.forEach(([x, y], i) => {
      const r = hash(x, y, 5);
      let hh = H, sx = 1, sz = 1, rot = 0, ox = 0, oz = 0;
      if (kind !== 'dungeon') {
        hh = H * (0.75 + 0.6 * fbm(x * 0.3, y * 0.3, 9));
        sx = 1.05 + r * 0.35; sz = 1.05 + hash(x, y, 6) * 0.35;
        rot = (r - 0.5) * 0.5;
        ox = (hash(x, y, 7) - 0.5) * 0.25; oz = (hash(x, y, 8) - 0.5) * 0.25;
      }
      p.set(x + 0.5 + ox, 0, y + 0.5 + oz);
      q.setFromAxisAngle(up, rot);
      s.set(sx, hh, sz);
      m4.compose(p, q, s);
      mesh.setMatrixAt(i, m4);
    });
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    mesh.name = 'walls';
    this.group.add(mesh);
    this.walls = mesh;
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
  }

  dispose() {
    this.group.traverse((o) => {
      if (o.geometry) o.geometry.dispose();
    });
  }
}
