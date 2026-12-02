#!/usr/bin/env python3
"""Downloads Poly Haven assets (CC0) used by the render scripts.

Usage: python3 tools/fetch_polyhaven.py <packs dir> textures|models <id> [<id> ...]

Textures: diffuse, OpenGL normal, roughness and displacement maps at 2k, as
<packs>/polyhaven/<id>/<id>_{diff,nor_gl,rough,disp}_2k.jpg.
Models: the glTF with its 2k textures, under <packs>/polyhaven/<id>/.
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
        print("fetched", aid)


if __name__ == "__main__":
    main()
