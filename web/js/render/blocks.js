// Ashen Abyss (web): instanced things laid out in blocks of the area.
// three.js leaves an instanced mesh out of a view only as a whole: one kind of tree, wall or rock
// spread over the whole area was drawn everywhere whenever any of it was on screen, several times
// what the screen shows, and again for the lantern's shadow. Split into blocks of the area, what is
// off screen is left out. (The view takes in some 35 units across: in blocks of 8 what is drawn
// comes to about twice what is in view, in about as many draw calls as one mesh per kind.)
export const BLOCK = 8;

// The indices of a list's items, block by block (at: item -> [x, z] in world units).
export function inBlocks(list, at) {
  const m = new Map();
  list.forEach((it, i) => {
    const [x, z] = at(it);
    const k = Math.floor(x / BLOCK) * 4096 + Math.floor(z / BLOCK);
    if (!m.has(k)) m.set(k, []);
    m.get(k).push(i);
  });
  return [...m.values()];
}
