#!/usr/bin/env python3
"""Ashen Abyss (web): gives the small props their pictures at 512 pixels instead of 1024.

A lantern, a chest or a tree stump stands a metre or two tall: from the game's camera it covers 60
to 150 pixels of the screen, a few times fewer than its 1024-pixel pictures hold, and its colour,
normal and roughness maps made up most of the first town's download. A model that stands no more
than 3 metres in any direction (and has no skeleton: heroes, monsters and the companions keep
theirs, for the panels that show them large) has each picture larger than 512 pixels shrunk to 512 on its longer side and stored again as WebP,
at the qualities of tools/webp_glb.py. Normal maps are made unit length again after shrinking.

Run it after tools/webp_glb.py. Running it twice changes nothing more.

Usage: python3 tools/prop_textures_glb.py <file.glb | directory> [<out directory>]
"""
import glob
import io
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from slim_glb import read_glb, view_bytes, write_glb  # noqa: E402
from webp_glb import roles  # noqa: E402

SIZE = 512
MAX_EXTENT = 3.0


def node_matrix(n):
    if 'matrix' in n:
        return np.array(n['matrix'], dtype=float).reshape(4, 4).T
    t = np.array(n.get('translation', [0, 0, 0]), dtype=float)
    x, y, z, w = n.get('rotation', [0, 0, 0, 1])
    s = np.array(n.get('scale', [1, 1, 1]), dtype=float)
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m = np.eye(4)
    m[:3, :3] = r * s
    m[:3, 3] = t
    return m


def extent(j):
    """The model's largest size in any direction (metres), from its accessors' bounds."""
    lo, hi = np.full(3, np.inf), np.full(3, -np.inf)

    def walk(i, parent):
        nonlocal lo, hi
        node = j['nodes'][i]
        m = parent @ node_matrix(node)
        if 'mesh' in node:
            for p in j['meshes'][node['mesh']]['primitives']:
                a = j['accessors'][p['attributes']['POSITION']]
                if 'min' not in a:
                    continue
                for cx in (a['min'][0], a['max'][0]):
                    for cy in (a['min'][1], a['max'][1]):
                        for cz in (a['min'][2], a['max'][2]):
                            v = (m @ np.array([cx, cy, cz, 1.0]))[:3]
                            lo, hi = np.minimum(lo, v), np.maximum(hi, v)
        for c in node.get('children', []):
            walk(c, m)

    scene = j['scenes'][j.get('scene', 0)]
    for r in scene['nodes']:
        walk(r, np.eye(4))
    return float((hi - lo).max()) if np.isfinite(lo).all() else 0.0


def shrink(data, role):
    im = Image.open(io.BytesIO(data))
    im.load()
    if max(im.size) <= SIZE:
        return None
    k = SIZE / max(im.size)
    size = (max(4, round(im.size[0] * k)), max(4, round(im.size[1] * k)))
    alpha = im.mode in ('RGBA', 'LA', 'P', 'PA') and im.convert('RGBA').getchannel('A').getextrema()[0] < 250
    im = im.convert('RGBA' if alpha else 'RGB').resize(size, Image.LANCZOS)
    if role == 'normal':
        a = np.asarray(im.convert('RGB'), dtype=np.float32) / 127.5 - 1.0
        a /= np.maximum(np.linalg.norm(a, axis=2, keepdims=True), 1e-6)
        im = Image.fromarray(np.clip((a + 1.0) * 127.5 + 0.5, 0, 255).astype(np.uint8), 'RGB')
    out = io.BytesIO()
    im.save(out, 'WEBP', quality=88 if role == 'normal' else 80, method=6, alpha_quality=90, exact=False)
    return out.getvalue()


def convert(src, dst):
    j, binary = read_glb(src)
    if j.get('skins') or not j.get('images') or extent(j) > MAX_EXTENT:
        if src != dst:
            write_glb(dst, j, binary)
        return
    role = roles(j)
    new_views = {}
    for i, im in enumerate(j['images']):
        if 'bufferView' not in im or im.get('mimeType') != 'image/webp':
            continue
        new = shrink(view_bytes(j, binary, im['bufferView']), role.get(i, 'color'))
        if new:
            new_views[im['bufferView']] = new
    if not new_views:
        if src != dst:
            write_glb(dst, j, binary)
        return
    out = bytearray()
    for vi, v in enumerate(j['bufferViews']):
        data = new_views.get(vi, view_bytes(j, binary, vi))
        out.extend(b'\0' * (-len(out) % 4))
        v['byteOffset'] = len(out)
        v['byteLength'] = len(data)
        v['buffer'] = 0
        out.extend(data)
    j['buffers'] = [{'byteLength': len(out)}]
    write_glb(dst, j, bytes(out))


def main():
    src = sys.argv[1]
    out_dir = sys.argv[2] if len(sys.argv) > 2 else None
    files = sorted(glob.glob(os.path.join(src, '*.glb'))) if os.path.isdir(src) else [src]
    before = after = 0
    for f in files:
        dst = os.path.join(out_dir, os.path.basename(f)) if out_dir else f
        if out_dir:
            os.makedirs(out_dir, exist_ok=True)
        a = os.path.getsize(f)
        convert(f, dst)
        b = os.path.getsize(dst)
        before, after = before + a, after + b
        if b != a:
            print(f'{os.path.basename(f)}: {a // 1024} -> {b // 1024} KB')
    print(f'total {before / 1e6:.1f} -> {after / 1e6:.1f} MB')


if __name__ == '__main__':
    main()
