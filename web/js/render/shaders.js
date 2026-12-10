// Ashen Abyss (web): shader additions shared by the world's materials.
// - Fog of war: a texture over the map (0 never seen, ~0.35 seen before, 1 in sight) darkens
//   everything drawn on it.
// - Cutaway: walls and trees standing between the camera and the hero fade (blended) about
//   the hero's shape on the screen, so the hero is never lost behind them.
import * as THREE from 'three';

// The picture's quality (?q=, else the menu's choice, else high; medium on a phone or tablet).
export function quality() {
  const q = new URLSearchParams(location.search).get('q');
  if (q) return q;
  const dflt = window.matchMedia && matchMedia('(pointer: coarse)').matches && !matchMedia('(pointer: fine)').matches ? 'medium' : 'high';
  try { return localStorage.getItem('ashen-abyss-quality') || dflt; } catch (e) { return dflt; }
}
// Above low quality the world is drawn multisampled. Whatever the cutaway thins (walls, trees, their
// leaves) is blended (CUT_BLEND), not faded through a screen-door pattern of dots.
export const MSAA = quality() === 'low' ? 0 : 4;

// A phone's browser holds little picture memory: a world's models carry some 150 pictures of
// 1024 x 1024 (near 700 MB once drawn), enough to have the page closed. On a phone or tablet, and
// at low quality, pictures are drawn at most this wide (a quarter of the memory at 512).
const COARSE = !!(window.matchMedia && matchMedia('(pointer: coarse)').matches && !matchMedia('(pointer: fine)').matches);
export const TEX_CAP = Number(new URLSearchParams(location.search).get('tex'))
  || (COARSE ? (quality() === 'high' ? 1024 : 512) : (quality() === 'low' ? 512 : 0));
const capped = new WeakSet();
export function capTexture(t) {
  if (!TEX_CAP || !t || !t.source || capped.has(t.source)) return t;
  const im = t.image;
  if (!im || !im.width || Math.max(im.width, im.height) <= TEX_CAP) return t;
  capped.add(t.source);
  const k = TEX_CAP / Math.max(im.width, im.height);
  const c = document.createElement('canvas');
  c.width = Math.max(1, Math.round(im.width * k)); c.height = Math.max(1, Math.round(im.height * k));
  c.getContext('2d').drawImage(im, 0, 0, c.width, c.height);
  if (im.close) im.close();
  t.image = c;
  t.needsUpdate = true;
  return t;
}
const MAPS = ['map', 'normalMap', 'roughnessMap', 'metalnessMap', 'emissiveMap', 'aoMap', 'alphaMap', 'bumpMap', 'specularMap'];
// Every picture of a loaded model (its materials), held to TEX_CAP.
export function capTextures(root) {
  if (!TEX_CAP || !root) return;
  root.traverse((o) => {
    const mats = o.material ? (Array.isArray(o.material) ? o.material : [o.material]) : [];
    for (const m of mats) for (const k of MAPS) if (m[k]) capTexture(m[k]);
  });
}

// A light's glare on what comes close to it is held to what it gives a little way off (an eighth
// of its reach; for the hero's lantern, the one light reaching past 16, what it gives the hero's
// head): a pale arch or a tree's crown beside the lantern is lit, not burnt white.
THREE.ShaderChunk.lights_pars_begin = THREE.ShaderChunk.lights_pars_begin.replace(
  'float distanceFalloff = 1.0 / max( pow( lightDistance, decayExponent ), 0.01 );',
  `float nearCap = cutoffDistance > 16.0 ? 3.4 : cutoffDistance * 0.13;
\t\tfloat distanceFalloff = 1.0 / max( pow( max( lightDistance, nearCap ), decayExponent ), 0.01 );`);

// The lantern's shadows (the only spot light, the only one of its kind that casts them) keep part
// of its light: a house or a rock beside the hero darkens what lies behind it without cutting out a
// hard-edged patch of cold night (on snow, a blue carpet the shape of the roof), and the hero's own
// shadow is a dark stain, not a hole.
THREE.ShaderChunk.lights_fragment_begin = THREE.ShaderChunk.lights_fragment_begin.replace(
  'directLight.color *= ( directLight.visible && receiveShadow ) ? getShadow( spotShadowMap[ i ]',
  'directLight.color *= ( directLight.visible && receiveShadow ) ? 0.3 + 0.7 * getShadow( spotShadowMap[ i ]');

export const worldUniforms = {
  uFogTex: { value: null },
  uFogSize: { value: new THREE.Vector2(1, 1) },
  uHero: { value: new THREE.Vector3() },
  uCamDir: { value: new THREE.Vector2(0.7071, 0.7071) },
  uCut: { value: 0 },
  uTime: { value: 0 },
  // (1 in caves and the open: the edge of sight wanders instead of running along the tiles)
  uFowWobble: { value: 0 },
};

const VERT_HEAD = `
varying vec3 vFowWorld;
varying vec3 vObjOrg;
varying float vObjSY;
`;
const VERT_BODY = `
  vec4 fowWorld = vec4(transformed, 1.0);
  vec4 objOrg = vec4(0.0, 0.0, 0.0, 1.0);
  #ifdef USE_INSTANCING
    fowWorld = instanceMatrix * fowWorld;
    objOrg = instanceMatrix * objOrg;
  #endif
  fowWorld = modelMatrix * fowWorld;
  vFowWorld = fowWorld.xyz;
  vObjOrg = (modelMatrix * objOrg).xyz;
  // (the copy's own height scale: a heap's small stone is not the size of its tallest boulder)
  #ifdef USE_INSTANCING
    vObjSY = length(instanceMatrix[1].xyz);
  #else
    vObjSY = 1.0;
  #endif
`;
const FRAG_HEAD = `
varying vec3 vFowWorld;
varying vec3 vObjOrg;
varying float vObjSY;
uniform sampler2D uFogTex;
uniform vec2 uFogSize;
uniform vec3 uHero;
uniform vec2 uCamDir;
uniform float uCut;
uniform float uFowWobble;
float fowSample(vec2 p) {
  // Sight is kept per tile: where a ridge of boulders thins in front of the hero, the dark past it
  // showed the tiles' straight rows as a ruled black wedge. In caves and the open the edge is
  // pushed about by a slow ripple, so it runs as ragged as the rock (rooms keep their straight one).
  vec2 q = p * 0.83;
  p += uFowWobble * 0.5 * vec2(sin(q.y * 1.9 + sin(q.x * 0.7) * 2.1), sin(q.x * 1.7 + sin(q.y * 0.9) * 1.9));
  vec2 uv = (p + vec2(0.0)) / uFogSize;
  if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return 0.0;
  return texture2D(uFogTex, uv).r;
}
float bayer4(vec2 p) {
  vec2 q = mod(floor(p), 4.0);
  float i = q.x + q.y * 4.0;
  // 4x4 ordered dither thresholds
  float m[16];
  m[0]=0.0; m[1]=8.0; m[2]=2.0; m[3]=10.0; m[4]=12.0; m[5]=4.0; m[6]=14.0; m[7]=6.0;
  m[8]=3.0; m[9]=11.0; m[10]=1.0; m[11]=9.0; m[12]=15.0; m[13]=7.0; m[14]=13.0; m[15]=5.0;
  for (int k = 0; k < 16; k++) { if (float(k) == i) return (m[k] + 0.5) / 16.0; }
  return 0.5;
}
`;

// Adds fog of war (and, with cut = true, the cutaway) to a built-in material.
// glow: a face that turns away from every light (a near wall's outer face, seen from behind the
// hero) is lit by its own picture near the hero, as the light radius lights all about it, fading
// out at that many tiles.
// cutFrom: the cutaway's hole about the hero takes only what stands higher than that above the
// hero's feet (a model's: a barrel or a chest at the hero's feet hides nothing but the feet, and
// whatever stands a stride or more in front rises over the hero higher than that).
// whole: masonry (a wall's blocks, its courses, a pillar): it fades as a whole, from its foot up,
// where it stands in front of the hero; cut only above the hero's knees, a pillar in front kept its
// foot and its crown ran out at the hero's feet, as if the hero stood on top of it.
// wholeH: the thing's height at its own size (each copy's scale times it), for a prop: it fades whole
// only where its top reaches the hero's feet on the screen (a rock four strides nearer the camera
// hides nothing of the hero; a heap's small stones went glassy with the height of its tallest).
export function patchWorldMaterial(mat, { cut = false, fow = true, glow = 0, cutFrom = 0, whole = false, wholeH = 0 } = {}) {
  if (mat.userData.patched) return mat;
  mat.userData.patched = true;
  // (a copy of a patched material keeps its flags but not its defines: it is marked again)
  if (cut && (mat.userData.cutBlend || !mat.transparent)) {
    // (drawn among the see-through things, after the hero and the ground it uncovers; leaves cut
    // out of a picture keep their edges smooth by the same blending, not by a pattern of dots)
    mat.transparent = true;
    mat.userData.cutBlend = true;
    mat.defines = Object.assign({}, mat.defines, mat.alphaTest > 0 ? { CUT_BLEND: '', CUT_LEAF: '' } : { CUT_BLEND: '' });
  }
  if (cut && whole) mat.defines = Object.assign({}, mat.defines, { CUT_WHOLE: '' });
  if (cut && whole && wholeH) mat.defines = Object.assign({}, mat.defines, { CUT_H: wholeH.toFixed(2) });
  const prev = mat.onBeforeCompile;
  mat.onBeforeCompile = (shader, renderer) => {
    if (prev) prev(shader, renderer);
    Object.assign(shader.uniforms, worldUniforms);
    shader.vertexShader = VERT_HEAD + shader.vertexShader.replace('#include <project_vertex>', '#include <project_vertex>\n' + VERT_BODY);
    let frag = FRAG_HEAD + shader.fragmentShader;
    if (glow) {
      frag = frag.replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
  totalEmissiveRadiance *= smoothstep(${glow.toFixed(2)}, 1.5, length(vFowWorld.xz - uHero.xz));`);
    }
    if (cut) {
      // A leaf's edge: as alpha to coverage takes it (a pixel wide), but blended.
      // Far off, the picture's smaller copies average thin blades and needles into faint alpha that
      // the cut then drops (grass vanished): the alpha is raised with the copy's level to keep them.
      frag = frag.replace('#include <alphatest_fragment>', `#ifdef CUT_LEAF
  #ifdef USE_MAP
  {
    vec2 texel = vMapUv * vec2(textureSize(map, 0));
    vec2 ddx = dFdx(texel), ddy = dFdy(texel);
    float lod = max(0.0, 0.5 * log2(max(dot(ddx, ddx), dot(ddy, ddy))));
    diffuseColor.a *= 1.0 + lod * 0.25;
  }
  #endif
  diffuseColor.a = smoothstep( alphaTest, alphaTest + fwidth( diffuseColor.a ), diffuseColor.a );
  if ( diffuseColor.a == 0.0 ) discard;
  #else
  #include <alphatest_fragment>
  #endif`);
      frag = frag.replace('#include <clipping_planes_fragment>', `#include <clipping_planes_fragment>
  float cutA = 1.0;
  {
    vec2 rel = vFowWorld.xz - uHero.xz;
    float ahead = dot(rel, uCamDir);
    float side = length(rel - ahead * uCamDir);
    // Where the point lands on the screen beside the hero (the camera looks down at 42 degrees):
    // across, and up from the hero's feet. Only what stands in front and over the hero's shape,
    // a soft oval about it, thins out; things beside the hero stay whole.
    float up = (vFowWorld.y - uHero.y) * 0.743 - ahead * 0.669;
    // (the oval ends just under the feet: what shows below them on the screen hides nothing of the
    // hero, and a mushroom's cap there was wiped off its stem, its shadow left on the ground)
    float d = length(vec2(side, (up - 0.7) * (up < 0.7 ? 2.0 : 0.85)));
    float near = smoothstep(2.15, 1.65, d) * smoothstep(0.2, 0.6, ahead);
    ${cutFrom ? `near *= smoothstep(${(cutFrom - 0.3).toFixed(2)}, ${(cutFrom + 0.3).toFixed(2)}, vFowWorld.y - uHero.y);` : ''}
    // A tree or a stretch of wall that stands in front of the hero, near the line of sight, fades
    // as a whole where it rises over the hero's ground on the screen (as Diablo's walls turn to
    // glass), so the fight about the hero is seen through it, not only the hero through a hole.
    // (by the thing's own foot, so a whole crown fades together; meshes merged at the origin skip it)
    // Only what stands higher than a chest does: a chest, a barrel or a rock beside the hero hides
    // nothing, and fading it only speckles it.
    vec2 relO = vObjOrg.xz - uHero.xz;
    float aheadO = dot(relO, uCamDir);
    float sideO = length(relO - aheadO * uCamDir);
    #ifdef CUT_WHOLE
    float fade = smoothstep(2.6, 1.8, sideO) * smoothstep(0.35, 1.0, aheadO) * smoothstep(7.0, 5.0, aheadO)
      * step(0.01, dot(vObjOrg, vObjOrg));
    #ifdef CUT_H
    fade *= smoothstep(-0.55, -0.15, CUT_H * vObjSY * 0.743 - aheadO * 0.669);
    #endif
    #else
    float fade = smoothstep(3.1, 2.3, sideO) * smoothstep(0.35, 1.0, aheadO) * smoothstep(9.0, 7.0, aheadO)
      * smoothstep(-0.4, 0.5, up) * step(0.01, dot(vObjOrg, vObjOrg))
      * smoothstep(1.0, 1.6, vFowWorld.y - uHero.y);
    #endif
    // (foliage further: a grove's crowns stand two or three deep in front of the hero, and each
    // faded only so far, together they would still hide the fight)
    // (and a whole thing as far: a heap of boulders three deep, or a wall's block behind its
    // masonry, each faded only so far, stood together nearly solid again)
    #if defined( CUT_LEAF ) || defined( CUT_WHOLE )
    near = max(near, fade * 0.8);
    #else
    near = max(near, fade * 0.62);
    #endif
    #if defined(ALPHA_TO_COVERAGE) || defined(CUT_BLEND)
    cutA = 1.0 - near * uCut;
    if (cutA < 0.04) discard;
    #else
    if (near * uCut > bayer4(gl_FragCoord.xy) * 0.92 + 0.04) discard;
    #endif
  }`);
      frag = frag.replace('#include <dithering_fragment>', `#include <dithering_fragment>
  #if defined(ALPHA_TO_COVERAGE) || defined(CUT_BLEND)
  gl_FragColor.a *= cutA;
  #endif`);
    }
    if (fow) {
      frag = frag.replace('#include <dithering_fragment>', `#include <dithering_fragment>
  {
    float f = fowSample(vFowWorld.xz);
    // Sight fades softly toward its reach, as a lantern's light does: the tiles' own edge of
    // sight (a polygon a tile wide) read as straight cut lines across the open ground.
    float far = smoothstep(7.5, 11.8, length(vFowWorld.xz - uHero.xz));
    f = mix(f, min(f, 0.36), far);
    gl_FragColor.rgb *= f;
  }`);
    }
    shader.fragmentShader = frag;
  };
  mat.customProgramCacheKey = () => (cut ? 'cut' : '') + (whole ? 'w' + wholeH : '') + (cutFrom ? 'f' + cutFrom : '') + (fow ? 'fow' : '') + (glow ? 'g' + glow : '') + (prev ? prev.toString() : '');
  return mat;
}
