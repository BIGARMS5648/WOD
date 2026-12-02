// Ashen Abyss (web): text over the world (names, drop labels, life bars, damage, speech), as HTML
// so Korean text stays sharp at any size. Elements are pooled and moved each frame.
import * as THREE from 'three';

const v = new THREE.Vector3();

export class Labels {
  constructor(root) {
    this.root = root;
    this.pools = {};
    this.used = {};
    this.floats = [];
    this.camera = null;
    this.w = 1; this.h = 1;
  }

  setView(camera, w, h) { this.camera = camera; this.w = w; this.h = h; }

  // World point (game x, y and height) to screen pixels, or null behind the camera / off screen.
  project(x, y, z) {
    v.set(x, z, y).project(this.camera);
    if (v.z > 1 || v.z < -1) return null;
    const sx = (v.x * 0.5 + 0.5) * this.w, sy = (-v.y * 0.5 + 0.5) * this.h;
    if (sx < -200 || sy < -100 || sx > this.w + 200 || sy > this.h + 100) return null;
    return [sx, sy];
  }

  begin() { for (const k in this.used) this.used[k] = 0; }

  el(kind) {
    const pool = this.pools[kind] || (this.pools[kind] = []);
    const n = this.used[kind] || 0;
    this.used[kind] = n + 1;
    let e = pool[n];
    if (!e) {
      e = document.createElement('div');
      e.className = kind === 'bar' ? 'bar' : 'lbl ' + kind;
      if (kind === 'bar') e.appendChild(document.createElement('i'));
      this.root.appendChild(e);
      pool.push(e);
      e._text = null;
    }
    e.style.display = '';
    return e;
  }

  end() {
    for (const kind in this.pools) {
      const pool = this.pools[kind], n = this.used[kind] || 0;
      for (let i = n; i < pool.length; i++) if (pool[i].style.display !== 'none') pool[i].style.display = 'none';
    }
  }

  text(kind, x, y, z, text, color, extra) {
    const s = this.project(x, y, z);
    if (!s) return null;
    const e = this.el(kind);
    if (e._text !== text) { e.textContent = text; e._text = text; }
    if (color && e._color !== color) { e.style.color = color; e._color = color; }
    const ox = extra && extra.dx || 0, oy = extra && extra.dy || 0;
    e.style.transform = `translate(${(s[0] + ox).toFixed(1)}px, ${(s[1] + oy).toFixed(1)}px) translate(-50%, -100%)`;
    if (extra && extra.opacity !== undefined) e.style.opacity = extra.opacity; else if (e.style.opacity) e.style.opacity = '';
    return e;
  }

  bar(x, y, z, width, frac, color) {
    const s = this.project(x, y, z);
    if (!s) return;
    const e = this.el('bar');
    e.style.width = width + 'px';
    e.style.transform = `translate(${(s[0] - width / 2).toFixed(1)}px, ${(s[1] - 6).toFixed(1)}px)`;
    const i = e.firstChild;
    i.style.width = (Math.max(0, Math.min(1, frac)) * 100).toFixed(1) + '%';
    if (i._c !== color) { i.style.background = color; i._c = color; }
  }

  // Damage numbers and the like rise and fade.
  floatText(x, y, z, text, r, g, b, big) {
    this.floats.push({ x, y, z, text: String(text), color: `rgb(${(r * 255) | 0},${(g * 255) | 0},${(b * 255) | 0})`, big, t: 0,
      dx: (Math.random() - 0.5) * 18 });
  }

  drawFloats(dt) {
    for (let i = this.floats.length - 1; i >= 0; i--) {
      const f = this.floats[i];
      f.t += dt;
      const k = f.t / 0.9;
      if (k >= 1) { this.floats.splice(i, 1); continue; }
      const e = this.text(f.big ? 'dmg crit' : 'dmg', f.x, f.y, f.z + k * 1.4, f.text, f.color, { dx: f.dx, opacity: 1 - k * k });
      if (e && f.big) e.style.transform += ` scale(${1.25 - Math.min(0.25, k)})`;
    }
  }
}
