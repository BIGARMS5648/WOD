#!/usr/bin/env python3
"""Builds the interface art (HUD, panels, slots, icons) and AshenAbyss/UIArt.lua.

Usage: python3 tools/build_ui.py <ui packs dir> <gui kit sheet> <flare-game checkout> [preview dir]

<ui packs dir> holds the extracted packs listed in CREDITS.md under these folder names:
  x_darkarpg    Dark ARPG UI (vault13dweller)
  x_healthorb   Health Orb 1.1 (itsmars)
  x_bankstash   RPG BankStash (itsmars)
  x_waypoint    Waypoint Screen (itsmars)
  x_painterly1..4  Painterly Spell Icons parts 1-4 (J. W. Bjerk)
<gui kit sheet> is rpg_gui_v1.png from the RPG GUI construction kit (Lamoot).
Nothing is drawn here: pieces are cropped, masked, resized and packed.

Needs Pillow, numpy and psd-tools (pip install psd-tools) to read single layers of the PSD sources.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image
from psd_tools import PSDImage

PACKS, GUI_SHEET, FLARE = sys.argv[1], sys.argv[2], sys.argv[3]
PREVIEW = sys.argv[4] if len(sys.argv) > 4 else None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AshenAbyss", "Art")
LUA = os.path.join(ROOT, "AshenAbyss", "UIArt.lua")

tex_lines = []


def load(*parts):
    return Image.open(os.path.join(PACKS, *parts)).convert("RGBA")


_psds = {}


def psd_layer(path, name):
    """The pixels of one named layer of a PSD (without layer effects)."""
    if path not in _psds:
        _psds[path] = PSDImage.open(os.path.join(PACKS, path))
    for layer in _psds[path].descendants():
        if layer.name == name and not layer.is_group():
            return layer.topil().convert("RGBA")
    raise KeyError(name)


def resize(im, size):
    return im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def bleed(im, iters=4):
    """Spreads edge colours into fully transparent pixels so filtering leaves no dark halo."""
    arr = np.array(im)
    rgb = arr[:, :, :3].astype(np.float32)
    known = arr[:, :, 3] > 0
    for _ in range(iters):
        if known.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros(known.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1))
            acc += np.roll(rgb, (dy, dx), (0, 1)) * k[:, :, None]
            cnt += k
        new = (~known) & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        known = known | new
    arr[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(arr)


def levels(im, gain=1.0, lift=0.0):
    """Brightens or darkens the colour channels."""
    arr = np.array(im).astype(np.float32)
    arr[:, :, :3] = np.clip(arr[:, :, :3] * gain + lift, 0, 255)
    return Image.fromarray(arr.astype(np.uint8))


def save(im, name, key=None):
    im.save(os.path.join(OUT, name + ".tga"))
    tex_lines.append('A.tex.%s = "%s"' % (key or name, name))
    if PREVIEW:
        bg = Image.new("RGB", im.size, (70, 40, 80))
        bg.paste(im, (0, 0), im)
        bg.save(os.path.join(PREVIEW, name + ".png"))


def nine(src, corner, size):
    """Re-cuts a framed box into a size x size nine-slice source: corners kept, edges and centre squeezed."""
    w, h = src.size
    c, m = corner, size - 2 * corner
    out = Image.new("RGBA", (size, size))
    for dx, sx, sw, dw in ((0, 0, c, c), (c, c, w - 2 * c, m), (size - c, w - c, c, c)):
        for dy, sy, sh, dh in ((0, 0, c, c), (c, c, h - 2 * c, m), (size - c, h - c, c, c)):
            out.paste(resize(src.crop((sx, sy, sx + sw, sy + sh)), (dw, dh)), (dx, dy))
    return out


def canvas(size, im, at=(0, 0)):
    c = Image.new("RGBA", size, (0, 0, 0, 0))
    c.paste(im, at)
    return c


# ---------------------------------------------------------------------------
# Panels: stone wall, gold frame, inset box, header strip, slot, buttons
# ---------------------------------------------------------------------------
def components(alpha, box):
    """Bounding boxes of the opaque blobs inside a region, in reading order."""
    x0, y0, x1, y1 = box
    a = alpha[y0:y1, x0:x1] > 40
    seen = np.zeros(a.shape, bool)
    out = []
    for y in range(a.shape[0]):
        for x in range(a.shape[1]):
            if a[y, x] and not seen[y, x]:
                stack = [(y, x)]
                seen[y, x] = True
                ys, xs = [y], [x]
                while stack:
                    cy, cx = stack.pop()
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            ny, nx = cy + dy, cx + dx
                            if 0 <= ny < a.shape[0] and 0 <= nx < a.shape[1] and a[ny, nx] and not seen[ny, nx]:
                                seen[ny, nx] = True
                                stack.append((ny, nx))
                                ys.append(ny)
                                xs.append(nx)
                out.append((x0 + min(xs), y0 + min(ys), x0 + max(xs) + 1, y0 + max(ys) + 1))
    return out


def build_panels():
    # Stone wall behind every panel. Shown 1:1 through texture coordinates, never stretched.
    wall = psd_layer("x_bankstash/BankStash.psd", "Stone Background").crop((15, 22, 527, 1046))
    save(levels(wall, 1.2, 3), "ui_wall")
    # Smooth slab for the recessed areas that hold text. Also shown cropped, not stretched.
    slab = psd_layer("x_bankstash/BankStash.psd", "Layer 53").crop((5, 5, 517, 517))
    save(levels(slab, 0.8), "ui_slab")

    # Gold frame with an open centre, assembled from the construction kit's corner and edge pieces.
    sheet = Image.open(GUI_SHEET).convert("RGBA")
    alpha = np.array(sheet)[:, :, 3]
    blobs = components(alpha, (850, 185, 1010, 325))
    blobs = [b for b in blobs if (b[2] - b[0]) * (b[3] - b[1]) > 60]
    cx = [(b[0] + b[2]) / 2 for b in blobs]
    cy = [(b[1] + b[3]) / 2 for b in blobs]
    xs, ys = sorted(set(round(v) for v in cx)), sorted(set(round(v) for v in cy))
    left, right, top, bottom = min(cx), max(cx), min(cy), max(cy)

    def pick(px, py):
        best = min(range(len(blobs)), key=lambda i: (cx[i] - px) ** 2 + (cy[i] - py) ** 2)
        return sheet.crop(blobs[best])

    midx, midy = (left + right) / 2, (top + bottom) / 2
    tl, tr = pick(left, top), pick(right, top)
    bl, br = pick(left, bottom), pick(right, bottom)
    te, be = pick(midx, top), pick(midx, bottom)
    le, re = pick(left, midy), pick(right, midy)
    c = tl.size[0]
    size = 128
    frame = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    frame.paste(resize(te, (size - 2 * c, te.size[1])), (c, 0))
    frame.paste(resize(be, (size - 2 * c, be.size[1])), (c, size - be.size[1]))
    frame.paste(resize(le, (le.size[0], size - 2 * c)), (0, c))
    frame.paste(resize(re, (re.size[0], size - 2 * c)), (size - re.size[0], c))
    frame.paste(tl, (0, 0))
    frame.paste(tr, (size - tr.size[0], 0))
    frame.paste(bl, (0, size - bl.size[1]))
    frame.paste(br, (size - br.size[0], size - br.size[1]))
    save(bleed(frame, 3), "ui_panel")
    frame_margin = c / size

    # Recessed dark box (one row of the waypoint list), as a nine-slice source.
    box = load("x_waypoint", "WaypointScreen.png").crop((90, 97, 527, 167))
    save(levels(nine(box, 8, 64), 1.15, 2), "ui_inset")

    # Stone strip for panel headers.
    strip = psd_layer("x_waypoint/WaypointScreen.psd", "StonePanel")
    save(levels(resize(strip, (512, 32)), 1.35, 6), "ui_header")

    # Bag slot.
    # Bag slot: the kit's cell over a darker piece of the same slab, so it is solid on any backing.
    cell = levels(slab.crop((96, 96, 160, 160)), 0.62)
    cell.alpha_composite(levels(psd_layer("x_bankstash/BankStash.psd", "outside"), 1.25, 4))
    save(cell, "ui_slot")

    # Buttons.
    for key, name, gain in (("ui_button", "button_2.png", 1.15), ("ui_button_down", "button_2_pressed.png", 1.15),
                            ("ui_button_off", "button_2.png", 0.55)):
        b = resize(load("x_darkarpg", name), (128, 64))
        if gain < 1:
            grey = b.convert("L").convert("RGBA")
            b = Image.blend(b, grey, 0.7)
        save(levels(b, gain), key)

    # Skill and potion sockets.
    save(levels(load("x_darkarpg", "button_0.png"), 1.2), "hud_socket")

    return frame_margin


# ---------------------------------------------------------------------------
# HUD: orb cups, bar, orbs
# ---------------------------------------------------------------------------
def build_hud():
    panel = load("x_healthorb", "HealthPanel.png")          # 530 x 129
    cup = panel.crop((0, 0, 230, 129))
    cup = resize(cup, (round(230 * 128 / 129), 128))
    cup_w = cup.size[0]
    save(bleed(canvas((256, 128), levels(cup, 1.3, 4))), "hud_cup")
    bar = resize(panel.crop((230, 0, 530, 129)), (256, 128))
    save(levels(bar, 1.3, 4), "hud_bar")

    # Orb layers share one 256 canvas: the ring is 230 across, glass and liquid 206.
    def centred(im):
        w, h = im.size
        return canvas((256, 256), im, ((256 - w) // 2, (256 - h) // 2))

    mask = load("x_darkarpg", "orb_mask.png")
    save(bleed(centred(mask)), "hud_orb_back")
    ma = np.array(mask)[:, :, 3].astype(np.float32) / 255
    for i in (0, 1):
        cloud = load("x_darkarpg", "orb_fill_%d.png" % i).crop((25, 25, 231, 231))
        arr = np.array(cloud).astype(np.float32)
        # Keep the cloud bright enough to take a strong tint.
        arr[:, :, :3] = np.clip(arr[:, :, :3] * 1.1 + 30, 0, 255)
        arr[:, :, 3] = 255 * ma
        save(bleed(centred(Image.fromarray(arr.astype(np.uint8)))), "hud_orb_fill%d" % i)
    save(bleed(centred(load("x_darkarpg", "orb_glass.png"))), "hud_orb_glass")
    save(bleed(centred(levels(load("x_healthorb", "DarkOrbBorder.png"), 1.0))), "hud_orb_ring")
    return cup_w / 256


# ---------------------------------------------------------------------------
# Equipment silhouettes and the stash banner
# ---------------------------------------------------------------------------
DOLL = [  # slot, top-left corner of its 62 px cell in Flare's inventory panel
    ("helm", 465, 73), ("gloves", 377, 137), ("chest", 465, 161), ("amulet", 553, 137),
    ("ring1", 377, 225), ("belt", 465, 249), ("ring2", 553, 225),
    ("weapon", 377, 313), ("boots", 465, 337), ("offhand", 553, 313),
]


def build_doll():
    inv = Image.open(os.path.join(FLARE, "mods/fantasycore/images/menus/inventory.png")).convert("RGBA")
    sheet = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
    lines = []
    for i, (slot, x, y) in enumerate(DOLL):
        cell = resize(inv.crop((x, y, x + 62, y + 62)), (64, 64))
        px, py = (i % 8) * 64, (i // 8) * 64
        sheet.paste(cell, (px, py))
        lines.append("    %s = { %d, %d }," % (slot, px, py))
    save(sheet, "ui_doll")
    banner = psd_layer("x_bankstash/BankStash.psd", "SkullTopper")
    save(bleed(canvas((512, 256), levels(resize(banner, (512, 237)), 1.5, 6))), "ui_banner")
    return lines


# ---------------------------------------------------------------------------
# Icons
# ---------------------------------------------------------------------------
SKILL_ICONS = {  # key -> painterly icon (motif-colour)
    # Vanguard
    "v_strike": "slice-orange", "v_mastery": "enchant-orange", "v_twin": "rip-sky", "v_whirl": "wind-red",
    "v_bleed": "rip-magenta", "v_execute": "enchant-red", "v_frenzy": "wild-orange", "v_storm": "wind-magenta",
    "v_bash": "protect-orange", "v_charge": "haste-fire", "v_heavy": "rock-plain", "v_slam": "rock-orange",
    "v_leap": "air-burst-air", "v_quake": "rock-royal", "v_avalanche": "rock-sky",
    "v_hide": "protect-royal", "v_roar": "horror-red", "v_taunt": "horror-eerie", "v_thorn": "vines-plain",
    "v_guard": "shielding-spirit", "v_break": "horror-acid", "v_undying": "heal-royal", "v_last": "protect-sky",
    # Emberweaver
    "e_bolt": "fireball-red", "e_attune": "runes-orange", "e_wave": "fire-arrows", "e_ground": "fog-orange",
    "e_star": "explosion-red", "e_pyre": "beam-orange", "e_rain": "fire-arrows-royal", "e_sun": "light-royal",
    "e_shard": "ice-sky", "e_ring": "air-burst-sky", "e_ward": "protect-blue", "e_lance": "ice-blue",
    "e_blizzard": "fire-arrows-sky", "e_rime": "beam-blue", "e_orb": "light-blue", "e_zero": "explosion-sky",
    "e_dart": "lighting-sky", "e_arc": "lightning-blue", "e_step": "air-burst-magenta", "e_overload": "link-blue",
    "e_cell": "fog-blue", "e_tempest": "lightning-magenta", "e_thunder": "lighting-royal", "e_maelstrom": "wind-blue",
    # Stalker
    "s_shot": "needles-royal", "s_keen": "evil-eye-eerie", "s_fan": "fire-arrows-jade", "s_pierce": "beam-jade",
    "s_rain": "needles-blue", "s_rapid": "haste-sky", "s_snipe": "beam-red", "s_storm": "wind-sky",
    "s_caltrop": "shielding-acid", "s_venom": "needles-acid", "s_snare": "vines-jade", "s_cloud": "fog-acid",
    "s_toxin": "leaf-acid", "s_turret": "enchant-jade", "s_blast": "explosion-royal", "s_plague": "fireball-acid",
    "s_step": "wind-grasp-eerie", "s_light": "haste-royal", "s_mark": "link-eerie", "s_veil": "fog-sky",
    "s_smoke": "fog-air", "s_blades": "slice-acid", "s_predator": "wild-eerie", "s_focus": "enchant-eerie",
    "s_doom": "evil-eye-red",
    # Shared
    "basic_melee": "slice-spirit", "basic_ranged": "needles-sky", "basic_magic": "fireball-sky",
    "class_vanguard": "protect-red", "class_ember": "explosion-orange", "class_stalker": "wild-jade",
    "recall": "runes-blue",
}
# Flare icon sheet indices (8 per row, 64 px). Lists run from plain to grand.
ITEM_ICONS = {
    "sword": [96, 97, 98, 100, 99], "axe2h": [117, 118, 119], "bow": [113, 114, 115],
    "staff": [106, 107], "wand": [104, 105], "shield": [120, 121, 122, 123],
    "tome": [225], "quiver": [8],
    "helm": [136, 144, 152, 160], "chest": [129, 137, 145, 153, 161], "gloves": [130, 138, 146, 154, 162],
    "boots": [132, 140, 148, 156, 164], "belt": [208],
    "amulet": [212, 213, 214, 215], "ring": [198, 199, 200, 201, 202, 203, 204, 205, 206, 207],
}
MISC_ICONS = {"potion_life": 64, "potion_mana": 65, "gold": 88}
SKILL_PX, ITEM_PX = 80, 64


def find_painterly(name):
    for n in (1, 2, 3, 4):
        hits = sorted(glob.glob(os.path.join(PACKS, "x_painterly%d" % n, "**", name + "-*.png"), recursive=True))
        hits = [h for h in hits if "/._" not in h and os.path.basename(h)[len(name) + 1:-4].isdigit()]
        if hits:
            return hits[-1]         # the highest numbered version is the most elaborate
    raise FileNotFoundError(name)


def build_icons():
    atlas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    lines = []
    x = y = 0
    for key in sorted(SKILL_ICONS):
        im = Image.open(find_painterly(SKILL_ICONS[key])).convert("RGBA")
        atlas.paste(resize(im, (SKILL_PX, SKILL_PX)), (x, y))
        lines.append('    %s = { %d, %d, %d },' % (key, x, y, SKILL_PX))
        x += SKILL_PX
        if x + SKILL_PX > 1024:
            x, y = 0, y + SKILL_PX
    x, y = 0, y + SKILL_PX
    flare = Image.open(os.path.join(FLARE, "mods/fantasycore/images/icons/icons.png")).convert("RGBA")
    placed = {}

    def place(idx):
        nonlocal x, y
        if idx not in placed:
            cell = flare.crop(((idx % 8) * 64, (idx // 8) * 64, (idx % 8) * 64 + 64, (idx // 8) * 64 + 64))
            # Item cells have a transparent or black backing; put them on solid black.
            backed = Image.new("RGBA", (64, 64), (0, 0, 0, 255))
            backed.paste(cell, (0, 0), cell)
            atlas.paste(backed, (x, y))
            placed[idx] = (x, y)
            x += ITEM_PX
            if x + ITEM_PX > 1024:
                x, y = 0, y + ITEM_PX
        return placed[idx]

    item_lines = []
    for base in sorted(ITEM_ICONS):
        keys = []
        for n, idx in enumerate(ITEM_ICONS[base], 1):
            px, py = place(idx)
            key = "%s_%d" % (base, n)
            lines.append('    %s = { %d, %d, %d },' % (key, px, py, ITEM_PX))
            keys.append('"%s"' % key)
        item_lines.append("    %s = { %s }," % (base, ", ".join(keys)))
    for key in sorted(MISC_ICONS):
        px, py = place(MISC_ICONS[key])
        lines.append('    %s = { %d, %d, %d },' % (key, px, py, ITEM_PX))
    save(atlas, "ui_icons")
    return lines, item_lines


def main():
    margin = build_panels()
    cup_u = build_hud()
    doll = build_doll()
    icons, items = build_icons()
    out = ["-- Generated by tools/build_ui.py. Do not edit by hand.",
           "local ADDON, ns = ...", "local A = ns.ART", ""]
    out += tex_lines
    out += ["", "-- Layout numbers the interface needs to place the art.",
            "A.ui = { frameMargin = %.4f, cupU = %.4f }" % (margin, cup_u),
            "", "-- Empty equipment slots: x, y of a 64 px cell in ui_doll (512 x 128).",
            "A.doll = {"] + doll + ["}",
            "", "-- Icons: x, y, size inside ui_icons (1024 x 1024).",
            "A.icons = {"] + icons + ["}",
            "", "-- Item icons per base type, from plain to grand.",
            "A.itemIcons = {"] + items + ["}", ""]
    with open(LUA, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print("UIArt.lua written, %d textures" % len(tex_lines))


if __name__ == "__main__":
    main()
