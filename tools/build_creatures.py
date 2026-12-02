#!/usr/bin/env python3
"""Packs Engvee's pre-rendered isometric creatures (itch.io, free for any use) into the addon.

Usage: python3 tools/build_creatures.py <packs dir> [preview dir]

<packs dir> holds each pack's downloaded zip under the folder named in CREATURES (the itch.io page
slug). Only the frames used are read from the zips. Output: AshenAbyss/Art/cr_*.tga and
AshenAbyss/Creatures.lua, which adds packed sprites to ns.ART.sprites.

Each creature keeps, for each of eight facings, 4 stance, 8 run, 8 attack, 8 death and 4 flinch
frames, cropped to what they show and shelf-packed into one or more 1024 x 1024 atlases.
"""
import io
import math
import os
import re
import sys
import zipfile

import numpy as np
from PIL import Image

PACKS = sys.argv[1]
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AshenAbyss", "Art")
LUA = os.path.join(ROOT, "AshenAbyss", "Creatures.lua")

# The game's eight facing rows and the pack's camera angles: the packs turn the model
# counter-clockwise from facing away (000) through left (090), towards the camera (180) and right.
ROW_ANGLE = ["045", "000", "315", "270", "225", "180", "135", "090"]
SEQ = [("stance", 4), ("run", 8), ("attack", 8), ("die", 8), ("hit", 4)]
ATLAS = 1024
MAX_ATLASES = 2
MAX_STAND = 150      # tallest a standing creature is kept in the atlas, in pixels

# key: pack folder, zip, resolution folder, animations, standing height in tiles, notes
CREATURES = {
    "c_demon": ("demon", "Unoptimized_Frames.zip", "Frames_256x256",
                dict(stance="Idle_Simple", run="Walk", attack="Attack_01", die="Death_from_Idle", hit="Hit"), 2.0),
    "c_hellbeast": ("free-animated-isometric-hellbeast", "Assembled_Shadow_Unoptimized_Frames.zip", "256x256",
                    dict(stance="Idle", run="Walk", attack="Attack_Swipe", die="Death", hit="Hit"), 2.5),
    "c_zombie": ("animated-isometric-zombie", "Skin1_256x256.zip", "256x256",
                 dict(stance="Idle", run="Walk", attack="Attack1", die="Death1", hit="Hit1"), 1.85),
    "c_ghoul": ("animated-isometric-zombie", "Skin2_256x256.zip", "256x256",
                dict(stance="Idle", run="Run", attack="Attack3", die="Death2", hit="Hit2"), 1.85),
    "c_icemummy": ("free-animated-isometric-glacier-mummy", "Opaque_Ice.zip", "256x256",
                   dict(stance="Idle", run="Walk", attack="Attack_Punch", die="Death_Back", hit=None), 1.9),
    "c_firemummy": ("free-animated-isometric-blazing-mummy", "AssembledShadow_Blazing_Mummy.zip", "256x256",
                    dict(stance="Idle", run="Walk", attack="Attack_Punch", die="Death_Forward", hit=None), 1.9),
    "c_icebeast": ("animated-isometric-ice-beast", "Assembled_Shadow_Uncompressed_Frames.zip", "256x256",
                   dict(stance="Idle", run="Walk_Forward", attack="Attack_01", die="Death", hit="Hit"), 2.6),
    "c_medusa": ("animated-isometric-medusa", "Update_SeparatedFrames.zip", "256x256",
                 dict(stance="Idle_01", run="Walk", attack="Attack_01", die="Death", hit="Hit"), 2.1),
    "c_palespider": ("animated-isometric-pale-spider", "DungeonMode_Frames_512x512.zip", "512x512",
                     dict(stance="Idle", run="Walk", attack="Attack1", die="Death1", hit="Hit_Front"), 1.3),
    "c_spider2": ("animated-isometric-spider2", "Separated frames 256x256.zip", "256x256",
                  dict(stance="Idle_Nervous", run="Walk", attack="Attack1", die="Die1", hit="Hit"), 1.25),
    "c_spider3": ("animated-isometric-spider3", "256x256.zip", "256x256",
                  dict(stance="Idle_Nervous", run="Walk", attack="Attack2", die="Die2", hit="Hit"), 1.25),
    "c_firespider": ("animated-isometric-yellow-spider", "256x256.zip", "256x256",
                     dict(stance="Idle", run="Walk", attack="Attack1", die="Death1", hit="Hit_Front"), 1.3),
    "c_redspider": ("free-animated-isometric-spider", "Red-Skin_Non-Optimized-Frames_With-Shadow-Layer.zip", "256x256",
                    dict(stance="Idle_01", run="Walk_Forward", attack="Attack_01", die="Death_01", hit="Hit_01"), 1.4),
    "c_beetle": ("free-animated-isometric-angry-beetle", "Assembled_Shadow.zip", "256x256",
                 dict(stance="Ground_Idle", run="Ground_Walk", attack="Ground_Attack_01", die="Ground_Death", hit="Ground_Hit"), 1.2),
    "c_ichtian": ("animated-isometric-ichtian", "Ichtian + Sword_1 + Shadows.zip", "180x180",
                  dict(stance="Idle_BattlePose", run="Walk_Forward", attack="Attack_01", die="Death_FallBack", hit="Hit_Stomach"), 1.95),
    "c_halberd": ("animated-isometric-halberd-warrior", "Frames_Separated_FullColor.zip", "256x256",
                  dict(stance="Idle", run="Walk", attack="Attack1", die="Death", hit="Hit"), 1.95),
    "c_reptile": ("animated-isometric-reptile", "256x256.zip", "256x256",
                  dict(stance="Idle", run="Walk", attack="Attack1", die="Death", hit="Hit"), 2.0),
}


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
        known |= new
    arr[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


class Pack:
    """Frames of one zip: (animation, part, angle) -> sorted member names."""

    def __init__(self, path, res):
        self.z = zipfile.ZipFile(path)
        self.frames = {}
        pat = re.compile(r"(?:^|/)([^/]+)/(?:(Body|Shadow)/)?(\d{3})/[^/]+\.png$", re.I)
        for name in self.z.namelist():
            if res not in name or "__MACOSX" in name or "Spritesheets" in name:
                continue
            m = pat.search(name)
            if m:
                self.frames.setdefault((m.group(1), (m.group(2) or "body").lower(), m.group(3)), []).append(name)
        for v in self.frames.values():
            v.sort()

    def anims(self):
        return sorted({k[0] for k in self.frames})

    def frame(self, anim, angle, i, n):
        body = self.frames[(anim, "body", angle)]
        pick = body[min(len(body) - 1, int(i * len(body) / n))]
        im = Image.open(io.BytesIO(self.z.read(pick))).convert("RGBA")
        shadow = self.frames.get((anim, "shadow", angle))
        if shadow:
            sh = Image.open(io.BytesIO(self.z.read(shadow[min(len(shadow) - 1, int(i * len(shadow) / n))]))).convert("RGBA")
            a = np.array(sh)[:, :, 3].astype(np.float32) * 0.55
            dark = np.zeros((sh.height, sh.width, 4), np.uint8)
            dark[:, :, 3] = a.astype(np.uint8)
            base = Image.fromarray(dark, "RGBA")
            if base.size != im.size:
                base = base.resize(im.size)
            base.alpha_composite(im)
            im = base
        return im


def build(key, cfg):
    folder, zname, res, anims, height = cfg
    pack = Pack(os.path.join(PACKS, folder, zname), res)
    have = pack.anims()
    for part, a in anims.items():
        if a and a not in have:
            sys.exit("%s: no animation %s (has %s)" % (key, a, ", ".join(have)))
    raw = []         # (image, part index) in row-major order
    for row in range(8):
        ang = ROW_ANGLE[row]
        for part, n in SEQ:
            a = anims[part]
            if part == "hit" and not a:
                a, n0 = anims["stance"], n          # no flinch of its own: hold the stance
                for i in range(n):
                    raw.append(pack.frame(a, ang, 0, n0))
                continue
            for i in range(n):
                raw.append(pack.frame(a, ang, i, n))
    fw, fh = raw[0].size
    # Feet and standing height from the stance frames: the solid body, not the soft shadow.
    bottoms, tops = [], []
    for row in range(8):
        al = np.array(raw[row * 32])[:, :, 3]
        ys = np.where((al > 230).any(axis=1))[0]
        if len(ys):
            tops.append(ys.min())
            bottoms.append(ys.max())
    feet_y = float(np.median(bottoms)) - fh * 0.01
    feet_x = fw / 2.0
    stand = feet_y - float(np.median(tops))
    pieces = []
    for im in raw:
        al = np.array(im)[:, :, 3]
        ys, xs = np.where(al > 6)
        if len(xs) == 0:
            pieces.append((Image.new("RGBA", (1, 1)), feet_x, feet_y))
            continue
        x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
        pieces.append((im.crop((x0, y0, x1, y1)), feet_x - x0, feet_y - y0))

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

    top = min(1.0, MAX_STAND / stand)
    natlas, placed, sc = 1, None, top
    for natlas in range(1, MAX_ATLASES + 1):
        lo, hi = 0.1, top
        if shelf(hi, natlas):
            lo = hi
        else:
            for _ in range(18):
                mid = (lo + hi) / 2
                if shelf(mid, natlas):
                    lo = mid
                else:
                    hi = mid
        sc = lo
        if sc >= top * 0.8 or natlas == MAX_ATLASES:
            break
    placed = shelf(sc, natlas)
    pages = max(p[0] for p in placed.values()) + 1
    atlases = [Image.new("RGBA", (ATLAS, ATLAS), (0, 0, 0, 0)) for _ in range(pages)]
    frames = []
    for i, (im, ox, oy) in enumerate(pieces):
        page, x, y, w, h = placed[i]
        atlases[page].paste(resize(im, (w, h)), (x, y))
        frames.append("{%d,%d,%d,%d,%.1f,%.1f,%d}" % (x, y, w, h, ox * sc, oy * sc, page + 1))
    files = []
    for p, at in enumerate(atlases):
        name = "cr_%s_%d" % (key[2:], p + 1)
        at = bleed(at)
        at.save(os.path.join(OUT, name + ".tga"))
        if PREVIEW:
            bg = Image.new("RGB", at.size, (58, 60, 68))
            bg.paste(at, (0, 0), at)
            bg.save(os.path.join(PREVIEW, name + ".png"))
        files.append('"%s"' % name)
    ppt = stand / height             # source pixels per tile
    k = 1 / (ppt * sc)
    print("%-12s %dx%d frames, stands %d px, scale %.2f, %d atlas(es)" % (key, fw, fh, stand, sc, pages))
    return ('    %s = { files = { %s }, W = %d, H = %d, packed = true, k = %.5f, tw = %.3f, th = %.3f, ax = 0.5, ay = 0.9, nf = 32,\n'
            '        frames = { %s } },' % (key, ", ".join(files), ATLAS, ATLAS, k, height, height, ", ".join(frames)))


def main():
    only = set(os.environ.get("ONLY", "").split(",")) - {""}
    lines = ["-- Generated by tools/build_creatures.py. Do not edit by hand.",
             "-- Pre-rendered creatures: 8 facings x 32 frames (stance 4, run 8, attack 8, death 8, flinch 4).",
             "local ADDON, ns = ...",
             "ns.CREATURE_SEQ = { stance = { 0, 4 }, run = { 4, 8 }, attack = { 12, 8 }, die = { 20, 8 }, hit = { 28, 4 } }",
             "local S = ns.ART.sprites"]
    defs = []
    for key in sorted(CREATURES):
        if only and key not in only:
            continue
        defs.append(build(key, CREATURES[key]))
    lines.append("for key, def in pairs({")
    lines += defs
    lines += ["}) do", "    def.file = def.files[1]", "    S[key] = def", "end", ""]
    if not only:
        with open(LUA, "w", encoding="utf-8") as f:
            f.write("\n".join(lines))


if __name__ == "__main__":
    main()
