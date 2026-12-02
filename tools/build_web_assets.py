"""Builds the browser version's 3D assets from the downloaded free packs.

Usage: python3 tools/build_web_assets.py <packs dir> [--tex] [--models]   (no flag: both)

<packs dir> is where tools/fetch_polyhaven.py and tools/fetch_sketchfab.py put their downloads
(<packs>/polyhaven/<asset>/..., <packs>/sketchfab/<uid>/...).

- Textures (Poly Haven, CC0): each PBR set becomes web/assets/tex/<name>_{diff,nor,rough}.jpg at
  1024 pixels, enough for ground and walls seen from the game's camera.
- Models: run through Blender (tools/web_models_blender.py): decimated, textures shrunk, written
  as web/assets/models/<name>.glb.
"""
import os
import subprocess
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEB = os.path.join(ROOT, "web")

# Ground, wall and trim materials used by the renderer (web/js/render/biomes.js).
TEXTURES = ["forrest_ground_01", "rocks_ground_02", "snow_02", "cobblestone_floor_04", "medieval_blocks_05",
            "slate_floor_02", "granite_tile", "castle_wall_slates", "stone_block_wall", "granite_wall", "cliff_side",
            "rock_face_03", "rock_face_04", "mossy_rock", "rock_06", "dark_wood", "metal_plate", "rusty_metal_02",
            "brown_mud_leaves_01", "aerial_beach_01", "aerial_grass_rock", "burned_ground_01", "snow_field_aerial",
            "coast_sand_rocks_02", "forest_leaves_02", "red_laterite_soil_stones", "volcanic_rock_tiles"]
SIZE = 1024


def build_textures(packs):
    src_root = os.path.join(packs, "polyhaven")
    dst = os.path.join(WEB, "assets", "tex")
    os.makedirs(dst, exist_ok=True)
    n = 0
    for name in TEXTURES:
        folder = os.path.join(src_root, name)
        if not os.path.isdir(folder):
            print("  (missing)", name)
            continue
        files = os.listdir(folder)
        for kind, key in (("diff", "_diff_"), ("nor", "_nor_gl_"), ("rough", "_rough_")):
            pick = [f for f in files if key in f and f.endswith((".jpg", ".png"))]
            if not pick:
                continue
            out = os.path.join(dst, f"{name}_{kind}.jpg")
            if os.path.exists(out):
                continue
            im = Image.open(os.path.join(folder, pick[0]))
            im = im.convert("L" if kind == "rough" else "RGB")
            im = im.resize((SIZE, SIZE), Image.LANCZOS)
            im.save(out, "JPEG", quality=86, optimize=True)
            n += 1
    print("textures:", n, "written to", dst)


def build_models(packs):
    blender = "blender"
    script = os.path.join(ROOT, "tools", "web_models_blender.py")
    out = os.path.join(WEB, "assets", "models")
    os.makedirs(out, exist_ok=True)
    subprocess.run([blender, "-b", "--factory-startup", "-P", script, "--", packs, out] + sys.argv[3:], check=True)


def main():
    packs = sys.argv[1]
    flags = set(a for a in sys.argv[2:] if a.startswith("--"))
    if not flags or "--tex" in flags:
        build_textures(packs)
    if not flags or "--models" in flags:
        build_models(packs)


if __name__ == "__main__":
    main()
