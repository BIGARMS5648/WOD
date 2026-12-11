// Ashen Abyss (web): building blocks of the windows: elements, item cells, tooltips, colour codes.
import { iconStyle } from './icons.js';

// The page's language: 0 Korean, 1 English. L('한국어', 'English') picks the words for it.
let LANG = 0;
export function setLang(l) { LANG = l ? 1 : 0; }
export const L = (ko, en) => (LANG ? en : ko);

// The edges a phone's notch, rounded corners and home bar take (0 elsewhere), in pixels, read from
// the page's own env(safe-area-inset-*): the world is drawn to the very edge, the interface kept
// inside them. (on an iPhone held sideways the character window's left side stood under the notch,
// the orbs in the rounded corners and the belt under the home bar)
let SAFE = null;
export function safe() {
  if (SAFE) return SAFE;
  let p = document.getElementById('safeprobe');
  if (!p) {
    p = document.createElement('div');
    p.id = 'safeprobe';
    p.style.cssText = 'position:fixed;left:0;top:0;width:0;height:0;visibility:hidden;pointer-events:none;' +
      'padding:env(safe-area-inset-top,0px) env(safe-area-inset-right,0px) env(safe-area-inset-bottom,0px) env(safe-area-inset-left,0px)';
    document.body.appendChild(p);
  }
  const c = getComputedStyle(p), n = (v) => Math.max(0, parseFloat(v) || 0);
  SAFE = { t: n(c.paddingTop), r: n(c.paddingRight), b: n(c.paddingBottom), l: n(c.paddingLeft) };
  return SAFE;
}
window.addEventListener('resize', () => { SAFE = null; }, true);

export function h(tag, attrs, ...kids) {
  const e = document.createElement(tag);
  if (attrs) {
    for (const k in attrs) {
      const v = attrs[k];
      if (v === undefined || v === null || v === false) continue;
      if (k === 'class') e.className = v;
      else if (k === 'style' && typeof v === 'object') Object.assign(e.style, v);
      else if (k.startsWith('on')) e.addEventListener(k.slice(2).toLowerCase(), v);
      else if (k === 'html') e.innerHTML = v;
      else e.setAttribute(k, v);
    }
  }
  for (const c of kids.flat()) {
    if (c === null || c === undefined || c === false) continue;
    e.appendChild(typeof c === 'string' || typeof c === 'number' ? document.createTextNode(String(c)) : c);
  }
  return e;
}

// The game's colour codes (|cffRRGGBB ... |r) as HTML.
export function rich(text) {
  const esc = String(text ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  let out = '', open = 0;
  const re = /\|c([0-9a-fA-F]{2})([0-9a-fA-F]{6})|\|r|\n/g;
  let last = 0, m;
  while ((m = re.exec(esc))) {
    out += esc.slice(last, m.index);
    if (m[0] === '|r') { if (open) { out += '</span>'; open--; } }
    else if (m[0] === '\n') out += '<br>';
    else { out += `<span style="color:#${m[2]}">`; open++; }
    last = re.lastIndex;
  }
  out += esc.slice(last);
  while (open--) out += '</span>';
  // (a key named {{K}} as a keycap, as the help window draws its keys: the key the player gave its
  // action, if moved)
  return out.replace(/\{\{([^{}<]{1,8})\}\}/g, (m, k) => `<span class="kc">${escHtml(capOf(k))}</span>`);
}
const escHtml = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

// ---------------------------------------------------------------- keys
// The keys the player may move (the game menu's controls), each action known by its key as made;
// what was chosen is kept. A key given a moved action stands for it; a key whose own action moved
// away does nothing (the windows' second keys, B, L and M, stay where nothing was put on them).
export const KEY_ACTIONS = [
  ['q', '기술 칸 1', 'Skill slot 1'], ['w', '기술 칸 2', 'Skill slot 2'], ['e', '기술 칸 3', 'Skill slot 3'], ['r', '기술 칸 4', 'Skill slot 4'],
  ['1', '생명 물약', 'Life potion'], ['2', '마나 물약', 'Mana potion'], ['3', '활력 물약', 'Rejuvenation potion'], ['t', '마을로 귀환', 'Town portal'],
  ['x', '무기 세트 바꾸기', 'Swap weapon sets'], [' ', '멈춤', 'Stand still'], ['f', '자동사냥', 'Auto-hunt'], ['tab', '지도', 'Map'],
  ['c', '캐릭터', 'Character'], ['i', '가방', 'Inventory'], ['k', '기술', 'Skills'], ['j', '퀘스트', 'Quests'],
  ['o', '용병', 'Hireling'], ['u', '도가니', 'Crucible'], ['h', '도움말', 'Help'],
];
const BINDABLE = new Set(KEY_ACTIONS.map((a) => a[0]));
const KEYS_KEY = 'ashen-abyss-keys';
let BIND = {};
try { BIND = JSON.parse(localStorage.getItem(KEYS_KEY) || '{}') || {}; } catch (e) { BIND = {}; }
const keepBinds = () => { try { localStorage.setItem(KEYS_KEY, JSON.stringify(BIND)); } catch (e) { /* storage unavailable */ } };
export function boundKey(def) { return BIND[def] || def; }
export function pressedAs(k) {
  for (const d in BIND) if (BIND[d] === k) return d;
  return BIND[k] && BIND[k] !== k ? null : k;
}
// (a key already in use goes to the action that gave its own up: the two change places)
export function bindKey(def, k) {
  const was = boundKey(def);
  const other = KEY_ACTIONS.map((a) => a[0]).find((d) => d !== def && boundKey(d) === k);
  if (other) { if (was === other) delete BIND[other]; else BIND[other] = was; }
  if (k === def) delete BIND[def]; else BIND[def] = k;
  keepBinds();
}
export function resetKeys() { BIND = {}; keepBinds(); }
const KEY_NAMES = { arrowup: '↑', arrowdown: '↓', arrowleft: '←', arrowright: '→', backspace: 'Bksp', delete: 'Del', insert: 'Ins',
  pageup: 'PgUp', pagedown: 'PgDn', escape: 'Esc', capslock: 'Caps' };
export function keyLabel(k) {
  if (k === ' ') return L('스페이스', 'Space');
  if (k.length === 1) return k.toUpperCase();
  return KEY_NAMES[k] || k[0].toUpperCase() + k.slice(1);
}
// A key as written in a line ({{Q}}, {{Tab}}, 스페이스): its cap, moved with its action.
export function capOf(name) {
  const d = name === 'Space' || name === '스페이스' ? ' ' : name.toLowerCase();
  return BINDABLE.has(d) ? keyLabel(boundKey(d)) : name;
}

// A screen with no mouse and no keys (a phone): the tips name the finger's ways instead - a tap, a
// long press - and leave out what only Shift does (where a long press does it, the window says so in
// its own words).
export const TOUCH = !!(window.matchMedia && matchMedia('(pointer: coarse)').matches && !matchMedia('(pointer: fine)').matches);
export function touchWords(s) {
  if (!TOUCH || typeof s !== 'string') return s;
  return keyless(s.replace(/\s*\((?:\{\{Shift\}\}|Shift):[^)]*\)/g, '')
    .replace(/클릭: 배우기/g, '다시 누르기: 배우기').replace(/Click: learn/g, 'Tap again: learn')
    .replace(/(?:우클릭|오른쪽 클릭):/g, '길게 누르기:').replace(/(?:좌클릭|왼쪽 클릭|클릭):/g, '누르기:')
    .replace(/Right click:/g, 'Long press:').replace(/(?:Left click|Click):/g, 'Tap:'));
}
// (a phone has no keys: a key named in a line, {{K}}, is left out with the space before it; the help,
// which only a key named, is said to be in the menu)
function keyless(s) {
  return s.replace(/도움말 \{\{H\}\}/g, '도움말은 메뉴에 있습니다.').replace(/Help \{\{H\}\}/g, 'Help is in the menu.')
    .replace(/ ?\{\{[^{}<]{1,8}\}\}/g, '');
}

// ---------------------------------------------------------------- tooltip
const tip = () => document.getElementById('tooltip');
// at: the box of the thing hovered, when it is small (a cell, a button): the tip then stands beside
// it rather than at the pointer, and never over it.
let anchor = null;
// Plain text with its keys, written {{K}}, as keycaps: the nodes to append.
export function keyed(text) {
  return (TOUCH ? keyless(String(text)) : String(text)).split(/\{\{([^{}]{1,8})\}\}/).map((t, n) => (n % 2 ? h('span', { class: 'kc' }, capOf(t)) : t));
}

export function showTip(x, y, lines, worn, at) {
  anchor = at || null;
  const t = tip();
  t.innerHTML = '';
  const block = (ls, cls) => {
    const d = h('div', { class: cls });
    ls.forEach((l, i) => {
      const [text, color] = Array.isArray(l) ? l : [l, '#fff'];
      const row = h('div', { class: i === 0 ? 't1' : '', html: rich(touchWords(text)) || '&nbsp;' });
      if (color) row.style.color = color;
      d.appendChild(row);
    });
    return d;
  };
  t.appendChild(block(lines, 'tipmain'));
  if (worn && worn.length) {
    const side = h('div', { class: 'tipside' });
    side.appendChild(h('div', { class: 'dim' }, L('현재 착용', 'Currently worn')));
    side.appendChild(block(worn, 'tipworn'));
    t.appendChild(side);
  }
  t.classList.remove('hidden');
  // (a long one, as a socketed weapon's beside the one worn, is drawn smaller on a low screen
  // rather than run off its foot)
  // (measured at the corner: left where the last one stood by the right edge, it was squeezed
  // narrow and tall)
  t.style.transform = '';
  t.style.transformOrigin = '0 0';
  t.style.width = '';
  const LAYS = ['cols', 'pair', 'flow2', 'flow3'];
  t.classList.remove(...LAYS);
  t.style.left = '0px'; t.style.top = '0px';
  const S = safe(), roomW = window.innerWidth - S.l - S.r - 16;
  const fitOf = (r) => Math.min(1, (window.innerHeight - S.t - S.b - 16) / Math.max(1, r.height), roomW / Math.max(1, r.width));
  let r0 = t.getBoundingClientRect(), best = { fit: fitOf(r0), cls: null, r: r0 };
  // (one too tall for a low screen, as a set piece's on a phone held sideways, is laid out wider
  // where the width allows: beside the one worn, the two side by side; else its lines run on into
  // two or three columns. The one that needs the least shrinking is kept.)
  if (best.fit < 1 && roomW > r0.width * 1.6) {
    const tries = worn && worn.length ? ['pair', 'flow2', 'flow3'] : ['flow2', 'flow3'];
    for (const cls of tries) {
      if (cls === 'flow3' && window.innerWidth < 700) continue;
      t.classList.add('cols', cls);
      const r = t.getBoundingClientRect(), fit = fitOf(r);
      t.classList.remove('cols', cls);
      if (fit > best.fit + 0.01) best = { fit, cls, r };
      if (fit >= 1) break;
    }
    if (best.cls) t.classList.add('cols', best.cls);
  }
  r0 = best.r;
  // (and kept at that width wherever it goes: by the right edge it would fold narrower again)
  t.style.width = Math.ceil(r0.width) + 'px';
  const fit = best.fit;
  if (fit < 1) t.style.transform = `scale(${Math.max(0.55, fit).toFixed(3)})`;
  placeTip(t, x, y);
}
// Beside the pointer, on whichever side has room; one wider than either side is kept on the screen.
function placeTip(t, x, y) {
  const r = t.getBoundingClientRect(), W = window.innerWidth, H = window.innerHeight, S = safe();
  const clampY = (v) => Math.max(8 + S.t, Math.min(v, H - S.b - r.height - 8));
  const clampX = (v) => Math.max(8 + S.l, Math.min(v, W - S.r - r.width - 8));
  let px = x + 18, py = y + 12;
  const a = anchor;
  if (a) {
    // (as Diablo II: over the console's buttons and belt the tip stands above the one hovered;
    // elsewhere beside it, toward the middle of the screen where there is room, level with it)
    const L = a.left - r.width - 10, R = a.right + 10;
    if (a.top > H * 0.62 && a.top - r.height - 8 >= 8 + S.t) {
      px = clampX(a.left + a.width / 2 - r.width / 2); py = a.top - r.height - 8;
    } else {
      const fitsL = L >= 8 + S.l, fitsR = R + r.width <= W - S.r - 8;
      const wantL = a.left + a.width / 2 > W / 2;
      px = (wantL && fitsL) || (!fitsR && fitsL) ? L : (fitsR ? R : clampX(x + 18));
      py = clampY(a.top + a.height / 2 - r.height / 2);
    }
    t.style.left = px + 'px';
    t.style.top = py + 'px';
    return;
  }
  if (px + r.width > W - S.r - 8) px = x - r.width - 18;
  px = clampX(px);
  py = clampY(py);
  t.style.left = px + 'px';
  t.style.top = py + 'px';
}
export function hideTip() { tip().classList.add('hidden'); }
if (TOUCH) document.addEventListener('pointerdown', (e) => { if (e.pointerType !== 'mouse') hideTip(); }, true);

// Hover tooltip whose lines come from a function (called on each hover).
export function withTip(el, fn) {
  const small = () => { const b = el.getBoundingClientRect(); return b.width <= 200 && b.height <= 200 ? b : null; };
  // (a finger has no pointer to rest: the tip comes with the tap itself, and goes with the next touch.
  // Raised by the mouse events a tap is followed by, it was taken down again at once where those
  // events moved off the thing, and iOS takes a tap that shows something on hover for the hover alone,
  // so the tap that should arm a thing armed nothing)
  if (TOUCH) {
    el.addEventListener('click', (e) => { const r = fn(); if (r) showTip(e.clientX, e.clientY, r.lines || r, r.worn, small()); }, true);
    return el;
  }
  el.addEventListener('mouseenter', (e) => { const r = fn(); if (r) showTip(e.clientX, e.clientY, r.lines || r, r.worn, small()); });
  el.addEventListener('mousemove', (e) => {
    const t = tip();
    if (t.classList.contains('hidden') || anchor) return;
    placeTip(t, e.clientX, e.clientY);
  });
  el.addEventListener('mouseleave', hideTip);
  return el;
}

// ---------------------------------------------------------------- item cells
const PIP = { ember: '#ff7a30', frost: '#7ac8ff', storm: '#c0c8ff', venom: '#80ff60', dawn: '#ffe080', dusk: '#b080ff',
  stone: '#c8b090', blood: '#ff4040', jewel: '#ff60c0' };

// How far to turn each long weapon's picture to stand it up (its hilt or head lies to that corner).
const LONG_TURN = { sword: -45, offblade: -45, dagger: -45, staff: 45, wand: 45 };
// The quiver lies a little flatter (its arrows to the upper right) and fills less of its picture: in
// any taller room it is turned upright and drawn larger, its length to the room's height.
const QUIVER_TURN = -55, QUIVER_LEN = 0.88;

export function itemCell(view, { size = 48, w, h: hgt, onClick, onRight, tipFn, mark, placeholder, ghost } = {}) {
  const W = w || size, H = hgt || size;
  const c = h('div', { class: 'cell', style: { width: W + 'px', height: H + 'px' } });
  const ic = h('div', { class: 'ic' });
  c.appendChild(ic);
  const q = h('div', { class: 'q' });
  c.appendChild(q);
  if (view) {
    // A thing taking more than one cell of the bags: its picture centred in its room. The long
    // weapons are painted lying corner to corner, so in a tall room the picture is turned upright
    // (a sword hilt up, a staff head up) and drawn large enough to fill it, as Diablo II's stand;
    // a belt fills its wide room by its width.
    const base = String(view.icon || '').replace(/_\d+$/, '');
    const quiver = base === 'quiver' && H > W;
    const turn = quiver ? QUIVER_TURN : H >= 2 * W ? (LONG_TURN[base] || 0) : 0;
    const isz = quiver ? Math.round(Math.min((H - 14) / QUIVER_LEN, W * 1.6))
      : turn ? Math.round((H - 6) / Math.SQRT2) : W > H && base === 'belt' ? W - 6 : Math.min(W, H) - 8;
    Object.assign(ic.style, iconStyle(view.icon, isz));
    if (W !== H) {
      Object.assign(ic.style, { inset: 'auto', left: ((W - isz) / 2) + 'px', top: ((H - isz) / 2) + 'px', width: isz + 'px', height: isz + 'px' });
      if (turn) ic.style.transform = `rotate(${turn}deg)`;
      c.style.overflow = 'hidden';
    }
    // As Diablo II: what the hero cannot use (or has broken) lies on a red ground.
    if (view.broken || view.unusable) c.classList.add('bad');
    if (view.rarity !== 1) q.style.borderColor = view.color;
    else q.style.borderColor = '#555';
    if (view.plus) c.appendChild(h('div', { class: 'n', style: { color: '#ffd966' } }, '+' + view.plus));
    if (view.sockets) {
      const pips = h('div', { style: { position: 'absolute', left: '3px', bottom: '3px', display: 'flex', gap: '2px' } });
      for (const s of view.stones) pips.appendChild(h('i', { style: { width: '5px', height: '5px', background: s ? (PIP[s] || '#aaa') : '#181818', border: '1px solid #000' } }));
      c.appendChild(pips);
    }
    if (view.abyssal) c.appendChild(h('i', { style: { position: 'absolute', left: '3px', top: '3px', width: '6px', height: '6px', background: '#b070ff' } }));
  } else if (ghost) {
    // An empty place on the paper doll shows the dim outline of what goes in it.
    const isz = Math.min(W, H) - 6;
    Object.assign(ic.style, iconStyle(ghost, isz), { inset: 'auto', left: ((W - isz) / 2) + 'px', top: ((H - isz) / 2) + 'px', width: isz + 'px', height: isz + 'px' });
    ic.classList.add('ghost');
  } else if (placeholder) {
    c.appendChild(h('div', { class: 'ph' }, placeholder));
  }
  if (mark) c.appendChild(h('div', { style: { position: 'absolute', right: '3px', top: '1px', color: '#66ff66', fontWeight: 700 } }, mark));
  if (onClick) tapTwice(c, onClick);
  if (onRight) c.addEventListener('contextmenu', (e) => { e.preventDefault(); hideTip(); onRight(e); });
  if (tipFn) withTip(c, onClick ? () => againWords(tipFn()) : tipFn);
  return c;
}

// On a touch screen a tap first shows what a thing is, its tip left up; the same thing tapped again
// does it. (A tap both showed the tip and bought, sold or put on the thing before it could be read:
// the click that follows a tap hid the tip it had just raised.)
let armed = null;
export function tapTwice(el, fn) {
  el.addEventListener('click', (e) => {
    if (TOUCH && armed !== el) { armed = el; return; }
    armed = null;
    hideTip();
    fn(e);
  });
  return el;
}

// A tip's "click:" as what it is there, the second tap (a long press and a right click left as they are).
export function againWords(r) {
  if (!TOUCH || !r) return r;
  const fix = (t) => (typeof t !== 'string' ? t : t
    .replace(/(?:우클릭|오른쪽 클릭|길게 누르기|Right click|Long press):/g, (m) => m.slice(0, -1) + '\u0001')
    .replace(/(?:좌클릭|왼쪽 클릭|클릭|누르기):/g, '다시 누르기:').replace(/(?:Left click|Click|Tap):/g, 'Tap again:')
    .replace(/\u0001/g, ':'));
  const lines = (r.lines || r).map((l) => (Array.isArray(l) ? [fix(l[0]), ...l.slice(1)] : fix(l)));
  return r.lines ? { ...r, lines } : lines;
}

// (sel: the tab that is showing, lit and not pressed again; off: one that cannot be pressed.)
// (onHold: what a Shift+click does, done on a phone by a long press, as it has no Shift)
// (short: what it costs is more gold than the hero has - its words go red, as a price out of reach
// does, but it still answers: the log says why nothing happened)
export function button(label, onClick, { off, sel, tipFn, width, onHold, short } = {}) {
  const b = h('button', { class: 'btn' + (off ? ' off' : '') + (sel ? ' sel' : '') + (short && !off ? ' short' : ''), style: width ? { width: width + 'px' } : null }, label);
  b.addEventListener('click', (e) => { if (!b.classList.contains('off') && !b.classList.contains('sel') && onClick) onClick(e); });
  if (onHold && TOUCH) b.addEventListener('contextmenu', (e) => { e.preventDefault(); if (!b.classList.contains('off')) onHold(e); });
  if (tipFn) withTip(b, tipFn);
  return b;
}

export function comma(n) { return Math.floor(n).toLocaleString('en-US'); }
