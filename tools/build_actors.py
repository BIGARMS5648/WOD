#!/usr/bin/env python3
"""Packs the frames tools/render_actors.py rendered into TGA atlases and AshenAbyss/Actors.lua.

Usage: python3 tools/build_actors.py <rendered dir> [key ...]

Each frame is cropped to what it shows, reduced so that the actor stands at most MAX_STAND pixels
tall, and placed on 1024 x 1024 atlases. Actors.lua lists every frame as { x, y, w, h, feet x, feet y,
atlas } (the same packed form the creature sprites use) and the order of the sequence (seq), and
replaces the sprite of the same key.
"""
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AshenAbyss", "Art")
LUA = os.path.join(ROOT, "AshenAbyss", "Actors.lua")
ATLAS = 1024
# Sprite units: the game draws a sprite 'tile' 0.79 floor-diamond widths wide, which is very
# nearly a metre across the screen; BOOST makes people a little larger than life, as in most of
# the genre, so that they read at a glance.
TONE_MEAN, KNEE = 82.0, 150.0     # see build(): actors toned to the monsters' brightness
METRE_TILES = 1 / 1.006
BOOST = 1.15

# key: largest standing height kept in the atlas (pixels), most atlases allowed
ACTORS = {
    "hero_vanguard": (150, 8), "hero_oath": (150, 8), "hero_ember": (150, 8), "hero_grave": (150, 8),
    "hero_stalker": (150, 8), "hero_wild": (150, 8), "hero_night": (150, 8),
    "pet_eagle": (220, 6), "pet_boar": (110, 6), "pet_wolf": (110, 6), "pet_bear": (130, 8),
    "pet_tiger": (120, 6), "pet_gorilla": (130, 8),
}


def resize(im, size):
    return im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def bleed(im, iters=3):
    """Spreads colour into the transparent border so filtering does not darken the edges."""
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


def build(src, key):
    d = os.path.join(src, key)
    meta = json.load(open(os.path.join(d, "meta.json")))
    seq = meta["seq"]
    nf = sum(n for _, n in seq)
    fx, fy = meta["feet"]
    raw = []
    for row in range(8):
        for f in range(nf):
            im = np.array(Image.open(os.path.join(d, "%d_%02d.png" % (row, f))).convert("RGBA"))
            # The shadow catcher leaves a faint speckle over the whole frame: not part of the shadow.
            im[:, :, 3][im[:, :, 3] < 16] = 0
            raw.append(Image.fromarray(im))
    # Tone: an actor no brighter than the creatures it fights. Polished armour under the render's
    # lights comes out far brighter than the pre-rendered monsters (mean luminance 127 against
    # 45 to 100); the whole actor is scaled down to at most TONE_MEAN and its highlights pressed
    # under a knee, so that in the game's dark it is lit like its surroundings, not cut out of them.
    lums = []
    for row in range(8):
        a = np.array(raw[row * nf]).astype(np.float32)
        body = a[..., 3] > 200
        lums.append((a[..., :3][body] @ np.array([0.299, 0.587, 0.114], np.float32)).mean())
    mean = float(np.mean(lums))
    gain = min(1.0, TONE_MEAN / max(1.0, mean))
    toned = []
    for im in raw:
        a = np.array(im).astype(np.float32)
        rgb = a[..., :3] * gain
        rgb = np.where(rgb > KNEE, KNEE + (rgb - KNEE) * 0.45, rgb)
        a[..., :3] = rgb
        toned.append(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)))
    raw = toned
    # Standing height: from the first stance frame of every facing (the solid body, not the shadow).
    tops = []
    for row in range(8):
        al = np.array(raw[row * nf])[:, :, 3]
        ys = np.where((al > 200).any(axis=1))[0]
        if len(ys):
            tops.append(ys.min())
    stand = fy - float(np.median(tops))
    max_stand, max_atlas = ACTORS[key]
    pieces = []
    for im in raw:
        al = np.array(im)[:, :, 3]
        ys, xs = np.where(al > 10)
        if len(xs) == 0:
            pieces.append((Image.new("RGBA", (1, 1)), fx, fy))
            continue
        x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
        pieces.append((im.crop((x0, y0, x1, y1)), fx - x0, fy - y0))

    def shelf(sc, natlas):
        out, x, y, rowh, page = {}, 1, 1, 0, 0
        for i in sorted(range(len(pieces)), key=lambda i: -pieces[i][0].height):
            im = pieces[i][0]
            w, h = max(1, round(im.width * sc)), max(1, round(im.height * sc))
            if x + w + 2 > ATLAS:
                x, y, rowh = 1, y + rowh + 2, 0
            if y + h + 2 > ATLAS:
                page += 1
                x, y, rowh = 1, 1, 0
                if page >= natlas:
                    return None
            out[i] = (page, x, y, w, h)
            x += w + 2
            rowh = max(rowh, h)
        return out

    top = min(1.0, max_stand / stand)
    placed = None
    for natlas in range(1, max_atlas + 1):
        placed = shelf(top, natlas)
        if placed:
            sc = top
            break
    else:
        lo, hi = 0.1, top
        for _ in range(18):
            mid = (lo + hi) / 2
            if shelf(mid, max_atlas):
                lo = mid
            else:
                hi = mid
        sc = lo
        placed = shelf(sc, max_atlas)
    pages = max(p[0] for p in placed.values()) + 1
    atlases = [Image.new("RGBA", (ATLAS, ATLAS), (0, 0, 0, 0)) for _ in range(pages)]
    frames = []
    for i, (im, ox, oy) in enumerate(pieces):
        page, x, y, w, h = placed[i]
        atlases[page].paste(resize(im, (w, h)), (x, y))
        frames.append("{%d,%d,%d,%d,%.1f,%.1f,%d}" % (x, y, w, h, ox * sc, oy * sc, page + 1))
    files = []
    for p, at in enumerate(atlases):
        name = "ac_%s_%d" % (key, p + 1)
        bleed(at).save(os.path.join(OUT, name + ".tga"))
        files.append('"%s"' % name)
    # Tiles per atlas pixel: the render's pixels per metre, reduced by sc.
    k = METRE_TILES * BOOST / (meta["px_per_m"] * sc)
    th = stand * sc * k
    order, at = [], 0
    for part, n in seq:
        order.append("%s = { %d, %d }" % (part, at, n))
        at += n
    print("%-14s stands %d px -> %d px, %d atlas(es), tone %.2f" % (key, stand, stand * sc, pages, gain))
    return ('    %s = { files = { %s }, W = %d, H = %d, packed = true, k = %.5f, tw = %.3f, th = %.3f, ax = 0.5, ay = 0.9, nf = %d,\n'
            '        seq = { %s },\n        frames = { %s } },'
            % (key, ", ".join(files), ATLAS, ATLAS, k, th, th, nf, ", ".join(order), ", ".join(frames)))


def main():
    src = sys.argv[1]
    keys = sys.argv[2:] or sorted(k for k in ACTORS if os.path.exists(os.path.join(src, k, "meta.json")))
    old = {}
    if os.path.exists(LUA):
        # Keep actors that are not rebuilt this time.
        cur = None
        for line in open(LUA, encoding="utf-8"):
            if line.startswith("    ") and " = { files = " in line:
                cur = line.split("=")[0].strip()
                old[cur] = line
            elif cur and line.startswith("        "):
                old[cur] += line
            else:
                cur = None
    defs = dict(old)
    for key in keys:
        defs[key] = build(src, key) + "\n"
    lines = ["-- Generated by tools/build_actors.py. Do not edit by hand.",
             "-- Rendered actors (tools/render_actors.py): 8 facings, each frame { x, y, w, h, feet x, feet y, atlas },",
             "-- seq = where each part of the sequence starts and how many frames it has. Replaces the sprite of",
             "-- the same key in Art.lua.",
             "local ADDON, ns = ...",
             "local S = ns.ART.sprites",
             "for key, def in pairs({"]
    out = "\n".join(lines) + "\n" + "".join(defs[k] for k in sorted(defs)) + "}) do\n    def.file = def.files[1]\n    S[key] = def\nend\n"
    with open(LUA, "w", encoding="utf-8") as f:
        f.write(out)


if __name__ == "__main__":
    main()
