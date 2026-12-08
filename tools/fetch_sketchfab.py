#!/usr/bin/env python3
"""Downloads Sketchfab models (glTF) for the browser version's model builds, keeping only free-to-use licences.

Usage: python3 tools/fetch_sketchfab.py <packs dir> <uid>[:<file in its source archive>] [...]

Each model is saved as <packs>/sketchfab/<uid>/model.glb (Sketchfab's single-file glTF, whose
textures are already sized for real-time use; the zipped glTF is taken only when there is no
.glb), with info.json holding its name, author,
page and licence, which CREDITS.md repeats. Only CC0 and CC-BY models are fetched: anything
non-commercial, no-derivatives or share-alike is refused.

A uid followed by a colon and a path (uid:source/model.fbx) also fetches that one file of the
model's original upload, as <packs>/sketchfab/<uid>/source.<extension>: for a model whose glTF
conversion broke something the original keeps (see render_actors.import_model). Only that file is
read out of the archive, by ranges: the whole would be hundreds of megabytes of 8K pictures.

The Sketchfab API wants a token for downloads; this environment's network proxy adds it to
requests to api.sketchfab.com, so the script sends none itself.
"""
import json
import os
import struct
import sys
import urllib.request
import zipfile
import zlib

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


def fetch_member(root, uid, member):
    out = os.path.join(root, "sketchfab", uid, "source" + os.path.splitext(member)[1].lower())
    if os.path.exists(out):
        print("have", uid, member)
        return
    src = get_json(API + uid + "/download")["source"]
    url, size = src["url"], src["size"]

    def ranged(a, b):
        req = urllib.request.Request(url, headers={**UA, "Range": "bytes=%d-%d" % (a, b)})
        with urllib.request.urlopen(req, timeout=900) as r:
            return r.read()
    # (the archive's directory is at its end: read it, find the file, then read just the file)
    tail = ranged(max(0, size - (1 << 20)), size - 1)
    i = tail.rfind(b"PK\x05\x06")
    cd_size, cd_off = struct.unpack("<II", tail[i + 12:i + 20])
    cd = tail[len(tail) - (size - cd_off):][:cd_size]
    p = 0
    while cd[p:p + 4] == b"PK\x01\x02":
        method = struct.unpack("<H", cd[p + 10:p + 12])[0]
        csize = struct.unpack("<I", cd[p + 20:p + 24])[0]
        n, e, c = struct.unpack("<HHH", cd[p + 28:p + 34])
        off = struct.unpack("<I", cd[p + 42:p + 46])[0]
        if cd[p + 46:p + 46 + n].decode("utf8", "replace") == member:
            ln, le = struct.unpack("<HH", ranged(off, off + 29)[26:30])
            body = ranged(off + 30 + ln + le, off + 30 + ln + le + csize - 1)
            with open(out, "wb") as f:
                f.write(body if method == 0 else zlib.decompress(body, -15))
            print("fetched", uid, member, os.path.getsize(out) // 1024, "KB", flush=True)
            return
        p += 46 + n + e + c
    print("not in the source archive:", uid, member)


def main():
    root, uids = sys.argv[1], sys.argv[2:]
    for uid in uids:
        try:
            if ":" in uid:
                fetch(root, uid.split(":")[0])
                fetch_member(root, *uid.split(":", 1))
                continue
            fetch(root, uid)
        except Exception as e:      # one failure should not stop the rest
            print("failed", uid, e)


if __name__ == "__main__":
    main()
