// Ashen Abyss (web): a hero's portrait, taken from its own model. The class's hero is stood in its
// idle pose, lit as on the new-hero window, and its head and shoulders are drawn once into a small
// picture; the hero list shows it in each hero's slot, as Diablo II shows the character itself.
import * as THREE from 'three';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { loadHero, standInStance, characterEnv, mirrorEnv, tameMaterial } from '../render/heroes.js';

const cache = new Map();
let stage = null, queue = Promise.resolve();

function setup() {
  const canvas = document.createElement('canvas');
  const renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true, preserveDrawingBuffer: true });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.25;
  const scene = new THREE.Scene();
  scene.add(new THREE.HemisphereLight(0x8a96b8, 0x1a120a, 0.8));
  const key = new THREE.DirectionalLight(0xffc890, 2.4);
  key.position.set(-2.5, 3.5, 6);
  scene.add(key);
  const rim = new THREE.DirectionalLight(0x7f9cff, 1.4);
  rim.position.set(3, 3, -5);
  scene.add(rim);
  const camera = new THREE.PerspectiveCamera(20, 1, 0.05, 50);
  return { renderer, scene, camera };
}

// The head bone of a rigged hero (its name holds "head"), or null.
function headOf(root) {
  let head = null;
  root.traverse((o) => { if (!head && o.isBone && /head/i.test(o.name) && !/end|top|nub/i.test(o.name)) head = o; });
  return head;
}

async function take(sprite, px) {
  const gltf = await loadHero(sprite);
  if (!gltf) return null;
  stage = stage || setup();
  const { renderer, scene, camera } = stage;
  const root = SkeletonUtils.clone(gltf.scene);
  root.traverse((o) => {
    if (!o.isMesh) return;
    o.frustumCulled = false;
    o.material = o.material.clone();
    if (o.material.roughness !== undefined) o.material.roughness = Math.max(o.material.roughness, 0.5);
    tameMaterial(o.material);
  });
  standInStance(root, gltf.animations);
  const stance = gltf.animations.find((c) => c.name === 'stance');
  let mixer = null;
  if (stance) { mixer = new THREE.AnimationMixer(root); mixer.clipAction(stance).play(); mixer.setTime(0.2); }
  scene.add(root);
  root.updateMatrixWorld(true);
  const env = await characterEnv(renderer);
  mirrorEnv(root, env);
  const box = new THREE.Box3().setFromObject(root, true);
  const H = Math.max(0.5, box.max.y - box.min.y);
  const head = headOf(root);
  const hp = head ? head.getWorldPosition(new THREE.Vector3()) : new THREE.Vector3((box.min.x + box.max.x) / 2, box.max.y - 0.08 * H, (box.min.z + box.max.z) / 2);
  // Head and shoulders: the view's middle at the head bone, a sixth of the height either way (set a
  // little under it, a helm's crest and a hood's peak were cut off by the picture's top edge).
  const at = new THREE.Vector3(hp.x, hp.y + 0.005 * H, hp.z);
  const half = 0.175 * H, dist = half / Math.tan(THREE.MathUtils.degToRad(camera.fov / 2));
  const yaw = THREE.MathUtils.degToRad(-14);
  camera.position.set(at.x + Math.sin(yaw) * dist, at.y + 0.02 * H, at.z + Math.cos(yaw) * dist);
  camera.lookAt(at);
  camera.near = dist * 0.3; camera.far = dist * 3;
  camera.updateProjectionMatrix();
  renderer.setSize(px, px, false);
  renderer.setClearColor(0x000000, 0);
  renderer.render(scene, camera);
  const url = renderer.domElement.toDataURL('image/png');
  scene.remove(root);
  if (mixer) mixer.stopAllAction();
  root.traverse((o) => { if (o.isMesh) o.material.dispose(); });
  return url;
}

// A promise of the portrait (a data URL) of the class whose model is `sprite`, `px` pixels square;
// null if the model will not load. Taken one at a time, and kept.
export function heroPortrait(sprite, px = 128) {
  const k = sprite + '@' + px;
  if (!cache.has(k)) {
    const pr = queue.then(() => take(sprite, px)).catch(() => null);
    queue = pr;
    cache.set(k, pr);
  }
  return cache.get(k);
}

// Shows in `el` (a picture box) the portrait taken from the model `sprite`, once taken; what it
// showed till then (a painted icon) stays meanwhile, and stays if the model will not load.
export function portraitInto(el, sprite, px = 96) {
  if (!el || !sprite || el._portrait === sprite) return;
  el._portrait = sprite;
  heroPortrait(sprite, px).then((url) => {
    if (!url || el._portrait !== sprite) return;
    Object.assign(el.style, { backgroundImage: `url(${url})`, backgroundSize: 'cover', backgroundPosition: 'center', backgroundRepeat: 'no-repeat' });
  });
}
