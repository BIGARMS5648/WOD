#!/usr/bin/env python3
"""Builds the interface skin from the renders of tools/render_ui.py and writes it over the
interface textures (same names and layouts as before), plus AshenAbyss/UISkin.lua.

Usage: python3 tools/build_ui_skin.py <render dir>

One carved frame (Poly Haven's fancy_picture_frame_02, CC0, rendered in blackened iron) gives every border: its ornate corners
the panels' corners, its plain run of moulding the panels' edges and, cut across and mitred, the
thin rims of buttons, slots and sockets; its rosette is the knot on the bar. Poly Haven's leathers
(brown_leather, fabric_leather_02) are the surfaces. Pieces are cropped, masked, toned, resized and
put together; nothing is drawn.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "AshenAbyss", "Art")
LUA = os.path.join(ROOT, "AshenAbyss", "UISkin.lua")
SRC = sys.argv[1]

METAL = (0.82, 0.78, 0.74)         # a cold cast to the iron
BORDER = 365                       # frame thickness in the render, from its outer edge
CORNER = 650                       # how far the corner ornament reaches
PLAIN = (700, 740)                 # a plain run of moulding along the top edge (x in the render)


def tone(im, rgb, k=1.0):
    a = np.array(im.convert("RGBA")).astype(np.float32)
    a[..., 0] *= rgb[0] * k
    a[..., 1] *= rgb[1] * k
    a[..., 2] *= rgb[2] * k
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def save(im, name):
    im.save(os.path.join(ART, name + ".tga"))


frame = ImageEnhance.Contrast(ImageEnhance.Color(Image.open(os.path.join(SRC, "frame.png")).convert("RGBA")).enhance(0.55)).enhance(1.15)
frame = tone(frame, METAL, 0.8)
fa = np.array(frame)
ys, xs = np.where(fa[..., 3] > 128)
OX, OY, OX2, OY2 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
# Inside the moulding (the backing board) is not frame.
fa[OY + BORDER:OY2 - BORDER, OX + BORDER:OX2 - BORDER, 3] = 0
frame = Image.fromarray(fa)
W, H = frame.size

leather = Image.open(os.path.join(SRC, "brown_leather.png")).convert("RGB")
tan = Image.open(os.path.join(SRC, "fabric_leather_02.png")).convert("RGB")


def dark(im, sat=0.45):
    """Leather drained of most of its colour: the dark ARPG palette is near black, not brown."""
    return ImageEnhance.Color(im).enhance(sat)


def surface(img, size, k, tint=(1, 1, 1)):
    """A leather surface of the given size, toned; the render is seamless and tiles."""
    w, h = size
    t = max(w, h, 256)                       # one piece wide enough that no seam shows
    tile = img.resize((t, t), Image.LANCZOS)
    out = Image.new("RGB", (w, h))
    for y in range(0, h, tile.height):
        for x in range(0, w, tile.width):
            out.paste(tile, (x, y))
    return tone(out, tint, k).convert("RGBA")


# The moulding cut across: outer edge at the top, inner edge at the bottom.
profile = frame.crop((PLAIN[0], OY, PLAIN[1], OY + BORDER))


def rim(size, t, fill):
    """A frame of moulding t pixels wide round a w x h picture, its corners mitred."""
    w, h = size
    out = fill.copy() if fill is not None else Image.new("RGBA", (w, h), (0, 0, 0, 0))
    top = profile.resize((w, t), Image.LANCZOS)
    side = profile.rotate(90, expand=True).resize((t, h), Image.LANCZOS)      # outer edge on the left
    yy, xx = np.mgrid[0:h, 0:w]
    parts = [
        (top, (0, 0), (yy <= xx) & (yy <= (w - 1 - xx))),
        (top.rotate(180), (0, h - t), ((h - 1 - yy) <= xx) & ((h - 1 - yy) <= (w - 1 - xx))),
        (side, (0, 0), (xx < yy) & (xx < (h - 1 - yy))),
        (side.rotate(180), (w - t, 0), ((w - 1 - xx) < yy) & ((w - 1 - xx) < (h - 1 - yy))),
    ]
    for im, (px, py), mask in parts:
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        layer.paste(im, (px, py))
        la = np.array(layer)
        la[..., 3] = (la[..., 3] * mask).astype(np.uint8)
        out.alpha_composite(Image.fromarray(la))
    return out


def nine(corner_px, size, m):
    """The ornate frame as a nine-slice texture: size x size, corners m x size wide."""
    c = int(size * m)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    corners = {
        (0, 0): frame.crop((OX, OY, OX + corner_px, OY + corner_px)),
        (1, 0): frame.crop((OX2 - corner_px, OY, OX2, OY + corner_px)),
        (0, 1): frame.crop((OX, OY2 - corner_px, OX + corner_px, OY2)),
        (1, 1): frame.crop((OX2 - corner_px, OY2 - corner_px, OX2, OY2)),
    }
    for (i, j), im in corners.items():
        out.paste(im.resize((c, c), Image.LANCZOS), (i * (size - c), j * (size - c)))
    span = size - 2 * c
    top = frame.crop((PLAIN[0], OY, PLAIN[1], OY + corner_px)).resize((span, c), Image.LANCZOS)
    bot = frame.crop((PLAIN[0], OY2 - corner_px, PLAIN[1], OY2)).resize((span, c), Image.LANCZOS)
    py = (OY + OY2) // 2 - 260               # a plain run down the sides, above the middle ornament
    left = frame.crop((OX, py, OX + corner_px, py + 40)).resize((c, span), Image.LANCZOS)
    right = frame.crop((OX2 - corner_px, py, OX2, py + 40)).resize((c, span), Image.LANCZOS)
    out.paste(top, (c, 0))
    out.paste(bot, (c, size - c))
    out.paste(left, (0, c))
    out.paste(right, (size - c, c))
    return out


def main():
    # Panels: the ornate frame (corners reach a quarter of the texture), dark leather behind.
    save(nine(CORNER, 256, 0.25), "ui_panel")
    save(dark(surface(leather, (512, 1024), 0.42)), "ui_wall")
    save(dark(surface(leather, (512, 512), 0.30)), "ui_slab")
    # The title band: darker leather between two runs of the moulding's twisted bead.
    bead = frame.crop((PLAIN[0], OY + 288, PLAIN[0] + 400, OY + 332))
    head = dark(surface(leather, (512, 32), 0.24))
    b = bead.resize((512, 5), Image.LANCZOS)
    head.alpha_composite(b, (0, 0))
    head.alpha_composite(b.rotate(180), (0, 27))
    save(head, "ui_header")
    # Buttons: dark leather in a thin iron rim, 384 x 48 on a 512 x 64 texture; four states.
    face = dark(surface(tan, (384, 48), 0.32), 0.35)
    btn = rim((384, 48), 9, face)
    for name, k, sat in (("ui_button", 1.0, 1.0), ("ui_button_hi", 1.28, 1.1), ("ui_button_down", 0.78, 1.0),
                         ("ui_button_off", 0.62, 0.15)):
        im = ImageEnhance.Brightness(btn).enhance(k)
        im = ImageEnhance.Color(im).enhance(sat)
        canvas = Image.new("RGBA", (512, 64), (0, 0, 0, 0))
        canvas.paste(im, (0, 0))
        save(canvas, name)
    # Slots and sockets: dark leather sunk in a narrow rim.
    # (the narrow rims are darker than the panels' frame, so that a grid of them stays quiet)
    save(tone(rim((64, 64), 4, dark(surface(leather, (64, 64), 0.42))), (1, 1, 1), 0.85), "ui_slot")
    save(tone(rim((64, 64), 4, surface(leather, (64, 64), 0.6, (1.05, 0.95, 0.8))), (1, 1, 1), 0.8), "ui_slot_on")
    save(tone(rim((64, 64), 8, surface(leather, (64, 64), 0.36)), (1, 1, 1), 0.78), "hud_socket")
    save(tone(rim((64, 64), 4, surface(leather, (64, 64), 0.42)), (1, 1, 1), 0.6), "ui_inset")
    save(rim((256, 256), 22, None), "ui_portrait")
    # The bar along the bottom: leather under a run of moulding; at each end the frame's corner
    # turns down to the orb; in the middle, the rosette from the top of the frame.
    G = 24                                    # moulding height on the bar (of the 70 rows used)
    run = dark(surface(leather, (64, 128), 0.26))
    run.alpha_composite(profile.resize((64, G), Image.LANCZOS), (0, 0))
    save(run, "hud_run")
    endt = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    endt.paste(dark(surface(leather, (128, 70), 0.26)), (0, 0))
    corner = frame.crop((OX, OY, OX + CORNER, OY + CORNER))
    cs = int(CORNER * G / BORDER)
    endt.alpha_composite(corner.resize((cs, cs), Image.LANCZOS).crop((0, 0, min(cs, 128), min(cs, 70))), (0, 0))
    endt.alpha_composite(profile.resize((128 - cs, G), Image.LANCZOS), (cs, 0)) if cs < 128 else None
    save(endt, "hud_end")
    cx = (OX + OX2) // 2
    rosette = frame.crop((cx - 190, OY, cx + 190, OY + 330))
    knot = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    r = rosette.resize((84, int(84 * 330 / 380)), Image.LANCZOS)
    knot.alpha_composite(r, (0, 0))
    save(knot, "hud_knot")
    # The title screen's buttons: one granite slab (from inside a single tile of Poly Haven's
    # granite_tile, so no joint shows) in a rim of the iron moulding, 448 x 56 on 512 x 64; the lit
    # state is the stone catching more light, the pressed one less.
    granite = Image.open(os.path.join(SRC, "granite_tile.png")).convert("RGB")
    slab = granite.crop((220, 420, 220 + 448, 420 + 56)).convert("RGBA")     # between the joints
    slab = ImageEnhance.Color(slab).enhance(0.6)
    big = rim((448, 56), 9, slab)
    for name, k in (("ui_menu", 0.95), ("ui_menu_hi", 1.35), ("ui_menu_down", 0.7), ("ui_menu_off", 0.55)):
        canvas = Image.new("RGBA", (512, 64), (0, 0, 0, 0))
        im = ImageEnhance.Brightness(big).enhance(k)
        if name == "ui_menu_off":
            im = ImageEnhance.Color(im).enhance(0.2)
        canvas.paste(im, (0, 0))
        save(canvas, name)
    with open(LUA, "w", encoding="utf-8") as f:
        f.write("-- Generated by tools/build_ui_skin.py. Do not edit by hand.\n"
                "-- The interface skin: a carved frame in blackened iron and dark leathers (Poly Haven),\n"
                "-- see tools/build_ui_skin.py.\n"
                "local ADDON, ns = ...\n"
                "ns.ART.ui.frameMargin = 0.25      -- the ornate corners take a quarter of ui_panel\n"
                "ns.ART.ui.frameOut = 24           -- how far a panel's frame stands outside it\n"
                "ns.ART.ui.frameWidth = 58         -- the frame's corner, on screen\n")
    print("skin written")


if __name__ == "__main__":
    main()
