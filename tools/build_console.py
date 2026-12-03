#!/usr/bin/env python3
"""Builds the browser's bottom console (web/assets/img/con_*.webp) from vault13dweller's Dark ARPG UI
and Chibizilla's Rusty Menu Icons.

Usage: python3 tools/build_console.py <Dark ARPG UI folder> <Rusty Menu Icons folder>

<Dark ARPG UI folder> holds the pieces from ui_3.zip and panel_2.png, the pack's mock-up shown on its
page. <Rusty Menu Icons folder> is the "Rusty Menu Icons" folder of rusty_menu_icons.zip.

The console is laid out as the mock-up lays it: angels holding the life and mana orbs at the ends,
the carved joints, the stone panel, gold-framed groups of buttons, the six riveted skill slots, the
weapon sets and the belt. Nothing is drawn here. The pack's pieces are copied; its grey orb liquid
is tinted as its author coloured it in the mock-up (the tints were fitted to it); the gold glyphs
the mock-up shows on its buttons (runner, bust, scroll, tree, sword, bow, triskelion) are lifted
off those buttons, the mock-up less the pack's bare button giving each pixel's cover; and three of
Chibizilla's gold glyphs (pouch, map, menu) are scaled for the buttons the mock-up lacks.

The same pieces dress the windows (see web/css/game.css): the panel's stone, tiled (a shade darker
inside a window), framed by the panel's own metal lip and the gold line of the carved joint, mitred
at the corners; the lip again under each title; the gold frame round each inset; the pack's wide
button for buttons and tabs; its belt slot for item cells and fields; its skill slot behind the
quest medallions; and the orb's liquid, red and gold, in the bars that fill.
"""
import os
import sys

import numpy as np
from PIL import Image

PACK, RUSTY = sys.argv[1], sys.argv[2]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "web", "assets", "img")

# Tints of the grey liquid: life red and mana blue (fitted to the pack's mock-up).
TINTS = {"life": (0, (0.93, 0.014, 0.014)), "mana": (1, (0.010, 0.61, 0.92))}
# The same liquid for the windows: the life red, and a gold.
LIQUIDS = {"red": (0, (0.93, 0.014, 0.014)), "gold": (0, (0.92, 0.62, 0.22))}
# Glyphs on the mock-up's buttons: name -> (bare button, its place in panel_2.png, areas to leave
# out: the marker over the first slot and set, the slot's number).
MOCK_GLYPHS = {"run": ("button_1", 381, 123, None), "char": ("button_0", 381, 159, None),
               "quests": ("button_0", 445, 159, None), "skills": ("button_0", 509, 159, None),
               "sword": ("button_2", 1189, 123, [(0, 0, 96, 12)]), "bow": ("button_2", 1285, 123, None),
               "auto": ("skill_base", 593, 125, [(0, 0, 96, 10), (0, 0, 24, 34)])}
# Chibizilla's glyphs (Icons sliced/<n>.png): name -> file number.
RUSTY_GLYPHS = {"inv": 2, "map": 4, "menu": 6}


def load(name):
    return Image.open(os.path.join(PACK, name + ".png")).convert("RGBA")


def save(im, name):
    im.save(os.path.join(OUT, name + ".webp"), "WEBP", lossless=True, method=6)


def grow(mask, r):
    out = mask.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            out |= np.roll(mask, (dy, dx), (0, 1))
    return out


def lift(mock, button, x, y, leave):
    """The glyph the mock-up shows on `button` at (x, y), on nothing."""
    base = np.asarray(load(button).convert("RGB"), np.float32)
    h, w, _ = base.shape
    m = mock[y:y + h, x:x + w]
    d = np.abs(m - base).max(-1)
    # (the mock-up's buttons differ from the bare ones by a few levels here and there: only what
    # lies near a clear difference is glyph)
    near = grow(d > 40, 2)
    a = np.clip((d - 8) / 48, 0, 1) * near
    for x0, y0, x1, y1 in leave or ():
        a[y0:y1, x0:x1] = 0
    rgb = np.clip(base + (m - base) / np.maximum(a, 1e-3)[..., None], 0, 255)
    im = Image.fromarray(np.dstack([rgb, a * 255]).astype(np.uint8), "RGBA")
    return im.crop(im.getbbox())


def window():
    """A window's frame, for a nine-slice of 14 pixels: from the outside in, the panel's upper edge
    (its metal lip and a band of its stone) and the gold line of the carved frame beside the orbs,
    on all four sides, mitred at the corners (each pixel taken from the edge it lies nearest)."""
    lip = np.asarray(load("panel"))[3:12]                               # 9 rows, 496 long
    joint = np.asarray(load("orb_panel"))
    gold = np.tile(joint[102:107, 214:225], (1, 46, 1))[:, :496]       # stone, gold line, shadow: 5 rows
    profile = np.concatenate([lip, gold], 0)                           # 14 deep
    depth, side = profile.shape[0], 2 * profile.shape[0] + 228
    out = np.zeros((side, side, 4), np.uint8)
    # (each side takes the stone from another stretch of the panel, so that no two sides match)
    strips = [np.roll(profile, -k * 120, 1) for k in range(4)]
    for y in range(side):
        for x in range(side):
            d = (y, side - 1 - y, x, side - 1 - x)             # to the top, bottom, left, right
            k = int(np.argmin(d))
            if d[k] >= depth:
                continue
            out[y, x] = strips[k][d[k], x if k < 2 else y]
    return Image.fromarray(out, "RGBA")


def main():
    for src, dst in (("orb_angel", "con_angel"), ("orb_panel", "con_joint"), ("panel", "con_panel"),
                     ("skill_base", "con_skill"), ("belt_slot", "con_belt"), ("divider", "con_divider"),
                     ("golden_frame", "con_frame"), ("active_action", "con_marker"), ("stamina_point", "con_pip"),
                     ("orb_glass", "con_glass"),
                     ("button_0", "con_btn0"), ("button_0_pressed", "con_btn0_down"),
                     ("button_1", "con_btn1"), ("button_1_pressed", "con_btn1_down"),
                     ("button_2", "con_btn2"), ("button_2_pressed", "con_btn2_down")):
        save(load(src), dst)
    # The windows: the panel's stone, without its edges, laid against itself upside down so that it
    # tiles both ways; its upper edge, a rule under each window's title; and the orb's liquid, red
    # (under what cannot be worn) and gold (in a bar that fills), without the orb's round mask.
    stone = load("panel").crop((0, 12, 496, 117))
    both = Image.new("RGBA", (496, 210))
    both.paste(stone, (0, 0))
    both.paste(stone.transpose(Image.FLIP_TOP_BOTTOM), (0, 105))
    save(both, "con_stone")
    save(load("panel").crop((0, 3, 496, 12)), "con_rule")
    # (the stone a shade darker for the windows' ground, as text sits on it)
    dark = np.asarray(both, np.float32)
    dark[..., :3] *= 0.62
    save(Image.fromarray(dark.astype(np.uint8), "RGBA"), "con_slab")
    save(window(), "con_win")
    for name, (i, tint) in LIQUIDS.items():
        grey = np.asarray(load("orb_fill_%d" % i).convert("L"), np.float32)[40:216, 40:216]
        rgb = np.stack([grey * t for t in tint], -1)
        save(Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB"), "con_" + name)
    mask = np.asarray(load("orb_mask"))[:, :, 3]
    for name, (i, tint) in TINTS.items():
        grey = np.asarray(load("orb_fill_%d" % i).convert("L"), np.float32)[25:231, 25:231]
        rgb = np.stack([grey * t for t in tint], -1)
        out = np.dstack([np.clip(rgb, 0, 255).astype(np.uint8), mask])
        save(Image.fromarray(out, "RGBA"), "con_orb_" + name)
    mock = np.asarray(Image.open(os.path.join(PACK, "panel_2.png")).convert("RGB"), np.float32)
    gold = []
    for name, (button, x, y, leave) in MOCK_GLYPHS.items():
        g = lift(mock, button, x, y, leave)
        save(g, "con_g_" + name)
        if name in ("char", "quests", "skills"):
            a = np.asarray(g, np.float32)
            gold.append(a[a[:, :, 3] > 200][:, :3])
    gold = np.concatenate(gold).mean(0)
    # (scaled to the size of the mock-up's own glyphs on the big buttons, and toned to their gold)
    for name, n in RUSTY_GLYPHS.items():
        g = Image.open(os.path.join(RUSTY, "Icons sliced", "%d.png" % n)).convert("RGBA")
        g = g.crop(g.getbbox())
        k = min(46 / g.width, 46 / g.height)
        g = g.convert("RGBa").resize((max(1, round(g.width * k)), max(1, round(g.height * k))), Image.LANCZOS).convert("RGBA")
        a = np.asarray(g, np.float32)
        own = a[a[:, :, 3] > 200][:, :3].mean(0)
        a[:, :, :3] = np.clip(a[:, :, :3] * (gold / own), 0, 255)
        save(Image.fromarray(a.astype(np.uint8), "RGBA"), "con_g_" + name)
    print("console:", OUT)


if __name__ == "__main__":
    main()
