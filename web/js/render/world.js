// Ashen Abyss (web): the 3D world. A perspective camera over the hero's shoulder in the genre's
// quarter view, real lights and shadows (the hero's lantern, fires, spells), fog of war, bloom and
// a tone curve; the creatures and effects of the game state each frame.
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { Terrain } from './terrain.js';
import { updateArches } from './dungeonwalls.js';
import { Models } from './models.js';
import { lookFor, MOODS } from './biomes.js';
import { preloadMonsters, monsterModelState, MonsterModel } from './monsters3d.js';
import { Weather } from './weather.js';
import { worldUniforms, patchWorldMaterial, quality, MSAA } from './shaders.js';
import { SheetCard, StandIn, faceRow, animFrame, cloneSheet, sheetTexture } from './actors.js';
import { Heroes, Rig, allyModel, impactK, loadHero, setWorldEnv, turnToward, worldEnvReady } from './heroes.js';
import { Fx } from './fx.js';
import { Missile } from './missiles.js';
import { Labels } from './labels.js';
import { GroundLoot } from './loot.js';
import { retire, releaseKept, keepFor } from './keep.js';

const CAM_PITCH = THREE.MathUtils.degToRad(42);
// ?cam=2 looks from twice as far (for checking a whole area).
const CAM_DIST = 21 * (Number(new URLSearchParams(location.search).get('cam')) || 1);
const BRIGHT_KEY = 'ashen-abyss-bright';
const ZOOM_KEY = 'ashen-abyss-zoom', ZOOM_MIN = 0.62, ZOOM_MAX = 1.3;
// The most bodies given a patch of shade at 'low'.
const BLOBS = 160;
const BLOB_M = new THREE.Matrix4();
// Where the moon stands from what it lights.
const MOON_FROM = new THREE.Vector3(-25, 40, 8);
const RARITY_COLOR = ['#ffffff', '#6f9cff', '#e8c070', '#ff8a30'];
const RARITY_RGB = [[1, 1, 1], [0.44, 0.61, 1], [0.91, 0.75, 0.44], [1, 0.54, 0.19]];
// When in a monster's swing as drawn (over 0.7 of its attack time) the game deals its blow, by its
// way of fighting (Monsters.lua): a blow at 0.35 of the attack time, a shot or a spell at 0.3. One
// that bursts has no moment to meet (its own clip plays as it is); the rest strike as fighters do.
const ATTACK_HIT = { ranged: 0.3 / 0.7, blaster: 0.3 / 0.7, summoner: 0.3 / 0.7, exploder: -1 };
// (the pictures a material may hold: see World.releaseTextures)
const TEX_KEYS = ['map', 'normalMap', 'roughnessMap', 'metalnessMap', 'aoMap', 'emissiveMap', 'alphaMap', 'bumpMap', 'lightMap', 'displacementMap', 'specularMap'];

// A grade-and-vignette pass after bloom: a slightly crushed, warm-shadowed look.
const GradeShader = {
  uniforms: { tDiffuse: { value: null }, uVig: { value: 0.9 }, uHurt: { value: 0 } },
  vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
  fragmentShader: `
    uniform sampler2D tDiffuse; uniform float uVig; uniform float uHurt; varying vec2 vUv;
    void main(){
      vec4 c = texture2D(tDiffuse, vUv);
      vec2 d = vUv - 0.5;
      float v = smoothstep(0.85, 0.25, length(d * vec2(1.15, 1.0)));
      c.rgb *= mix(1.0 - uVig * 0.75, 1.0, v);
      float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
      c.rgb = mix(vec3(l), c.rgb, 0.9);
      c.rgb = mix(c.rgb, c.rgb * vec3(1.06, 0.98, 0.92), 0.6);
      // A blow taken stains the edges with blood: the light there turns red and darkens, rather than
      // a flat red laid over the dark.
      float h = uHurt * (1.0 - v);
      c.rgb = mix(c.rgb, c.rgb * vec3(1.25, 0.32, 0.28) + vec3(0.07, 0.0, 0.0), min(1.0, h * 1.4));
      gl_FragColor = c;
    }`,
};

// Graphics quality: high (the lantern's and the moon's shadows, full bloom), medium (the lantern's
// shadows only: about the hero the moon gives a tenth of the lantern's light, and its shadows
// there, under the hero and the monsters, did not show), low (no shadows, lower resolution). ?q=low|medium|high, else remembered, else high.

export class World {
  constructor(container, data) {
    this.data = data;
    this.q = quality();
    this.container = container;
    const r = this.renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
    keepFor(r);
    this.basePR = Math.min(window.devicePixelRatio || 1, this.q === 'high' ? 2 : this.q === 'medium' ? 1.5 : 1) * (this.q === 'low' ? 0.75 : 1);
    r.setPixelRatio(this.basePR);
    r.outputColorSpace = THREE.SRGBColorSpace;
    r.toneMapping = THREE.ACESFilmicToneMapping;
    r.toneMappingExposure = 1.15;
    r.shadowMap.enabled = this.q !== 'low';
    r.shadowMap.type = THREE.PCFSoftShadowMap;
    container.appendChild(r.domElement);
    setWorldEnv(r);

    this.scene = new THREE.Scene();
    // (it never moves: left to remake its matrix each frame, it made every piece under it remake its own)
    this.scene.matrixAutoUpdate = false;
    this.scene.background = new THREE.Color(0x000000);
    this.camera = new THREE.PerspectiveCamera(30, 1, 0.5, 160 * (Number(new URLSearchParams(location.search).get('cam')) || 1));
    this.camTarget = new THREE.Vector3();
    this.camForward = new THREE.Vector3();

    // Light: sky and ground, the moon (outdoors), and the lantern the hero carries.
    this.hemi = new THREE.HemisphereLight(0x3a4a5a, 0x15120e, 0.5);
    this.scene.add(this.hemi);
    this.moon = new THREE.DirectionalLight(0x8aa0c0, 0.8);
    this.moon.position.copy(MOON_FROM);
    this.moon.castShadow = this.q === 'high';
    this.moon.shadow.mapSize.set(2048, 2048);
    const sc = this.moon.shadow.camera;
    sc.left = -28; sc.right = 28; sc.top = 28; sc.bottom = -28; sc.near = 1; sc.far = 120;
    this.moon.shadow.bias = -0.0005;
    this.scene.add(this.moon, this.moon.target);
    this.weather = new Weather(this.scene);
    // (a spot opened almost flat, hung over the hero and turned straight down: it lights the ground and
    // walls around as the old point light did, but its shadow is one picture a frame, not six, and
    // that picture covers the ground about the hero, 13 m each way, at 1.3 cm a texel)
    this.lantern = new THREE.SpotLight(0xffb46a, 55, 19, 1.48, 0.2, 1.5);
    this.lantern.castShadow = this.q !== 'low';
    this.lantern.shadow.mapSize.setScalar(this.q === 'high' ? 2048 : 1024);
    this.lantern.shadow.focus = 0.82;
    this.lantern.shadow.bias = -0.0004;
    this.lantern.shadow.normalBias = 0.02;
    this.lantern.shadow.camera.near = 0.5;
    this.scene.add(this.lantern, this.lantern.target);
    // A faint second glow on the camera's side of the hero: the faces of walls and rocks turned
    // towards the viewer (away from the lantern) show dimly within the light's reach instead of
    // standing as black slabs.
    this.fill = new THREE.PointLight(0xffb46a, 10, 14, 1.6);
    this.scene.add(this.fill);

    // Fog of war texture.
    this.fogData = new Uint8Array(4);
    this.fogTex = new THREE.DataTexture(this.fogData, 1, 1, THREE.RedFormat);
    worldUniforms.uFogTex.value = this.fogTex;

    this.labels = new Labels(document.getElementById('labels'));
    this.fx = new Fx(this.scene, data, this.labels);
    this.fx.resolve = (ref) => this.resolve(ref);
    this.heroes = new Heroes(this.scene);
    // At 'low' no shadows are drawn, and the hero and the creatures stood on the ground as if pasted
    // over it: a soft dark patch under each body, the particle pack's glow in black, sets it down.
    if (this.q === 'low') {
      const mat = new THREE.MeshBasicMaterial({ map: sheetTexture('p_glow'), color: 0x000000, transparent: true, opacity: 0.8, depthWrite: false });
      // (the glow's edge, its square root: as it is, its dark heart lay hidden under the body standing on it)
      mat.onBeforeCompile = (sh) => {
        sh.fragmentShader = sh.fragmentShader.replace('#include <map_fragment>', '#include <map_fragment>\n  diffuseColor.a = sqrt(diffuseColor.a);');
      };
      this.blobs = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), mat, BLOBS);
      this.blobs.frustumCulled = false;
      this.blobs.count = 0;
      this.scene.add(this.blobs);
    }

    this.monsters = new Map();
    this.allies = new Map();
    this.objects = new Map();
    this.drops = new Map();
    this.projs = new Map();
    this.effects = new Map();
    this.monInfo = new Map();
    this.dropInfo = new Map();
    this.prev = null; this.cur = null;
    this.hover = null;
    this.mouse = { x: -1, y: -1 };
    this.shake = 0; this.hurt = 0;
    this.clock = 0;

    // Post-processing.
    this.composer = new EffectComposer(r, new THREE.WebGLRenderTarget(256, 256, { type: THREE.HalfFloatType, samples: MSAA }));
    this.composer.addPass(new RenderPass(this.scene, this.camera));
    this.bloom = new UnrealBloomPass(new THREE.Vector2(256, 256), 0.55, 0.55, 0.78);
    // Lone pixels thousands of times brighter than white (a lamp's glints off rippling water)
    // bloomed into soft squares from the blur's small levels. The bright pass takes each 2x2 of the
    // picture as one, each pixel weighed down by its own brightness (Karis's average), and no more
    // than three times white: a lone glint is lost in its dark neighbours, a fire's broad glow stays.
    const hp = this.bloom.materialHighPassFilter;
    hp.fragmentShader = hp.fragmentShader.replace('vec4 texel = texture2D( tDiffuse, vUv );', `
			vec2 px = 0.5 / vec2( textureSize( tDiffuse, 0 ) );
			vec4 texel = vec4( 0.0 ); float wsum = 0.0;
			for ( int k = 0; k < 4; k ++ ) {
				vec2 o = vec2( ( k == 0 || k == 2 ) ? - px.x : px.x, k < 2 ? - px.y : px.y );
				vec4 s = texture2D( tDiffuse, vUv + o );
				s.rgb = clamp( s.rgb, vec3( 0.0 ), vec3( 3.0 ) );
				float wk = 1.0 / ( 1.0 + dot( s.rgb, vec3( 0.299, 0.587, 0.114 ) ) );
				texel += s * wk; wsum += wk;
			}
			texel /= wsum;`);
    hp.needsUpdate = true;
    if (this.q !== 'low') this.composer.addPass(this.bloom);
    this.grade = new ShaderPass(GradeShader);
    this.composer.addPass(this.grade);
    // The player's brightness, as Diablo II's gamma, on the finished picture: the dark lifted (or
    // sunk) the most, white left white.
    const out = new OutputPass();
    out.uniforms.uGamma = { value: 1 };
    out.material.fragmentShader = out.material.fragmentShader
      .replace('uniform sampler2D tDiffuse;', 'uniform sampler2D tDiffuse;\nuniform float uGamma;')
      .replace(/(gl_FragColor = sRGBTransferOETF\( gl_FragColor \);\s*#endif)/, '$1\n\t\t\tgl_FragColor.rgb = pow( max( gl_FragColor.rgb, 0.0 ), vec3( uGamma ) );');
    this.gamma = out.uniforms.uGamma;
    this.brightness = World.brightness;
    this.composer.addPass(out);

    this.raycaster = new THREE.Raycaster();
    this.groundPlane = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0);
    this.resize();
    window.addEventListener('resize', () => this.resize());
  }

  // The brightness the player chose (the options' slider): 1 as made, up to 1.8 for a dim screen or
  // a bright room, down to 0.7; kept.
  static get brightness() {
    let b = 1;
    try { b = Number(localStorage.getItem(BRIGHT_KEY)) || 1; } catch (e) { /* storage unavailable */ }
    return Math.min(1.8, Math.max(0.7, b));
  }
  get brightness() { return 1 / this.gamma.value; }
  set brightness(b) {
    b = Math.min(1.8, Math.max(0.7, Number(b) || 1));
    this.gamma.value = 1 / b;
    try { localStorage.setItem(BRIGHT_KEY, String(b)); } catch (e) { /* storage unavailable */ }
  }

  // Dynamic resolution: frames that keep coming late while the drawing, not the rules, takes the
  // time (a laptop's own graphics under a sharp screen, at the default quality: twice the pixels
  // each way, four samples each, two shadows and the bloom) draw the world a step smaller, down to
  // a floor; a long run of frames on time takes a step back up, but not, for a while, to a size
  // that was just left for being too slow. ms: the time between two frames; busy: the part of it
  // the page itself spent (rules, labels, sending the drawing).
  pace(ms, busy) {
    const d = this.dyn || (this.dyn = { lv: 0, ms: [], busy: [], t: 0, hold: 3000, banned: {} });
    if (!(ms > 0) || ms > 1500) return;
    if (d.hold > 0) { d.hold -= ms; if (d.hold <= 0) { d.ms = []; d.busy = []; d.t = 0; } return; }
    d.ms.push(ms); d.busy.push(busy); d.t += ms;
    const floor = this.basePR > 1.2 ? 3 : 2;          // (a sharp screen down to 0.6 of its pixels each way, a plain one to 0.72)
    // (the middle frame of the run, not the average: a lone hitch - a picture sent, a sweep of
    // memory - is no reason to blur the world)
    const mid = (a) => a.slice().sort((x, y) => x - y)[a.length >> 1];
    if (d.t < 1500 || d.ms.length < 8) return;
    const m = mid(d.ms), cpu = mid(d.busy);
    let to = d.lv;
    // (a step down that bought nothing - a browser holding every page to 30 frames to spare a
    // battery, a slowness the page's own clock did not see - is taken back, and none tried for two
    // minutes, then four, then eight...)
    if (d.proof) {
      const before = d.proof; d.proof = 0;
      if (m > before * 0.9) {
        d.fails = (d.fails || 0) + 1;
        d.noDown = performance.now() + 120000 * 2 ** (d.fails - 1);
        d.ms = []; d.busy = []; d.t = 0;
        this.setPace(d.lv - 1);
        return;
      }
    }
    if (m > 21 && cpu < m * 0.6 && d.lv < floor && !(d.noDown > performance.now())) to = d.lv + 1;
    else if (d.t >= 6000 && m < 17.8 && d.lv > 0 && !(d.banned[d.lv - 1] > performance.now())) to = d.lv - 1;
    else if (d.t < 6000) return;
    d.last = [m, cpu];
    if (to > d.lv) { d.banned[d.lv] = performance.now() + 30000; d.proof = m; }
    d.ms = []; d.busy = []; d.t = 0;
    if (to !== d.lv) this.setPace(to);
  }

  setPace(lv) {
    const d = this.dyn;
    d.lv = lv; d.hold = 2000;
    const pr = this.basePR * [1, 0.85, 0.72, 0.6][lv];
    this.renderer.setPixelRatio(pr);
    this.composer.setPixelRatio(pr);
    this.resize();
  }

  // (an area newly entered compiles its pictures' programs on the first frames: not counted)
  paceHold(ms = 3000) { if (this.dyn) this.dyn.hold = ms; else this.dyn = { lv: 0, ms: [], busy: [], t: 0, hold: ms, banned: {} }; }

  resize() {
    const w = this.container.clientWidth || window.innerWidth, h = this.container.clientHeight || window.innerHeight;
    this.renderer.setSize(w, h, false);
    this.composer.setSize(w, h);
    this.camera.aspect = w / h;
    // Wide windows see further across, not closer (but a phone held sideways, short as it is,
    // must still see a bow's reach above and below the hero).
    this.camera.fov = THREE.MathUtils.clamp(34 * (16 / 9) / Math.max(1.2, w / h), 31, 40);
    this.camera.updateProjectionMatrix();
    // The hero stands in the middle of the world left above the console's bar, not of the whole
    // window (the console's scale as hud.js lays it; its bar is the lower half of its height).
    const hudS = Math.min(1, w / 1977, h * 0.24 / 237);
    const lift = 0.5 * 0.55 * 237 * hudS;
    this.heroLift = lift * 2 * CAM_DIST * Math.tan(THREE.MathUtils.degToRad(this.camera.fov / 2)) / h / Math.sin(CAM_PITCH);
    this.labels.setView(this.camera, w, h);
    this.w = w; this.h = h;
  }

  // ------------------------------------------------------------ the area
  async setMap(map, heroSprite) {
    this.clearArea();
    const info = map.info;
    this.info = info;
    const look = lookFor(info.look, info.gen);
    this.look = look;
    // (the hero's own model too, so that the area never comes up with a stand-in in the hero's place)
    await Promise.all([Models.ensure(look, map.townProps), preloadMonsters(info.monsters || []), heroSprite ? loadHero(heroSprite) : null,
      // (the broken walls' model, only for an area with ruins)
      (map.townProps || []).some((tp) => tp[2] === 'ruinwall') ? Models.load('ruin_kit') : null,
      // (and a town wall's, of a castle's curtain wall)
      (map.townProps || []).some((tp) => tp[2] === 'stonewall') ? Models.load('dungeon_kit_keep') : null]);
    // The townsfolk of this town and the guards stand as rigged models: load them first.
    if (info.town) {
      const story = this.data.story.acts[(info.act || 1) - 1] || {};
      const want = new Set([GATE_GUARD]);
      for (const role of ['quest', 'vendor', 'smith', 'captain']) { const l = NPC_MODEL[story[role]]; if (l) want.add(l[0]); }
      await Promise.all([...want].map((k) => (STILL_FOLK.has(k) ? Models.load(k)
        : loadHero(k).then((g) => { allyModel(k); return g; }))));
    }
    this.terrain = new Terrain(map, look, this.renderer);
    // (the area's ground, walls and scenery never move: their matrices are made once here, not
    // again every frame for the thousands of pieces a dungeon is laid in)
    this.terrain.group.traverse((o) => { o.updateMatrix(); o.matrixAutoUpdate = false; });
    this.terrain.group.updateMatrixWorld(true);
    this.scene.add(this.terrain.group);
    // Real flames on everything that burns: a looping flame picture over a hot glow.
    this.flames = [];
    // (The standing flame; the big fire picture is a ball, seen from above.)
    const flameDef = this.data.art.fx.flame || this.data.art.fx.fire_big;
    for (const l of this.terrain.lights) {
      if (!l.flame || !flameDef) continue;
      const t = cloneSheet(flameDef.file);
      t.repeat.set(1 / (flameDef.cols || 4), 1 / (flameDef.rows || 4));
      const mat = new THREE.SpriteMaterial({ map: t, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true });
      mat.color.setRGB(1, 0.9, 0.78);
      const sp = new THREE.Sprite(mat);
      const size = 0.3 + l.flame * 0.8;
      sp.scale.set(size, size * 1.4, 1);
      sp.center.set(0.5, 0.08);
      sp.position.set(l.x, l.h, l.y);
      // (drawn after the see-through props: a fire pit sorted after its flame painted over it)
      sp.renderOrder = 2;
      this.scene.add(sp);
      // A warm haze round it.
      const gm = new THREE.SpriteMaterial({ map: cloneSheet('p_glow'), blending: THREE.AdditiveBlending, depthWrite: false, transparent: true,
        opacity: 0.14 });
      gm.color.setHex(0xff7a30);
      const glow = new THREE.Sprite(gm);
      glow.scale.set(size * 2.6, size * 2.6, 1);
      glow.position.set(l.x, l.h + size * 0.45, l.y);
      glow.renderOrder = 2;
      this.scene.add(glow);
      this.flames.push({ sp, mat, glow, gm, def: flameDef, phase: Math.random() * 16 });
    }
    this.map = map;
    // Rain, snow, spores, ash or dust in the air.
    this.weather.set(look.key, this.q, look.kind === 'outdoor');
    // Air and light for this place.
    const mood = MOODS[info.town ? 'town' : look.mood] || MOODS.cave;
    // Haze by distance from the camera: none over the ground round the hero, thickening towards
    // the far edge of the view (everything on screen is about as far from the camera, so a fog by
    // density alone would darken it all alike).
    this.scene.fog = new THREE.Fog(mood.fog, CAM_DIST * 0.95, CAM_DIST * (1.25 + 0.035 / mood.fogD));
    this.fogBase = [this.scene.fog.near, this.scene.fog.far];
    this.scene.background.setHex(mood.fog);
    this.hemi.color.setHex(mood.sky); this.hemi.groundColor.setHex(mood.earth); this.hemi.intensity = mood.amb;
    this.moon.visible = mood.moonI > 0;
    this.moon.color.setHex(mood.moon || 0);
    this.moon.intensity = mood.moonI;
    // (a look may carry its own: the frozen halls are seen by a colder light)
    this.lantern.color.setHex(look.lantern || mood.lantern);
    this.fill.color.setHex(look.lantern || mood.lantern);
    this.lantern.intensity = look.kind === 'outdoor' ? 75 : 99;
    // Fog of war.
    this.fogData = new Uint8Array(map.w * map.h);
    this.fogRaw = new Uint8Array(map.w * map.h);
    this.fogTex.dispose();
    this.fogTex = new THREE.DataTexture(this.fogData, map.w, map.h, THREE.RedFormat);
    this.fogTex.magFilter = THREE.LinearFilter;
    this.fogTex.minFilter = THREE.LinearFilter;
    this.fogTex.needsUpdate = true;
    worldUniforms.uFogTex.value = this.fogTex;
    worldUniforms.uFogSize.value.set(map.w, map.h);
    worldUniforms.uFowWobble.value = look.kind === 'dungeon' ? 0 : 1;
    this.fogW = map.w;
    // Static objects come from the map; their state from each frame.
    for (const o of map.objects) this.objectInfo.set(o.uid, o);
    // Guards at the camp gate.
    this.guards = [];
    for (const tp of map.townProps || []) {
      if (tp[2] !== 'guard') continue;
      const g = allyModel(GATE_GUARD);
      if (!g) continue;
      const rig = new Rig(g);
      // (in the town's colours, a shade darker than a hired sword)
      rig.root.traverse((o) => { if (o.isMesh) o.material.color.multiply(new THREE.Color(0.7, 0.62, 0.56)); });
      rig.root.position.set(tp[0] + 0.5, 0, tp[1] + 0.5);
      rig.root.rotation.y = Math.PI / 2;     // looking out along the road
      rig.play('stance');
      rig.mixer.setTime(Math.random() * 3);
      this.scene.add(rig.root);
      this.guards.push(rig);
    }
    this.camSnap = true;
    await this.warmShaders(info);
  }

  // The shaders of the area and of each kind of creature in it made now, behind the veil: the first
  // of a kind to come into sight stalled the frame while its shaders were made (a good part of a
  // second on a phone). One of each is stood in the scene while they are made, then given back, its
  // materials held for the rest of the area (keep.js). Made as the scene is drawn: into the frame
  // the passes work on, not the screen, or they come out in the wrong colours and are made again.
  async warmShaders(info) {
    const r = this.renderer;
    // (made side by side, off the page's own thread, where the browser can; else at once. Where it
    // cannot tell when they are done, three's waiting would never end: so only where it can, and not
    // for more than a few seconds)
    const side = !!(r.extensions && r.extensions.has('KHR_parallel_shader_compile'));
    const made = [], group = new THREE.Group();
    for (const kind of new Set(info.monsters || [])) {
      const st = monsterModelState(kind);
      if (!st) continue;
      const m = new MonsterModel(kind, st, {}, this.q !== 'low');
      group.add(m.root);
      made.push(m);
    }
    // (and one of each kind of thing standing in the area, a pot, a chest, a shrine: made as it will
    // be when it comes into sight, and let go after, as one out of sight is)
    const things = [], kinds = new Set();
    for (const o of this.objectInfo.values()) {
      if (kinds.has(o.kind) || this.objects.has(o.uid)) continue;
      kinds.add(o.kind);
      try {
        const v = this.objectVisual([o.uid, o.kind, o.x, o.y]);
        group.add(v.root);
        if (v.card) group.add(v.card.pivot);
        things.push([o.uid, v]);
      } catch (e) { /* made when seen */ }
    }
    // (once for each way an area is lit - under the moon or without it, which makes them anew - the
    // bodies of thrown things and the two kinds of thing dropped: the same in every area; the first
    // arrow and the first drop stalled the fight)
    const once = [];
    const lit = 'moon:' + this.moon.visible;
    this.warmedLit = this.warmedLit || new Set();
    if (!this.warmedLit.has(lit)) {
      this.warmedLit.add(lit);
      for (const key of ['arrow', 'bone', 'knife', 'axe', 'hammer', 'ice']) {
        try { const m = new Missile(this.fx, key, 'phys'); group.add(m.root); once.push(m); } catch (e) { /* made when thrown */ }
      }
      // (a champion's ring and an effect's mark on the ground)
      for (const face of [THREE.FrontSide, THREE.DoubleSide]) {
        const mark = new THREE.Mesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2),
          new THREE.MeshBasicMaterial({ map: cloneSheet('p_ring'), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: face }));
        group.add(mark);
        once.push({ dispose: () => { mark.geometry.dispose(); retire(mark.material, true, true); } });
      }
      const icons = Object.keys(this.data.art.icons || {});
      for (const info of [{ kind: 'misc', loot: 'scroll' }, icons.length ? { kind: 'item', base: 'sword', icon: icons[0] } : null]) {
        if (info) try { once.push(new GroundLoot(this.data.art, info, group)); } catch (e) { /* made when dropped */ }
      }
    }
    // (as they are drawn: a figure takes the room's reflections a moment after it is made, and made
    // without them its shaders were made again at first sight)
    await worldEnvReady();
    // (with the whole area's, far corners and all: walking on into a part not yet seen stalled the
    // frame while its scenery's see-through shaders were made; a tenth of a second more to wait)
    const was = r.getRenderTarget();
    let done = null;
    try {
      r.setRenderTarget(this.composer.renderTarget1);
      this.scene.add(group);
      if (side) done = r.compileAsync(this.scene, this.camera);
      else r.compile(this.scene, this.camera);
    } catch (e) { /* the first frames make what is left */ }
    r.setRenderTarget(was);
    if (done) await Promise.race([done.catch(() => {}), new Promise((ok) => setTimeout(ok, 4000))]);
    this.scene.remove(group);
    for (const m of made) m.rig.dispose();
    for (const o of once) o.dispose();
    for (const [uid, v] of things) {
      if (this.objects.get(uid) !== v) continue;
      this.removeVisual(v);
      if (v.card) this.scene.remove(v.card.pivot);
      this.objects.delete(uid);
    }
  }

  // The pictures of the areas left behind are let go from the graphics card: every area's models
  // stay loaded (for the way back), and their pictures stayed on the card with them, some hundreds
  // more with each act walked into. Whatever the scene has not shown in this area or the one before
  // goes; its picture is kept, and goes up again if it is wanted.
  releaseTextures() {
    const seen = this.texSeen || (this.texSeen = new Map());
    const n = this.areaCount = (this.areaCount || 0) + 1;
    this.scene.traverse((o) => {
      if (!o.material) return;
      for (const m of Array.isArray(o.material) ? o.material : [o.material]) {
        for (const k of TEX_KEYS) {
          const t = m[k];
          if (t && t.isTexture && !t.isRenderTargetTexture && t !== this.fogTex) seen.set(t, n);
        }
      }
    });
    for (const [t, at] of seen) if (at < n - 1) { t.dispose(); seen.delete(t); }
  }

  clearArea() {
    for (const f of this.flames || []) {
      this.scene.remove(f.sp); f.mat.map.dispose(); f.mat.dispose();
      if (f.glow) { this.scene.remove(f.glow); f.gm.map.dispose(); f.gm.dispose(); }
    }
    this.flames = [];
    if (this.terrain) { this.scene.remove(this.terrain.group); this.terrain.dispose(); this.terrain = null; }
    for (const g of this.guards || []) { this.scene.remove(g.root); g.dispose(); }
    this.guards = [];
    for (const m of [this.monsters, this.allies, this.objects, this.drops, this.projs, this.effects]) {
      for (const v of m.values()) this.removeVisual(v, m === this.allies);
      m.clear();
    }
    this.monInfo.clear();
    this.dropInfo.clear();
    this.objectInfo = new Map();
    this.fx.clear();
    // (what the area's passing things held compiled and uploaded: see keep.js)
    releaseKept();
  }

  // How fast a thing goes over the ground, from where it is drawn frame to frame (smoothed; a jump
  // across the map is not counted).
  groundSpeed(v, x, y, start) {
    const dt = this.lastDt || 0.016;
    if (v.spd === undefined) v.spd = start;
    if (v.gx !== undefined) {
      const inst = Math.hypot(x - v.gx, y - v.gy) / Math.max(dt, 1e-3);
      if (inst < 25) v.spd += (inst - v.spd) * Math.min(1, dt * 8);
    }
    v.gx = x; v.gy = y;
    return v.spd;
  }

  // (lasting: a companion's, who comes along into the next area, its shaders kept: keep.js)
  removeVisual(v, lasting = false) {
    // (a champion's ring and aura lie in the scene apart from its body: left behind on leaving an
    // area, they glowed on as empty rings on the ground of the next one)
    for (const g of [v.ring, v.aura]) {
      if (!g) continue;
      this.scene.remove(g);
      retire(g.material, true, true); g.geometry.dispose();
    }
    if (v.missile) v.missile.dispose();
    if (v.loot) v.loot.dispose();
    if (v.root) this.scene.remove(v.root);
    // (a figure's own materials and bones: see Rig.dispose)
    if (v.model) v.model.rig.dispose(lasting);
    if (v.rig && v.rig.dispose) v.rig.dispose(lasting);
    if (v.card) v.card.dispose();
    if (v.mats) v.mats.forEach((m) => retire(m));
    if (v.geos) v.geos.forEach((g) => g.dispose());
    if (v.swirl) this.fx.drop(v.swirl);
  }

  applyFog(f) {
    if (!f || !this.fogData) return;
    const [x0, y0, w, h, s] = f;
    const W = this.fogW, H = this.fogData.length / W;
    if (!this.fogRaw || this.fogRaw.length !== this.fogData.length) this.fogRaw = new Uint8Array(this.fogData.length);
    const raw = this.fogRaw;
    let k = 0;
    for (let y = y0; y < y0 + h; y++) {
      for (let x = x0; x < x0 + w; x++) {
        const c = s.charCodeAt(k++);
        raw[y * W + x] = c === 50 ? 255 : (c === 49 ? 92 : 0);
      }
    }
    // Sight stops at a wall's near face, but the camera sees its far side too (the faces turned
    // to the viewer, rock masses a few tiles thick): solid tiles take the best light of the ground
    // within two tiles, as Diablo II shows a wall whole once its foot is seen.
    const tiles = this.terrain && this.terrain.tiles, R = 2;
    const ax = Math.max(0, x0 - R), ay = Math.max(0, y0 - R), bx = Math.min(W - 1, x0 + w - 1 + R), by = Math.min(H - 1, y0 + h - 1 + R);
    for (let y = ay; y <= by; y++) {
      for (let x = ax; x <= bx; x++) {
        const i = y * W + x;
        let v = raw[i];
        if (tiles && (tiles[i] === 0 || tiles[i] === 3)) {
          for (let dy = -R; dy <= R; dy++) {
            const yy = y + dy;
            if (yy < 0 || yy >= H) continue;
            for (let dx = -R; dx <= R; dx++) {
              const xx = x + dx;
              if (xx < 0 || xx >= W) continue;
              const j = yy * W + xx;
              if (tiles[j] !== 0 && tiles[j] !== 3 && raw[j] > v) v = raw[j];
            }
          }
        }
        this.fogData[i] = v;
      }
    }
    this.fogTex.needsUpdate = true;
  }

  // The ground under the hero's feet, for the footsteps: by the area's ground texture.
  footSurface() {
    const g = (this.look && this.look.ground) || '';
    if (/snow/.test(g)) return 'snow';
    if (/cobble|block|slate|granite|tile/.test(g)) return 'stone';
    if (/leaves|forest|forrest|grass/.test(g)) return 'leaves';
    return 'sand';
  }

  // What the air sounds like here, for the ambient sound (see Audio.ambience): rain or wind by the
  // weather, a cave's hum below ground, a fire's crackle by how near the nearest fire is, waves on
  // the coast.
  ambience() {
    const look = this.look;
    if (!look) return {};
    const kinds = (this.weather && this.weather.kinds) || [];
    const has = (k) => kinds.includes(k);
    const out = look.kind === 'outdoor';
    const w = {};
    if (!out) w.cave = 0.6;
    if (has('rain')) w.rain = 0.65; else if (has('drizzle')) w.rain = 0.38;
    if (has('blizzard')) w.wind = 0.75;
    else if (has('snow') || has('voidsnow')) w.wind = out ? 0.42 : 0.15;
    else if (out && (has('ash') || has('spores') || has('motes'))) w.wind = 0.22;
    let fire = 0;
    if (this.terrain) for (const l of this.terrain.lights) {
      if (!(l.flame >= 0.25)) continue;
      const d = Math.hypot(l.x - this.heroPos.x, l.y - this.heroPos.y);
      const reach = 4 + 5 * Math.min(1.6, l.flame);
      if (d < reach) fire = Math.max(fire, Math.min(1, l.flame) * Math.pow(1 - d / reach, 1.4));
    }
    if (fire > 0.02) w.fire = 0.9 * fire;
    if (out && /coast|shore|tidepool|cliffs/.test(look.key)) w.waves = 1;
    return w;
  }

  fogAt(x, y) {
    if (!this.fogData) return 0;
    const xi = Math.floor(x), yi = Math.floor(y);
    if (xi < 0 || yi < 0 || xi >= this.fogW || yi >= this.fogData.length / this.fogW) return 0;
    return this.fogData[yi * this.fogW + xi];
  }

  // ------------------------------------------------------------ helpers
  resolve(ref) {
    if (ref === 'p') return this.heroPos;
    if (ref && ref.uid !== undefined) {
      const m = this.monsters.get(ref.uid) || this.allies.get(ref.uid);
      if (m) return m.pos;
    }
    return null;
  }

  // Interpolated position of a row between the last two frames.
  lerpPos(prevMap, uid, x, y, a) {
    const p = prevMap && prevMap.get(uid);
    if (!p || Math.abs(p[0] - x) > 3 || Math.abs(p[1] - y) > 3) return [x, y];
    return [p[0] + (x - p[0]) * a, p[1] + (y - p[1]) * a];
  }

  // Ground point under a screen pixel.
  groundAt(px, py) {
    const ndc = new THREE.Vector2((px / this.w) * 2 - 1, -(py / this.h) * 2 + 1);
    this.raycaster.setFromCamera(ndc, this.camera);
    const hit = new THREE.Vector3();
    if (!this.raycaster.ray.intersectPlane(this.groundPlane, hit)) return null;
    return { x: hit.x, y: hit.z };
  }

  // ------------------------------------------------------------ a frame
  // snap: the game state (bridge.lua Web.Snap), alpha: how far real time is between the last two
  // steps (for smooth motion), dt: real seconds since the last drawn frame.
  frame(snap, alpha, dt, web) {
    this.clock += dt;
    this.lastDt = dt;
    if (snap !== this.cur) { this.prev = this.cur; this.cur = snap; this.prevPos = this.curPos; this.curPos = this.indexPositions(snap); }
    const p = snap.p;
    const hp = this.lerpPos(this.prevPos, 'p', p.x, p.y, alpha);
    this.heroPos = { x: hp[0], y: hp[1] };
    if (snap.fog) this.applyFog(snap.fog);
    this.updateCamera(dt);
    this.labels.begin();
    this.heroes.update(p, this.heroPos, dt, this.data);
    if (this.blobs) this.blobs.count = 0;
    if (!p.dead) this.blob(this.heroPos.x, this.heroPos.y, 0.42);
    this.updateMonsters(snap, alpha, web);
    this.updateAllies(snap, alpha);
    if (this.blobs) this.blobs.instanceMatrix.needsUpdate = true;
    this.updateObjects(snap);
    this.updateDrops(snap, web);
    this.updateProjectiles(snap, alpha);
    this.updateEffects(snap);
    // Each snapshot's events once (a snapshot is drawn again on frames between steps), after any
    // banner held over from the snapshot that changed the area.
    if (snap !== this.fxSnap) {
      this.fxSnap = snap;
      if (this.heldBanners) { for (const e of this.heldBanners) this.onBanner && this.onBanner(e); this.heldBanners = null; }
      if (snap.fx) for (const e of snap.fx) {
        if (e.type === 'banner') { this.onBanner && this.onBanner(e); continue; }
        this.fx.event(e);
      }
    }
    // (a flake's size in pixels follows the picture's height: drawn as at 720 lines, in a small window
    // the snow fell in white balls)
    this.weather.update(dt, this.heroPos.x + 0.5, this.heroPos.y + 0.5, this.renderer.domElement.height / 720);
    // The lantern hangs at the hero's side; the moon's shadows follow the hero around.
    // Held high (an arch or a wall beside the hero must not burn white under it); brighter to make up.
    // (at 5 m with a steeper falloff the floor is lit as before, but a pillar's top beside the hero
    // gets four times the floor's light, not nine)
    this.lantern.position.set(this.heroPos.x + 0.5, 5.0, this.heroPos.y + 0.5);
    this.lantern.target.position.set(this.heroPos.x + 0.5, 0, this.heroPos.y + 0.5);
    // (lanternK: an area's own share of it, where the ground under it is white)
    this.lantern.intensity = (this.look && this.look.kind === 'outdoor' ? 99 : 116) * ((this.look && this.look.lanternK) || 1) * (0.96 + 0.04 * Math.sin(this.clock * 9));
    this.fill.position.set(this.heroPos.x + 0.5 + 4.2, 3.2, this.heroPos.y + 0.5 + 4.2);
    this.fill.intensity = this.look && this.look.kind === 'outdoor' ? 6 : 12;
    this.placeMoon();
    if (this.terrain) for (const l of this.terrain.lights) {
      if (Math.abs(l.x - this.heroPos.x) < 24 && Math.abs(l.y - this.heroPos.y) < 24 && this.fogAt(l.x, l.y) > 0) {
        const flick = 0.85 + 0.1 * Math.sin(this.clock * 11 + l.x) + 0.05 * Math.sin(this.clock * 23 + l.y);
        // The light above the flame (close over the stones it burned them white).
        this.fx.lights.want(l.x, l.y, l.h + 0.4 + (l.flame || 0) * 0.6, l.color, l.power * flick, l.power > 1 ? 11 : 6);
        // The flame itself: rising embers and a hot core, smoke above a fire.
        if (l.flame && Math.random() < dt * 22 * l.flame) {
          const s = l.flame;
          this.fx.add.spawn(l.x + (Math.random() - 0.5) * 0.35 * s, l.h + 0.05, l.y + (Math.random() - 0.5) * 0.35 * s,
            (Math.random() - 0.5) * 0.3, 0.8 + Math.random() * 1.2, (Math.random() - 0.5) * 0.3, 0.45 + Math.random() * 0.4,
            0.2 * (0.5 + s), 1, 0.45 + Math.random() * 0.25, 0.12, 0.75, -0.6, -0.7);
          if (s >= 1 && Math.random() < 0.6) this.fx.smoke.spawn(l.x, l.h + 0.8, l.y, (Math.random() - 0.5) * 0.2, 0.6, (Math.random() - 0.5) * 0.2,
            2.2, 0.6, 0.12, 0.1, 0.09, 0.35, -0.1, 2.5);
        }
      }
    }
    for (const g of this.guards || []) g.update(dt);
    for (const f of this.flames || []) {
      const fr = Math.floor(this.clock * 18 + f.phase) % (f.def.frames || 16), cols = f.def.cols || 4, rows = f.def.rows || 4;
      f.mat.map.offset.set((fr % cols) / cols, 1 - (Math.floor(fr / cols) + 1) / rows);
      f.sp.visible = this.fogAt(f.sp.position.x, f.sp.position.z) > 0;
      if (f.glow) { f.glow.visible = f.sp.visible; f.gm.opacity = 0.12 + 0.04 * Math.sin(this.clock * 7 + f.phase); }
    }
    this.fx.camForward.copy(this.camForward);
    this.fx.update(dt, this.heroPos);
    worldUniforms.uHero.value.set(this.heroPos.x, 0, this.heroPos.y);
    if (this.terrain && this.terrain.masonry) updateArches(this.terrain.masonry, this.heroPos.x, this.heroPos.y, dt);
    // (the cutaway is off while the story is filmed from afar, and comes back as the camera settles)
    worldUniforms.uCut.value = !this.cine ? 1 : this.cine.closing ? this.cine.back * this.cine.back : 0;
    worldUniforms.uTime.value = this.clock;
    if (snap.shake) this.shake = Math.max(this.shake, snap.shake);
    if (snap.hurt) this.hurt = Math.max(this.hurt, snap.hurt);
    this.hurt = Math.max(0, this.hurt - dt * 2.2);
    // (life under three tenths: the edges beat red at a heart's pace, stronger the less is left, so
    // that a hero near death is felt even with the eyes on the fight and not on the orb)
    // (not in town, where nothing strikes)
    const lf = p.dead || !p.maxLife || (this.info && this.info.town) ? 1 : p.life / p.maxLife;
    this.beat = (this.beat || 0) + dt * (1.1 + (0.3 - Math.min(0.3, lf)) * 3);
    const low = lf < 0.3 ? (0.24 + (0.3 - lf) * 1.2) * (0.5 + 0.5 * Math.pow(Math.max(0, Math.sin(this.beat * Math.PI * 2)), 3)) : 0;
    this.grade.uniforms.uHurt.value = Math.max(this.hurt * 0.6, low);
    this.labels.drawFloats(dt);
    this.labels.end();
    this.composer.render(dt);
  }

  indexPositions(snap) {
    const m = new Map();
    if (!snap) return m;
    m.set('p', [snap.p.x, snap.p.y]);
    for (const r of snap.m) m.set(r[0], [r[1], r[2]]);
    for (const r of snap.a) m.set('a' + r[0], [r[2], r[3]]);
    for (const r of snap.pr) m.set('pr' + r[0], [r[1], r[2]]);
    return m;
  }

  // The story told over the world is filmed: the camera stands back high over the place, off to
  // one side, and drifts slowly in towards the hero while the pages are read, as an act's opening
  // film would; when the story ends it settles back to the play view.
  startCine() {
    if (this.cine && !this.cine.closing) return;
    this.cine = { t: 0, back: 0 };
  }

  endCine() { if (this.cine) this.cine.closing = true; }

  cineShot(dt) {
    const c = this.cine;
    c.t += dt;
    const ease = (k) => k * k * (3 - 2 * k);
    // (along the screen: right is +x -y, up is -x -y in the game's ground)
    const k = ease(Math.min(1, c.t / 40));
    const right = 9 * (1 - k), up = 4.5 * (1 - k);
    let zoom = 1.75 + (1.12 - 1.75) * k;
    let ox = (right - up) / Math.SQRT2, oy = (-right - up) / Math.SQRT2;
    if (c.closing) {
      c.back = Math.min(1, c.back + dt / 1.6);
      const b = ease(c.back);
      zoom += (1 - zoom) * b; ox *= 1 - b; oy *= 1 - b;
      if (c.back >= 1) this.cine = null;
    }
    return { zoom, ox, oy };
  }

  // The moon's shadow picture covers what the camera sees and no more. (It was a square 56 m each
  // way about the hero, most of it off screen: every boulder, shrub and root there was drawn into
  // it each frame, a frame's worst cost outdoors, and the window's far corner was still left out
  // in a squarer window.) A shadow falls where the moon's ray through its caster meets the ground,
  // so the ground in view, and what stands up to 8 m over it, seen from the moon, is all it needs.
  // Its size changes only with the window or the camera's zoom, and it moves in steps of its own
  // texels, so that its edges do not crawl as the hero walks.
  placeMoon() {
    const sc = this.moon.shadow.camera, cam = this.camera;
    const key = `${cam.fov}|${cam.aspect}|${this.camZoom}`;
    if (key !== this.moonKey) {
      this.moonKey = key;
      const axes = new THREE.Matrix4().lookAt(MOON_FROM, new THREE.Vector3(), new THREE.Vector3(0, 1, 0));
      this.moonX = new THREE.Vector3().setFromMatrixColumn(axes, 0);
      this.moonY = new THREE.Vector3().setFromMatrixColumn(axes, 1);
      // (the camera as it stands over a target at the origin, unshaken)
      const fit = new THREE.PerspectiveCamera(cam.fov, cam.aspect, cam.near, cam.far);
      const h = Math.sin(CAM_PITCH) * CAM_DIST * this.camZoom, d = Math.cos(CAM_PITCH) * CAM_DIST * this.camZoom / Math.SQRT2;
      fit.position.set(d, 0.8 + h, d);
      fit.lookAt(0, 0.8, 0);
      fit.updateMatrixWorld();
      const lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
      const v = new THREE.Vector3(), dir = new THREE.Vector3();
      for (const [sx, sy] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
        dir.set(sx, sy, 0.5).unproject(fit).sub(fit.position).normalize();
        for (const y of [0, 8]) {
          v.copy(fit.position).addScaledVector(dir, (y - fit.position.y) / dir.y);
          const a = v.dot(this.moonX), b = v.dot(this.moonY);
          lo[0] = Math.min(lo[0], a); hi[0] = Math.max(hi[0], a);
          lo[1] = Math.min(lo[1], b); hi[1] = Math.max(hi[1], b);
        }
      }
      // (a metre over, for the soft edge's samples)
      sc.left = Math.floor(lo[0] - 1); sc.right = Math.ceil(hi[0] + 1);
      sc.bottom = Math.floor(lo[1] - 1); sc.top = Math.ceil(hi[1] + 1);
      sc.updateProjectionMatrix();
    }
    const c = new THREE.Vector3(this.camTarget.x, 0, this.camTarget.z);
    const tx = (sc.right - sc.left) / this.moon.shadow.mapSize.x, ty = (sc.top - sc.bottom) / this.moon.shadow.mapSize.y;
    const a = c.dot(this.moonX), b = c.dot(this.moonY);
    c.addScaledVector(this.moonX, Math.round(a / tx) * tx - a).addScaledVector(this.moonY, Math.round(b / ty) * ty - b);
    this.moon.target.position.copy(c);
    this.moon.position.copy(c).add(MOON_FROM);
  }

  // The player's own zoom (the mouse wheel, a pinch): from close over the hero's shoulders to a
  // wider look about, kept between visits. It eases there rather than jumping a step at a time.
  get zoomWant() {
    if (this._zoomWant === undefined) {
      let z = 1;
      try { z = Number(localStorage.getItem(ZOOM_KEY)) || 1; } catch (e) { /* storage unavailable */ }
      this._zoomWant = Math.min(ZOOM_MAX, Math.max(ZOOM_MIN, z));
    }
    return this._zoomWant;
  }

  set zoomWant(z) {
    this._zoomWant = Math.min(ZOOM_MAX, Math.max(ZOOM_MIN, z));
    clearTimeout(this.zoomSave);
    this.zoomSave = setTimeout(() => { try { localStorage.setItem(ZOOM_KEY, this._zoomWant.toFixed(3)); } catch (e) { /* none */ } }, 400);
  }

  updateCamera(dt) {
    const shot = this.cine ? this.cineShot(dt) : null;
    if (this.zoomNow === undefined) this.zoomNow = this.zoomWant;
    this.zoomNow += (this.zoomWant - this.zoomNow) * Math.min(1, dt * 9);
    if (Math.abs(this.zoomWant - this.zoomNow) < 0.002) this.zoomNow = this.zoomWant;
    const zoom = (shot ? shot.zoom : 1) * this.zoomNow;
    this.camZoom = zoom;
    // (towards the camera by the console's lift: the hero shows that much higher)
    const lift = (this.heroLift || 0) * zoom / Math.SQRT2;
    // (and aside, by the pixels a window open at one side asks (panels.js): along the screen's
    // right, which on the ground is (1, -1); the hero then shows that far right of the middle)
    const side = shot || !this.h ? 0 : (this.viewShift || 0) * zoom * CAM_DIST * Math.tan(THREE.MathUtils.degToRad(this.camera.fov / 2)) / this.h * Math.SQRT2;
    // The view held on the hero, as in Diablo II: only its offsets (the console's lift, a window's
    // shift) ease. (Eased after the hero too, the view trailed a running hero by six tenths of a
    // metre, and the hero drifted off the middle of the screen each time it ran and stopped.)
    const ox = lift - side + (shot ? shot.ox : 0), oz = lift + side + (shot ? shot.oy : 0);
    if (!this.camOff || this.camSnap || shot) this.camOff = { x: ox, z: oz };
    else {
      const k = Math.min(1, dt * 8);
      this.camOff.x += (ox - this.camOff.x) * k;
      this.camOff.z += (oz - this.camOff.z) * k;
    }
    this.camSnap = false;
    this.camTarget.set(this.heroPos.x + this.camOff.x, 0.8, this.heroPos.y + this.camOff.z);
    if (this.scene.fog && this.fogBase) { this.scene.fog.near = this.fogBase[0] * zoom; this.scene.fog.far = this.fogBase[1] * zoom; }
    const h = Math.sin(CAM_PITCH) * CAM_DIST * zoom, d = Math.cos(CAM_PITCH) * CAM_DIST * zoom / Math.SQRT2;
    const cam = this.camera;
    cam.position.set(this.camTarget.x + d, this.camTarget.y + h, this.camTarget.z + d);
    if (this.shake > 0) {
      const a = this.shake * 0.25;
      cam.position.x += Math.sin(this.clock * 71) * a;
      cam.position.y += Math.cos(this.clock * 53) * a * 0.7;
      this.shake = Math.max(0, this.shake - dt * 3.2);
    }
    cam.lookAt(this.camTarget);
    cam.getWorldDirection(this.camForward);
    worldUniforms.uCamDir.value.set(0.7071, 0.7071);
  }

  // A body's patch of shade at 'low' (r: its radius on the ground).
  blob(x, y, r) {
    const b = this.blobs;
    if (!b || b.count >= BLOBS) return;
    b.setMatrixAt(b.count++, BLOB_M.makeScale(r * 3.4, 1, r * 3.4).setPosition(x, 0.03, y));
  }

  // ------------------------------------------------------------ monsters
  monsterVisual(uid, web) {
    let v = this.monsters.get(uid);
    if (v) return v;
    let info = this.monInfo.get(uid);
    if (!info) {
      info = JSON.parse(web.Monster(uid));
      if (!info) return null;
      this.monInfo.set(uid, info);
    }
    // A 3D model where the kind has one (still loading: drawn once it has come), else a card.
    const st = info.type ? monsterModelState(info.type) : false;
    if (st === null) return null;
    if (st) {
      const model = new MonsterModel(info.type, st, info, this.q !== 'low');
      this.scene.add(model.root);
      v = { root: model.root, model, info, pos: { x: 0, y: 0 } };
    } else {
      const sheet = this.data.art.sprites[info.sprite];
      if (!sheet) return null;
      const card = new SheetCard(sheet, this.data.art.creatureSeq);
      this.scene.add(card.pivot);
      v = { root: card.pivot, card, info, pos: { x: 0, y: 0 } };
    }
    // Champions and leaders stand in a ring of their colour; an aura's holder in its glyph too.
    if (info.rarity > 0) {
      const c = RARITY_RGB[info.rarity];
      v.ring = new THREE.Mesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2),
        new THREE.MeshBasicMaterial({ map: cloneSheet('p_ring'), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
          color: new THREE.Color(c[0] * 0.6, c[1] * 0.6, c[2] * 0.6) }));
      v.ring.scale.setScalar(info.r * 4.4);
      this.scene.add(v.ring);
    }
    if (info.aura && info.auraColor) {
      const c = info.auraColor;
      v.aura = new THREE.Mesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2),
        new THREE.MeshBasicMaterial({ map: cloneSheet('p_rune2'), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, color: new THREE.Color(c[0], c[1], c[2]), opacity: 0.45 }));
      // (a glyph turning under its feet, just outside its ring, as an aura's sign was shown in
      // Diablo II: laid out to the aura's whole reach, 12 m across, its five little circles stood
      // about the field like the rings of creatures that were not there)
      v.aura.scale.setScalar(Math.min(7, Math.max(2.6, info.r * 7.5)));
      this.scene.add(v.aura);
    }
    this.monsters.set(uid, v);
    return v;
  }

  updateMonsters(snap, alpha, web) {
    const seen = new Set();
    const camQ = this.camera.quaternion;
    this.hoverCandidates = [];
    for (const r of snap.m) {
      const [uid, x, y, fx, fy, anim, animT, deadT, life, flags] = r;
      const v = this.monsterVisual(uid, web);
      if (!v) continue;
      seen.add(uid);
      const [ix, iy] = this.lerpPos(this.prevPos, uid, x, y, alpha);
      v.pos.x = ix; v.pos.y = iy;
      const dead = (flags & 1) !== 0, gibbed = (flags & 2) !== 0;
      const visible = this.fogAt(ix, iy) === 255 && !(dead && gibbed);
      v.root.visible = visible;
      if (v.ring) v.ring.visible = visible && !dead;
      if (v.aura) v.aura.visible = visible && !dead && (flags & 128) !== 0;
      if (!visible) continue;
      const info = v.info;
      const e = { anim, animT, deadT, dead };
      let k;
      if (anim === 'attack') k = Math.min(0.999, animT / Math.max(0.2, info.atkTime * 0.7));
      // (its swing drawn so that the blow lands as the game deals it: a melee blow a third of its
      // attack time in, half its swing as drawn; a shot or a spell a little before)
      if (k !== undefined && v.model) k = impactK(v.model.key, k, ATTACK_HIT[info.ai] ?? 0.5);
      if (v.model) {
        v.root.position.set(ix, 0, iy);
        // (the camera looks from +x, +y: a monster that way from the hero has the lantern behind it)
        const hx = ix - this.heroPos.x - 0.5, hy = iy - this.heroPos.y - 0.5;
        const toward = THREE.MathUtils.clamp((hx + hy) / 6, 0, 1);
        const near = 1 - THREE.MathUtils.smoothstep(Math.hypot(hx, hy), 9, 15);
        const lift = dead ? 0 : toward * near;
        // (its run played at the speed it really goes over the ground, slowed or hastened, so its
        // feet do not slide; a creature smaller than a man may run it faster, its legs a blur)
        const spd = this.groundSpeed(v, ix, iy, info.speed || 3.2);
        const gait = anim === 'walk' && v.model.rig.clips.walk ? 'walk' : 'run';
        const rate = v.model.rig.runRate(spd, Math.max(0.5, Math.min(2.2, (info.speed || 3.2) / 3.2)), v.model.height < 1.1 ? 3 : 2.2, gait);
        v.model.update({ anim, k, dead, deadT, flags, fx, fy, lift, rate, hover: uid === this.hoverMon }, this.lastDt || 0.016);
      } else {
        const row = faceRow(fx, fy);
        const frame = animFrame(v.card.A, this.data.art.creatureSeq, e, k);
        v.card.show(row, frame, info.scale, camQ);
        v.root.position.set(ix, 0, iy);
        // Pull the card a little toward the camera so its lower edge does not sink into the ground.
        v.root.position.addScaledVector(this.camForward, -0.35);
        let cr = 1, cg = 1, cb = 1;
        if (info.tint) { cr = info.tint[0]; cg = info.tint[1]; cb = info.tint[2]; }
        if (flags & 16) { cr = Math.min(1.6, cr * 1.5 + 0.2); cg *= 0.85; cb *= 0.8; }
        if (flags & 4) { cr = cr * 0.45 + 0.25; cg = cg * 0.6 + 0.35; cb = Math.min(1.4, cb * 0.8 + 0.6); }
        else if (flags & 8) { cr *= 0.6; cg *= 0.8; }
        const a = dead ? Math.max(0, Math.min(1, (30 - deadT) / 3)) : 1;
        v.card.setColor(cr, cg, cb, a);
      }
      // (the rings dim with the sight's reach, as the ground and the creature on them do: a ring
      // shone on in the dark where its creature was hardly seen)
      const reach = 1 - 0.78 * THREE.MathUtils.smoothstep(Math.hypot(ix - this.heroPos.x, iy - this.heroPos.y), 7, 11.8);
      if (v.ring) { v.ring.position.set(ix, 0.05, iy); v.ring.rotation.y = this.clock * 0.8; v.ring.material.opacity = reach; }
      if (v.aura) { v.aura.position.set(ix, 0.06, iy); v.aura.rotation.y = -this.clock * 0.3; v.aura.material.opacity = 0.8 * reach; }
      if (!dead) this.blob(ix, iy, info.r || 0.4);
      if (!dead) {
        const top = v.model ? v.model.height + 0.3 : (v.card.height || 1.5) + 0.25;
        v.top = top;
        const hovered = this.hoverMon === uid;
        // (as in Diablo II, a creature's life shows at the top of the screen; over it only for a
        // unique or a boss)
        const bar = info.rarity >= 2
          ? { w: info.rarity === 3 ? 90 : 42, frac: life, color: RARITY_COLOR[info.rarity] } : null;
        const name = (info.rarity >= 2 || (hovered && info.rarity > 0))
          ? { kind: info.rarity === 3 ? 'boss' : 'name', text: info.name, color: RARITY_COLOR[info.rarity] } : null;
        if ((bar || name) && uid !== this.topUid) this.labels.plate(ix, iy, top, { bar, name, pri: (hovered ? 4 : 0) + info.rarity });
        this.hoverCandidates.push({ uid, x: ix, y: iy, top, r: info.r, life, info });
      }
    }
    for (const [uid, v] of this.monsters) {
      if (!seen.has(uid)) {
        this.removeVisual(v);
        this.monsters.delete(uid);
      }
    }
  }

  updateAllies(snap, alpha) {
    const seen = new Set();
    const camQ = this.camera.quaternion;
    for (const r of snap.a) {
      const [uid, sprite, x, y, fx, fy, anim, animT, a, hit, hire, life, scale, tint] = r;
      const gltf = allyModel(sprite);
      const key = uid + ':' + sprite + (gltf ? ':3d' : '');
      let v = this.allies.get(key);
      if (!v) {
        if (gltf) {
          // A rigged model; the hireling wears its tint on its armour.
          const rig = new Rig(gltf);
          if (tint) rig.root.traverse((o) => { if (o.isMesh) o.material.color.multiply(new THREE.Color(tint[0], tint[1], tint[2])); });
          rig.root.scale.setScalar(scale || 1);
          this.scene.add(rig.root);
          v = { root: rig.root, rig, pos: { x: 0, y: 0 } };
          const old = this.allies.get(uid + ':' + sprite);
          if (old) { this.removeVisual(old); this.allies.delete(uid + ':' + sprite); }
        } else {
          // (one with a model of its own appears once the model has loaded: the web has no sheets
          // for those)
          const sheet = !/^(pet_|hero_|npc_|mon_|merc_)/.test(sprite) && this.data.art.sprites[sprite];
          if (!sheet) continue;
          const card = new SheetCard(sheet, this.data.art.creatureSeq);
          this.scene.add(card.pivot);
          v = { root: card.pivot, card, pos: { x: 0, y: 0 } };
        }
        this.allies.set(key, v);
      }
      seen.add(key);
      const [ix, iy] = this.lerpPos(this.prevPos, 'a' + uid, x, y, alpha);
      v.pos.x = ix; v.pos.y = iy;
      let top = 1.8;
      if (v.root.visible) this.blob(ix, iy, 0.4);
      if (v.rig) {
        v.root.position.set(ix, 0, iy);
        if (!v.turn) v.turn = { yaw: v.root.rotation.y, vel: 0 };
        v.root.rotation.y = turnToward(v.turn, Math.atan2(fx, fy), Math.min(this.lastDt, 0.1), anim === 'attack' ? 0.06 : 0.09, 13);
        // (the companion's blow lands a quarter second into its swing: see allyStrike in Skills.lua)
        if (anim === 'attack') v.rig.play('attack', impactK(sprite, Math.min(0.999, animT / 0.6), 0.25 / 0.6));
        else if (anim === 'run') v.rig.play('run', undefined, v.rig.runRate ? v.rig.runRate(this.groundSpeed(v, ix, iy, 4.5), 1) : 1);
        else if (anim === 'die' || r[14]) v.rig.play('die', Math.min(1, animT));
        else v.rig.play('stance');
        v.rig.update(this.lastDt);
        v.root.visible = a > 0.05;
        top = 1.9 * (scale || 1);
      } else {
        v.card.show(faceRow(fx, fy), animFrame(v.card.A, this.data.art.creatureSeq, { anim, animT }), scale, camQ);
        v.root.position.set(ix, 0, iy).addScaledVector(this.camForward, -0.35);
        const c = tint || [1, 1, 1];
        v.card.setColor(c[0] * (hit ? 1.3 : 1), c[1], c[2], a);
        top = (v.card.height || 1.6) + 0.25;
      }
      if (hire && life < 0.999) this.labels.plate(ix, iy, top, { bar: { w: 40, frac: life, color: '#3fd84c' }, pri: -1 });
    }
    for (const [k, v] of this.allies) if (!seen.has(k)) { this.removeVisual(v); this.allies.delete(k); }
  }

  // ------------------------------------------------------------ things lying about
  objectVisual(row) {
    const [uid, kind, x, y] = row;
    let v = this.objects.get(uid);
    if (v) return v;
    const info = this.objectInfo.get(uid) || { kind, x, y, name: '' };
    const root = new THREE.Group();
    root.position.set(x, 0, y);
    v = { root, info, kind, mats: [], geos: [] };
    // (a plane or a material made for this one thing goes with it when it goes: left behind, every
    // visit to an area added a few more to the card's memory)
    const own = (mesh) => { v.geos.push(mesh.geometry); v.mats.push(mesh.material); return mesh; };
    const std = (color, opts = {}) => {
      const m = new THREE.MeshStandardMaterial({ color, roughness: 0.85, ...opts });
      patchWorldMaterial(m);
      v.mats.push(m);
      return m;
    };
    const model = (name, sc = 1, rot = 0) => {
      const m = Models.mesh(name, sc);
      if (m) { m.rotation.y = rot; root.add(m); }
      return m;
    };
    const rnd = ((uid * 2654435761) >>> 0) / 4294967295;
    if (kind === 'waygate') {
      // A waypoint of the old roads: a round dais of carved stone, rings of runes cut in it, a
      // well of blue light over it and weathered standing stones about it.
      const dais = model('waystone_dais', 1, rnd * 6.28);
      if (dais) dais.traverse((m) => { if (m.isMesh) { m.castShadow = false; m.receiveShadow = true; } });
      for (let i = 0; i < 5; i++) {
        const a = (i / 5) * Math.PI * 2 + 0.45 + rnd;
        const st = Models.mesh('menhir_marz', 0.42 + 0.12 * (((uid + i) * 7919) % 5) / 5);
        if (!st) continue;
        st.position.set(Math.cos(a) * 2.15, -0.05, Math.sin(a) * 2.15);
        st.rotation.set((i % 2 ? 0.06 : -0.05), a * 2.3, (i % 3 ? 0.05 : -0.04));
        root.add(st);
      }
      // A soft well of light (a hard disc of it burned white on snow).
      const glow = own(new THREE.Mesh(new THREE.PlaneGeometry(3.2, 3.2), new THREE.MeshBasicMaterial({
        map: cloneSheet('p_glow'), color: 0x3f78e0, transparent: true, opacity: 0.5, blending: THREE.AdditiveBlending, depthWrite: false })));
      glow.rotation.x = -Math.PI / 2; glow.position.y = 0.19;
      root.add(glow);
      v.glow = glow;
      v.motes = { color: [0.45, 0.7, 1], rate: 0.6, r: 1.0 };
      v.light = { color: 0x5a8aff, power: 1.1, radius: 9, h: 2.2 };
    } else if (kind === 'portal') {
      const glow = own(new THREE.Mesh(new THREE.PlaneGeometry(2.2, 2.2), new THREE.MeshBasicMaterial({
        map: cloneSheet('p_glow'), color: 0xffb050, transparent: true, opacity: 0.6, blending: THREE.AdditiveBlending, depthWrite: false })));
      glow.rotation.x = -Math.PI / 2; glow.position.y = 0.07;
      root.add(glow);
      v.glow = glow;
      v.motes = { color: [1, 0.7, 0.3], rate: 1.2, r: 0.8, rise: 2.4 };
      // The way home stands open over its spot: a swirl of dim gold (its light held high, so one
      // stepping into it is not burned white).
      // (a little behind the spot, so one standing in it is seen in front of it; its light faint,
      // on snow a stronger one burned the ground about it white)
      v.swirl = this.fx.keep('portal_gold', x - 0.3, y - 0.3, 1.55, 3.1);
      v.light = { color: 0xffa040, power: 0.45, radius: 7, h: 2.2 };
    } else if (kind === 'chest') {
      model('treasure_chest', info.hoard ? 1.45 : (info.quest ? 1.15 : 0.95), rnd * 6.28);
      if (info.quest) v.motes = { color: [1, 0.8, 0.3], rate: 0.25, r: 0.5 };
      // A side dungeon's hoard glows gold until it is opened.
      if (info.hoard) { v.motes = { color: [1, 0.78, 0.3], rate: 0.45, r: 0.8 }; v.light = { color: 0xffc060, power: 0.7, radius: 6, h: 1.4 }; }
    } else if (kind === 'stash') {
      model('treasure_chest', 1.6, 0.6);
    } else if (kind === 'urn') {
      const pick = ['ceramic_pot', 'antique_ceramic_vase_01', 'wicker_basket_01'][Math.floor(rnd * 3)];
      model(pick, 1, rnd * 6.28);
    } else if (kind === 'shrine') {
      model('gothic_statue', 0.9, rnd * 6.28);
      v.motes = { color: [0.75, 0.82, 1], rate: 0.4, r: 0.6, rise: 2.2 };
      v.light = { color: 0xbfd0ff, power: 0.9, radius: 6, h: 2.0 };
    } else if (kind === 'exit') {
      // The way down: a crypt's door (in a cave, a mine's timbered mouth) over the dark; the way up:
      // the same with pale light falling through it. A road off the edge: only a faint light on the
      // ground. (It stands a little back from the spot, facing the camera, so the hero halts before it.)
      if (info.style === 'up' || info.style === 'down') {
        const down = info.style === 'down';
        const cave = this.look && this.look.kind === 'cave';
        const gate = model(cave ? 'mine_gate' : 'crypt_gate', cave ? 0.78 : 0.74, Math.PI / 4)
          || model('stone_arch', 0.52, Math.PI / 4) || model('large_iron_gate', 0.8, Math.PI / 4);
        if (gate) gate.position.set(-0.42, 0, -0.42);
        // (its rocks take the colour of the area's own: grey-blue in the ice caves)
        const rt = this.look && this.look.rockTint;
        if (gate && rt) {
          const tone = new THREE.Color(rt[0], rt[1], rt[2]);
          gate.traverse((o) => {
            if (!o.isMesh) return;
            const m = o.material.clone();
            m.color.multiply(tone);
            m.userData = Object.assign({}, m.userData, { patched: false });
            patchWorldMaterial(m, { cut: true, cutFrom: 1 });
            o.material = m;
            v.mats.push(m);
          });
        }
        const door = own(new THREE.Mesh(new THREE.PlaneGeometry(1.1, 1.7).translate(0, 0.85, 0), new THREE.MeshBasicMaterial({
          map: doorwayTexture(down), transparent: true, depthWrite: false, fog: false,
          blending: down ? THREE.NormalBlending : THREE.AdditiveBlending })));
        patchWorldMaterial(door.material);
        door.rotation.y = Math.PI / 4;
        door.position.set(-0.5, 0, -0.5);
        root.add(door);
        // (lit from before its door, so the face is seen and the roof does not burn white)
        v.light = { color: down ? 0x7a8aa8 : 0xc8d4ff, power: down ? 0.35 : 0.3, radius: 5, h: 1.8, dx: 0.9, dy: 0.9 };
      }
      // A soft pool of pale light on the ground before it (no hard-edged disc). A road off the edge
      // is lit by a real light on the ground's own grain, the glow only a breath under it: alone,
      // the glow lay on the ground as a flat white oval.
      const road = !(info.style === 'up' || info.style === 'down');
      if (road) v.light = { color: 0xa8bce0, power: 0.55, radius: 4.5, h: 1.6 };
      const glow = own(new THREE.Mesh(new THREE.PlaneGeometry(road ? 3.2 : 2.4, road ? 3.2 : 2.4), new THREE.MeshBasicMaterial({
        map: cloneSheet('p_glow'), color: 0x7f93b4, transparent: true, opacity: road ? 0.12 : 0.35, blending: THREE.AdditiveBlending, depthWrite: false })));
      glow.rotation.x = -Math.PI / 2; glow.position.y = 0.05;
      root.add(glow);
    } else if (this.data.townsfolk[kind]) {
      const story = this.data.story && this.data.story.acts[(this.info && this.info.act || 1) - 1];
      const person = (story && story[this.data.townsfolk[kind].key]) || 'maren';
      const look = NPC_MODEL[person];
      const still = look && STILL_FOLK.has(look[0]) && Models.mesh(look[0], 1);
      const g = look && !still && allyModel(look[0]);
      if (still) {
        const rig = new StillFolk(still, look[1] !== undefined ? new THREE.Color(look[1], look[2], look[3]) : null);
        rig.root.rotation.y = Math.random() * Math.PI * 2;
        root.add(rig.root);
        v.rig = rig;
      } else if (g) {
        const rig = new Rig(g);
        if (look[1] !== undefined) rig.root.traverse((o) => {
          if (!o.isMesh) return;
          o.material.color.multiply(new THREE.Color(look[1], look[2], look[3]));
          // (a darkened cloth keeps no mirror-bright sheen)
          if (o.material.specularIntensity !== undefined) o.material.specularIntensity *= Math.max(look[1], look[2], look[3]) ** 2;
        });
        rig.play('stance');
        rig.mixer.setTime(Math.random() * 3);
        rig.root.scale.setScalar(npcScale(look[0], rig.root));
        rig.root.rotation.y = Math.random() * Math.PI * 2;
        root.add(rig.root);
        v.rig = rig;
      } else {
        const card = new SheetCard(this.data.art.npcs, null);
        v.card = card;
        this.scene.add(card.pivot);
      }
      v.npc = true;
    } else if (kind === 'door') {
      // Two leaves hinged at the sides of the doorway; they swing back as it opens.
      const span = info.span || 3, half = span / 2;
      const frame = new THREE.Group();
      if (info.axis === 'y') frame.rotation.y = Math.PI / 2;
      root.add(frame);
      v.leaves = [];
      for (const side of [-1, 1]) {
        const pivot = new THREE.Group();
        pivot.position.set(side * half, 0, 0);
        const leaf = Models.mesh('door_panel', 1);
        if (leaf) {
          const e = Models.size('door_panel');
          // (a leaf swung open stands edge on to the hero's lantern shining through the doorway,
          // and its dark oak went black: its own grain glows a little, as dark gear's does)
          leaf.traverse((o) => {
            const m = o.isMesh && o.material;
            if (!m || m.userData.lift || !m.map || !m.emissive) return;
            m.userData.lift = true;
            m.emissiveMap = m.map;
            m.emissive.setScalar(1.0);
            m.needsUpdate = true;
          });
          leaf.scale.set(half / Math.max(0.3, e.width) * 0.98, 1.2, 1.1);
          leaf.position.set(-side * half / 2, 0, 0);
          pivot.add(leaf);
        }
        frame.add(pivot);
        v.leaves.push({ pivot, side, open: 0 });
      }
    } else if (kind === 'trap') {
      // A stone lion's head in the wall, spitting darts from its mouth.
      const a = Math.atan2(info.dx || 0, info.dy || 1);
      const head = model('lion_head', 0.75, a);
      if (head) head.position.set((info.dx || 0) * 0.55, 1.05, (info.dy || 0) * 0.55);
    } else if (kind === 'herocorpse') {
      // The hero's own body, fallen as it died (the last frame of its death), a little greyed.
      const key = this.heroes.key;
      if (key) {
        loadHero(key).then((g) => {
          if (!g || this.objects.get(uid) !== v) return;
          const rig = new Rig(g);
          v.rig = rig;
          rig.root.traverse((o) => { if (o.isMesh) o.material.color.multiplyScalar(0.7); });
          rig.play('die', 1);
          rig.update(0);
          rig.root.rotation.y = rnd * 6.28;
          root.add(rig.root);
        });
      }
    }
    this.scene.add(root);
    this.objects.set(uid, v);
    return v;
  }

  updateObjects(snap) {
    const seen = new Set();
    const camQ = this.camera.quaternion;
    const story = this.data.story && this.data.story.acts[(this.info && this.info.act || 1) - 1];
    // (a fight on: a living creature within reach of the hero's light)
    const hp = this.heroPos;
    const fight = (this.hoverCandidates || []).some((c) => Math.hypot(c.x - hp.x, c.y - hp.y) < 10);
    for (const row of snap.o) {
      const [uid, kind, x, y, used] = row;
      const v = this.objectVisual(row);
      seen.add(uid);
      const vis = this.fogAt(x, y);
      v.root.visible = vis > 0;
      if (kind === 'urn' && used) v.root.visible = false;
      if (v.leaves) {
        // A door swings open over half a second once it is open.
        for (const l of v.leaves) {
          l.open = Math.min(1, l.open + (used ? this.lastDt * 2.2 : -1));
          if (l.open < 0) l.open = 0;
          const k = 1 - (1 - l.open) * (1 - l.open);
          l.pivot.rotation.y = -l.side * k * Math.PI * 0.55;
        }
      }
      if (v.card) {
        const person = (story && story[this.data.townsfolk[kind].key]) || 'maren';
        const look = NPC_LOOK[person] || NPC_LOOK.maren;
        const A = this.data.art.npcs;
        const idx = (A.index && A.index[look[0]]) || 0;
        const frame = [0, 1, 2, 3, 2, 1][Math.floor(this.clock * 2.2 + x) % 6];
        v.card.show(0, 0, 1, camQ);
        npcFrame(v.card, A, idx, frame);
        v.card.setColor(look[1] ?? 1, look[2] ?? 1, look[3] ?? 1);
        v.card.pivot.position.set(x, 0, y).addScaledVector(this.camForward, -0.35);
        v.card.pivot.visible = vis > 0;
        if (vis > 0) this.labels.plate(x, y, 2.0, { name: { kind: 'oname', text: v.info.name || '', color: '#ffe680' }, pri: -2 });
      }
      if (v.rig && kind !== 'herocorpse') {
        // Townsfolk turn to face a hero who comes near, else look to the fire.
        // (not the hero's own corpse, which lies as it fell)
        const hx = this.heroPos.x - x, hy = this.heroPos.y - y;
        const near = hx * hx + hy * hy < 49;
        const tx = near ? hx : 24 - x, ty = near ? hy : 20 - y;
        const want = Math.atan2(tx, ty);
        let d = want - v.rig.root.rotation.y;
        while (d > Math.PI) d -= Math.PI * 2;
        while (d < -Math.PI) d += Math.PI * 2;
        v.rig.root.rotation.y += d * Math.min(1, this.lastDt * 3);
        v.rig.update(this.lastDt);
        if (vis > 0) this.labels.plate(x, y, 2.15, { name: { kind: 'oname', text: v.info.name || '', color: '#ffe680' }, pri: -2 });
      }
      if (kind === 'npc_quest') this.questMark(v, x, y, used, vis);
      if (v.glow) v.glow.material.opacity = (0.38 + 0.12 * Math.sin(this.clock * 3 + x)) * (kind === 'portal' ? 0.45 : 1);
      if (v.swirl) v.swirl.sprite.visible = vis > 0;
      if (v.light && vis > 0 && !(kind === 'chest' && used)) this.fx.lights.want(x + (v.light.dx || 0), y + (v.light.dy || 0), v.light.h, v.light.color, v.light.power, v.light.radius);
      // Motes of light rising from waygates, portals, shrines and quest chests.
      if (v.motes && vis === 255 && !used && Math.random() < v.motes.rate) {
        const a = Math.random() * Math.PI * 2, d = Math.random() * v.motes.r, c = v.motes.color;
        this.fx.add.spawn(x + Math.cos(a) * d, 0.1, y + Math.sin(a) * d, 0, 0.6 + Math.random() * (v.motes.rise || 1.2), 0,
          1.2 + Math.random(), 0.14, c[0], c[1], c[2], 0.9, -0.2, -0.5);
      }
      // (a chest's name over a fight only where the pointer is on it: always shown, it was laid
      // across the creatures fought in front of it)
      if (vis > 0 && !v.card && (kind === 'waygate' || kind === 'portal' || kind === 'stash' || kind === 'herocorpse'
        || (kind === 'chest' && !used && (!fight || this.hoverObject === uid || this.showAll)) || kind === 'exit')) {
        const near = Math.hypot(x - this.heroPos.x, y - this.heroPos.y) < 10;
        const lh = kind === 'waygate' ? 2.3 : kind === 'portal' ? 2.9 : (kind === 'exit' && (v.info.style === 'up' || v.info.style === 'down') ? 2.6 : 1.3);
        if (kind !== 'exit' || near) this.labels.plate(x, y, lh, { name: { kind: 'oname', text: v.info.name || '', color: kind === 'exit' ? '#b8c8e0' : '#a8d8ff' }, pri: -3 });
      }
    }
    for (const [uid, v] of this.objects) {
      if (!seen.has(uid)) { this.removeVisual(v); if (v.card) this.scene.remove(v.card.pivot); this.objects.delete(uid); }
    }
  }

  // The mark over the quest giver: a "!" with a task to give, a "?" with one done to hand in. It
  // turns slowly and bobs over the head, glows, and gives off a glint and a few sparks.
  questMark(v, x, y, mark, vis) {
    if (!v.qm) {
      const bang = Models.mesh('quest_mark', 1), ask = Models.mesh('quest_done', 1);
      if (!bang || !ask) return;
      const g = new THREE.Group();
      for (const m of [bang, ask]) {
        m.traverse((o) => {
          if (!o.isMesh) return;
          o.castShadow = false;
          o.material = o.material.clone();
          v.mats.push(o.material);
          // (the yellow glows of itself, enough for the bloom to catch it, and deeper, a gold: lit
          // and glowing as it came it burnt out to cream; its dark rim a little)
          if (o.material.emissive) {
            const c = o.material.color, gold = c.r + c.g > 1.5;
            if (gold) c.setRGB(1, 0.66, 0.06);
            o.material.emissive.copy(c).multiplyScalar(gold ? 0.42 : 0.2);
          }
        });
        g.add(m);
      }
      const gm = new THREE.SpriteMaterial({ map: cloneSheet('p_glint2'), transparent: true, depthWrite: false,
        blending: THREE.AdditiveBlending, opacity: 0.7, fog: false });
      gm.color.setRGB(1, 0.78, 0.25);
      v.mats.push(gm);
      const glint = new THREE.Sprite(gm);
      g.add(glint);
      g.scale.setScalar(1.3);
      v.root.add(g);
      v.qm = { g, bang, ask, glint };
    }
    const q = v.qm;
    q.g.visible = !!mark && vis > 0;
    if (!q.g.visible) return;
    q.bang.visible = mark === 1;
    q.ask.visible = mark === 2;
    const t = this.clock;
    // (over the name plate, which stands at 2.15)
    q.g.position.y = 2.5 + Math.sin(t * 2.4) * 0.06;
    q.g.rotation.y = t * 1.3;
    const pulse = 0.5 + 0.5 * Math.sin(t * 5.2);
    q.glint.position.set(0.12, 0.5, 0.12);
    q.glint.scale.setScalar(0.22 + 0.2 * pulse);
    q.glint.material.rotation = t * 0.8;
    q.glint.material.opacity = 0.25 + 0.55 * pulse;
    if (vis === 255) {
      this.fx.lights.want(x, y, 2.9, 0xffd060, 0.22, 2.6);
      if (Math.random() < 0.18) {
        const a = Math.random() * Math.PI * 2, r = 0.12 + Math.random() * 0.18;
        this.fx.add.spawn(x + Math.cos(a) * r, q.g.position.y + 0.1 + Math.random() * 0.7, y + Math.sin(a) * r,
          Math.cos(a) * 0.25, 0.35 + Math.random() * 0.4, Math.sin(a) * 0.25, 0.6 + Math.random() * 0.5, 0.07, 1, 0.85, 0.35, 0.9, -0.1, -0.4);
      }
    }
  }

  updateDrops(snap, web) {
    const seen = new Set();
    for (const [uid, x, y] of snap.d) {
      seen.add(uid);
      let info = this.dropInfo.get(uid);
      if (!info) { info = JSON.parse(web.Drop(uid)); if (!info) continue; this.dropInfo.set(uid, info); }
      let v = this.drops.get(uid);
      if (!v) {
        v = { loot: new GroundLoot(this.data.art, info, this.scene), info };
        this.drops.set(uid, v);
      }
      const vis = this.fogAt(x, y) > 0;
      v.x = x; v.y = y; v.vis = vis;
      v.loot.update(x, y, this.camera.quaternion, this.lastDt || 1 / 60, this.clock, vis);
      // (named once it has landed; plain gear only with Alt held or under the pointer)
      if (vis && v.loot.age > 0.4 && (!info.quiet || this.showAll || uid === this.hoverDrop)) {
        const c = info.color || [1, 1, 1];
        const css = `rgb(${(c[0] * 255) | 0},${(c[1] * 255) | 0},${(c[2] * 255) | 0})`;
        this.labels.tag(x, y, 0.5, info.text, css, uid, info.kind === 'item' ? (info.rarity || 0) : 1);
        if ((info.rarity || 0) >= 3) this.fx.lights.want(x, y, 1.3, new THREE.Color(c[0], c[1], c[2]).getHex(), 0.28 / (v.loot.crowd || 1), 2.2);
      }
    }
    // (a heap of loot: the pools and lights of its pieces added up to a white blot that burnt their
    // pictures out; each shines the less, the more lie about it)
    const lit = [];
    for (const v of this.drops.values()) if (v.vis && (v.loot.pool || v.loot.beam)) lit.push(v);
    for (const v of lit) {
      let n = 0;
      for (const u of lit) if (Math.abs(u.x - v.x) < 1.3 && Math.abs(u.y - v.y) < 1.3) n++;
      v.loot.crowd = Math.sqrt(n);
    }
    for (const [uid, v] of this.drops) if (!seen.has(uid)) { this.removeVisual(v); this.drops.delete(uid); this.dropInfo.delete(uid); }
  }

  updateProjectiles(snap, alpha) {
    const seen = new Set();
    const dt = this.lastDt || 1 / 60;
    for (const r of snap.pr) {
      const [uid, x, y, vx, vy, kind, el] = r;
      seen.add(uid);
      let v = this.projs.get(uid);
      if (!v) {
        v = { missile: new Missile(this.fx, kind, el) };
        this.projs.set(uid, v);
      }
      const [ix, iy] = this.lerpPos(this.prevPos, 'pr' + uid, x, y, alpha);
      v.missile.update(dt, ix, iy, vx, vy, this.fogAt(ix, iy) > 0);
    }
    for (const [uid, v] of this.projs) if (!seen.has(uid)) { this.removeVisual(v); this.projs.delete(uid); }
  }

  updateEffects(snap) {
    const seen = new Set();
    for (const r of snap.e) {
      const [uid, kind, x, y, rad, t, total, left, color, fxKey, el, meteor] = r;
      seen.add(uid);
      let v = this.effects.get(uid);
      const c = color || [1, 0.4, 0.3];
      if (!v) {
        const tex = kind === 'blast' ? 'p_rune' : 'p_rune2';
        const m = new THREE.MeshBasicMaterial({ map: cloneSheet(tex), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
          color: new THREE.Color(c[0], c[1], c[2]) });
        const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), m);
        const root = new THREE.Group();
        root.add(mesh);
        this.scene.add(root);
        v = { root, mesh, mats: [m] };
        this.effects.set(uid, v);
      }
      v.root.position.set(x, 0.05, y);
      v.root.visible = this.fogAt(x, y) > 0;
      if (kind === 'blast') {
        v.mesh.scale.setScalar(rad * 2.1);
        v.mesh.rotation.y = this.clock * 1.5;
        v.mats[0].opacity = 0.55 + 0.25 * Math.sin(this.clock * 18);
      } else {
        v.mesh.scale.setScalar(rad * 2.1);
        v.mesh.rotation.y = -this.clock * 0.6;
        v.mats[0].opacity = Math.min(1, left * 2) * 0.7;
        if (v.root.visible && el && el !== 'phys' && Math.random() < 0.6) {
          const a = Math.random() * Math.PI * 2, d = Math.random() * rad;
          this.fx.add.spawn(x + Math.cos(a) * d, 0.1, y + Math.sin(a) * d, 0, 1 + Math.random() * 1.5, 0, 0.7, 0.3, c[0], c[1], c[2], 0.8, -0.5, -0.4);
        }
        if (v.root.visible) this.fx.lights.want(x, y, 0.8, new THREE.Color(c[0], c[1], c[2]).getHex(), 0.9, rad * 2.5);
      }
    }
    for (const [uid, v] of this.effects) if (!seen.has(uid)) { this.removeVisual(v); this.effects.delete(uid); }
  }

  // ------------------------------------------------------------ what is under the cursor
  pick(px, py, slack = 1) {
    const g = this.groundAt(px, py);
    // (the reach of the pointer as large as the world is drawn: a metre is 41 pixels on a 720-line
    // screen at the camera's own height, half as much again on a 1080-line one and more again
    // zoomed in, where a creature's head was out of a fixed reach and the click walked instead)
    const t = this.camTarget, a = this.labels.project(t.x, t.z, 0), b = this.labels.project(t.x, t.z, 1);
    // (a finger is as wide on a small screen as on a large one: a touch's reach never less than it was)
    slack *= a && b ? Math.min(2.6, Math.max(slack > 1 ? 1 : 0.6, (a[1] - b[1]) / 41)) : 1;
    let best = null, bd = 48 * slack;
    for (const c of this.hoverCandidates || []) {
      const s = this.labels.project(c.x, c.y, c.top * 0.5);
      if (!s) continue;
      const d = Math.hypot(s[0] - px, (s[1] - py) * 0.8);
      if (d < bd) { bd = d; best = c; }
    }
    let obj = null, od = 46 * slack;
    for (const [uid, v] of this.objects) {
      if (v.kind === 'door' || v.kind === 'trap') continue;
      const [x, y] = [v.root.position.x || v.info.x, v.root.position.z || v.info.y];
      if (!v.root.visible && !(v.card && v.card.pivot.visible)) continue;
      const s = this.labels.project(v.info.x ?? x, v.info.y ?? y, v.kind === 'herocorpse' ? 0.25 : 0.8);
      if (!s) continue;
      const d = Math.hypot(s[0] - px, s[1] - py);
      if (d < od) { od = d; obj = uid; }
    }
    // (the hero's own corpse under the pointer comes before whatever stands over it: clicked, the
    // hero struck at a creature on it and never got it back)
    const corpse = obj && this.objects.get(obj).kind === 'herocorpse' && od < 34 * slack ? obj : null;
    // A thing on the ground under the pointer (its picture, not only its name).
    let drop = null, dd = 26 * slack;
    for (const [uid, v] of this.drops) {
      if (!v.vis) continue;
      const s = this.labels.project(v.x, v.y, 0.15);
      if (!s) continue;
      const d = Math.hypot(s[0] - px, s[1] - py);
      if (d < dd) { dd = d; drop = uid; }
    }
    return { ground: g, monster: best, object: obj, drop, corpse };
  }
}


// The townsfolk as 3D: person -> model (assets/models) and tint.
// (The templar's white tabard burned out under the lantern: its captains are laid darker.)
const NPC_MODEL = {
  maren: ['npc_woman'], tobin: ['npc_innkeeper'], bram: ['npc_smith'], sera: ['npc_crossbow'],
  ivar: ['npc_oldwizard'], helga: ['npc_woman', 0.85, 0.9, 1], ulf: ['npc_smith', 1, 0.92, 0.85], bryn: ['npc_crossbow', 0.9, 1, 0.88],
  nell: ['npc_witch'], gurum: ['npc_plague'], mor: ['npc_smith', 0.88, 0.95, 0.85], luka: ['merc_guard', 0.74, 0.8, 0.7],
  oren: ['npc_villager'], tess: ['npc_woman', 1, 0.88, 0.8], kara: ['npc_crossbow', 1, 0.88, 0.8], hagen: ['merc_guard', 0.84, 0.76, 0.68],
  ilsa: ['npc_witch', 0.85, 0.9, 1], doran: ['npc_innkeeper', 0.85, 0.9, 1], vail: ['npc_smith', 0.85, 0.9, 1], jorn: ['merc_guard', 0.72, 0.76, 0.9],
};
// Townsfolk without a skeleton: they stand as models, breathing and shifting their weight. (None
// now: the sculpted townsfolk have one laid in and idle as the others do, each keeping its own pose,
// a hand on a staff, a crossbow at the shoulder; tools/web_models_blender.py, FOLK_SCULPTS.)
// The camp's gate guards: the hired swords' templar, standing with his shield up.
const GATE_GUARD = 'merc_guard';
const STILL_FOLK = new Set([]);
class StillFolk {
  constructor(mesh, tint) {
    this.root = new THREE.Group();
    this.body = mesh;
    this.root.add(mesh);
    // (its own materials: a tint must not darken every copy)
    mesh.traverse((o) => {
      if (o.isMesh) {
        // (a clone keeps the patched flag but not the patch, which is a property of the original)
        const m = o.material.clone();
        m.userData = Object.assign({}, m.userData, { patched: false });
        patchWorldMaterial(m, { cut: true, cutFrom: 1 });
        if (tint) m.color.multiply(tint);
        o.material = m;
      }
    });
    this.t = Math.random() * 20;
    this.base = mesh.scale.clone();
  }
  // (its own materials; the shapes and pictures are the shared model's)
  dispose() { this.body.traverse((o) => { if (o.isMesh) retire(o.material); }); }
  update(dt) {
    this.t += dt;
    const t = this.t, b = this.base;
    // A breath every three seconds or so, and a slow sway from foot to foot.
    const breath = Math.sin(t * 2.1);
    this.body.scale.set(b.x * (1 - 0.004 * breath), b.y * (1 + 0.009 * breath), b.z * (1 + 0.006 * breath));
    this.body.rotation.z = 0.014 * Math.sin(t * 0.62) + 0.004 * Math.sin(t * 1.7);
    this.body.rotation.x = 0.008 * Math.sin(t * 0.47 + 1.3);
  }
}
// A man's height whatever the model was made at (one came out of its conversion seventy metres
// tall): measured once per model, standing in its idle pose.
const npcScales = {};
function npcScale(key, root) {
  if (npcScales[key] === undefined) {
    root.updateMatrixWorld(true);
    const h = new THREE.Box3().setFromObject(root, true).getSize(new THREE.Vector3()).y;
    npcScales[key] = h > 2.4 || h < 1.2 ? 1.78 / Math.max(0.01, h) : 1;
  }
  return npcScales[key];
}
// Who the townsfolk are: person -> sheet model and tint.
const NPC_LOOK = {
  maren: ['woman1'], tobin: ['man2'], ivar: ['man1'], helga: ['woman2'],
  nell: ['woman2', 0.85, 1, 0.85], gurum: ['trader'], oren: ['guild'],
  kara: ['woman1', 1, 0.85, 0.75], ilsa: ['woman2', 0.85, 0.9, 1], doran: ['man1', 0.9, 0.9, 1],
  bram: ['man1', 0.9, 0.85, 0.8], sera: ['woman2', 0.85, 0.9, 1], ulf: ['man2', 1, 0.9, 0.8], bryn: ['woman1', 0.9, 1, 0.85],
  mor: ['man1', 0.85, 1, 0.85], luka: ['guild', 0.85, 0.95, 0.85], tess: ['woman2', 1, 0.9, 0.85], hagen: ['man1', 1, 0.85, 0.8],
  vail: ['man2', 0.85, 0.9, 1], jorn: ['guild', 0.8, 0.85, 1],
};
// Four idle frames per person on the townsfolk sheet.
function npcFrame(card, A, person, frame) {
  const idx = person * 4 + frame;
  const col = idx % A.cols, rw = Math.floor(idx / A.cols);
  card.mat.map.repeat.set(A.sw / A.W, A.sh / A.H);
  card.mat.map.offset.set((col * A.cw + 1) / A.W, 1 - (rw * A.ch + 1 + A.sh) / A.H);
}

// The inside of a doorway: dark falling away into the depths (down), or pale light (up).
const doorways = {};
function doorwayTexture(down) {
  const key = down ? 'down' : 'up';
  if (doorways[key]) return doorways[key];
  const c = document.createElement('canvas');
  c.width = 64; c.height = 128;
  const g = c.getContext('2d');
  const img = g.createImageData(64, 128);
  for (let y = 0; y < 128; y++) for (let x = 0; x < 64; x++) {
    // Rounded at the top as the arch is, soft at the sides.
    const u = (x + 0.5) / 64 * 2 - 1, v = 1 - (y + 0.5) / 128;
    const top = v > 0.7 ? Math.sqrt(Math.max(0, 1 - ((v - 0.7) / 0.3) ** 2)) : 1;
    const side = Math.max(0, Math.min(1, (top - Math.abs(u)) * 6));
    const o = (y * 64 + x) * 4;
    if (down) {
      const a = side * (0.92 - 0.25 * v);
      img.data[o] = 4; img.data[o + 1] = 4; img.data[o + 2] = 8; img.data[o + 3] = a * 255;
    } else {
      const a = side * (0.22 - 0.16 * v) * (0.7 + 0.3 * Math.cos(u * 1.6));
      img.data[o] = 150; img.data[o + 1] = 170; img.data[o + 2] = 210; img.data[o + 3] = a * 255;
    }
  }
  g.putImageData(img, 0, 0);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  doorways[key] = t;
  return t;
}
