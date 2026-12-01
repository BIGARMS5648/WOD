#!/usr/bin/env python3
"""Builds the addon's TGA textures and Art.lua from the free asset packs listed in CREDITS.md.

Usage: python3 tools/build_art.py <downloads dir> [preview dir]

The downloads dir is expected to hold the extracted packs under the folder names used below.
Output goes to AshenAbyss/Art/*.tga and AshenAbyss/Art.lua.
"""
import math
import os
import sys

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

SRC = sys.argv[1]
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AshenAbyss", "Art")
LUA = os.path.join(ROOT, "AshenAbyss", "Art.lua")
os.makedirs(OUT, exist_ok=True)

PPT = 44.0          # sprite pixels per world tile at native resolution
ANCHOR_Y = 0.77     # feet line inside a native frame


def load(path):
    return Image.open(os.path.join(SRC, path)).convert("RGBA")


def save_tga(im, name):
    im.save(os.path.join(OUT, name + ".tga"))
    if PREVIEW:
        bg = Image.new("RGB", im.size, (58, 60, 68))
        bg.paste(im, (0, 0), im)
        bg.save(os.path.join(PREVIEW, name + ".png"))


def resize(im, size):
    """Alpha-correct Lanczos resize."""
    return im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def bleed(im, iters=6):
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
        known |= new
    arr[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


# ---------------------------------------------------------------------------
# Creature and hero sprite atlases
# ---------------------------------------------------------------------------
STANCE, RUN = [0, 2], [4, 6, 8, 10]
HERO = "assets2/hero/x/isometric_hero/"
HEROINE = "assets2/heroine/x/isometric_heroine/"

# key, source, native frame size, attack frames, death frames, pixels-per-tile
CREATURES = [
    ("zombie", "assets3/zombie/_archive.png", 128, [12, 14, 16, 18], [24, 25, 26, 27], PPT),
    ("skeleton", "assets2/skeleton/_archive.png", 128, [12, 13, 14, 15], [24, 25, 26, 27], PPT),
    ("goblin", "assets2/goblin/_archive.png", 128, [12, 14, 16, 18], [36, 37, 38, 39], PPT),
    ("ant", "assets3/iceant/_archive.png", 128, [12, 13, 14, 15], [24, 26, 28, 31], PPT),
    ("slime", "assets2/slime/_archive.png", 128, [14, 16, 18, 20], [30, 31, 32, 33], PPT),
    ("orc_archer", "assets3/orc_archer/_archive.png", 128, [24, 25, 26, 27], [20, 21, 22, 23], PPT),
    ("orc_heavy", "assets3/orc_heavy/_archive.png", 128, [12, 13, 14, 15], [20, 21, 22, 23], PPT),
    ("spider", "assets3/spider/_archive.png", 128, [12, 13, 14, 15], [20, 21, 22, 23], PPT),
    ("bear", "assets3/werebear_white/_archive.png", 128, [24, 25, 26, 27], [20, 21, 22, 23], PPT),
    ("minotaur", "assets3/minotaur/_archive.png", 128, [12, 13, 14, 15], [20, 21, 22, 23], PPT),
    ("demon", "assets2/demon/_archive.png", 256, [12, 14, 16, 19], [33, 36, 39, 41], 62.0),
]
# key, layers, attack frames
HEROES = [
    ("hero_vanguard", dict(body=HERO + "steel_armor.png", head=HERO + "male_head1.png",
                           main=HERO + "longsword.png", off=HERO + "shield.png"), [12, 13, 14, 15]),
    ("hero_ember", dict(body=HEROINE + "clothes.png", head=HEROINE + "head_long.png",
                        main=HEROINE + "staff.png"), [24, 25, 26, 27]),
    ("hero_stalker", dict(body=HERO + "leather_armor.png", head=HERO + "male_head2.png",
                          main=HERO + "longbow.png"), [28, 29, 30, 31]),
    ("cultist", dict(body=HERO + "clothes.png", head=HERO + "male_head3.png",
                     main=HERO + "greatstaff.png"), [24, 25, 26, 27]),
]
# Draw order of the layered hero per facing (rows: W, NW, N, NE, E, SE, S, SW).
LAYER_ORDER = {
    0: ("off", "body", "head", "main"),
    1: ("main", "body", "head", "off"),
    2: ("main", "body", "head", "off"),
    3: ("main", "body", "head", "off"),
    4: ("main", "body", "head", "off"),
    5: ("body", "head", "main", "off"),
    6: ("off", "body", "head", "main"),
    7: ("off", "body", "head", "main"),
}


def compose_hero(layers):
    imgs = {k: load(p) for k, p in layers.items()}
    w, h = imgs["body"].size
    fh = h // 8
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for d in range(8):
        row = Image.new("RGBA", (w, fh), (0, 0, 0, 0))
        for name in LAYER_ORDER[d]:
            if name in imgs:
                row = Image.alpha_composite(row, imgs[name].crop((0, d * fh, w, (d + 1) * fh)))
        out.paste(row, (0, d * fh))
    return out


def pack_creature(key, sheet, fw, attack, die, ppt):
    order = STANCE + RUN + attack + die
    frames = []
    for d in range(8):
        for f in order:
            frames.append(sheet.crop((f * fw, d * fw, (f + 1) * fw, (d + 1) * fw)))
    alpha = np.max(np.stack([np.array(fr)[:, :, 3] for fr in frames]), axis=0)
    ys, xs = np.where(alpha > 6)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    bw, bh = x1 - x0, y1 - y0
    n = len(frames)
    best = None
    for size in ((1024, 512), (1024, 1024)):
        for cols in range(8, 24):
            rows = math.ceil(n / cols)
            s = min(1.0, (size[0] / cols - 2) / bw, (size[1] / rows - 2) / bh)
            if s <= 0:
                continue
            # Prefer the larger scale; among near-equal scales prefer the smaller texture.
            score = s - (0.04 if size[1] == 1024 else 0)
            if best is None or score > best[0]:
                best = (score, s, size, cols, rows)
    _, s, size, cols, rows = best
    sw, sh = max(1, round(bw * s)), max(1, round(bh * s))
    cw, ch = size[0] // cols, size[1] // rows
    atlas = Image.new("RGBA", size, (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        cell = fr.crop((x0, y0, x1, y1))
        if s < 1.0:
            cell = resize(cell, (sw, sh))
        atlas.paste(cell, ((i % cols) * cw + 1, (i // cols) * ch + 1))
    save_tga(bleed(atlas, 3), "spr_" + key)
    ax = (fw * 0.5 - x0) / bw
    ay = (fw * ANCHOR_Y - y0) / bh
    print("sprite %-14s bbox %3dx%-3d scale %.2f atlas %dx%d cols %d" % (key, bw, bh, s, size[0], size[1], cols))
    return ('    %s = { file = "spr_%s", W = %d, H = %d, cols = %d, cw = %d, ch = %d, sw = %d, sh = %d, '
            'tw = %.3f, th = %.3f, ax = %.3f, ay = %.3f },'
            % (key, key, size[0], size[1], cols, cw, ch, sw, sh, bw / ppt, bh / ppt, ax, ay))


# ---------------------------------------------------------------------------
# Effect flipbooks (16 frames, 4x4)
# ---------------------------------------------------------------------------
VFX = "assets/rpgvfx/x/rpg_vfx_pack/"
FLIPBOOKS = [
    ("fire_burst", "32_frames/vfx_sequence_x32_fire_3.png", 32, 128),
    ("explosion", "32_frames/vfx_sequence_x32_explosion_1.png", 32, 128),
    ("cold_burst", "32_frames/vfx_sequence_x32_water.png", 32, 128),
    ("poison_burst", "32_frames/vfx_sequence_x32_earth_2.png", 32, 128),
    ("void_burst", "16_frames/vfx_sequence_x16_chaos.png", 16, 128),
    ("gold_burst", "16_frames/vfx_sequence_x16_impact_divine_2.png", 16, 128),
    ("hit", "16_frames/vfx_sequence_x16_impact_air_1.png", 16, 64),
    ("blood", "16_frames/vfx_sequence_x16_blood.png", 16, 64),
    ("ice_hit", "16_frames/vfx_sequence_x16_impact_water_1.png", 16, 64),
    ("leaf_hit", "16_frames/vfx_sequence_x16_impact_earth_1.png", 16, 64),
    ("fire_orb", "64_frames/vfx_sequence_x64_fire_3.png", 64, 64),
    ("fire_big", "64_frames/vfx_sequence_x64_fire_5.png", 64, 128),
    ("void_orb", "64_frames/vfx_sequence_x64_chaos.png", 64, 64),
    ("portal", "64_frames/vfx_sequence_x64_chaos_2.png", 64, 128),
    ("portal_gold", "64_frames/vfx_sequence_x64_divine.png", 64, 128),
    ("ring", "32_frames/vfx_sequence_x32_air_3.png", 32, 128),
    ("tornado", "64_frames/vfx_sequence_x64_tornado.png", 64, 128),
    ("flame", "64_frames/vfx_sequence_x64_fire_1.png", 64, 64),
    ("sparkle", "64_frames/vfx_sequence_x64_water_1.png", 64, 64),
]


def pack_flipbook(key, path, count, cell):
    sheet = load(VFX + path)
    w, h = sheet.size
    rows = count // 8
    fw, fh = w // 8, h // rows
    atlas = Image.new("RGBA", (cell * 4, cell * 4), (0, 0, 0, 0))
    for i in range(16):
        f = min(count - 1, int(round(i * (count - 1) / 15.0)))
        fr = sheet.crop(((f % 8) * fw, (f // 8) * fh, (f % 8 + 1) * fw, (f // 8 + 1) * fh))
        fr = resize(fr, (cell, cell))
        atlas.paste(fr, ((i % 4) * cell, (i // 4) * cell))
    save_tga(bleed(atlas, 2), "fx_" + key)
    return '    %s = { file = "fx_%s", cols = 4, rows = 4, frames = 16 },' % (key, key)


# ---------------------------------------------------------------------------
# Single particle textures (white on alpha, tinted in game)
# ---------------------------------------------------------------------------
KENNEY = "assets/kenney_particles/x/PNG/"
PARTICLES = [
    ("glow", "circle_05", 128), ("ring", "circle_02", 256), ("ringsoft", "circle_01", 256),
    ("dirt", "dirt_02", 128), ("fireblob", "fire_01", 128), ("burst", "muzzle_02", 128),
    ("flare", "flare_01", 128), ("light", "light_01", 256), ("disc", "light_03", 128),
    ("rune", "magic_02", 256), ("rune2", "magic_01", 256), ("star", "magic_05", 128),
    ("scorch", "scorch_03", 256), ("claw", "scratch_01", 128),
    ("slash", "slash_01", 256), ("slash2", "slash_04", 256),
    ("smoke", "smoke_04", 128), ("smoke2", "smoke_08", 128), ("smokering", "smoke_10", 128),
    ("bolt", "spark_05", 256), ("bolt2", "spark_06", 256), ("beam", "spark_07", 256), ("elec", "spark_02", 128),
    ("glint", "star_06", 128), ("glint2", "star_08", 128),
    ("trace", "trace_01", 128), ("trace2", "trace_03", 128),
    ("twirl", "twirl_01", 256), ("vortex", "twirl_03", 256),
]


def pack_particle(key, name, size):
    im = Image.open(os.path.join(SRC, KENNEY + name + ".png")).convert("RGBA")
    arr = np.array(resize(im, (size, size)))
    # Kenney particles are white shapes; keep brightness as alpha and make colour pure white.
    lum = arr[:, :, :3].max(axis=2).astype(np.float32) / 255.0
    alpha = arr[:, :, 3].astype(np.float32) * lum
    out = np.zeros_like(arr)
    out[:, :, :3] = 255
    out[:, :, 3] = np.clip(alpha, 0, 255).astype(np.uint8)
    # A fully transparent border keeps rotated sampling clean.
    out[0, :, 3] = 0; out[-1, :, 3] = 0; out[:, 0, 3] = 0; out[:, -1, 3] = 0
    save_tga(Image.fromarray(out, "RGBA"), "p_" + key)
    return '    %s = "p_%s",' % (key, key)


# ---------------------------------------------------------------------------
# Ground textures
# ---------------------------------------------------------------------------
GROUNDS = [
    ("cobble", "assets/rock/x/rock_03/rock_03.png"),
    ("slab", "assets/rock/x/rock_02/rock_02.png"),
    ("rocks", "assets/rock/x/rock_01/rock_01.png"),
    ("strata", "assets/rock/x/rock_04/rock_04.png"),
]


def pack_ground(key, path, sat=0.45, target=0.8):
    im = load(path).convert("RGB").resize((512, 512), Image.LANCZOS)
    a = np.asarray(im).astype(np.float32) / 255.0
    lum = (a * np.array([0.299, 0.587, 0.114], np.float32)).sum(-1, keepdims=True)
    a = lum + (a - lum) * sat
    a = a * (target / float(lum.mean()))
    out = np.zeros((512, 512, 4), np.uint8)
    out[:, :, :3] = np.clip(a * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 3] = 255
    save_tga(Image.fromarray(out, "RGBA"), "g_" + key)
    return '    g_%s = "g_%s",' % (key, key)


# ---------------------------------------------------------------------------
# Interface pieces (RPG GUI construction kit) and the treasure chest
# ---------------------------------------------------------------------------
GUI = "assets4/gui/_archive.png"
GUI_PIECES = [
    # key, crop box, output size
    ("ui_panel", (117, 450, 199, 532), (128, 128)),
    ("ui_slot", (38, 487, 84, 533), (64, 64)),
    ("ui_button", (13, 126, 298, 182), (256, 64)),
    ("ui_button_off", (13, 360, 298, 416), (256, 64)),
    ("ui_check_off", (148, 13, 172, 37), (32, 32)),
    ("ui_check_on", (148, 56, 176, 81), (32, 32)),
]


def pack_gui():
    sheet = load(GUI)
    lines = []
    for key, box, size in GUI_PIECES:
        piece = resize(sheet.crop(box), size)
        save_tga(bleed(piece, 2), key)
        lines.append('    %s = "%s",' % (key, key))
    return lines


def pack_chest():
    """The chest render sits on an opaque black backdrop: remove the connected background."""
    from PIL import ImageDraw
    im = load("assets4/chest/_archive.png").convert("RGB")
    mask = Image.new("L", im.size, 255)
    work = im.copy()
    key = (255, 0, 255)
    w, h = im.size
    for seed in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (w // 2, h - 1), (0, h // 2), (w - 1, h // 2)):
        if work.getpixel(seed) != key:
            ImageDraw.floodfill(work, seed, key, thresh=26)
    arr = np.array(work)
    bg = (arr[:, :, 0] == 255) & (arr[:, :, 1] == 0) & (arr[:, :, 2] == 255)
    out = np.dstack([np.array(im), np.where(bg, 0, 255).astype(np.uint8)])
    cut = Image.fromarray(out, "RGBA")
    cut = cut.crop(cut.getbbox())
    side = max(cut.size)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(cut, ((side - cut.size[0]) // 2, side - cut.size[1]))
    save_tga(bleed(resize(sq, (128, 128)), 2), "obj_chest")
    return '    chest = { file = "obj_chest" },'


def pack_waygate():
    src = load("assets2/teleport/_archive.png")
    atlas = Image.new("RGBA", (256, 1024), (0, 0, 0, 0))
    atlas.paste(src, (0, 0))
    save_tga(bleed(atlas, 3), "obj_waygate")
    return '    waygate = { file = "obj_waygate", frames = 5, fh = 128, H = 1024 },'


def main():
    out = ["-- Generated by tools/build_art.py. Do not edit by hand.",
           "local ADDON, ns = ...",
           'local PATH = "Interface\\\\AddOns\\\\" .. ns.ADDON .. "\\\\Art\\\\"',
           "ns.ART = { path = PATH }",
           "", "-- Animated sprites: 8 facings x 14 frames (stance 2, run 4, attack 4, die 4).",
           "ns.ART.sprites = {"]
    for key, path, fw, attack, die, ppt in CREATURES:
        out.append(pack_creature(key, load(path), fw, attack, die, ppt))
    for key, layers, attack in HEROES:
        out.append(pack_creature(key, compose_hero(layers), 128, attack, [20, 21, 22, 23], PPT))
    out += ["}", "", "-- Flipbook effects.", "ns.ART.fx = {"]
    for key, path, count, cell in FLIPBOOKS:
        out.append(pack_flipbook(key, path, count, cell))
    out += ["}", "", "-- Single textures.", "ns.ART.tex = {"]
    for key, name, size in PARTICLES:
        out.append(pack_particle(key, name, size))
    for key, path in GROUNDS:
        out.append(pack_ground(key, path))
    out += pack_gui()
    out += ["}", "", "ns.ART.objects = {", pack_waygate(), pack_chest(), "}", "",
            "function ns.ART.File(name)", '    return PATH .. name .. ".tga"', "end", ""]
    with open(LUA, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print("wrote %d textures, %.1f MB" % (len(os.listdir(OUT)), total / 1e6))


if __name__ == "__main__":
    main()
