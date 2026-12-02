#!/usr/bin/env python3
"""Rasterises a display list written by tests/run_ui.lua into a PNG, using the addon's real textures.

Usage: python3 tools/render_preview.py shot.json out.png [more.json more.png ...]

This is only an approximation of the WoW renderer (client icons are drawn as placeholders),
good enough to check layout, sprite anchoring, tints and effects without the game.
"""
import json
import math
import os
import re
import sys
import zlib

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "AshenAbyss", "Art")
FONT_PATHS = [
    "/usr/share/fonts/truetype/nanum/NanumGothicBold.ttf",
    "/usr/share/fonts/truetype/nanum/NanumSquareRoundB.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
]
FONT_FILE = next((p for p in FONT_PATHS if os.path.exists(p)), None)

_tex = {}
_fonts = {}


SERIF_FILE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "AshenAbyss", "Fonts",
                          "NanumMyeongjoBold.ttf")


def font(size, serif=False):
    size = max(6, int(round(size)))
    key = (size, serif)
    if key not in _fonts:
        path = SERIF_FILE if (serif and os.path.exists(SERIF_FILE)) else FONT_FILE
        _fonts[key] = ImageFont.truetype(path, size) if path else ImageFont.load_default()
    return _fonts[key]


def texture(path):
    if path in _tex:
        return _tex[path]
    low = path.lower().replace("/", "\\")
    arr = None
    if low in ("white", "interface\\buttons\\white8x8"):
        arr = np.full((8, 8, 4), 255, np.uint8)
    elif "\\addons\\ashenabyss\\art\\" in low:
        name = path.replace("/", "\\").split("\\")[-1]
        f = os.path.join(ART, name)
        if os.path.exists(f):
            arr = np.array(Image.open(f).convert("RGBA"))
    elif low.startswith("interface\\icons\\"):
        # Client icon: not available here, draw a labelled placeholder tile.
        name = path.split("\\")[-1]
        h = zlib.crc32(name.encode())
        col = (90 + h % 120, 70 + (h >> 8) % 110, 60 + (h >> 16) % 120)
        im = Image.new("RGBA", (64, 64), col + (255,))
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, 63, 63), outline=(20, 20, 20, 255), width=3)
        d.text((6, 24), name.split("_")[-2][:6] if "_" in name else name[:6], fill=(255, 255, 255, 255))
        arr = np.array(im)
    if arr is None:
        arr = np.zeros((8, 8, 4), np.uint8)
        arr[:, :] = (140, 140, 140, 90)
    _tex[path] = arr
    return arr


def composite(canvas, src, x, y, clip, add):
    """src: float RGBA array (h, w, 4) in 0..1. (x, y) is the top-left in canvas pixels."""
    H, W = canvas.shape[:2]
    h, w = src.shape[:2]
    x0, y0, x1, y1 = x, y, x + w, y + h
    cx0, cy0, cx1, cy1 = 0, 0, W, H
    if clip:
        cx0, cy0, cx1, cy1 = max(0, clip[0]), max(0, clip[1]), min(W, clip[2]), min(H, clip[3])
    ix0, iy0, ix1, iy1 = max(x0, cx0), max(y0, cy0), min(x1, cx1), min(y1, cy1)
    if ix1 <= ix0 or iy1 <= iy0:
        return
    s = src[iy0 - y0:iy1 - y0, ix0 - x0:ix1 - x0]
    dst = canvas[iy0:iy1, ix0:ix1]
    a = s[:, :, 3:4]
    if add:
        dst += s[:, :, :3] * a
    else:
        dst *= (1 - a)
        dst += s[:, :, :3] * a


SEG = re.compile(r"\|c[0-9a-fA-F]{2}([0-9a-fA-F]{6})|\|r")


def segments(text, base):
    out, pos, col = [], 0, base
    for m in SEG.finditer(text):
        if m.start() > pos:
            out.append((text[pos:m.start()], col))
        col = tuple(int(m.group(1)[i:i + 2], 16) for i in (0, 2, 4)) if m.group(1) else base
        pos = m.end()
    if pos < len(text):
        out.append((text[pos:], col))
    return out


def draw_text(canvas, it, H):
    size = it["size"]
    f = font(size * 0.92, it.get("serif"))
    c = it.get("color") or [1, 1, 1, 1]
    base = tuple(int(max(0, min(1, v)) * 255) for v in c[:3])
    alpha = max(0.0, min(1.0, (c[3] if len(c) > 3 else 1) * it.get("alpha", 1)))
    lines = it["text"].split("\n")
    wrap = it.get("wrapW")
    if wrap:
        wrapped = []
        for line in lines:
            cur = ""
            for ch in line:
                plain = SEG.sub("", cur + ch)
                if f.getlength(plain) > wrap and cur:
                    wrapped.append(cur)
                    cur = ch
                else:
                    cur += ch
            wrapped.append(cur)
        lines = wrapped
    lh = size * 1.25
    width = int(max(1, max(f.getlength(SEG.sub("", ln)) for ln in lines))) + 6
    height = int(lh * len(lines)) + 6
    im = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for i, line in enumerate(lines):
        lw = f.getlength(SEG.sub("", line))
        x = 3
        j = it.get("justify")
        if j == "CENTER" or (not j and not wrap):
            x = 3 + (width - 6 - lw) / 2
        elif j == "RIGHT":
            x = width - 3 - lw
        for seg, col in segments(line, base):
            d.text((x, 2 + i * lh), seg, font=f, fill=col + (255,), stroke_width=1, stroke_fill=(0, 0, 0, 255))
            x += f.getlength(seg)
    arr = np.asarray(im).astype(np.float32) / 255.0
    arr[:, :, 3] *= alpha
    # Place inside the region's rectangle according to justification.
    l, b, w, h = it["l"], it["b"], it["w"], it["h"]
    j = it.get("justify")
    if j == "LEFT" or (wrap and not j):
        x = l - 3
    elif j == "RIGHT":
        x = l + w - width + 3
    else:
        x = l + w / 2 - width / 2
    y = H - (b + h) + (h - height) / 2 if (not wrap or it.get("middle")) else H - (b + h) - 2
    clip = it.get("clip")
    clipr = None
    if clip:
        clipr = (int(clip[0]), int(H - (clip[1] + clip[3])), int(clip[0] + clip[2]), int(H - clip[1]))
    composite(canvas, arr, int(round(x)), int(round(y)), clipr, False)


def render(src, dst):
    data = json.load(open(src, encoding="utf-8"))
    W, H = int(data["w"]), int(data["h"])
    canvas = np.zeros((H, W, 3), np.float32)
    canvas[:, :] = (0.16, 0.2, 0.17)
    bounds = None
    for it in data["items"]:
        clip = it.get("clip")
        clipr = None
        if clip:
            clipr = (int(clip[0]), int(H - (clip[1] + clip[3])), int(clip[0] + clip[2]), int(H - clip[1]))
        kind = it["kind"]
        if kind == "FontString":
            draw_text(canvas, it, H)
            continue
        col = it.get("color") or [1, 1, 1, 1]
        alpha = (col[3] if len(col) > 3 else 1) * it.get("alpha", 1)
        add = it.get("blend") == "ADD"
        if kind == "Line":
            im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(im).line((it["x0"], H - it["y0"], it["x1"], H - it["y1"]),
                                    fill=tuple(int(max(0, min(1, v)) * 255) for v in col[:3]) + (int(255 * max(0, min(1, alpha)) * 0.6),),
                                    width=max(1, int(it["thick"] * 0.25)))
            composite(canvas, np.asarray(im).astype(np.float32) / 255.0, 0, 0, clipr, add)
            continue
        w, h = it["w"], it["h"]
        iw, ih = int(round(w)), int(round(h))
        if iw < 1 or ih < 1 or alpha <= 0.003:
            continue
        x, y = int(round(it["l"])), int(round(H - (it["b"] + h)))
        if x > W or y > H or x + iw < 0 or y + ih < 0:
            continue
        if clipr and (x > clipr[2] or y > clipr[3] or x + iw < clipr[0] or y + ih < clipr[1]):
            continue
        tex = texture(it["file"])
        th, tw = tex.shape[:2]
        tc = it.get("tc") or [0, 1, 0, 1]
        cx0, cx1 = sorted((tc[0] * tw, tc[1] * tw))
        cy0, cy1 = sorted((tc[2] * th, tc[3] * th))
        box = (int(math.floor(cx0)), int(math.floor(cy0)), max(int(math.floor(cx0)) + 1, int(math.ceil(cx1))),
               max(int(math.floor(cy0)) + 1, int(math.ceil(cy1))))
        crop = Image.fromarray(tex, "RGBA").crop(box).convert("RGBa").resize((iw, ih), Image.BILINEAR).convert("RGBA")
        # Reversed texture coordinates mirror the image, as the client does.
        if tc[0] > tc[1]:
            crop = crop.transpose(Image.FLIP_LEFT_RIGHT)
        if tc[2] > tc[3]:
            crop = crop.transpose(Image.FLIP_TOP_BOTTOM)
        rot = it.get("rot")
        if rot:
            crop = crop.rotate(math.degrees(rot), resample=Image.BILINEAR)
        arr = np.asarray(crop).astype(np.float32) / 255.0
        arr = arr.copy()
        arr[:, :, 0] *= col[0]; arr[:, :, 1] *= col[1]; arr[:, :, 2] *= col[2]
        arr[:, :, 3] *= max(0.0, min(1.0, alpha))
        composite(canvas, arr, x, y, clipr, add)
        if it["level"] <= 2 and it["layer"] == 1:
            # The window's own background pieces give the crop rectangle.
            if bounds is None:
                bounds = (x, y, x + iw, y + ih)
            else:
                bounds = (min(bounds[0], x), min(bounds[1], y), max(bounds[2], x + iw), max(bounds[3], y + ih))
    out = Image.fromarray((np.clip(canvas, 0, 1) * 255).astype(np.uint8), "RGB")
    if bounds:
        pad = 6
        out = out.crop((max(0, bounds[0] - pad), max(0, bounds[1] - pad), min(W, bounds[2] + pad), min(H, bounds[3] + pad)))
    out.save(dst)
    print("rendered", dst, out.size)


if __name__ == "__main__":
    args = sys.argv[1:]
    for i in range(0, len(args), 2):
        render(args[i], args[i + 1])
