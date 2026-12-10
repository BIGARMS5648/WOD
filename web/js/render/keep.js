// Ashen Abyss (web): what a passing thing's material leaves compiled and uploaded for the next one.
//
// A blow's spark, an arrow's trail, a drop's glint, a slain creature's body: each has materials of
// its own, given back when it goes. The renderer forgets a shader once no material uses it any more,
// and a picture once no copy of it is drawn, so the next arrow after the last one had landed, the
// next of a kind after the last had died, compiled its shader and sent its picture to the card anew -
// a stall of a frame or more each time on a phone. Here the last such material of each shader and
// picture is held back instead of given back, so that the next one finds both ready. A creature's
// are given back with the area (a new one brings its own creatures); an effect's, a drop's and a
// missile's are kept while the game runs (a handful, the same in every area).

let props = null;            // the renderer's own record of each material (the shader it drew with)
const kept = new Map();      // shader and picture -> the material held for them

export function keepFor(renderer) { props = renderer.properties; }

// Gives back a passing thing's material - or holds it, if it is the first of its shader and picture
// to go. own: its picture (map) is its own copy, given back with it. lasting: held past the area too
// (an effect's, a drop's, a missile's: every area has them, from a few pictures, and the first spark
// or arrow of each new area stalled again; a creature's body is its area's own)
export function retire(m, own = false, lasting = false) {
  if (!m) return;
  const rec = props && props.get(m);
  const prog = rec && rec.currentProgram;
  if (prog) {
    const key = prog.id + ':' + (m.map && m.map.source ? m.map.source.uuid : '');
    if (!kept.has(key)) { kept.set(key, { m, own, lasting }); return; }
  }
  if (own && m.map) m.map.dispose();
  m.dispose();
}

// Gives back all held for the area alone.
export function releaseKept() {
  for (const [key, { m, own, lasting }] of kept) {
    if (lasting) continue;
    if (own && m.map) m.map.dispose();
    m.dispose();
    kept.delete(key);
  }
}
