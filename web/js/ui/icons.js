// Ashen Abyss (web): icons from the game's icon atlases as CSS backgrounds.
import { SKILL_ICONS } from '../../gen/skill_icons.js';

let ART = null;
export function initIcons(art) { ART = art; }

// Style for an element of `size` pixels showing icon `key` (an ART.icons entry).
export function iconStyle(key, size) {
  // Skills (and the classes, and the scroll of recall) have painted icons of their own.
  const si = SKILL_ICONS.at[key];
  if (si !== undefined) {
    const c = SKILL_ICONS.cell, k = size / c;
    return {
      backgroundImage: `url(assets/img/${SKILL_ICONS.img}.webp)`,
      backgroundSize: `${SKILL_ICONS.w * k}px ${SKILL_ICONS.h * k}px`,
      backgroundPosition: `${-(si % SKILL_ICONS.cols) * c * k}px ${-Math.floor(si / SKILL_ICONS.cols) * c * k}px`,
      backgroundRepeat: 'no-repeat',
    };
  }
  const ic = ART && ART.icons && ART.icons[key];
  if (!ic) return { backgroundImage: 'none' };
  const at = ART.iconAtlas[ic[3] - 1] || ART.iconAtlas[0];
  const k = size / ic[2];
  return {
    backgroundImage: `url(assets/img/${at[0]}.webp)`,
    backgroundSize: `${at[1] * k}px ${at[2] * k}px`,
    backgroundPosition: `${-ic[0] * k}px ${-ic[1] * k}px`,
    backgroundRepeat: 'no-repeat',
  };
}

// An item's icon (its base's picture for its level, or a named one).
export function itemIconKey(icon) { return icon || 'empty'; }
