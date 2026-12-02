#!/usr/bin/env python3
"""Builds the quarter-view tile atlases and AshenAbyss/Tiles.lua from Flare's tilesets.

Usage: python3 tools/build_tiles.py <flare-game checkout> [preview dir]

For each tileset this packs the tiles the addon needs (everything the automapping rules can
place, floor variants, chosen props) into half-resolution TGA atlases and writes the tile
rectangles, the converted rules and the prop lists to Tiles.lua.
"""
import math
import os
import sys

from PIL import Image

import flare_tiles as ft

Image.MAX_IMAGE_PIXELS = None

FLARE = sys.argv[1]
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AshenAbyss", "Art")
LUA = os.path.join(ROOT, "AshenAbyss", "Tiles.lua")
SCALE = 0.5
ATLAS_W = 2048


def r(a, b):
    return list(range(a, b + 1))


# What each tileset contributes besides the tiles its rules place.
# props block movement; decor is scenery that can be walked through.
TILESETS = {
    "cave": dict(
        floors=r(16, 31), decor=r(48, 55),
        props=[144, 145, 146, 147, 148, 149, 150, 151, 152, 153, 132, 133, 134, 135],
        small=[144, 145, 146, 150, 151, 152, 132, 133, 134, 135],
        chest=(160, 176), boss=(266, 267), gate=(264, 265), urn=(162, 163), urn_open=(),
        town=dict(tent=[162, 163], fire=[150], crate=[163], logs=[162]),
        themes={}, belt=[],
    ),
    "dungeon": dict(
        floors=[16, 17, 18, 19], decor=r(176, 183),
        props=[110, 111, 128, 129, 130, 131, 118, 120, 146, 147, 151, 194, 197],
        small=[110, 111, 128, 129, 130, 131, 146, 147, 151],
        chest=(144, 160), boss=(288, 289), gate=(264, 265), urn=(146, 147), urn_open=(),
        town=dict(tent=[134, 135], fire=[151], crate=[147], logs=[146]),
        themes={}, belt=[],
    ),
    "grassland": dict(
        floors=r(16, 31), decor=r(112, 127),
        props=r(240, 255) + r(128, 137) + [140, 141, 142],
        small=r(240, 255) + r(128, 131) + [136, 137],
        chest=(76, 77), boss=(297, 298), gate=(264, 265), urn=(96, 98), urn_open=(97, 99),
        # Tents are two tiles: tentA with tentA2 one cell north of it, tentB with tentB2 one cell west.
        town=dict(tentA=[72], tentA2=[73], tentB=[75], tentB2=[74], fire=[102], crate=[96, 98, 99], logs=[100, 101],
                  anvil=[103], rock=r(128, 131), tree=r(252, 255) + r(248, 251), sign=[138, 139], stump=[136, 137]),
        # A cluster of scenery uses one theme, so a grove is a grove and a graveyard a graveyard.
        themes=dict(leaf=r(240, 243), pine=r(248, 251), oak=r(252, 255), dead=r(244, 247),
                    rocks=r(132, 135) + r(128, 131), graves=[140, 141, 142, 142, 244], stumps=[136, 137, 128, 129]),
        belt=r(248, 255),
    ),
    "snowplains": dict(
        floors=r(16, 31), decor=r(112, 127),
        props=r(244, 247) + r(128, 137) + [140, 141, 142, 143],
        small=r(244, 247) + r(128, 131) + [136, 137],
        # The snow set has no chests of its own: they come from the grassland set.
        borrow={900: ("grassland", 76), 901: ("grassland", 77), 902: ("grassland", 297), 903: ("grassland", 298)},
        chest=(900, 901), boss=(902, 903), gate=(264, 265), urn=(96, 98), urn_open=(97, 99),
        town=dict(tentA=[72], tentA2=[73], tentB=[75], tentB2=[74], fire=[102], crate=[96, 98, 99], logs=[100, 101],
                  anvil=[103], rock=r(128, 131), tree=r(244, 247), sign=[536, 537], stump=[136, 137], cart=r(540, 543)),
        themes=dict(dead=r(244, 247), rocks=r(132, 135) + r(128, 131), graves=[140, 141, 142, 143, 245],
                    stumps=[136, 137, 128, 129]),
        belt=r(244, 247) + r(244, 247) + r(132, 135),
    ),
}


GATE_RX, GATE_RY, GATE_CY = 0.372, 0.425, 0.485


def lua_list(seq):
    return "{ " + ", ".join(str(v) for v in seq) + " }"


def lua_set(seq):
    return "{ " + ", ".join("[%d] = true" % v for v in sorted(seq)) + " }"


def disc_only(piece):
    """The gate tiles carry a diamond of their own ground under the stone ring. Only the ring is kept, so it sits
    on whatever ground the zone has."""
    import numpy as np
    arr = np.asarray(piece).astype(np.float32)
    h, w = arr.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot((xx - w * 0.5) / (w * GATE_RX), (yy - h * GATE_CY) / (h * GATE_RY))
    arr[..., 3] *= np.clip((1.0 - d) / 0.035, 0, 1)
    return Image.fromarray(arr.astype("uint8"), "RGBA")


# Stairs from the dungeon set, lent to every set: up (two facings), then down into the ground.
STAIRS = {910: ("dungeon", 284), 911: ("dungeon", 285), 912: ("dungeon", 286), 913: ("dungeon", 287)}


def build(name, spec):
    mod = os.path.join(FLARE, "mods", "fantasycore")
    tiles = ft.load_tileset_def(os.path.join(mod, "tilesetdefs", "tileset_%s.txt" % name))
    spec = dict(spec)
    spec["borrow"] = dict(spec.get("borrow", {}))
    spec["borrow"].update(STAIRS)
    spec["stairs"] = sorted(STAIRS)
    for new_id, (other, tid) in spec.get("borrow", {}).items():
        tiles[new_id] = ft.load_tileset_def(os.path.join(mod, "tilesetdefs", "tileset_%s.txt" % other))[tid]
    set_types, rules = ft.load_rules(os.path.join(FLARE, "tiled", name, "rules.txt"))

    used = set()
    for rule in rules:
        for alt in rule["alts"]:
            for w in alt:
                used.add(w[3])
    lists = {}
    for key in ("floors", "decor", "props", "small"):
        lists[key] = [t for t in spec[key] if t in tiles]
        used.update(lists[key])
    for key in ("chest", "boss", "gate", "urn", "urn_open", "stairs"):
        lists[key] = [t for t in spec[key] if t in tiles]
        used.update(lists[key])
    town = {k: [t for t in v if t in tiles] for k, v in spec["town"].items()}
    for v in town.values():
        used.update(v)
    themes = {k: [t for t in v if t in tiles] for k, v in spec["themes"].items()}
    for v in themes.values():
        used.update(v)
    belt = [t for t in spec["belt"] if t in tiles]
    used.update(belt)
    missing = sorted(t for t in used if t not in tiles)
    used = sorted(t for t in used if t in tiles)

    # Shelf-pack the tiles at half resolution.
    images = {}
    items = []
    for tid in used:
        img, x, y, w, h, ox, oy = tiles[tid]
        if img not in images:
            images[img] = Image.open(os.path.join(mod, img)).convert("RGBA")
        sw, sh = max(1, round(w * SCALE)), max(1, round(h * SCALE))
        items.append((tid, img, x, y, w, h, ox, oy, sw, sh))
    items.sort(key=lambda it: (-it[9], -it[8]))
    atlases, placed = [], {}
    cur = dict(x=2, y=2, rowh=0, tiles=[])
    limit = 2048
    for it in items:
        tid, sw, sh = it[0], it[8], it[9]
        if cur["x"] + sw + 2 > ATLAS_W:
            cur["x"], cur["y"], cur["rowh"] = 2, cur["y"] + cur["rowh"] + 2, 0
        if cur["y"] + sh + 2 > limit:
            atlases.append(cur)
            cur = dict(x=2, y=2, rowh=0, tiles=[])
        cur["tiles"].append((it, cur["x"], cur["y"]))
        placed[tid] = (len(atlases) + 1, cur["x"], cur["y"], sw, sh, it[6] * SCALE, it[7] * SCALE)
        cur["x"] += sw + 2
        cur["rowh"] = max(cur["rowh"], sh)
    atlases.append(cur)

    atlas_meta = []
    total = 0
    for i, at in enumerate(atlases, 1):
        height = at["y"] + at["rowh"] + 2
        ph = 2 ** math.ceil(math.log2(max(64, height)))
        canvas = Image.new("RGBA", (ATLAS_W, ph), (0, 0, 0, 0))
        for it, px, py in at["tiles"]:
            tid, img, x, y, w, h, ox, oy, sw, sh = it
            piece = images[img].crop((x, y, x + w, y + h))
            if tid in spec["gate"]:
                piece = disc_only(piece)
            piece = piece.convert("RGBa").resize((sw, sh), Image.LANCZOS).convert("RGBA")
            canvas.paste(piece, (px, py))
        fname = "ts_%s_%d" % (name, i)
        canvas.save(os.path.join(OUT, fname + ".tga"))
        if PREVIEW:
            bg = Image.new("RGB", canvas.size, (58, 60, 68))
            bg.paste(canvas, (0, 0), canvas)
            bg.save(os.path.join(PREVIEW, fname + ".png"))
        atlas_meta.append((fname, ATLAS_W, ph))
        total += ATLAS_W * ph * 4
    print("%-11s %3d tiles, %3d rules, %d atlas(es) %s, %.1f MB%s" % (
        name, len(used), len(rules), len(atlases), [m[2] for m in atlas_meta], total / 1e6,
        (", missing ids %s" % missing) if missing else ""))

    out = ['T["%s"] = {' % name, "    scale = %s," % SCALE,
           "    atlas = { %s }," % ", ".join('{ "%s", %d, %d }' % m for m in atlas_meta),
           "    floors = %s," % lua_list(lists["floors"]),
           "    decor = %s," % lua_list(lists["decor"]),
           "    props = %s," % lua_list(lists["props"]),
           "    small = %s," % lua_list(lists["small"]),
           "    chest = %s, boss = %s, gate = %s," % (lua_list(lists["chest"]), lua_list(lists["boss"]), lua_list(lists["gate"])),
           "    urn = %s, urnOpen = %s," % (lua_list(lists["urn"]), lua_list(lists["urn_open"])),
           "    stairs = %s," % lua_list(lists["stairs"]),
           "    town = { %s }," % ", ".join("%s = %s" % (k, lua_list(v)) for k, v in sorted(town.items())),
           "    themes = { %s }," % ", ".join("%s = %s" % (k, lua_list(v)) for k, v in sorted(themes.items())),
           "    themeList = { %s }," % ", ".join('"%s"' % k for k in sorted(themes)),
           "    belt = %s," % lua_list(belt),
           "    -- id = { atlas, x, y, w, h, offset x, offset y } in atlas pixels",
           "    tiles = {"]
    for tid in used:
        a, x, y, w, h, ox, oy = placed[tid]
        out.append("        [%d] = { %d, %d, %d, %d, %d, %s, %s }," % (tid, a, x, y, w, h, ("%.1f" % ox).rstrip("0").rstrip("."),
                                                                   ("%.1f" % oy).rstrip("0").rstrip(".")))
    out.append("    },")
    out.append("    -- del: clear the region first; region: dx, dy pairs; cells: { dx, dy, set types, object ids };")
    out.append("    -- alts: alternative outputs as flat dx, dy, layer, tile groups")
    out.append("    rules = {")
    for rule in rules:
        cells = []
        for dx, dy, ss, oo in rule["cells"]:
            cells.append("{ %d, %d, %s, %s }" % (dx, dy, lua_set(ss) if ss else "false", lua_set(oo) if oo else "false"))
        alts = []
        for alt in rule["alts"]:
            flat = []
            for (dx, dy, layer, tid) in alt:
                if tid in tiles:
                    flat += [dx, dy, layer, tid]
            alts.append(lua_list(flat))
        region = []
        for dx, dy in rule["region"]:
            region += [dx, dy]
        out.append("        { del = %s, layers = %s, region = %s, cells = { %s }, alts = { %s } }," % (
            "true" if rule["delete"] else "false", lua_list(rule["layers"]), lua_list(region),
            ", ".join(cells), ", ".join(alts)))
    out.append("    },")
    out.append("}")
    return out


def main():
    for f in os.listdir(OUT):
        if f.startswith("ts_") or f.startswith("iso_"):
            os.remove(os.path.join(OUT, f))
    lines = ["-- Generated by tools/build_tiles.py from Flare's tilesets and automapping rules. Do not edit by hand.",
             "local ADDON, ns = ...", "local T = {}", "ns.TILESETS = T", ""]
    for name, spec in TILESETS.items():
        lines += build(name, spec)
        lines.append("")
    with open(LUA, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print("Tiles.lua: %.0f KB" % (os.path.getsize(LUA) / 1024))


if __name__ == "__main__":
    main()
