#!/usr/bin/env python3
"""Downloads Sketchfab models (glTF) for the render scripts, keeping only free-to-use licences.

Usage: python3 tools/fetch_sketchfab.py <packs dir> <uid> [<uid> ...]

Each model is saved as <packs>/sketchfab/<uid>/model.glb (Sketchfab's single-file glTF, whose
textures are already sized for real-time use; the zipped glTF is taken only when there is no
.glb), with info.json holding its name, author,
page and licence, which CREDITS.md repeats. Only CC0 and CC-BY models are fetched: anything
non-commercial, no-derivatives or share-alike is refused.

The Sketchfab API wants a token for downloads; this environment's network proxy adds it to
requests to api.sketchfab.com, so the script sends none itself.
"""
import json
import os
import sys
import urllib.request
import zipfile

API = "https://api.sketchfab.com/v3/models/"
UA = {"User-Agent": "ashen-abyss-asset-build"}
FREE = ("CC Attribution", "CC0 Public Domain")


def get_json(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return json.load(r)


def fetch(root, uid):
    out = os.path.join(root, "sketchfab", uid)
    if os.path.exists(os.path.join(out, "info.json")):
        print("have", uid)
        return
    m = get_json(API + uid)
    lic = (m.get("license") or {}).get("label", "")
    if lic not in FREE:
        print("refused", uid, m.get("name"), "licence:", lic)
        return
    d = get_json(API + uid + "/download")
    os.makedirs(out, exist_ok=True)
    pick = d.get("glb") or d.get("gltf")
    if not pick:
        print("no glTF", uid)
        return
    # The file comes from a signed storage URL: no credentials go with it.
    tmp = os.path.join(out, "download.part")
    with urllib.request.urlopen(urllib.request.Request(pick["url"], headers=UA), timeout=900) as r, open(tmp, "wb") as f:
        while True:
            chunk = r.read(1 << 20)
            if not chunk:
                break
            f.write(chunk)
    size = os.path.getsize(tmp)
    if d.get("glb"):
        os.replace(tmp, os.path.join(out, "model.glb"))
    else:
        with zipfile.ZipFile(tmp) as z:
            base = os.path.abspath(out) + os.sep
            for n in z.namelist():
                if not os.path.abspath(os.path.join(out, n)).startswith(base):
                    raise SystemExit("unsafe path in archive: " + n)
            z.extractall(out)
        os.remove(tmp)
    info = {
        "uid": uid, "name": m.get("name"), "author": m["user"]["displayName"], "user": m["user"]["username"],
        "page": m.get("viewerUrl"), "license": lic, "licenseUrl": (m.get("license") or {}).get("url"),
        "animations": m.get("animationCount"), "faces": m.get("faceCount"),
    }
    json.dump(info, open(os.path.join(out, "info.json"), "w"), indent=1, ensure_ascii=False)
    print("fetched", uid, info["name"], "by", info["author"], "(%s)" % lic, size // 1024, "KB", flush=True)


def main():
    root, uids = sys.argv[1], sys.argv[2:]
    for uid in uids:
        try:
            fetch(root, uid)
        except Exception as e:      # one failure should not stop the rest
            print("failed", uid, e)


if __name__ == "__main__":
    main()
