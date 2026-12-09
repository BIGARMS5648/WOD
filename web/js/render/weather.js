// Ashen Abyss (web): the weather and the air of each area: rain over the Salt Coast, snow in the
// highlands and on the peak, spores drifting in the Mycelium Deep, ash and embers under the Dead Sun,
// dust hanging in caves and halls. Thousands of points moved in the vertex shader (nothing per point
// on the CPU), in a box that travels with the hero. Each point is a sprite of Kenney's Particle Pack:
// a streak for a raindrop, a ring for its splash, a soft glow for a flake, a spore or a mote.
import * as THREE from 'three';
import { worldUniforms } from './shaders.js';
import { sheetTexture } from './actors.js';

// kind: count, box size (x, y, z), fall velocity (x, y, z), size in pixels at 20 m (in a picture 720
// lines high), colour, alpha,
// streak (rain), glow (additive), sway.
const KINDS = {
  rain: { n: 4200, box: [44, 22, 44], vel: [1.6, -17, 0.8], size: 26, color: 0x9fb4c8, alpha: 0.34, streak: 1 },
  drizzle: { n: 1800, box: [44, 22, 44], vel: [1.2, -13, 0.6], size: 20, color: 0x9fb4c8, alpha: 0.26, streak: 1 },
  // Rings where drops strike the ground: rate is how many times a second each one lands.
  splash: { n: 700, box: [34, 0, 34], vel: [0, 0, 0], size: 24, color: 0xa8b8c8, alpha: 0.42, splash: 2.2 },
  sprinkle: { n: 260, box: [34, 0, 34], vel: [0, 0, 0], size: 20, color: 0xa8b8c8, alpha: 0.34, splash: 1.6 },
  snow: { n: 3200, box: [44, 22, 44], vel: [0.6, -1.6, 0.3], size: 7, color: 0xeef3ff, alpha: 0.85, sway: 0.8 },
  blizzard: { n: 5200, box: [44, 22, 44], vel: [6.5, -3.2, 1.5], size: 6.5, color: 0xe4ecff, alpha: 0.75, sway: 1.2 },
  voidsnow: { n: 3000, box: [44, 22, 44], vel: [0.4, -1.3, 0.2], size: 7, color: 0xd8c8ff, alpha: 0.8, sway: 0.9 },
  spores: { n: 900, box: [40, 12, 40], vel: [0.15, 0.25, 0.1], size: 10, color: 0x9cff9a, alpha: 0.7, glow: 1, sway: 1.4 },
  ash: { n: 2600, box: [44, 22, 44], vel: [0.9, -1.1, 0.4], size: 8, color: 0x8a8480, alpha: 0.8, sway: 0.7 },
  embers: { n: 500, box: [40, 14, 40], vel: [0.5, 1.4, 0.2], size: 7, color: 0xff7a2a, alpha: 0.95, glow: 1, sway: 1.1 },
  dust: { n: 700, box: [36, 8, 36], vel: [0.05, -0.04, 0.03], size: 6, color: 0xc8b89a, alpha: 0.35, sway: 0.5 },
  motes: { n: 500, box: [36, 10, 36], vel: [0.05, 0.12, 0.04], size: 8, color: 0xb48cff, alpha: 0.7, glow: 1, sway: 1.2 },
};

// What each look has in its air.
const BY_LOOK = {
  town_coast: ['drizzle', 'sprinkle'], shore: ['rain', 'splash'], marsh: ['rain', 'splash'], cliffs: ['drizzle', 'sprinkle'],
  grotto: ['dust'], tidepool: ['dust'], cellar: ['dust'], lighthouse: ['dust'],
  town_snow: ['snow'], snow: ['blizzard'], ice: ['snow'], ridge: ['blizzard'],
  crystal: ['dust'], rimecave: ['dust'], ossuary: ['dust'], keep: ['dust'],
  town_moss: ['spores'], fungal: ['spores'], fen: ['spores'], glow: ['spores'], burrow: ['dust'], root: ['dust'],
  catacomb: ['dust'], heart: ['spores'], garden: ['spores'],
  town_ash: ['ash'], cinder: ['ash', 'embers'], charred: ['ash', 'embers'], obsidian: ['dust'], ashpit: ['embers', 'dust'],
  rift: ['motes'], sanctum: ['embers'], stair: ['dust'], altar: ['embers'],
  town_peak: ['snow'], slope: ['snow'], falls: ['blizzard'], windscar: ['dust'], observatory: ['dust'],
  voidsnow: ['voidsnow', 'motes'], hollows: ['motes'], lightless: ['motes'], summit: ['voidsnow'], oblivion: ['ash', 'motes'],
};

const VERT = `
uniform float uTime;
uniform vec3 uCenter;
uniform vec3 uBox;
uniform vec3 uVel;
uniform float uSize;
uniform float uSway;
uniform float uScale;
uniform float uSplash;
attribute vec4 seed;
varying float vAlpha;
varying float vFade;
varying vec2 vWorld;
varying float vPhase;
void main() {
  vPhase = 0.0;
  if (uSplash > 0.0) {
    // A drop striking the ground: each time round it lands somewhere new in the box.
    float t = uTime * uSplash + seed.w * 7.0;
    float k = floor(t);
    vPhase = fract(t);
    vec2 q = fract(seed.xy + vec2(fract(sin(k * 12.9898 + seed.z * 78.233) * 43758.5453), fract(sin(k * 39.346 + seed.z * 11.135) * 24634.6345)));
    vec3 lo = uCenter - uBox * 0.5;
    // A sprite has one depth; held a little above the ground so the ground nearer the camera
    // does not hide the lower half of its ring.
    vec3 p = vec3(lo.x + q.x * uBox.x, 0.35, lo.z + q.y * uBox.z);
    vWorld = p.xz;
    vec4 mv = modelViewMatrix * vec4(p, 1.0);
    gl_Position = projectionMatrix * mv;
    gl_PointSize = uSize * uScale * (0.7 + 0.6 * seed.z) / max(1.0, -mv.z) * 20.0;
    vec3 d = abs(p - uCenter) / (uBox * 0.5 + 0.001);
    vFade = 1.0 - smoothstep(0.6, 1.0, max(d.x, d.z));
    vAlpha = 1.0;
    return;
  }
  // Where the point is now: its start moved by the wind, wrapped in the box round the hero.
  vec3 p = seed.xyz * uBox + uVel * uTime;
  p.x += sin(uTime * 0.7 + seed.w * 40.0) * uSway;
  p.z += cos(uTime * 0.6 + seed.w * 31.0) * uSway * 0.7;
  vec3 lo = uCenter - uBox * 0.5;
  p = lo + mod(p - lo, uBox);
  vWorld = p.xz;
  vec4 mv = modelViewMatrix * vec4(p, 1.0);
  gl_Position = projectionMatrix * mv;
  float depth = -mv.z;
  gl_PointSize = min(uSize * uScale * 1.8, uSize * uScale * (0.6 + 0.8 * seed.w) / max(1.0, depth) * 20.0);
  // Thinner towards the edges of the box, so it has no hard border.
  vec3 d = abs(p - uCenter) / (uBox * 0.5);
  // ... and fading out as it comes close to the camera.
  vFade = (1.0 - smoothstep(0.7, 1.0, max(d.x, d.z))) * smoothstep(7.0, 13.0, depth);
  vAlpha = 0.55 + 0.45 * fract(seed.w * 7.31);
}`;
const FRAG = `
uniform vec3 uColor;
uniform float uAlpha;
uniform float uStreak;
uniform float uSplash;
uniform sampler2D uTex;
uniform sampler2D uDot;
uniform sampler2D uFogTex;
uniform vec2 uFogSize;
uniform float uFogFloor;
varying float vAlpha;
varying float vFade;
varying vec2 vWorld;
varying float vPhase;
void main() {
  vec2 c = gl_PointCoord - 0.5;
  float a;
  if (uSplash > 0.0) {
    // The ring lying on the ground (squashed by the camera's tilt), widening and fading, and the
    // glow of the drop at its heart for the first moment.
    vec2 q = vec2(c.x, c.y / 0.67);
    float grow = 0.12 + 0.88 * vPhase;
    vec2 ru = q / grow + 0.5;
    float fade = (1.0 - vPhase) * (1.0 - vPhase);
    a = (ru.x < 0.0 || ru.y < 0.0 || ru.x > 1.0 || ru.y > 1.0) ? 0.0 : texture2D(uTex, ru).a * fade;
    vec2 du = q / 0.16 + 0.5;
    if (du.x > 0.0 && du.y > 0.0 && du.x < 1.0 && du.y < 1.0) a += texture2D(uDot, du).a * (1.0 - smoothstep(0.0, 0.25, vPhase)) * 0.8;
  } else if (uStreak > 0.5) {
    // A falling streak, leaning a little with the wind.
    a = texture2D(uTex, vec2(c.x + c.y * 0.08, c.y) + 0.5).a;
  } else {
    a = texture2D(uTex, gl_PointCoord).a;
  }
  // Only over ground that has been seen (outdoors, weather shows a little over the rest).
  vec2 fuv = vWorld / uFogSize;
  float fog = (fuv.x < 0.0 || fuv.y < 0.0 || fuv.x > 1.0 || fuv.y > 1.0) ? 0.0 : texture2D(uFogTex, fuv).r;
  a *= uAlpha * vAlpha * vFade * max(uFogFloor, fog);
  if (a < 0.01) discard;
  gl_FragColor = vec4(uColor, a);
}`;

export class Weather {
  constructor(scene) {
    this.scene = scene;
    this.layers = [];
    this.time = 0;
  }

  set(lookKey, quality, outdoor) {
    this.clear();
    const kinds = BY_LOOK[lookKey] || [];
    this.kinds = kinds;
    const scale = quality === 'low' ? 0.5 : 1;
    for (const k of kinds) {
      const d = KINDS[k];
      const n = Math.round(d.n * scale);
      const seeds = new Float32Array(n * 4);
      for (let i = 0; i < n * 4; i++) seeds[i] = Math.random();
      const g = new THREE.BufferGeometry();
      g.setAttribute('seed', new THREE.BufferAttribute(seeds, 4));
      // Positions are made in the shader; a dummy attribute keeps three.js content.
      g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(n * 3), 3));
      g.boundingSphere = new THREE.Sphere(new THREE.Vector3(), 1e6);
      const c = new THREE.Color(d.color);
      const m = new THREE.ShaderMaterial({
        uniforms: {
          uTime: { value: 0 }, uCenter: { value: new THREE.Vector3() }, uBox: { value: new THREE.Vector3(...d.box) },
          uVel: { value: new THREE.Vector3(...d.vel) }, uSize: { value: d.size }, uSway: { value: d.sway || 0 },
          uScale: { value: 1 }, uColor: { value: new THREE.Vector3(c.r, c.g, c.b) }, uAlpha: { value: d.alpha },
          uStreak: { value: d.streak || 0 }, uSplash: { value: d.splash || 0 },
          uTex: { value: sheetTexture(d.splash ? 'p_ring' : d.streak ? 'p_trace' : 'p_glow') }, uDot: { value: sheetTexture('p_glow') },
          uFogTex: worldUniforms.uFogTex, uFogSize: worldUniforms.uFogSize,
          uFogFloor: { value: outdoor ? 0.3 : 0 },
        },
        vertexShader: VERT, fragmentShader: FRAG, transparent: true, depthWrite: false,
        blending: d.glow ? THREE.AdditiveBlending : THREE.NormalBlending,
      });
      const pts = new THREE.Points(g, m);
      pts.frustumCulled = false;
      pts.renderOrder = 5;
      this.scene.add(pts);
      this.layers.push({ pts, m, d });
    }
  }

  clear() {
    for (const l of this.layers) { this.scene.remove(l.pts); l.pts.geometry.dispose(); l.m.dispose(); }
    this.layers = [];
  }

  update(dt, hx, hy, pixelScale) {
    this.time += dt;
    for (const l of this.layers) {
      const u = l.m.uniforms;
      u.uTime.value = this.time;
      u.uCenter.value.set(hx, l.d.box[1] * (l.d.vel[1] > 0 ? 0.35 : 0.5), hy);
      u.uScale.value = pixelScale;
    }
  }
}
