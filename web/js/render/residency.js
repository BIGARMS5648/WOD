// Ashen Abyss (web): which loaded models and pictures stay in memory.
// Every model, rigged figure and ground picture, once loaded, used to be kept for the whole
// session: a hero who walked every area of the five acts carried some 2-3 GB of decoded pictures,
// and the page ran out of memory and died on the way into the last one. Each loaded thing is
// registered here with what it weighs and how to let it go; whatever an area asks for is marked as
// used in it; and once an area is entered (and its stragglers have had a moment to ask), what no
// recent area used is let go, the longest unused first, until what is idle fits a budget. Anything
// let go is simply loaded again when it is next wanted.

import { quality } from './shaders.js';

let area = 0;
const entries = new Map();          // key -> { bytes, used, free }

// What may stay loaded though no recent area used it (bytes on the card): the way back to the town
// or to the last area is not loaded afresh, and a phone or a weaker machine keeps less.
const COARSE = !!(window.matchMedia && matchMedia('(pointer: coarse)').matches && !matchMedia('(pointer: fine)').matches);
export const IDLE_BUDGET = (COARSE ? 128 : ({ high: 512, medium: 384 }[quality()] || 192)) * 1e6;

// The weight of a picture once on the card (with its smaller copies).
export function pictureBytes(t) {
  const im = t && t.image;
  if (!im || !im.width) return 0;
  return im.width * im.height * 4 * (t.generateMipmaps === false ? 1 : 1.33);
}

// Every picture of a loaded scene (or of a list of materials), counted once.
export function sceneBytes(root) {
  const seen = new Set();
  let n = 0;
  const mat = (m) => {
    for (const k of ['map', 'normalMap', 'roughnessMap', 'metalnessMap', 'emissiveMap', 'aoMap', 'alphaMap', 'bumpMap', 'specularMap']) {
      const t = m[k];
      if (t && !seen.has(t)) { seen.add(t); n += pictureBytes(t); }
    }
  };
  root.traverse((o) => { if (o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach(mat); });
  return n;
}

// Gives back what a loaded scene holds on the card: its shapes, materials and pictures.
export function freeScene(root) {
  const done = new Set();
  root.traverse((o) => {
    if (o.geometry && !done.has(o.geometry)) { done.add(o.geometry); o.geometry.dispose(); }
    for (const m of o.material ? (Array.isArray(o.material) ? o.material : [o.material]) : []) {
      if (done.has(m)) continue;
      done.add(m);
      for (const v of Object.values(m)) if (v && v.isTexture && !done.has(v)) { done.add(v); v.dispose(); }
      m.dispose();
    }
  });
}

export function track(key, bytes, free) { entries.set(key, { bytes, used: area, free }); }
export function touch(key) { const e = entries.get(key); if (e) e.used = area; }
export function weigh(key, bytes) { const e = entries.get(key); if (e) e.bytes = bytes; }

// A new area is being entered: what it asks for from now on is marked as its own.
export function nextArea() { area++; }

// Lets go of what no recent area used, the longest unused first, until what is left idle weighs
// no more than the budget (in bytes).
export function trim(budget = IDLE_BUDGET) {
  const idle = [...entries].filter(([, e]) => e.used < area).sort((a, b) => a[1].used - b[1].used);
  let total = idle.reduce((s, [, e]) => s + e.bytes, 0);
  let freed = 0;
  for (const [key, e] of idle) {
    if (total <= budget) break;
    entries.delete(key);
    try { e.free(); } catch (err) { /* (a thing half gone is gone all the same) */ }
    total -= e.bytes;
    freed += e.bytes;
  }
  return freed;
}

// What is kept, for the tests: keys, weights and the area each was last used in.
export function residents() {
  return { area, list: [...entries].map(([k, e]) => [k, Math.round(e.bytes / 1e6), e.used]) };
}
