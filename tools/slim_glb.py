#!/usr/bin/env python3
"""Ashen Abyss (web): makes the browser version's models smaller to download, without changing
how they look or what the code reads from them.

- UV sets that no material of the mesh samples are dropped (the scanned and rigged models carry
  two to four, for baking).
- Normals are stored as signed bytes (KHR_mesh_quantization, as meshoptimizer does by default).
- Skin weights are stored as normalized 16-bit integers (core glTF), summing exactly to one.
- UVs that stay within 0..1 are stored as normalized 16-bit integers (core glTF).
- The conifers' needle pictures (cut out by their alpha) are stored with 256 colours: no difference
  to see among a thousand needles, a fifth of the size. (Not the creatures' skins: gradients band.)
- JPEG pictures saved near quality 100 are saved again at 86 (keeping their colour sampling, which
  normal maps need); every JPEG and PNG has its coding tables optimized (a picture is only replaced when the new file is smaller).

- Parts a model's source carried only for its showcase (a turntable base under a figure) are
  dropped with their meshes, materials and pictures (DROP_NODES).

Positions and indices are left as they are (the scenery code bakes node transforms into its
geometry, which quantized positions would not survive).

Usage: python3 tools/slim_glb.py <file.glb | directory> [<out directory>]
       (in place when no out directory is given; running it twice changes nothing more)
"""
import glob
import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT2': 4, 'MAT3': 9, 'MAT4': 16}
ARRAY_BUFFER = 34962
# Models whose PNG pictures (needles and twigs, cut out by alpha) are stored as 256-colour palettes.
PALETTE = {'noble_fir', 'conifer_shrub', 'conifer_sapling'}


def read_glb(path):
    b = open(path, 'rb').read()
    magic, _, _ = struct.unpack_from('<III', b, 0)
    assert magic == 0x46546C67, path + ': not a glb'
    jl, _ = struct.unpack_from('<II', b, 12)
    j = json.loads(b[20:20 + jl])
    binary = b''
    if len(b) > 20 + jl:
        bl, _ = struct.unpack_from('<II', b, 20 + jl)
        binary = b[28 + jl:28 + jl + bl]
    return j, binary


def write_glb(path, j, binary):
    js = json.dumps(j, separators=(',', ':')).encode('utf-8')
    js += b' ' * (-len(js) % 4)
    binary += b'\0' * (-len(binary) % 4)
    out = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + (8 + len(binary) if binary else 0))
    out += struct.pack('<II', len(js), 0x4E4F534A) + js
    if binary:
        out += struct.pack('<II', len(binary), 0x004E4942) + binary
    open(path, 'wb').write(out)


def view_bytes(j, binary, vi):
    bv = j['bufferViews'][vi]
    o = bv.get('byteOffset', 0)
    return binary[o:o + bv['byteLength']]


def accessor_array(j, binary, ai):
    a = j['accessors'][ai]
    bv = j['bufferViews'][a['bufferView']]
    if not a['count']:
        return np.zeros((0, NC[a['type']]), CT[a['componentType']])
    dt, nc = np.dtype(CT[a['componentType']]), NC[a['type']]
    off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    stride = bv.get('byteStride', dt.itemsize * nc)
    raw = np.frombuffer(binary, dtype=np.uint8, count=stride * (a['count'] - 1) + dt.itemsize * nc, offset=off)
    rows = np.lib.stride_tricks.as_strided(raw, shape=(a['count'], dt.itemsize * nc), strides=(stride, 1))
    return np.ascontiguousarray(rows).view(dt).reshape(a['count'], nc)


def tex_coords_used(material):
    """The UV sets a material samples (texture infos anywhere in it, extensions included)."""
    used = set()

    def walk(x):
        if isinstance(x, dict):
            # (in a material, only a texture info has an index)
            if isinstance(x.get('index'), int):
                tt = (x.get('extensions') or {}).get('KHR_texture_transform') or {}
                used.add(tt.get('texCoord', x.get('texCoord', 0)))
            for v in x.values():
                walk(v)
        elif isinstance(x, list):
            for v in x:
                walk(v)
    walk(material)
    return used


def slim_image(data, mime, palette=False):
    try:
        im = Image.open(io.BytesIO(data))
        im.load()
    except Exception:
        return data
    out = io.BytesIO()
    if mime == 'image/jpeg' and im.format == 'JPEG' and getattr(im, 'quantization', None):
        q = sum(im.quantization[0]) // 64
        if q < 10:
            im.save(out, 'JPEG', quality=86, subsampling='keep', optimize=True, progressive=True)
        else:
            im.save(out, 'JPEG', qtables=im.quantization, subsampling='keep', optimize=True, progressive=True)
    elif mime == 'image/png' and im.format == 'PNG':
        if palette and im.mode in ('RGBA', 'RGB'):
            im = im.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG)
        im.save(out, 'PNG', optimize=True)
    else:
        return data
    new = out.getvalue()
    return new if len(new) < len(data) else data


# The clips the game plays. A model that has them keeps no others (a source file's own take,
# left over from the conversion, can outweigh all of the game's clips together).
CLIPS = {'stance', 'run', 'attack', 'die', 'hit'}


# Nodes (by name, with everything under them) whose meshes are dropped, per model.
DROP_NODES = {'npc_templar': {'Cylinder001'}}


def drop_nodes(j, names):
    """The named nodes and their children lose their meshes (the nodes stay, so skins and clips keep
    their indices); meshes, materials, textures and pictures nothing uses any more are removed."""
    nodes = j.get('nodes', [])

    def strip(i):
        nodes[i].pop('mesh', None)
        for c in nodes[i].get('children', []):
            strip(c)
    for i, n in enumerate(nodes):
        if n.get('name') in names:
            strip(i)

    def renumber(items, used):
        order = sorted(used)
        return [items[i] for i in order], {old: new for new, old in enumerate(order)}

    j['meshes'], mm = renumber(j.get('meshes', []), {n['mesh'] for n in nodes if 'mesh' in n})
    for n in nodes:
        if 'mesh' in n:
            n['mesh'] = mm[n['mesh']]
    prims = [p for m in j['meshes'] for p in m['primitives']]
    j['materials'], mt = renumber(j.get('materials', []), {p['material'] for p in prims if 'material' in p})
    for p in prims:
        if 'material' in p:
            p['material'] = mt[p['material']]

    def texture_infos(x, out):
        if isinstance(x, dict):
            if isinstance(x.get('index'), int):
                out.append(x)
            for v in x.values():
                texture_infos(v, out)
        elif isinstance(x, list):
            for v in x:
                texture_infos(v, out)
        return out
    infos = texture_infos(j['materials'], [])
    j['textures'], tm = renumber(j.get('textures', []), {t['index'] for t in infos})
    for t in infos:
        t['index'] = tm[t['index']]

    def sources(t):
        out = [t] if 'source' in t else []
        return out + [e for e in (t.get('extensions') or {}).values() if isinstance(e, dict) and 'source' in e]
    srcs = [s for t in j['textures'] for s in sources(t)]
    j['images'], im = renumber(j.get('images', []), {s['source'] for s in srcs})
    for s in srcs:
        s['source'] = im[s['source']]
    for key in ('meshes', 'materials', 'textures', 'images'):
        if not j[key]:
            del j[key]


def slim(src, dst):
    j, binary = read_glb(src)
    drop = DROP_NODES.get(os.path.basename(src)[:-4])
    if drop:
        drop_nodes(j, drop)
    anims = j.get('animations', [])
    if any(a.get('name') in CLIPS for a in anims):
        j['animations'] = [a for a in anims if a.get('name') in CLIPS]
    acc, views = j.get('accessors', []), j.get('bufferViews', [])
    new_views = {}            # bufferView index -> new bytes (replacing its contents)
    extra_views = []          # (bytes, view dict) appended
    done = set()
    quantized_normals = False

    def replace(ai, arr, ctype, normalized, stride=None):
        a = acc[ai]
        data = arr.tobytes()
        v = {'buffer': 0, 'byteLength': len(data), 'target': ARRAY_BUFFER}
        if stride:
            v['byteStride'] = stride
        extra_views.append((data, v))
        a['bufferView'] = ('new', len(extra_views) - 1)
        a['byteOffset'] = 0
        a['componentType'] = ctype
        a['normalized'] = normalized
        a.pop('min', None)
        a.pop('max', None)

    for mesh in j.get('meshes', []):
        for p in mesh['primitives']:
            attrs = p['attributes']
            used = tex_coords_used(j['materials'][p['material']]) if 'material' in p else {0}
            used.add(0)
            for k in list(attrs):
                if k.startswith('TEXCOORD_') and int(k[9:]) not in used:
                    del attrs[k]
            for k, ai in attrs.items():
                if ai in done:
                    continue
                a = acc[ai]
                if a['componentType'] != 5126 or 'sparse' in a:
                    continue
                if k == 'NORMAL' and a['type'] == 'VEC3':
                    n = accessor_array(j, binary, ai).astype(np.float64)
                    ln = np.linalg.norm(n, axis=1, keepdims=True)
                    n = np.where(ln > 1e-8, n / np.maximum(ln, 1e-8), np.array([[0.0, 1.0, 0.0]]))
                    q = np.zeros((len(n), 4), np.int8)
                    q[:, :3] = np.clip(np.round(n * 127), -127, 127)
                    replace(ai, q, 5120, True, stride=4)
                    quantized_normals = True
                    done.add(ai)
                elif k.startswith('WEIGHTS_') and a['type'] == 'VEC4':
                    w = np.clip(accessor_array(j, binary, ai).astype(np.float64), 0, None)
                    s = w.sum(axis=1, keepdims=True)
                    w = np.where(s > 0, w / np.maximum(s, 1e-12), np.array([[1.0, 0, 0, 0]]))
                    q = np.round(w * 65535).astype(np.int64)
                    # (the largest share takes the rounding, so each vertex's weights sum to one)
                    big = q.argmax(axis=1)
                    q[np.arange(len(q)), big] += 65535 - q.sum(axis=1)
                    replace(ai, q.astype(np.uint16), 5123, True)
                    done.add(ai)
                elif k.startswith('TEXCOORD_') and a['type'] == 'VEC2':
                    uv = accessor_array(j, binary, ai).astype(np.float64)
                    if len(uv) and uv.min() >= 0.0 and uv.max() <= 1.0:
                        replace(ai, np.round(uv * 65535).astype(np.uint16), 5123, True)
                        done.add(ai)

    drop_unused_accessors(j)
    acc = j.get('accessors', [])

    # Pictures.
    for im in j.get('images', []):
        if 'bufferView' in im:
            vi = im['bufferView']
            new_views[vi] = slim_image(view_bytes(j, binary, vi), im.get('mimeType', ''),
                                       os.path.basename(src)[:-4] in PALETTE)

    # Repack: only the views still referenced, in their old order, then the new ones.
    refs = set()
    for a in acc:
        bv = a.get('bufferView')
        if isinstance(bv, int):
            refs.add(bv)
        for part in ('indices', 'values'):
            if 'sparse' in a:
                refs.add(a['sparse'][part]['bufferView'])
    for im in j.get('images', []):
        if 'bufferView' in im:
            refs.add(im['bufferView'])
    out = bytearray()
    remap = {}
    out_views = []

    def put(data, v):
        out.extend(b'\0' * (-len(out) % 4))
        v = dict(v)
        v['buffer'] = 0
        v['byteOffset'] = len(out)
        v['byteLength'] = len(data)
        out.extend(data)
        out_views.append(v)
        return len(out_views) - 1

    for vi in sorted(refs):
        data = new_views.get(vi, view_bytes(j, binary, vi))
        remap[vi] = put(data, views[vi])
    new_index = [put(data, v) for data, v in extra_views]
    for a in acc:
        bv = a.get('bufferView')
        if isinstance(bv, tuple):
            a['bufferView'] = new_index[bv[1]]
        elif isinstance(bv, int):
            a['bufferView'] = remap[bv]
        if 'sparse' in a:
            for part in ('indices', 'values'):
                a['sparse'][part]['bufferView'] = remap[a['sparse'][part]['bufferView']]
    for im in j.get('images', []):
        if 'bufferView' in im:
            im['bufferView'] = remap[im['bufferView']]
    j['bufferViews'] = out_views
    j['buffers'] = [{'byteLength': len(out)}] if out else []
    if quantized_normals:
        for key in ('extensionsUsed', 'extensionsRequired'):
            lst = j.setdefault(key, [])
            if 'KHR_mesh_quantization' not in lst:
                lst.append('KHR_mesh_quantization')
    write_glb(dst, j, bytes(out))


def drop_unused_accessors(j):
    """Accessors nothing refers to (the UV sets dropped above) are removed and the rest renumbered
    (their views are left out when the buffer is packed again)."""
    acc = j.get('accessors', [])
    used = set()
    for m in j.get('meshes', []):
        for p in m['primitives']:
            used.update(p['attributes'].values())
            if 'indices' in p:
                used.add(p['indices'])
            for t in p.get('targets', []):
                used.update(t.values())
    for s in j.get('skins', []):
        if 'inverseBindMatrices' in s:
            used.add(s['inverseBindMatrices'])
    for an in j.get('animations', []):
        for sm in an['samplers']:
            used.add(sm['input'])
            used.add(sm['output'])
    if len(used) == len(acc):
        return
    order = sorted(used)
    remap = {old: new for new, old in enumerate(order)}
    j['accessors'] = [acc[i] for i in order]
    for m in j.get('meshes', []):
        for p in m['primitives']:
            p['attributes'] = {k: remap[v] for k, v in p['attributes'].items()}
            if 'indices' in p:
                p['indices'] = remap[p['indices']]
            if 'targets' in p:
                p['targets'] = [{k: remap[v] for k, v in t.items()} for t in p['targets']]
    for s in j.get('skins', []):
        if 'inverseBindMatrices' in s:
            s['inverseBindMatrices'] = remap[s['inverseBindMatrices']]
    for an in j.get('animations', []):
        for sm in an['samplers']:
            sm['input'] = remap[sm['input']]
            sm['output'] = remap[sm['output']]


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
        slim(f, dst)
        b = os.path.getsize(dst)
        before += a
        after += b
        print('%-34s %7.2f -> %7.2f MB' % (os.path.basename(f), a / 1e6, b / 1e6))
    print('total %.1f -> %.1f MB' % (before / 1e6, after / 1e6))


if __name__ == '__main__':
    main()
