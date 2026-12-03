#!/usr/bin/env python3
"""Ashen Abyss (web): stores the browser version's model pictures as WebP (EXT_texture_webp), a
third to a tenth of the download of their JPEGs and PNGs, the cut-out PNGs (leaves, hair, cloth
edges) most of all.

- Colour pictures at quality 80, normal maps at 88 (their errors show as lighting), the rest
  (roughness, occlusion) at 80. A picture keeps its alpha only where it uses it.
- A picture is replaced only where the WebP is smaller.
- A material whose colour picture was a JPEG is marked `extras.opaquePic` (the scenery code draws
  such a material solid whatever its alpha mode says, as it did when it could see the JPEG).

Run it last, after tools/slim_glb.py. Running it twice changes nothing more.

Usage: python3 tools/webp_glb.py <file.glb | directory> [<out directory>]
"""
import glob
import io
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from slim_glb import read_glb, write_glb, view_bytes  # noqa: E402

EXT = 'EXT_texture_webp'


def texture_image(tex):
    return (tex.get('extensions') or {}).get(EXT, {}).get('source', tex.get('source'))


def roles(j):
    """Image index -> 'normal' | 'color' | 'data', by how the materials sample it."""
    out = {}
    texs = j.get('textures', [])

    def mark(info, role):
        if isinstance(info, dict) and isinstance(info.get('index'), int):
            src = texture_image(texs[info['index']])
            if src is not None and out.get(src) != 'normal':
                out[src] = role if out.get(src) in (None, 'data') else out[src]

    for m in j.get('materials', []):
        pbr = m.get('pbrMetallicRoughness', {})
        mark(m.get('normalTexture'), 'normal')
        mark(pbr.get('baseColorTexture'), 'color')
        mark(m.get('emissiveTexture'), 'color')
        mark(pbr.get('metallicRoughnessTexture'), 'data')
        mark(m.get('occlusionTexture'), 'data')
    return out


def to_webp(data, role):
    try:
        im = Image.open(io.BytesIO(data))
        im.load()
    except Exception:
        return None
    alpha = False
    if im.mode in ('RGBA', 'LA', 'P', 'PA'):
        im = im.convert('RGBA')
        alpha = im.getchannel('A').getextrema()[0] < 250
    if not alpha:
        im = im.convert('RGB')
    out = io.BytesIO()
    im.save(out, 'WEBP', quality=88 if role == 'normal' else 80, method=6, alpha_quality=90, exact=False)
    return out.getvalue()


def convert(src, dst):
    j, binary = read_glb(src)
    images = j.get('images', [])
    role = roles(j)
    new_views = {}
    webp = set()
    for i, im in enumerate(images):
        if im.get('mimeType') == 'image/webp':
            webp.add(i)
            continue
        if 'bufferView' not in im:
            continue
        old = view_bytes(j, binary, im['bufferView'])
        new = to_webp(old, role.get(i, 'color'))
        if new and len(new) < len(old):
            new_views[im['bufferView']] = new
            webp.add(i)
    if not new_views:
        if src != dst:
            write_glb(dst, j, binary)
        return
    # (the colour pictures that were JPEGs: drawn solid, as before)
    texs = j.get('textures', [])
    for m in j.get('materials', []):
        bc = m.get('pbrMetallicRoughness', {}).get('baseColorTexture')
        if bc is not None:
            src_i = texture_image(texs[bc['index']])
            if src_i is not None and images[src_i].get('mimeType') == 'image/jpeg':
                m.setdefault('extras', {})['opaquePic'] = True
    for i in webp:
        images[i]['mimeType'] = 'image/webp'
    for t in texs:
        s = texture_image(t)
        if s in webp:
            t.pop('source', None)
            t.setdefault('extensions', {})[EXT] = {'source': s}
    for key in ('extensionsUsed', 'extensionsRequired'):
        lst = j.setdefault(key, [])
        if EXT not in lst:
            lst.append(EXT)
    # Repack the views in their order, the pictures replaced.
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
        before += a
        after += b
        print('%-34s %7.2f -> %7.2f MB' % (os.path.basename(f), a / 1e6, b / 1e6))
    print('total %.1f -> %.1f MB' % (before / 1e6, after / 1e6))


if __name__ == '__main__':
    main()
