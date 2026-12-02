// Ashen Abyss (web): shader additions shared by the world's materials.
// - Fog of war: a texture over the map (0 never seen, ~0.35 seen before, 1 in sight) darkens
//   everything drawn on it.
// - Cutaway: walls and trees standing between the camera and the hero thin out (dithered) about
//   the hero's shape on the screen, so the hero is never lost behind them.
import * as THREE from 'three';

export const worldUniforms = {
  uFogTex: { value: null },
  uFogSize: { value: new THREE.Vector2(1, 1) },
  uHero: { value: new THREE.Vector3() },
  uCamDir: { value: new THREE.Vector2(0.7071, 0.7071) },
  uCut: { value: 0 },
  uTime: { value: 0 },
};

const VERT_HEAD = `
varying vec3 vFowWorld;
`;
const VERT_BODY = `
  vec4 fowWorld = vec4(transformed, 1.0);
  #ifdef USE_INSTANCING
    fowWorld = instanceMatrix * fowWorld;
  #endif
  fowWorld = modelMatrix * fowWorld;
  vFowWorld = fowWorld.xyz;
`;
const FRAG_HEAD = `
varying vec3 vFowWorld;
uniform sampler2D uFogTex;
uniform vec2 uFogSize;
uniform vec3 uHero;
uniform vec2 uCamDir;
uniform float uCut;
float fowSample(vec2 p) {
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
export function patchWorldMaterial(mat, { cut = false, fow = true } = {}) {
  if (mat.userData.patched) return mat;
  mat.userData.patched = true;
  const prev = mat.onBeforeCompile;
  mat.onBeforeCompile = (shader, renderer) => {
    if (prev) prev(shader, renderer);
    Object.assign(shader.uniforms, worldUniforms);
    shader.vertexShader = VERT_HEAD + shader.vertexShader.replace('#include <project_vertex>', '#include <project_vertex>\n' + VERT_BODY);
    let frag = FRAG_HEAD + shader.fragmentShader;
    if (cut) {
      frag = frag.replace('#include <clipping_planes_fragment>', `#include <clipping_planes_fragment>
  {
    vec2 rel = vFowWorld.xz - uHero.xz;
    float ahead = dot(rel, uCamDir);
    float side = length(rel - ahead * uCamDir);
    // Where the point lands on the screen beside the hero (the camera looks down at 42 degrees):
    // across, and up from the hero's feet. Only what stands in front and over the hero's shape,
    // a soft oval about it, thins out; things beside the hero stay whole.
    float up = (vFowWorld.y - uHero.y) * 0.743 - ahead * 0.669;
    float d = length(vec2(side, (up - 0.7) * 0.85));
    float near = smoothstep(2.3, 1.2, d) * smoothstep(0.2, 1.0, ahead);
    if (near * uCut > bayer4(gl_FragCoord.xy) * 0.92 + 0.04) discard;
  }`);
    }
    if (fow) {
      frag = frag.replace('#include <dithering_fragment>', `#include <dithering_fragment>
  {
    float f = fowSample(vFowWorld.xz);
    gl_FragColor.rgb *= f;
  }`);
    }
    shader.fragmentShader = frag;
  };
  mat.customProgramCacheKey = () => (cut ? 'cut' : '') + (fow ? 'fow' : '') + (prev ? 'p' : '');
  return mat;
}
