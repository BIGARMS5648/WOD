// Ashen Abyss (web): the heroes standing in a row behind the cards of the new-hero window, as
// Diablo II shows its classes on the character screen. Each stands above its card in its idle pose,
// lit by a warm light from the front; the one under the mouse steps into a brighter light and
// swings its weapon.
import * as THREE from 'three';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { loadHero, standInStance, characterEnv, mirrorEnv, tameMaterial } from '../render/heroes.js';

export class Lineup {
  // host: the element the cards sit in (positioned); cards: the card elements, in order;
  // sprites: the model of each card's class.
  constructor(host, cards, sprites) {
    this.host = host;
    this.cards = cards;
    this.canvas = document.createElement('canvas');
    this.canvas.className = 'lineup';
    host.prepend(this.canvas);
    this.renderer = new THREE.WebGLRenderer({ canvas: this.canvas, alpha: true, antialias: true });
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.05;
    this.renderer.setPixelRatio(Math.min(2, window.devicePixelRatio || 1));
    // (cleared to nothing: until a hero is drawn the cards show through, not a black slab)
    this.renderer.setClearColor(0x000000, 0);
    this.scene = new THREE.Scene();
    this.camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0.1, 50);
    this.scene.add(new THREE.HemisphereLight(0x8a96b8, 0x1a120a, 0.85));
    const key = new THREE.DirectionalLight(0xffc890, 2.0);
    key.position.set(-2, 4, 6);
    this.scene.add(key);
    const rim = new THREE.DirectionalLight(0x7f9cff, 1.1);
    rim.position.set(2, 3, -5);
    this.scene.add(rim);
    this.heroes = sprites.map((sprite, i) => {
      const group = new THREE.Group();
      this.scene.add(group);
      const light = new THREE.PointLight(0xffb070, 0, 4.5, 1.6);
      light.position.set(0, 1.6, 1.4);
      group.add(light);
      const h = { group, light, mixer: null, actions: {}, glow: 0, i };
      // (a card whose model is still on its way glows faintly, not an empty box among the six)
      if (cards[i]) cards[i].classList.add('loading');
      loadHero(sprite).then((gltf) => {
        if (!gltf || this.dead) { if (cards[i]) cards[i].classList.remove('loading'); return; }
        const root = SkeletonUtils.clone(gltf.scene);
        root.traverse((o) => {
          if (o.isMesh) {
            o.frustumCulled = false;
            o.material = o.material.clone();
            if (o.material.roughness !== undefined) o.material.roughness = Math.max(o.material.roughness, 0.5);
            tameMaterial(o.material);
          }
        });
        group.add(root);
        h.root = root;
        h.fade = 0;
        // (and steps out only once the cellar's light is on its steel: before it came the plate and
        // mail of the armoured heroes stood black, as cut-outs, while the cloth ones were lit)
        characterEnv(this.renderer).then((e) => {
          mirrorEnv(root, e);
          h.lit = true;
          if (cards[i]) cards[i].classList.remove('loading');
        });
        standInStance(root, gltf.animations);
        h.mixer = new THREE.AnimationMixer(root);
        for (const c of gltf.animations) h.actions[c.name] = h.mixer.clipAction(c);
        const stance = h.actions.stance;
        if (stance) { stance.play(); h.mixer.setTime(i * 0.37); }
        if (h.actions.attack) { h.actions.attack.setLoop(THREE.LoopOnce, 1); h.actions.attack.clampWhenFinished = true; }
        // How far the hero reaches to either side in its stance (a shield held out, a bow): the
        // widest are drawn a little smaller, to stand within their cards.
        group.updateMatrixWorld(true);
        const b = new THREE.Box3().setFromObject(root, true), gx = group.position.x, sc = group.scale.x || 1;
        // (and one who reaches out to one side only stands a little off the middle, his reach
        // centred on the card: the vanguard's shield was cut at its edge)
        if (!b.isEmpty()) {
          h.cx = Math.max(-0.22, Math.min(0.22, ((b.max.x + b.min.x) / 2 - gx) / sc));
          h.half = Math.max(b.max.x - gx, gx - b.min.x) / sc - Math.abs(h.cx);
        }
      });
      return h;
    });
    this.focus = -1;
    this.clock = new THREE.Clock();
    const loop = () => {
      if (this.dead) return;
      if (!this.canvas.isConnected) { this.dispose(); return; }
      this.frame();
      this.raf = requestAnimationFrame(loop);
    };
    this.raf = requestAnimationFrame(loop);
  }

  // The hero over card i comes forward into the light (-1: none).
  setFocus(i) {
    if (i === this.focus) return;
    this.focus = i;
    const h = this.heroes[i];
    if (h && h.actions.attack) {
      const a = h.actions.attack;
      a.reset().play();
      a.crossFadeFrom(h.actions.stance, 0.15, false);
      h.mixer.addEventListener('finished', function back(e) {
        if (e.action !== a) return;
        h.mixer.removeEventListener('finished', back);
        h.actions.stance.reset().play();
        h.actions.stance.crossFadeFrom(a, 0.25, false);
      });
    }
  }

  // Sizes the view to the cards and stands each hero over the middle of its card.
  layout() {
    const box = this.host.getBoundingClientRect();
    const W = Math.max(1, Math.round(box.width)), H = Math.max(1, Math.round(box.height));
    // (drawn at the size it shows at, and laid out at that size undone by the window's own scale:
    // a window grown on a large screen grew its heroes' picture again over its cards)
    const z = this.host.offsetWidth > 0 ? box.width / this.host.offsetWidth : 1;
    if (this.w !== W || this.h !== H || this.z !== z) {
      this.w = W; this.h = H; this.z = z;
      this.renderer.setSize(W, H, false);
      this.canvas.style.width = (W / z).toFixed(2) + 'px';
      this.canvas.style.height = (H / z).toFixed(2) + 'px';
    }
    // The camera's view is the host's box, a pixel k metres: its bottom edge at height 0. A hero
    // stands on its card above the name, as tall as the card's room over it.
    const cardH = this.cards[0] ? this.cards[0].getBoundingClientRect().height : H;
    // (a short card, on a sideways phone, has a smaller name under the hero and less room to spare)
    const FOOT = cardH < 140 ? 22 : 34;
    const k = 1.9 / Math.max(40, cardH - FOOT - (cardH < 140 ? 8 : 14));
    const cam = this.camera;
    cam.left = -W / 2 * k; cam.right = W / 2 * k; cam.top = H * k; cam.bottom = 0;
    cam.position.set(0, 0, 10);
    cam.updateProjectionMatrix();
    this.cards.forEach((c, i) => {
      const r = c.getBoundingClientRect();
      const h = this.heroes[i];
      if (!h) return;
      h.fit = h.half ? Math.min(1, Math.max(0.86, r.width * k * 0.44 / h.half)) : 1;
      h.group.position.set((r.left + r.width / 2 - box.left - W / 2) * k - (h.cx || 0) * h.fit, (box.bottom - r.bottom + FOOT) * k, 0);
    });
  }

  frame() {
    const dt = Math.min(0.05, this.clock.getDelta());
    this.layout();
    for (const h of this.heroes) {
      const want = h.i === this.focus ? 1 : 0;
      h.glow += (want - h.glow) * Math.min(1, dt * 6);
      h.light.intensity = 6 * h.glow;
      h.group.scale.setScalar((h.fit || 1) * (1 + 0.05 * h.glow));
      if (h.mixer) h.mixer.update(dt);
      // (a hero whose model has just come steps out of the dark, rather than popping in)
      if (h.root && h.lit && h.fade < 1) h.fade = Math.min(1, h.fade + dt * 1.4);
    }
    // Each hero is drawn within its own card's width: a shield or a blade held out wide is cut at
    // the card's edge rather than laid over the next card.
    const r = this.renderer, box = this.host.getBoundingClientRect();
    r.autoClear = false;
    r.setScissorTest(false);
    r.clear();
    r.setScissorTest(true);
    for (const h of this.heroes) {
      const c = this.cards[h.i];
      if (!h.root || !h.lit || !c) continue;
      const cr = c.getBoundingClientRect();
      for (const o of this.heroes) if (o.root) o.root.visible = o === h;
      r.setScissor(cr.left - box.left, 0, cr.width, this.h);
      const f = h.fade ?? 1;
      r.toneMappingExposure = 1.05 * f * f * (3 - 2 * f);
      r.render(this.scene, this.camera);
    }
    r.toneMappingExposure = 1.05;
    for (const o of this.heroes) if (o.root) o.root.visible = true;
    r.setScissorTest(false);
  }

  dispose() {
    this.dead = true;
    cancelAnimationFrame(this.raf);
    this.renderer.dispose();
    this.renderer.forceContextLoss();
  }
}
