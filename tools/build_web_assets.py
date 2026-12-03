"""Builds the browser version's 3D assets from the downloaded free packs.

Usage: python3 tools/build_web_assets.py <packs dir> [--tex] [--models]   (no flag: both)

<packs dir> is where tools/fetch_polyhaven.py and tools/fetch_sketchfab.py put their downloads
(<packs>/polyhaven/<asset>/..., <packs>/sketchfab/<uid>/...).

- Textures (Poly Haven, CC0): each PBR set becomes web/assets/tex/<name>_{diff,nor,rough}.jpg at
  1024 pixels, enough for ground and walls seen from the game's camera.
- Models: run through Blender (tools/web_models_blender.py): decimated, textures shrunk, written
  as web/assets/models/<name>.glb, then made smaller to download (tools/slim_glb.py, then its
  pictures stored as WebP by tools/webp_glb.py, a small prop's at 512 pixels by tools/prop_textures_glb.py).
"""
import os
import subprocess
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import slim_glb  # noqa: E402
import webp_glb  # noqa: E402
import prop_textures_glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WEB = os.path.join(ROOT, "web")

# Ground, wall and trim materials used by the renderer (web/js/render/biomes.js).
TEXTURES = ["forrest_ground_01", "rocks_ground_02", "snow_02", "cobblestone_floor_04", "medieval_blocks_05",
            "slate_floor_02", "granite_tile", "castle_wall_slates", "stone_block_wall", "granite_wall", "cliff_side",
            "rock_face_03", "rock_face_04", "mossy_rock", "rock_06", "dark_wood", "metal_plate", "rusty_metal_02",
            "brown_mud_leaves_01", "aerial_beach_01", "aerial_grass_rock", "burned_ground_01", "snow_field_aerial",
            "coast_sand_rocks_02", "forest_leaves_02", "red_laterite_soil_stones", "volcanic_rock_tiles",
            # Roads through open ground.
            "rocky_trail", "dirt", "cobblestone_floor_08"]
SIZE = 1024
# Sets with small dark things strewn on them (twigs on snow_02) that tile into rows of the same
# marks across open ground: those are filled in from about them, in all three maps alike.
CLEAN = {"snow_02": 0.07}


def _blur(x, sigma):
    """A Gaussian blur that wraps across the edges (as the set tiles), by way of the FFT."""
    import numpy as np
    fy = np.fft.fftfreq(x.shape[0])[:, None]
    fx = np.fft.rfftfreq(x.shape[1])[None, :]
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(x) * g, s=x.shape)


def speck_mask(diff, depth):
    """Where a picture is darker than its surroundings by more than depth (0..1): a mask,
    widened and softened."""
    import numpy as np
    from PIL import ImageFilter
    lum = np.asarray(diff.convert("L"), dtype=np.float64) / 255.0
    dark = ((_blur(lum, 14) - lum) > depth).astype(np.uint8) * 255
    m = Image.fromarray(dark).filter(ImageFilter.MaxFilter(9))
    return np.clip(_blur(np.asarray(m, dtype=np.float64) / 255.0, 2.5) * 1.6, 0, 1)


def fill_specks(im, mask):
    """Fills the masked part of im from the picture about it (a blur that leaves the masked
    pixels out, widening until all are reached)."""
    import numpy as np
    a = np.asarray(im, dtype=np.float64)
    chans = a[..., None] if a.ndim == 2 else a
    keep = (mask < 0.05).astype(np.float64)
    out = np.zeros_like(chans)
    have = np.zeros(keep.shape, bool)
    for r in (3, 6, 12, 24, 48):
        w = _blur(keep, r)
        reach = (w > 0.02) & ~have
        for c in range(chans.shape[2]):
            v = _blur(chans[..., c] * keep, r) / np.maximum(w, 1e-6)
            out[..., c][reach] = v[reach]
        have |= reach
    k = mask[..., None]
    res = chans * (1 - k) + out * k
    res = res[..., 0] if a.ndim == 2 else res
    return Image.fromarray(np.clip(res + 0.5, 0, 255).astype(np.uint8))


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
        mask = None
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
            if name in CLEAN:
                if mask is None:
                    diff = [f for f in files if "_diff_" in f][0]
                    mask = speck_mask(Image.open(os.path.join(folder, diff)).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS), CLEAN[name])
                im = fill_specks(im, mask)
            im.save(out, "JPEG", quality=86, optimize=True)
            n += 1
    print("textures:", n, "written to", dst)


def shrink_glb(path, size):
    """Re-encodes the pictures inside a .glb at most `size` pixels on a side: JPEG (quality 84), or
    PNG where there is transparency. Blender's exporter keeps the sources' own 2k-4k files."""
    import io
    import json
    import struct
    data = open(path, "rb").read()
    magic, version, total = struct.unpack("<4sII", data[:12])
    jlen, jtype = struct.unpack("<II", data[12:20])
    doc = json.loads(data[20:20 + jlen])
    off = 20 + jlen
    blen, btype = struct.unpack("<II", data[off:off + 8])
    bin_ = data[off + 8:off + 8 + blen]
    views = doc.get("bufferViews", [])
    image_views = {}
    for img in doc.get("images", []):
        if "bufferView" in img:
            image_views[img["bufferView"]] = img
    out = bytearray()
    for i, v in enumerate(views):
        chunk = bin_[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        if i in image_views:
            im = Image.open(io.BytesIO(chunk))
            im.load()
            has_alpha = im.mode in ("RGBA", "LA") and im.getchannel("A").getextrema()[0] < 250
            if max(im.size) <= size and (im.format == "JPEG" or (im.format == "PNG" and has_alpha)):
                # Already small: left as it is (no second round of JPEG loss). A PNG without
                # transparency (normal and roughness maps) is re-encoded as JPEG below.
                while len(out) % 4:
                    out.append(0)
                v["byteOffset"] = len(out)
                out += chunk
                continue
            if max(im.size) > size:
                k = size / max(im.size)
                im = im.resize((max(4, int(im.size[0] * k)), max(4, int(im.size[1] * k))), Image.LANCZOS)
            alpha = im.mode in ("RGBA", "LA") and im.getchannel("A").getextrema()[0] < 250
            buf = io.BytesIO()
            if alpha:
                im.save(buf, "PNG", optimize=True)
                image_views[i]["mimeType"] = "image/png"
            else:
                im.convert("RGB").save(buf, "JPEG", quality=86 if im.format == "PNG" else 84, optimize=True)
                image_views[i]["mimeType"] = "image/jpeg"
            chunk = buf.getvalue()
        while len(out) % 4:
            out.append(0)
        v["byteOffset"] = len(out)
        v["byteLength"] = len(chunk)
        out += chunk
    while len(out) % 4:
        out.append(0)
    doc["buffers"][0]["byteLength"] = len(out)
    js = json.dumps(doc, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    res = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(js) + 8 + len(out))
    res += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(out), 0x004E4942) + bytes(out)
    open(path, "wb").write(res)


def build_models(packs):
    blender = "blender"
    script = os.path.join(ROOT, "tools", "web_models_blender.py")
    out = os.path.join(WEB, "assets", "models")
    os.makedirs(out, exist_ok=True)
    names = [a for a in sys.argv[3:] if not a.startswith("--")]
    if not names:
        r = subprocess.run([blender, "-b", "--factory-startup", "-P", script, "--", packs, out, "--list"],
                           capture_output=True, text=True)
        line = [ln for ln in r.stdout.splitlines() if ln.startswith("NAMES ")][0]
        names = [n for n in line.split()[1:] if not os.path.exists(os.path.join(out, n + ".glb"))]
    # One Blender per model: a heavy source cannot take the others down with it.
    for name in names:
        r = subprocess.run([blender, "-b", "--factory-startup", "-P", script, "--", packs, out, name],
                           capture_output=True, text=True)
        p = os.path.join(out, name + ".glb")
        if r.returncode != 0 or not os.path.exists(p):
            tail = "\n".join((r.stdout + r.stderr).splitlines()[-4:])
            print("  FAILED", name, r.returncode, tail, flush=True)
            continue
        before = os.path.getsize(p)
        shrink_glb(p, 1024)
        # (spare UV sets dropped, normals and weights packed small, near-lossless JPEGs saved again)
        slim_glb.slim(p, p)
        # (and its pictures as WebP, a third to a tenth of the JPEGs' and PNGs' download)
        webp_glb.convert(p, p)
        # (a small prop's pictures at 512 pixels: it covers a hundred or so on screen)
        prop_textures_glb.convert(p, p)
        print("  ", name, before // 1024, "->", os.path.getsize(p) // 1024, "KB", flush=True)


def main():
    packs = sys.argv[1]
    flags = set(a for a in sys.argv[2:] if a.startswith("--"))
    if not flags or "--tex" in flags:
        build_textures(packs)
    if not flags or "--models" in flags:
        build_models(packs)


if __name__ == "__main__":
    main()
