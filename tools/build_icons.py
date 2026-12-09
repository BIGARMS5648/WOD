"""Builds the page's icons (tab, home screen) from the title screen's picture: the fortress gate,
lit by its braziers, cut square from web/assets/img/title_bg.webp (see CREDITS.md, Title screen).

Usage: python3 tools/build_icons.py   (needs Pillow)

Writes web/assets/img/icon_64.png, icon_192.png and icon_512.png.
"""
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMG = os.path.join(ROOT, "web", "assets", "img")

# The gate's arch, its wall and the two braziers before it (in the 2048 x 1024 picture).
CX, CY, SIDE = 1024, 600, 640


def main():
    bg = Image.open(os.path.join(IMG, "title_bg.webp")).convert("RGB")
    sq = bg.crop((CX - SIDE // 2, CY - SIDE // 2, CX + SIDE // 2, CY + SIDE // 2))
    for size in (64, 192, 512):
        path = os.path.join(IMG, "icon_%d.png" % size)
        sq.resize((size, size), Image.LANCZOS).save(path, optimize=True)
        print(path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
