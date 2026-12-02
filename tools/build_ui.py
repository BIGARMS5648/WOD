#!/usr/bin/env python3
"""Builds the interface art (HUD, panels, slots, icons) and AshenAbyss/UIArt.lua.

Usage: python3 tools/build_ui.py <ui packs dir> <gui kit sheet> <flare-game checkout> [preview dir]

<ui packs dir> holds the extracted packs listed in CREDITS.md under these folder names:
  x_darkarpg    Dark ARPG UI (vault13dweller)
  x_healthorb   Health Orb 1.1 (itsmars)
  x_bankstash   RPG BankStash (itsmars)
  x_waypoint    Waypoint Screen (itsmars)
  x_lorc        700+ RPG Icons (Lorc)
  x_xelu        FREE Keyboard and controllers prompts pack (xelu)
  x_pdportraits public domain portraits (qubodup): the 200x200 PNG files
<gui kit sheet> is rpg_gui_v1.png from the RPG GUI construction kit (Lamoot).
Nothing is drawn here: pieces are cropped, masked, resized and packed.

Needs Pillow, numpy and psd-tools (pip install psd-tools) to read single layers of the PSD sources.
"""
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
# Skill, class and menu icons: glyphs from Lorc's icon set (set.number), cut into a metal plate.
GLYPHS = {
    # Vanguard
    "v_strike": "1.3", "v_mastery": "7.96", "v_twin": "1.2", "v_whirl": "4.97", "v_bleed": "5.12", "v_execute": "1.81",
    "v_frenzy": "2.96", "v_storm": "5.79",
    "v_bash": "8.36", "v_charge": "8.87", "v_heavy": "2.24", "v_slam": "6.3", "v_leap": "2.56", "v_quake": "5.94",
    "v_avalanche": "3.54",
    "v_hide": "6.94", "v_roar": "2.57", "v_taunt": "1.22", "v_thorn": "5.65", "v_guard": "1.51", "v_break": "1.78",
    "v_undying": "8.9", "v_last": "3.17",
    # Emberweaver
    "e_bolt": "1.24", "e_attune": "6.88", "e_wave": "3.66", "e_ground": "7.10", "e_star": "2.27", "e_pyre": "3.80",
    "e_rain": "1.46", "e_sun": "1.98",
    "e_shard": "4.86", "e_ring": "2.66", "e_ward": "2.13", "e_lance": "6.76", "e_blizzard": "8.86", "e_rime": "2.39",
    "e_orb": "4.61", "e_zero": "3.98",
    "e_dart": "1.12", "e_arc": "2.84", "e_step": "3.2", "e_overload": "5.52", "e_cell": "5.91", "e_tempest": "3.20",
    "e_thunder": "5.75", "e_maelstrom": "8.30",
    # Stalker
    "s_shot": "4.81", "s_keen": "1.11", "s_fan": "1.42", "s_pierce": "2.38", "s_rain": "1.45", "s_rapid": "7.89",
    "s_snipe": "2.22", "s_storm": "8.43",
    "s_caltrop": "7.94", "s_venom": "8.14", "s_snare": "5.98", "s_cloud": "8.24", "s_toxin": "1.83", "s_turret": "7.2",
    "s_blast": "3.45", "s_plague": "8.16",
    "s_step": "6.8", "s_light": "6.84", "s_mark": "6.16", "s_veil": "2.30", "s_smoke": "3.30", "s_blades": "7.35",
    "s_predator": "2.11", "s_focus": "3.91", "s_doom": "8.7",
    # The skills that bring the first three classes' trees to ten
    "v_cleave": "2.93", "v_rend": "1.68", "v_throw": "7.28", "v_momentum": "4.33", "v_shatter": "3.29", "v_wind": "1.9",
    "v_aegis": "8.10",
    "e_pillar": "6.58", "e_phoenix": "8.50", "e_brittle": "5.37", "e_comet": "4.35", "e_burst": "2.40", "e_conduit": "3.14",
    "s_ricochet": "1.44", "s_volley": "8.37", "s_bola": "5.27", "s_mines": "5.13", "s_double": "4.13",
    # Oathknight
    "o_smite": "4.76", "o_devotion": "8.5", "o_zeal": "6.26", "o_rush": "2.31", "o_hammer": "2.25", "o_vengeance": "7.33",
    "o_judgment": "3.21", "o_wrath": "2.55", "o_crusade": "2.58", "o_heavens": "8.49",
    "o_might": "1.29", "o_guard": "1.88", "o_thorns": "8.83", "o_swift": "3.95", "o_mend": "7.49", "o_fire": "3.12",
    "o_warding": "3.100", "o_oathkeeper": "6.92", "o_zealot": "3.38", "o_sanctuary": "4.53",
    "o_bolt": "1.76", "o_bless": "6.86", "o_ward": "3.13", "o_consecrate": "7.47", "o_rebuke": "4.58", "o_grace": "4.80",
    "o_lance": "3.81", "o_brand": "5.24", "o_martyr": "3.77", "o_dawn": "3.49",
    # Gravecaller
    "g_shard": "7.14", "g_marrow": "8.38", "g_teeth": "4.38", "g_ward": "7.67", "g_spear": "5.28", "g_cage": "8.47",
    "g_splinter": "2.63", "g_spirit": "6.18", "g_storm": "5.90", "g_reaper": "1.47",
    "g_frail": "1.1", "g_dim": "2.9", "g_rot": "5.30", "g_siphon": "6.4", "g_dread": "4.43", "g_pest": "5.69",
    "g_hexlore": "3.6", "g_ruin": "1.36", "g_wither": "4.96", "g_pact": "1.19",
    "g_shade": "1.57", "g_command": "1.50", "g_archer": "2.32", "g_feast": "8.26", "g_magus": "1.40", "g_colossus": "5.78",
    "g_frenzy": "5.2", "g_legion": "1.39", "g_revenant": "6.72", "g_army": "1.38",
    # Wildcaller
    "w_gust": "2.36", "w_skybreath": "6.64", "w_hail": "3.70", "w_bolt": "2.2", "w_twister": "1.41", "w_squall": "2.35",
    "w_fork": "6.78", "w_eye": "5.74", "w_stormcraft": "2.19", "w_thunderhead": "5.7",
    "w_rake": "6.20", "w_hide": "6.33", "w_bear": "7.86", "w_maul": "1.31", "w_roar": "4.42", "w_pounce": "2.72",
    "w_feral": "1.21", "w_swipe": "8.29", "w_primal": "4.64", "w_shaker": "3.75",
    "w_brood": "1.99", "w_kin": "2.20", "w_bramble": "2.41", "w_bearpal": "7.85", "w_mend": "2.26", "w_swarm": "2.8",
    "w_howl": "6.59", "w_bark": "2.6", "w_warden": "8.58", "w_stampede": "1.97",
    # Nightblade
    "n_cut": "2.43", "n_finesse": "6.6", "n_flurry": "6.70", "n_fan": "4.45", "n_dance": "3.50", "n_gash": "1.13",
    "n_riposte": "1.52", "n_heart": "1.55", "n_craft": "8.11", "n_thousand": "3.16",
    "n_lunge": "7.36", "n_shroud": "2.68", "n_ambush": "1.23", "n_after": "8.39", "n_mark": "1.16", "n_backstab": "4.9",
    "n_instinct": "6.87", "n_twin": "6.1", "n_coup": "8.40", "n_nightfall": "1.59",
    "n_coat": "4.88", "n_toxic": "1.69", "n_dart": "1.73", "n_smoke": "6.32", "n_caltrop": "5.31", "n_cloud": "8.88",
    "n_hamstring": "5.56", "n_virulence": "2.51", "n_burst": "1.94", "n_trap": "3.26",
    # Shared
    "basic_melee": "7.50", "basic_ranged": "7.95", "basic_magic": "2.1",
    "class_vanguard": "1.80", "class_ember": "4.51", "class_stalker": "4.60",
    "class_oath": "1.5", "class_grave": "8.32", "class_wild": "7.24", "class_night": "6.10",
    "recall": "3.67",
    # Menu bar
    "m_char": "2.67", "m_inv": "6.37", "m_skills": "2.81", "m_quests": "5.85", "m_auto": "7.55", "m_setup": "3.89",
    "m_help": "3.19", "m_speed": "3.1", "m_map": "6.38",
}
# Flare icon sheet indices (8 per row, 64 px). Lists run from plain to grand.
ITEM_ICONS = {
    "sword": [97, 98, 100, 99], "axe2h": [117, 118, 119], "bow": [113, 114, 115],
    "dagger": [96, 97], "offblade": [96], "mace": [109, 110, 111, 101, 102, 103],
    "staff": [106, 107], "wand": [104, 105], "shield": [120, 121, 122, 123],
    "tome": [225], "quiver": [8],
    "helm": [136, 144, 152, 160], "chest": [129, 137, 145, 153, 161], "gloves": [130, 138, 146, 154, 162],
    "boots": [132, 140, 148, 156, 164], "belt": [208],
    "amulet": [212, 213, 214, 215], "ring": [198, 199, 200, 201, 202, 203, 204, 205, 206, 207],
}
MISC_ICONS = {"potion_life": 64, "potion_mana": 65, "gold": 88,
              "gem_sapphire": 68, "gem_emerald": 69, "gem_ruby": 70, "gem_diamond": 71}
# Key prompts (xelu's pack, dark set): icon key -> file stem.
KEYS = {
    "k_lmb": "Mouse_Left", "k_rmb": "Mouse_Right", "k_q": "Q", "k_w": "W", "k_e": "E", "k_r": "R", "k_1": "1", "k_2": "2",
    "k_t": "T", "k_c": "C", "k_i": "I", "k_k": "K", "k_j": "J", "k_m": "M", "k_f": "F", "k_h": "H", "k_esc": "Esc",
    "k_space": "Space", "k_alt": "Alt", "k_shift": "Shift", "k_tab": "Tab",
}
# NPC portraits (details of old oil paintings, public domain): key -> file stem.
FACES = {
    "maren": "frederic_yates1", "tobin": "richard_bergh2",
    "ivar": "nikolai_alexandrowitsch_jaroschenko1", "helga": "alice_pike_barney1",
    "nell": "antonello_messina1", "gurum": "giovanni_battista_tiepolo1",
    "oren": "francisco_zurbaran1", "kara": "velazquez_diego1",
    "ilsa": "alessandro_allori1", "doran": "francesco_hayez1",
}
SKILL_PX, ITEM_PX, KEY_PX, FACE_PX = 64, 64, 48, 160


def lorc(code):
    s, n = code.split(".")
    name = ("Icons8_%02d.png" % int(n)) if s == "8" else ("Icon.%s_%02d.png" % (s, int(n)))
    return os.path.join(PACKS, "x_lorc", "789_Lorc_RPG_icons", name)


def carve(code, plate, size):
    """A glyph cut into the plate: lit along its upper edge, shadowed along its lower one."""
    g = Image.open(lorc(code)).convert("L")
    w = g.size[0]
    g = g.crop((int(w * 0.06), int(w * 0.06), int(w * 0.94), int(w * 0.94)))
    inner = int(size * 0.74)
    g = g.resize((inner, inner), Image.LANCZOS)
    alpha = Image.new("L", (size, size), 0)
    alpha.paste(g, ((size - inner) // 2, (size - inner) // 2))
    out = plate.resize((size, size), Image.LANCZOS).convert("RGBA")
    k = max(1, size // 32)

    def lay(colour, strength, dx, dy):
        layer = Image.new("RGBA", (size, size), colour + (0,))
        a = Image.new("L", (size, size), 0)
        a.paste(alpha.point(lambda v: int(v * strength)), (dx, dy))
        layer.putalpha(a)
        out.alpha_composite(layer)

    lay((0, 0, 0), 0.9, k, k)
    lay((255, 246, 220), 0.5, -1, -1)
    lay((214, 198, 160), 1.0, 0, 0)
    return out


class Atlas:
    def __init__(self, w, h):
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.x = self.y = self.rowh = 0

    def add(self, im):
        w, h = im.size
        if self.x + w > self.im.size[0]:
            self.x, self.y, self.rowh = 0, self.y + self.rowh, 0
        assert self.y + h <= self.im.size[1], "icon atlas is full"
        self.im.paste(im, (self.x, self.y))
        at = (self.x, self.y)
        self.x += w
        self.rowh = max(self.rowh, h)
        return at

    def newline(self):
        self.x, self.y, self.rowh = 0, self.y + self.rowh, 0


def build_icons():
    flare = Image.open(os.path.join(FLARE, "mods/fantasycore/images/icons/icons.png")).convert("RGBA")

    def cell(idx):
        return flare.crop(((idx % 8) * 64, (idx // 8) * 64, (idx % 8) * 64 + 64, (idx // 8) * 64 + 64))

    plate = cell(47)                       # an empty plate from Flare's own icon sheet
    lines = []
    a1 = Atlas(1024, 1024)                 # skills
    for key in sorted(GLYPHS):
        if not key.startswith("m_"):
            x, y = a1.add(carve(GLYPHS[key], plate, SKILL_PX))
            lines.append('    %s = { %d, %d, %d, 1 },' % (key, x, y, SKILL_PX))
    save(a1.im, "ui_icons")
    a1 = Atlas(1024, 512)                  # items (the third atlas)
    placed = {}

    def place(idx):
        if idx not in placed:
            backed = Image.new("RGBA", (64, 64), (0, 0, 0, 255))
            backed.alpha_composite(cell(idx))
            placed[idx] = a1.add(backed)
        return placed[idx]

    item_lines = []
    for base in sorted(ITEM_ICONS):
        keys = []
        for n, idx in enumerate(ITEM_ICONS[base], 1):
            px, py = place(idx)
            key = "%s_%d" % (base, n)
            lines.append('    %s = { %d, %d, %d, 3 },' % (key, px, py, ITEM_PX))
            keys.append('"%s"' % key)
        item_lines.append("    %s = { %s }," % (base, ", ".join(keys)))
    for key in sorted(MISC_ICONS):
        px, py = place(MISC_ICONS[key])
        lines.append('    %s = { %d, %d, %d, 3 },' % (key, px, py, ITEM_PX))
    save(a1.im, "ui_icons3")

    a2 = Atlas(1024, 512)                  # menu glyphs, key prompts, portraits
    for key in sorted(GLYPHS):
        if key.startswith("m_"):
            x, y = a2.add(carve(GLYPHS[key], plate, SKILL_PX))
            lines.append('    %s = { %d, %d, %d, 2 },' % (key, x, y, SKILL_PX))
    a2.newline()
    kdir = os.path.join(PACKS, "x_xelu", "Keyboard & Mouse", "Dark")
    for key in sorted(KEYS):
        im = Image.open(os.path.join(kdir, KEYS[key] + "_Key_Dark.png")).convert("RGBA")
        x, y = a2.add(bleed(resize(im, (KEY_PX, KEY_PX)), 2))
        lines.append('    %s = { %d, %d, %d, 2 },' % (key, x, y, KEY_PX))
    a2.newline()
    pdir = os.path.join(PACKS, "x_pdportraits")
    # The paintings sink into shadow towards the frame, so they sit in the dark panels.
    yy, xx = np.mgrid[0:FACE_PX, 0:FACE_PX].astype(np.float32)
    rad = np.hypot((xx - FACE_PX / 2 + 0.5) / (FACE_PX / 2), (yy - FACE_PX / 2 + 0.5) / (FACE_PX / 2))
    shade = np.clip(1.08 - 0.42 * np.clip(rad - 0.55, 0, 1) ** 1.3 * 2.2, 0.35, 1.0)[..., None]
    for key in sorted(FACES):
        im = resize(Image.open(os.path.join(pdir, FACES[key] + ".png")).convert("RGBA"), (FACE_PX, FACE_PX))
        arr = np.asarray(im).astype(np.float32)
        arr[..., :3] = np.clip(arr[..., :3] * shade, 0, 255)
        im = Image.fromarray(arr.astype(np.uint8), "RGBA")
        x, y = a2.add(bleed(im, 2))
        lines.append('    face_%s = { %d, %d, %d, 2 },' % (key, x, y, FACE_PX))
    save(a2.im, "ui_icons2")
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
            "", "-- Icons: x, y, size and which atlas (1 = skills, 2 = menu glyphs, keys and portraits, 3 = items).",
            'A.iconAtlas = { { "ui_icons", 1024, 1024 }, { "ui_icons2", 1024, 512 }, { "ui_icons3", 1024, 512 } }',
            "A.icons = {"] + icons + ["}",
            "", "-- Item icons per base type, from plain to grand.",
            "A.itemIcons = {"] + items + ["}", ""]
    with open(LUA, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print("UIArt.lua written, %d textures" % len(tex_lines))


if __name__ == "__main__":
    main()
