#!/usr/bin/env python3
"""Packs the props (tools/render_props.py) and wall blocks (tools/render_walls.py) into TGA atlases
and writes AshenAbyss/Props.lua.

Usage: python3 tools/build_props.py <props dir> <walls dir>

Every image is cleared of the shadow catcher's faint speckle, cropped to what it shows, reduced to
PX pixels per cell and placed on 2048 x 2048 atlases (obj_props_N). Props.lua registers them as
tiles of every tileset (ids from 20001 for props, 21001 for walls) and says which props dress which
tileset; TileMap.lua puts them on the map.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AshenAbyss", "Art")
LUA = os.path.join(ROOT, "AshenAbyss", "Props.lua")
ATLAS = 2048
PX = 128                      # cell width in the atlases (the floors have 192, Flare's tiles 96)

# What each tileset is dressed with. Lists name props; a list given for a key replaces the
# tileset's own (Flare) tiles for it. belt: the forest edge; props: scenery that blocks the way;
# decor: small things on open ground; themes: what a cluster of scenery is made of; town: camp
# furniture by kind; urn: breakable pots (when broken they leave a stain); chest: closed, then open.
DRESS = {
    "grassland": dict(
        belt=["pine1", "pine3", "pine4", "pine2", "leaf1", "oak1", "dead4"],
        props=["pine1", "pine3", "leaf1", "dead1", "dead2", "oak1", "oak2", "boulder1", "boulder2", "rocks1", "rocks3",
               "stump1", "stump2", "log1", "snag1"],
        small=["boulder1", "boulder3", "rock1", "rock2", "stump1", "stump2", "shrub1", "shrub2"],
        decor=["fern", "shrub3", "shrub4", "nettle", "grass", "branches", "bark", "stone1", "stone2"],
        themes=dict(dead=["dead1", "dead2", "dead3", "oak2", "oak3"], graves=["angel1", "angel2", "angel3", "angel4", "tomb"],
                    leaf=["leaf1", "leaf2", "oak1"], oak=["oak1", "oak2", "oak3"], pine=["pine1", "pine2", "pine3", "pine4"],
                    rocks=["boulder1", "boulder2", "boulder3", "boulder4", "rocks1", "rocks2", "rock1", "rock3"],
                    stumps=["stump1", "stump2", "log1", "log2", "snag1", "roots"]),
        town=dict(crate=["crate1", "crate2", "barrels"], fire=["firepit"], logs=["log1", "log2"], rock=["boulder1", "boulder5"],
                  stump=["stump1", "stump2"], tree=["oak1", "leaf1", "pine3"], anvil=["barrel1"], sign=["lamp"]),
        urn=["pot", "vase", "bucket", "basket"], urnOpen=[], chest=["chest"]),
    "snowplains": dict(
        belt=["fir1", "fir2", "fir3", "fir4", "dead4"],
        props=["fir1", "fir2", "fir3", "dead1", "dead3", "boulder4", "boulder6", "rocks2", "rocks4", "stump2", "log2"],
        small=["boulder4", "boulder6", "rock3", "rock4", "stump2"],
        decor=["branches", "bark", "stone1", "stone2"],
        themes=dict(dead=["fir1", "fir2", "fir3", "fir4", "dead3"], graves=["angel1", "angel3", "angel4", "tomb"],
                    rocks=["boulder4", "boulder5", "boulder6", "rocks2", "rocks4", "rock3", "rock4"],
                    stumps=["stump2", "log2", "snag2", "roots"]),
        town=dict(crate=["crate1", "crate2", "barrels"], fire=["firepit"], logs=["log1", "log2"], rock=["boulder4", "boulder6"],
                  stump=["stump2"], tree=["fir2", "fir4"], cart=["table"], anvil=["barrel1"], sign=["lamp"]),
        urn=["pot", "vase", "bucket", "basket"], urnOpen=[], chest=["chest"]),
    "cave": dict(
        props=["boulder2", "boulder3", "boulder4", "boulder6", "rocks1", "rocks2", "rocks3", "rocks4", "rock3", "rock4", "stone1"],
        small=["boulder3", "rock3", "rock4", "stone1", "stone2"],
        decor=["stone1", "stone2", "bark", "roots"],
        town=dict(crate=["crate1", "crate2"], fire=["firepit"], logs=["log2"], tent=["barrels"]),
        urn=["pot", "vase", "basket"], urnOpen=[], chest=["chest"]),
    "dungeon": dict(
        props=["statue", "horse", "bust", "angel1", "angel4", "cabinet", "barrels", "crate1", "candles", "barrel1", "crate2"],
        small=["barrel1", "crate1", "crate2", "candles", "candle", "bucket"],
        decor=["candle", "spade", "bucket", "stone2"],
        town=dict(crate=["crate2"], fire=["firepit"], logs=["barrels"], tent=["cabinet"]),
        urn=["pot", "vase", "bucket"], urnOpen=[], chest=["chest"]),
}
WALL_STYLE = {"cave": "cave", "dungeon": "dungeon", "grassland": "cliff", "snowplains": "snowcliff"}


def resize(im, size):
    return im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def bleed(im, iters=3):
    arr = np.array(im)
    rgb = arr[:, :, :3].astype(np.float32)
    known = arr[:, :, 3] > 0
    for _ in range(iters):
        acc = np.zeros_like(rgb)
        cnt = np.zeros(known.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1)).astype(np.float32)
            acc += np.roll(rgb, (dy, dx), (0, 1)) * k[:, :, None]
            cnt += k
        new = (~known) & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        known = known | new
    arr[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(arr)


def piece(path, anchor, px):
    im = np.array(Image.open(path).convert("RGBA"))
    im[:, :, 3][im[:, :, 3] < 16] = 0
    ys, xs = np.where(im[:, :, 3] > 0)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    sc = PX / px
    img = Image.fromarray(im[y0:y1, x0:x1])
    w, h = max(1, round(img.width * sc)), max(1, round(img.height * sc))
    return resize(img, (w, h)), (anchor[0] - x0) * sc, (anchor[1] - y0) * sc


def main():
    pdir, wdir = sys.argv[1], sys.argv[2]
    props = json.load(open(os.path.join(pdir, "props.json")))
    walls = json.load(open(os.path.join(wdir, "walls.json")))
    items = []                                   # (kind, key, image, ax, ay)
    for key in sorted(props):
        m = props[key]
        f = os.path.join(pdir, key + ".png")
        if os.path.exists(f):
            im, ax, ay = piece(f, m["anchor"], m["px"])
            items.append(("prop", key, im, ax, ay))
    for key in sorted(walls):
        m = walls[key]
        f = os.path.join(wdir, key + ".png")
        if os.path.exists(f):
            im, ax, ay = piece(f, m["anchor"], m["px"])
            items.append(("wall", key, im, ax, ay))
    # Shelf packing, tallest first.
    order = sorted(range(len(items)), key=lambda i: -items[i][2].height)
    pages, place = [], {}
    x, y, rowh, page = 1, 1, 0, 0
    pages.append(Image.new("RGBA", (ATLAS, ATLAS), (0, 0, 0, 0)))
    for i in order:
        im = items[i][2]
        if x + im.width + 2 > ATLAS:
            x, y, rowh = 1, y + rowh + 2, 0
        if y + im.height + 2 > ATLAS:
            pages.append(Image.new("RGBA", (ATLAS, ATLAS), (0, 0, 0, 0)))
            page += 1
            x, y, rowh = 1, 1, 0
        pages[page].paste(im, (x, y))
        place[i] = (page + 1, x, y)
        x += im.width + 2
        rowh = max(rowh, im.height)
    names = []
    for p, at in enumerate(pages):
        name = "obj_props_%d" % (p + 1)
        bleed(at).save(os.path.join(OUT, name + ".tga"))
        names.append(name)
    print("%d props and wall blocks on %d atlas(es)" % (len(items), len(pages)))

    prop_lines, wall_lines = [], {}
    for i, (kind, key, im, ax, ay) in enumerate(items):
        a, px_, py_ = place[i]
        entry = "{ %d, %d, %d, %d, %d, %.1f, %.1f }" % (a, px_, py_, im.width, im.height, ax, ay)
        if kind == "prop":
            prop_lines.append("    %s = %s," % (key, entry))
        else:
            style, cell = key.rsplit("_", 1)
            wall_lines.setdefault(style, {})[int(cell[0]) * 4 + int(cell[1])] = entry

    def lst(keys):
        return "{ " + ", ".join('"%s"' % k for k in keys) + " }"

    dress = []
    for ts in sorted(DRESS):
        d = DRESS[ts]
        parts = []
        for field in sorted(d):
            v = d[field]
            if isinstance(v, dict):
                parts.append("%s = { %s }" % (field, ", ".join("%s = %s" % (k, lst(v[k])) for k in sorted(v))))
            else:
                parts.append("%s = %s" % (field, lst(v)))
        dress.append("    %s = {\n        %s,\n    }," % (ts, ",\n        ".join(parts)))
    walls_out = []
    for style in sorted(wall_lines):
        cells = wall_lines[style]
        walls_out.append("    %s = { %s }," % (style, ", ".join("[%d] = %s" % (c, cells[c]) for c in sorted(cells))))

    lua = """-- Generated by tools/build_props.py. Do not edit by hand.
-- Props and wall blocks rendered from 3D models (Poly Haven, Sketchfab; see CREDITS.md):
-- { atlas, x, y, w, h, anchor x, anchor y } in atlas pixels, %d pixels to a cell's width.
local ADDON, ns = ...
local PX = %d
ns.PROP_ATLASES = { %s }
ns.PROP_ART = {
%s
}
-- Wall blocks: sixteen per style, for map square (x, y) the one at (y %% 4) * 4 + x %% 4.
ns.WALL_ART = {
%s
}
ns.WALL_STYLE = { %s }
ns.PROP_DRESS = {
%s
}

-- Every tileset gets the atlases and the tiles: props from 20001 (in name order), walls from 21001
-- (sixteen to a style, styles in name order). A tile carries its pixel density relative to the
-- tileset's as an eighth field. The dressing lists then replace the tileset's own.
local pkeys, wkeys = {}, {}
for k in pairs(ns.PROP_ART) do pkeys[#pkeys + 1] = k end
for k in pairs(ns.WALL_ART) do wkeys[#wkeys + 1] = k end
table.sort(pkeys)
table.sort(wkeys)
ns.PROP_ID = {}
for i, k in ipairs(pkeys) do ns.PROP_ID[k] = 20000 + i end
for name, ts in pairs(ns.TILESETS) do
    local first = #ts.atlas
    for _, f in ipairs(ns.PROP_ATLASES) do ts.atlas[#ts.atlas + 1] = { f, %d, %d } end
    local d = PX / (192 * ts.scale)
    local function tile(e) return { first + e[1], e[2], e[3], e[4], e[5], e[6], e[7], d } end
    for k, e in pairs(ns.PROP_ART) do ts.tiles[ns.PROP_ID[k]] = tile(e) end
    for si, style in ipairs(wkeys) do
        for c, e in pairs(ns.WALL_ART[style]) do ts.tiles[21000 + (si - 1) * 16 + c + 1] = tile(e) end
        if ns.WALL_STYLE[name] == style then ts.wallBase = 21000 + (si - 1) * 16 + 1 end
    end
    local dress = ns.PROP_DRESS[name]
    if dress then
        local function ids(list)
            local out = {}
            for _, k in ipairs(list) do out[#out + 1] = ns.PROP_ID[k] end
            return out
        end
        for field, v in pairs(dress) do
            if field == "themes" or field == "town" then
                ts[field] = ts[field] or {}
                for kind, list in pairs(v) do ts[field][kind] = ids(list) end
                if field == "themes" then
                    ts.themeList = {}
                    for kind in pairs(ts.themes) do ts.themeList[#ts.themeList + 1] = kind end
                    table.sort(ts.themeList)
                end
            else
                ts[field] = ids(v)
            end
        end
    end
end
""" % (PX, PX, ", ".join('"%s"' % n for n in names), "\n".join(prop_lines), "\n".join(walls_out),
       ", ".join("%s = \"%s\"" % (k, WALL_STYLE[k]) for k in sorted(WALL_STYLE)), "\n".join(dress), ATLAS, ATLAS)
    with open(LUA, "w", encoding="utf-8") as f:
        f.write(lua)


if __name__ == "__main__":
    main()
