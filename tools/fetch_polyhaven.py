#!/usr/bin/env python3
"""Downloads Poly Haven assets (CC0) for the browser version's model and texture builds.

Usage: python3 tools/fetch_polyhaven.py <packs dir> textures|models <id> [<id> ...]

Textures: diffuse, OpenGL normal, roughness and displacement maps at 2k, as
<packs>/polyhaven/<id>/<id>_{diff,nor_gl,rough,disp}_2k.jpg.
Models: the glTF with its 2k textures, under <packs>/polyhaven/<id>/. Where the model's cut-out (grass
blades on cards) comes as a separate Alpha map, it is folded into the diffuse picture's alpha channel as a
PNG, and the glTF pointed at that, since the glTF's own diffuse JPEG has none.
"""
import json
import os
import sys
import urllib.request

API = "https://api.polyhaven.com/files/"


def get(url, dst):
    if os.path.exists(dst) and os.path.getsize(dst) > 0:
        return
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": "ashen-abyss-asset-build"})
    with urllib.request.urlopen(req, timeout=120) as r, open(dst + ".part", "wb") as f:
        f.write(r.read())
    os.replace(dst + ".part", dst)


def fold_alpha(out, gltf_path, alpha_url):
    from PIL import Image
    apath = os.path.join(out, "textures", os.path.basename(alpha_url))
    get(alpha_url, apath)
    with open(gltf_path) as f:
        g = json.load(f)
    for mat in g.get("materials", []):
        bc = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if bc is None:
            continue
        img = g["images"][g["textures"][bc["index"]]["source"]]
        if img["uri"].endswith(".png"):
            continue
        diff = Image.open(os.path.join(out, img["uri"])).convert("RGB")
        alpha = Image.open(apath).convert("L").resize(diff.size)
        diff.putalpha(alpha)
        rel = os.path.splitext(img["uri"])[0] + "_alpha.png"
        diff.save(os.path.join(out, rel), optimize=True)
        img["uri"], img["mimeType"] = rel, "image/png"
        mat["alphaMode"] = "MASK"
        mat["alphaCutoff"] = 0.5
    with open(gltf_path, "w") as f:
        json.dump(g, f)


def main():
    root, kind, ids = sys.argv[1], sys.argv[2], sys.argv[3:]
    for aid in ids:
        with urllib.request.urlopen(urllib.request.Request(API + aid, headers={"User-Agent": "ashen-abyss-asset-build"}),
                                    timeout=60) as r:
            files = json.load(r)
        out = os.path.join(root, "polyhaven", aid)
        if kind == "textures":
            for key, short in (("Diffuse", "diff"), ("nor_gl", "nor_gl"), ("Rough", "rough"), ("Displacement", "disp")):
                if key in files:
                    get(files[key]["2k"]["jpg"]["url"], os.path.join(out, "%s_%s_2k.jpg" % (aid, short)))
        else:
            g = files["gltf"]["2k"]["gltf"]
            get(g["url"], os.path.join(out, os.path.basename(g["url"])))
            for rel, inc in g.get("include", {}).items():
                get(inc["url"], os.path.join(out, rel))
            if "Alpha" in files:
                fold_alpha(out, os.path.join(out, os.path.basename(g["url"])), files["Alpha"]["2k"]["png"]["url"])
        print("fetched", aid)


if __name__ == "__main__":
    main()
