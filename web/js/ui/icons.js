// Ashen Abyss (web): icons from the game's icon atlases as CSS backgrounds.
let ART = null;
export function initIcons(art) { ART = art; }

// Style for an element of `size` pixels showing icon `key` (an ART.icons entry).
export function iconStyle(key, size) {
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
