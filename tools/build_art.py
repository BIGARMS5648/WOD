#!/usr/bin/env python3
"""Builds the addon's TGA textures and Art.lua from the free asset packs listed in CREDITS.md.

Usage: python3 tools/build_art.py <downloads dir> <flare-game checkout> [preview dir]

The downloads dir is expected to hold the extracted packs under the folder names used below.
Townsfolk and the items lying on the ground come from the flare-game checkout.
Output goes to AshenAbyss/Art/*.tga and AshenAbyss/Art.lua.
"""
import math
import os
import sys

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None

SRC = sys.argv[1]
FLARE = os.path.join(sys.argv[2], "mods", "fantasycore")
PREVIEW = sys.argv[3] if len(sys.argv) > 3 else None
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
# key, layers, attack frames (the classic layered hero sheet: only the cultists still use it)
HEROES = [
    ("cultist", dict(body=HERO + "clothes.png", head=HERO + "male_head3.png",
                     main=HERO + "greatstaff.png"), [24, 25, 26, 27]),
]
# The seven heroes are dressed from Flare's avatar layers: key, body, what is worn in each slot,
# attack frames (12-15 swing, 24-27 cast, 28-31 shoot), tint.
SWING, CAST, SHOOT = [12, 13, 14, 15], [24, 25, 26, 27], [28, 29, 30, 31]
AVATARS = [
    ("hero_vanguard", "male", dict(head="head_short", chest="chain_cuirass", legs="chain_greaves", feet="chain_boots",
                                   hands="chain_gloves", main="longsword", off="shield"), SWING, None),
    ("hero_oath", "male", dict(head="plate_helm", chest="plate_cuirass", legs="plate_greaves", feet="plate_boots",
                               hands="plate_gauntlets", main="mace", off="kite_shield"), SWING, None),
    ("hero_ember", "female", dict(head="head_long", chest="mage_vest_alt2", legs="mage_skirt_alt2", feet="mage_boots_alt2",
                                  hands="mage_sleeves_alt2", main="staff"), CAST, None),
    ("hero_grave", "male", dict(head="mage_hood_alt1", chest="mage_vest_alt1", legs="mage_skirt_alt1", feet="mage_boots_alt1",
                                hands="mage_sleeves_alt1", main="rod"), CAST, (0.8, 0.82, 0.95)),
    ("hero_stalker", "male", dict(head="head_short", chest="leather_chest", legs="leather_pants", feet="leather_boots",
                                  hands="leather_gloves", main="longbow"), SHOOT, None),
    ("hero_wild", "female", dict(head="head_long", chest="cloth_shirt", legs="leather_pants", feet="cloth_sandals",
                                 hands="default_hands", main="staff"), CAST, None),
    ("hero_night", "male", dict(head="leather_hood", chest="leather_chest", legs="leather_pants", feet="leather_boots",
                                hands="leather_gloves", main="dagger"), SWING, (0.72, 0.72, 0.9)),
]
AVATAR_CELL = 320
HERO_PPT = 80.0     # Flare's avatars are rendered larger than the classic sheets
# Where each of Flare's animations sits on the classic 32-frame row.
AVATAR_LAYOUT = [("stance", 4, 0), ("run", 8, 4), ("swing", 4, 12), ("block", 2, 16), ("die", 6, 18), ("cast", 4, 24),
                 ("shoot", 4, 28)]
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


def avatar_layer_order():
    """Draw order of the equipment slots for each facing, from Flare's engine settings."""
    names = ["SW", "W", "NW", "N", "NE", "E", "SE", "S"]
    order = {}
    with open(os.path.join(FLARE, "engine", "hero_layers.txt"), encoding="utf-8") as f:
        for ln in f:
            if ln.startswith("layer="):
                parts = ln.strip()[6:].split(",")
                order[names.index(parts[0])] = parts[1:]
    return order


def compose_avatar(gender, parts, tint):
    """Lays Flare's packed equipment layers out as a classic sheet: 32 frames by 8 facings."""
    order = avatar_layer_order()
    layers = {slot: flare_anim("animations/avatar/%s/%s.txt" % (gender, name)) for slot, name in parts.items()}
    c = AVATAR_CELL
    ax, ay = c // 2, round(c * ANCHOR_Y)
    sheet = Image.new("RGBA", (32 * c, 8 * c), (0, 0, 0, 0))
    for d in range(8):
        for anim, n, base in AVATAR_LAYOUT:
            for f in range(n):
                cell = Image.new("RGBA", (c, c), (0, 0, 0, 0))
                for slot in order[d]:
                    if slot in layers:
                        img, frames = layers[slot]
                        fr = frames.get((anim, f, d))
                        if fr:
                            x, y, w, h, ox, oy = fr
                            piece = Image.new("RGBA", (c, c), (0, 0, 0, 0))
                            piece.paste(img.crop((x, y, x + w, y + h)), (ax - ox, ay - oy))
                            cell = Image.alpha_composite(cell, piece)
                sheet.paste(cell, ((base + f) * c, d * c))
    if tint:
        arr = np.asarray(sheet).astype(np.float32)
        for i in range(3):
            arr[..., i] *= tint[i]
        sheet = Image.fromarray(arr.astype(np.uint8), "RGBA")
    return sheet


def pack_avatar(key, sheet, fw, attack, die, ppt):
    """Packs a hero tightly: every frame is cropped to what it shows and remembers where its feet are.
    A swung sword or a body on the ground reaches far past a standing figure, so equal cells would
    waste most of the texture."""
    order = STANCE + RUN + attack + die
    ax, ay = fw // 2, round(fw * ANCHOR_Y)
    pieces = []
    for d in range(8):
        for f in order:
            cell = sheet.crop((f * fw, d * fw, (f + 1) * fw, (d + 1) * fw))
            ys, xs = np.where(np.array(cell)[:, :, 3] > 6)
            if len(xs) == 0:
                x0, y0, x1, y1 = ax, ay, ax + 1, ay + 1
            else:
                x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
            pieces.append((cell.crop((x0, y0, x1, y1)), ax - x0, ay - y0))
    size = 1024

    def shelf(sc):
        x, y, rowh, out = 1, 1, 0, {}
        for i in sorted(range(len(pieces)), key=lambda i: -pieces[i][0].height):
            im = pieces[i][0]
            w, h = max(1, round(im.width * sc)), max(1, round(im.height * sc))
            if x + w + 2 > size:
                x, y, rowh = 1, y + rowh + 2, 0
            if y + h + 2 > size:
                return None
            out[i] = (x, y, w, h)
            x += w + 2
            rowh = max(rowh, h)
        return out

    lo, hi = 0.2, 1.0
    for _ in range(20):
        mid = (lo + hi) / 2
        if shelf(mid):
            lo = mid
        else:
            hi = mid
    sc = lo
    placed = shelf(sc)
    atlas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    frames = []
    for i, (im, ox, oy) in enumerate(pieces):
        x, y, w, h = placed[i]
        atlas.paste(resize(im, (w, h)), (x, y))
        frames.append("{%d,%d,%d,%d,%.1f,%.1f}" % (x, y, w, h, ox * sc, oy * sc))
    save_tga(bleed(atlas, 3), "spr_" + key)
    stand = max(pieces[d * 14][2] for d in range(8))        # head height of the standing figure
    th = stand / ppt / 0.9
    print("sprite %-14s packed, scale %.2f, stands %d px" % (key, sc, stand))
    return ('    %s = { file = "spr_%s", W = %d, H = %d, packed = true, k = %.5f, tw = %.3f, th = %.3f, ax = 0.5, ay = 0.9,\n'
            '        frames = { %s } },' % (key, key, size, size, 1 / (ppt * sc), th, th, ", ".join(frames)))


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
# Flare's packed sprites: townsfolk and loot
# ---------------------------------------------------------------------------
FLARE_PPT = 108.0    # pixels per world tile for Flare's full-size renders, matched to the heroes' height


def flare_anim(rel):
    """Reads a Flare animation file: the sheet and {(animation, frame, facing): (x, y, w, h, ox, oy)}."""
    img, anim, frames = None, None, {}
    with open(os.path.join(FLARE, rel), encoding="utf-8", errors="ignore") as f:
        for ln in f:
            ln = ln.strip()
            if ln.startswith("INCLUDE "):
                return flare_anim(ln[8:].strip())
            if ln.startswith("image="):
                img = Image.open(os.path.join(FLARE, ln[6:])).convert("RGBA")
            elif ln.startswith("["):
                anim = ln[1:-1]
            elif ln.startswith("frame="):
                v = [int(x) for x in ln[6:].split(",")]
                frames[(anim, v[0], v[1])] = tuple(v[2:])
    return img, frames


def flare_cell(img, fr, size=320, anchor=(160, 250)):
    x, y, w, h, ox, oy = fr
    cell = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cell.paste(img.crop((x, y, x + w, y + h)), (anchor[0] - ox, anchor[1] - oy))
    return cell


# key, animation file. Four frames of the idle stance, facing the camera.
NPCS = [("woman1", "peasant_woman1"), ("woman2", "peasant_woman2"), ("man1", "peasant_man1"),
        ("man2", "peasant_man2"), ("guild", "guild_man"), ("trader", "wandering_trader")]
NPC_FACING = 6


def pack_npcs():
    cells = []
    for key, name in NPCS:
        img, frames = flare_anim("animations/npcs/%s.txt" % name)
        count = max(k[1] for k in frames) + 1
        for i in range(4):
            f = (i * count) // 4
            cells.append(flare_cell(img, frames[("stance", f, NPC_FACING)]))
    alpha = np.max(np.stack([np.array(c)[:, :, 3] for c in cells]), axis=0)
    ys, xs = np.where(alpha > 6)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    bw, bh = x1 - x0, y1 - y0
    W, H, cols = 1024, 512, 8
    cw, ch = W // cols, H // 3
    s = min(1.0, (cw - 2) / bw, (ch - 2) / bh)
    sw, sh = round(bw * s), round(bh * s)
    atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for i, c in enumerate(cells):
        c = c.crop((x0, y0, x1, y1))
        if s < 1.0:
            c = resize(c, (sw, sh))
        atlas.paste(c, ((i % cols) * cw + 1, (i // cols) * ch + 1))
    save_tga(bleed(atlas, 3), "spr_npcs")
    print("npcs bbox %dx%d scale %.2f" % (bw, bh, s))
    out = ["-- Townsfolk: four idle frames each, facing the camera.",
           "ns.ART.npcs = { file = \"spr_npcs\", W = %d, H = %d, cols = %d, cw = %d, ch = %d, sw = %d, sh = %d, "
           "tw = %.3f, th = %.3f, ax = %.3f, ay = %.3f," % (W, H, cols, cw, ch, sw, sh, bw / FLARE_PPT, bh / FLARE_PPT,
                                                           (160 - x0) / bw, (250 - y0) / bh),
           "    index = { %s } }" % ", ".join("%s = %d" % (k, i) for i, (k, _) in enumerate(NPCS))]
    return out


def pack_shrine():
    """Standing stones for shrines: two makes, three frames of their glow each."""
    cells = []
    for name in ("return_obelisk1", "return_obelisk2"):
        img, frames = flare_anim("animations/npcs/%s.txt" % name)
        for f in (0, 2, 4):
            cells.append(flare_cell(img, frames[("stance", f, 0)]))
    alpha = np.max(np.stack([np.array(c)[:, :, 3] for c in cells]), axis=0)
    ys, xs = np.where(alpha > 6)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    bw, bh = x1 - x0, y1 - y0
    cw, ch = 84, 128
    sc = min(1.0, (cw - 2) / bw, (ch - 2) / bh)
    w, h = round(bw * sc), round(bh * sc)
    atlas = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
    for i, c in enumerate(cells):
        atlas.paste(resize(c.crop((x0, y0, x1, y1)), (w, h)), (i * cw + 1, 1))
    save_tga(bleed(atlas, 3), "obj_shrine")
    return ["-- Shrines: two makes of standing stone, three frames each.",
            "ns.ART.shrine = { file = \"obj_shrine\", W = 512, H = 128, cw = %d, sw = %d, sh = %d, tw = %.3f, th = %.3f, "
            "ax = %.3f, ay = %.3f }" % (cw, w, h, bw / FLARE_PPT, bh / FLARE_PPT, (160 - x0) / bw, (250 - y0) / bh)]


# What lies on the ground for each item base, potion and heap of gold: key -> Flare loot animation.
LOOT = dict(sword="longsword", axe2h="battle_axe", bow="longbow", staff="greatstaff", wand="wand", shield="shield",
            tome="book", quiver="pouch", helm="pouch", chest="steel_armor", gloves="clothes", boots="boots", belt="belt",
            amulet="gem", ring="ring", life="hp_potion", mana="mp_potion", gold1="coins5", gold2="coins25",
            gold3="coins100", mace="mace", dagger="dagger", rod="rod", hammer="war_hammer", club="club",
            buckler="buckler", greatsword="greatsword", shortbow="shortbow", leather="leather_armor", scroll="scroll")


def pack_loot():
    W = H = 512
    cols, cell = 8, 64
    atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    lines = ["-- Items lying on the ground: key = { x, y, w, h, anchor x, anchor y, width in tiles, height in tiles }.",
             "ns.ART.loot = { file = \"obj_loot\", W = %d, H = %d, items = {" % (W, H)]
    for i, key in enumerate(sorted(LOOT)):
        img, frames = flare_anim("animations/loot/%s.txt" % LOOT[key])
        last = max(k[1] for k in frames if k[2] == 0)
        x, y, w, h, ox, oy = frames[("power", last, 0)]
        piece = img.crop((x, y, x + w, y + h))
        s = min(1.0, (cell - 2) / w, (cell - 2) / h)
        sw, sh = max(1, round(w * s)), max(1, round(h * s))
        if s < 1.0:
            piece = resize(piece, (sw, sh))
        px, py = (i % cols) * cell + 1, (i // cols) * cell + 1
        atlas.paste(piece, (px, py))
        lines.append("    %s = { %d, %d, %d, %d, %.3f, %.3f, %.3f, %.3f }," % (
            key, px, py, sw, sh, ox / w, oy / h, w / FLARE_PPT, h / FLARE_PPT))
    save_tga(bleed(atlas, 3), "obj_loot")
    lines.append("} }")
    return lines


# Things in flight, drawn for each of the eight headings: key -> Flare power animation.
PROJECTILES = [("arrow", "arrows"), ("knife", "throw_knife"), ("axe", "throw_axe"), ("ice", "icicle"),
               ("fire", "fireball"), ("spear", "spear"), ("bola", "bolas"), ("spit", "spit"), ("bolt", "lightning"),
               ("stone", "stone")]


def pack_projectiles():
    W = H = 1024
    cell = 64
    atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    lines = ["-- Things in flight: three frames for each of eight headings, in 64 px cells. A kind starts at",
             "-- cell index * 24; w and h are a cell's size in tiles.",
             "ns.ART.proj = { file = \"fx_proj\", W = %d, H = %d, cell = %d, cols = %d, kinds = {" % (W, H, cell, W // cell)]
    for t, (key, name) in enumerate(PROJECTILES):
        img, frames = flare_anim("animations/powers/%s.txt" % name)
        count = max(k[1] for k in frames) + 1
        pieces = []
        for d in range(8):
            for i in range(3):
                x, y, w, h, ox, oy = frames[("power", (i * count) // 3, d)]
                pieces.append(img.crop((x, y, x + w, y + h)))
        bw, bh = max(p.width for p in pieces), max(p.height for p in pieces)
        sc = min(1.0, (cell - 2) / bw, (cell - 2) / bh)
        for i, piece in enumerate(pieces):
            w, h = max(1, round(piece.width * sc)), max(1, round(piece.height * sc))
            if sc < 1.0:
                piece = resize(piece, (w, h))
            idx = t * 24 + i
            cx, cy = (idx % (W // cell)) * cell, (idx // (W // cell)) * cell
            atlas.paste(piece, (cx + (cell - w) // 2, cy + (cell - h) // 2))
        lines.append("    %s = { index = %d, size = %.3f }," % (key, t, cell / sc / FLARE_PPT))
    save_tga(bleed(atlas, 3), "fx_proj")
    lines.append("} }")
    return lines


# Effects that play out on the ground or stand up from it: key, Flare power animation, cell size,
# additive (light) or painted.
GROUND_FX = [
    ("strike", "thunderstrike", (120, 344), True), ("quake", "quake", (256, 140), False),
    ("frost", "freeze", (128, 134), False), ("blast", "blast", (256, 166), True), ("mend", "heal", (128, 126), True),
    ("barrier", "shield", (112, 128), True), ("spikes", "spikes", (68, 128), False), ("mist", "dark_mist", (192, 161), False),
    ("gore", "rupture", (128, 111), False), ("sigil", "runes", (192, 94), True), ("caltrops", "caltrops", (64, 63), False),
    ("trap", "bear_trap", (96, 62), False),
]


def pack_ground_fx():
    out = []
    for key, name, (cw, ch), additive in GROUND_FX:
        img, frames = flare_anim("animations/powers/%s.txt" % name)
        count = max(k[1] for k in frames if k[2] == 0) + 1
        cells = []
        for f in range(count):
            cells.append(flare_cell(img, frames[("power", f, 0)], 900, (450, 760)))
        alpha = np.max(np.stack([np.array(c)[:, :, 3] for c in cells]), axis=0)
        ys, xs = np.where(alpha > 6)
        x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
        bw, bh = x1 - x0, y1 - y0
        sc = min(1.0, (cw - 2) / bw, (ch - 2) / bh)
        w, h = max(1, round(bw * sc)), max(1, round(bh * sc))
        cols = min(count, 1024 // cw)
        rows = math.ceil(count / cols)
        W = 2 ** math.ceil(math.log2(cols * cw))
        H = 2 ** math.ceil(math.log2(rows * ch))
        atlas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        for i, c in enumerate(cells):
            c = resize(c.crop((x0, y0, x1, y1)), (w, h))
            atlas.paste(c, ((i % cols) * cw + 1, (i // cols) * ch + 1))
        save_tga(bleed(atlas, 3), "fx_" + key)
        # ax, ay: where the ground point sits inside a frame; size: frame width in tiles.
        out.append('    %s = { file = "fx_%s", W = %d, H = %d, cw = %d, ch = %d, sw = %d, sh = %d, cols = %d, frames = %d, '
                   'ax = %.3f, ay = %.3f, size = %.3f, add = %s },'
                   % (key, key, W, H, cw, ch, w, h, cols, count, (450 - x0) / bw, (760 - y0) / bh, bw / FLARE_PPT,
                      "true" if additive else "false"))
    return ["-- Effects on the ground: frames laid out in cells of cw x ch, of which sw x sh is drawn.",
            "ns.ART.ground = {"] + out + ["}"]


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
# Check boxes (RPG GUI construction kit). The rest of the interface art comes from build_ui.py.
# ---------------------------------------------------------------------------
GUI = "assets4/gui/_archive.png"
GUI_PIECES = [
    # key, crop box, output size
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


def main():
    out = ["-- Generated by tools/build_art.py. Do not edit by hand.",
           "local ADDON, ns = ...",
           'local PATH = "Interface\\\\AddOns\\\\" .. ns.ADDON .. "\\\\Art\\\\"',
           "ns.ART = { path = PATH }",
           "", "-- Animated sprites: 8 facings x 14 frames (stance 2, run 4, attack 4, die 4). Packed sprites list",
           "-- every frame as { x, y, w, h, feet x, feet y } in texture pixels; k is tiles per pixel.",
           "ns.ART.sprites = {"]
    for key, path, fw, attack, die, ppt in CREATURES:
        out.append(pack_creature(key, load(path), fw, attack, die, ppt))
    for key, layers, attack in HEROES:
        out.append(pack_creature(key, compose_hero(layers), 128, attack, [20, 21, 22, 23], PPT))
    for key, gender, parts, attack, tint in AVATARS:
        out.append(pack_avatar(key, compose_avatar(gender, parts, tint), AVATAR_CELL, attack, [20, 21, 22, 23], HERO_PPT))
    out += ["}", "", "-- Flipbook effects.", "ns.ART.fx = {"]
    for key, path, count, cell in FLIPBOOKS:
        out.append(pack_flipbook(key, path, count, cell))
    out += ["}", "", "-- Single textures.", "ns.ART.tex = {"]
    for key, name, size in PARTICLES:
        out.append(pack_particle(key, name, size))
    out += pack_gui()
    out += ["}", ""]
    out += pack_npcs() + [""] + pack_loot() + [""] + pack_shrine() + [""] + pack_projectiles() + [""] + pack_ground_fx()
    out += ["",
            "function ns.ART.File(name)", '    return PATH .. name .. ".tga"', "end", ""]
    with open(LUA, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print("wrote %d textures, %.1f MB" % (len(os.listdir(OUT)), total / 1e6))


if __name__ == "__main__":
    main()
