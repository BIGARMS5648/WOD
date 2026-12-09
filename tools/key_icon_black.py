#!/usr/bin/env python3
"""Cuts the black ground out from under the item pictures in an icon atlas.

Usage: python3 tools/key_icon_black.py <atlas.webp> <cell px> <x,y,w,h>[:holes] [...]

Flare's item icons are painted on black. Drawn by lightening, the black gave way to the slot
behind, but so did every part of the item darker than that slot: on the red ground of a thing
the hero cannot use, a brown quiver or a dark glove vanished into it. Here the black that reaches
a cell's edge (only that: a dark buckle inside the picture keeps its colour) becomes see-through,
the pixels at the picture's rim fading with their brightness, so the pictures can be laid over
any ground as they are. Each x,y,w,h is a block of cells (in pixels) to treat; the rest of the
atlas is left as it is. A block marked :holes also has the black closed in by its pictures cut
away (inside a ring, a necklace's loop): only rings and necklaces, since in other pictures that
black is the painting's own (the gaps between a cuirass's plates).

Applied to the atlases as they came (each once):
  key_icon_black.py web/assets/img/ui_icons3.webp 64 0,0,1024,320 0,0,256,64:holes 832,0,192,64:holes \
      448,128,576,64:holes 0,192,64,64:holes
  key_icon_black.py web/assets/img/ui_icons5.webp 64 0,0,128,64 256,0,256,64 0,64,512,64 0,192,192,64
"""
import sys
from collections import deque

from PIL import Image

DARK = 14      # (0-255) as dark as this and joined to the cell's edge: the ground
RIM = 48       # rim pixels darker than this fade with their brightness
HOLE, HOLE_SIZE = 6, 12   # black closed in by the picture: this dark, this many pixels


def key_cell(px, W, x0, y0, n, holes):
    dark = lambda x, y: max(px[x, y][:3]) <= DARK
    ground = set()
    q = deque()
    for i in range(n):
        for (x, y) in ((x0 + i, y0), (x0 + i, y0 + n - 1), (x0, y0 + i), (x0 + n - 1, y0 + i)):
            if (x, y) not in ground and dark(x, y):
                ground.add((x, y)); q.append((x, y))
    while q:
        x, y = q.popleft()
        for (u, v) in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if x0 <= u < x0 + n and y0 <= v < y0 + n and (u, v) not in ground and dark(u, v):
                ground.add((u, v)); q.append((u, v))
    # Black closed in by the picture (inside a ring, a necklace's loop) is ground too: a patch of it
    # of some size, quite black (the painting's own shadows are seldom that dark, or that large).
    seen = set(ground)
    for y in range(y0, y0 + n if holes else y0):
        for x in range(x0, x0 + n):
            if (x, y) in seen or max(px[x, y][:3]) > HOLE:
                continue
            patch = [(x, y)]; seen.add((x, y)); q.append((x, y))
            while q:
                a, b = q.popleft()
                for (u, v) in ((a + 1, b), (a - 1, b), (a, b + 1), (a, b - 1)):
                    if x0 <= u < x0 + n and y0 <= v < y0 + n and (u, v) not in seen and max(px[u, v][:3]) <= HOLE:
                        seen.add((u, v)); patch.append((u, v)); q.append((u, v))
            if len(patch) >= HOLE_SIZE:
                ground.update(patch)
    for (x, y) in ground:
        px[x, y] = (0, 0, 0, 0)
    # The rim: a pixel touching the ground, dark, is part ground (it was painted antialiased on black).
    for y in range(y0, y0 + n):
        for x in range(x0, x0 + n):
            if (x, y) in ground:
                continue
            if not any((u, v) in ground for (u, v) in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))):
                continue
            r, g, b, a = px[x, y]
            m = max(r, g, b)
            if m < RIM:
                k = m / RIM
                px[x, y] = (min(255, round(r / k)), min(255, round(g / k)), min(255, round(b / k)), round(a * k))


def main():
    path, n = sys.argv[1], int(sys.argv[2])
    im = Image.open(path).convert("RGBA")
    px = im.load()
    cells = {}
    for block in sys.argv[3:]:
        box, _, flag = block.partition(":")
        bx, by, bw, bh = map(int, box.split(","))
        for y0 in range(by, by + bh, n):
            for x0 in range(bx, bx + bw, n):
                cells[(x0, y0)] = cells.get((x0, y0), False) or flag == "holes"
    for (x0, y0), holes in sorted(cells.items()):
        key_cell(px, im.width, x0, y0, n, holes)
    im.save(path, lossless=True, method=6)
    print("keyed", path)


if __name__ == "__main__":
    main()
