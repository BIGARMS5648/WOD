// Ashen Abyss (web): the heroes standing in a row behind the cards of the new-hero window, as
// Diablo II shows its classes on the character screen. Each stands above its card in its idle pose,
// lit by a warm light from the front; the one under the mouse steps into a brighter light and
// swings its weapon.
import * as THREE from 'three';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { loadHero } from '../render/heroes.js';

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
      loadHero(sprite).then((gltf) => {
        if (!gltf || this.dead) return;
        const root = SkeletonUtils.clone(gltf.scene);
        root.traverse((o) => {
          if (o.isMesh) {
            o.frustumCulled = false;
            o.material = o.material.clone();
            if (o.material.roughness !== undefined) o.material.roughness = Math.max(o.material.roughness, 0.5);
          }
        });
        group.add(root);
        h.mixer = new THREE.AnimationMixer(root);
        for (const c of gltf.animations) h.actions[c.name] = h.mixer.clipAction(c);
        const stance = h.actions.stance;
        if (stance) { stance.play(); h.mixer.setTime(i * 0.37); }
        if (h.actions.attack) { h.actions.attack.setLoop(THREE.LoopOnce, 1); h.actions.attack.clampWhenFinished = false; }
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
    if (this.w !== W || this.h !== H) {
      this.w = W; this.h = H;
      this.renderer.setSize(W, H, false);
      this.canvas.style.width = W + 'px';
      this.canvas.style.height = H + 'px';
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
      if (h) h.group.position.set((r.left + r.width / 2 - box.left - W / 2) * k, (box.bottom - r.bottom + FOOT) * k, 0);
    });
  }

  frame() {
    const dt = Math.min(0.05, this.clock.getDelta());
    this.layout();
    for (const h of this.heroes) {
      const want = h.i === this.focus ? 1 : 0;
      h.glow += (want - h.glow) * Math.min(1, dt * 6);
      h.light.intensity = 6 * h.glow;
      h.group.scale.setScalar(1 + 0.05 * h.glow);
      if (h.mixer) h.mixer.update(dt);
    }
    this.renderer.render(this.scene, this.camera);
  }

  dispose() {
    this.dead = true;
    cancelAnimationFrame(this.raf);
    this.renderer.dispose();
    this.renderer.forceContextLoss();
  }
}
