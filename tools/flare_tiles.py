#!/usr/bin/env python3
"""Shared helpers for reading Flare's Tiled maps, tileset definitions and automapping rules.

Flare (https://github.com/flareteam/flare-game, CC-BY-SA 3.0) ships its tilesets with Tiled
automapping rule maps: a mapper paints a "set" layer (floor / pit / wall / void) and the rules
turn it into background and object tiles. This module converts those rule maps into a compact
form and can apply them, which is how the addon lays out its own generated maps.
"""
import base64
import gzip
import os
import re
import struct
import zlib

FLOOR, PIT, WALL, VOID = 1, 2, 3, 4
SET_NAMES = {FLOOR: "floor", PIT: "pit", WALL: "wall", VOID: "void"}
# Output layers, in draw order: two ground layers, then objects, then things drawn over objects.
LAYERS = {"background": 1, "background_fringe": 2, "backgroundfringe": 2, "snowbottom": 2,
          "object": 3, "snowtop": 4}


def load_tmx(path):
    s = open(path, encoding="utf-8").read()
    tag = re.search(r"<map[^>]*>", s).group(0)
    w = int(re.search(r'\bwidth="(\d+)"', tag).group(1))
    h = int(re.search(r'\bheight="(\d+)"', tag).group(1))
    props = dict(re.findall(r'<property name="([^"]+)"[^>]*?value="([^"]*)"', s.split("<tileset")[0]))
    tilesets = []
    for m in re.finditer(r'<tileset firstgid="(\d+)"([^>]*)>', s):
        name = re.search(r'(?:name|source)="([^"]*)"', m.group(2))
        tilesets.append((int(m.group(1)), os.path.basename(name.group(1)) if name else ""))
    layers = []
    for name, attrs, data in re.findall(r'<layer[^>]*?name="([^"]+)"[^>]*>.*?<data([^>]*)>(.*?)</data>', s, re.S):
        if "csv" in attrs:
            vals = [int(v) for v in data.replace("\n", "").split(",") if v.strip()]
        else:
            raw = base64.b64decode(data.strip())
            if "zlib" in attrs:
                raw = zlib.decompress(raw)
            elif "gzip" in attrs:
                raw = gzip.decompress(raw)
            vals = list(struct.unpack("<%dI" % (len(raw) // 4), raw))
        vals = [v & 0x1FFFFFFF for v in vals]
        layers.append((name, [vals[r * w:(r + 1) * w] for r in range(h)]))
    return {"w": w, "h": h, "tilesets": tilesets, "layers": layers, "props": props}


def load_tileset_def(path):
    """Returns {tile id: (image path, x, y, w, h, offset x, offset y)}."""
    tiles, img = {}, None
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if line.startswith("img="):
            img = line[4:]
        elif line.startswith("tile="):
            v = [int(x) for x in line[5:].split(",")]
            tiles[v[0]] = (img, v[1], v[2], v[3], v[4], v[5], v[6])
    return tiles


def _regions(grid, w, h):
    """Connected groups of marked cells (4-connectivity), ordered by top-left corner."""
    seen, out = set(), []
    for y in range(h):
        for x in range(w):
            if grid[y][x] and (x, y) not in seen:
                stack, cells = [(x, y)], []
                seen.add((x, y))
                while stack:
                    cx, cy = stack.pop()
                    cells.append((cx, cy))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h and grid[ny][nx] and (nx, ny) not in seen:
                            seen.add((nx, ny))
                            stack.append((nx, ny))
                out.append(cells)
    out.sort(key=lambda c: (min(p[1] for p in c), min(p[0] for p in c)))
    return out


def load_rules(rule_dir_file):
    """Reads the rule maps listed in a rules.txt. Returns (set gid -> set type, rule list).

    A rule is {cells: [(dx, dy, allowed set types or None, allowed object ids or None)],
               alts: [[(dx, dy, layer, tile)]], delete: bool, layers: set of layers it writes}.
    """
    base = os.path.dirname(rule_dir_file)
    files = [l.strip() for l in open(rule_dir_file) if l.strip()]
    set_types, rules = {}, []
    for fi, rel in enumerate(files):
        m = load_tmx(os.path.join(base, rel))
        w, h = m["w"], m["h"]
        by_name = {}
        for name, rows in m["layers"]:
            by_name.setdefault(name.lower(), []).append(rows)
        regions = by_name.get("regions", [None])[0]
        delete = m["props"].get("DeleteTiles", "0").lower() in ("1", "true")
        in_set = by_name.get("input_automap", []) + by_name.get("input_set", [])
        in_obj = by_name.get("input_object", [])
        outs = {}
        for name, layer_list in by_name.items():
            mm = re.match(r"output(\d*)_(.+)$", name)
            if mm:
                for rows in layer_list:
                    outs.setdefault(mm.group(1), []).append((mm.group(2), rows))
        if fi == 0:
            # The first rule map is one cell per set tile: learn what each set tile means.
            coll = dict(outs.get("", [])).get("collision")
            bg = dict(outs.get("", [])).get("background")
            for y in range(h):
                for x in range(w):
                    g = in_set[0][y][x]
                    if g:
                        c = coll[y][x] if coll else 0
                        if c == 1:
                            set_types[g] = WALL
                        elif c == 3:
                            set_types[g] = VOID
                        elif c in (2, 4):
                            set_types[g] = PIT
                        else:
                            set_types[g] = FLOOR
        for cells in _regions(regions, w, h):
            x0, y0 = min(c[0] for c in cells), min(c[1] for c in cells)
            rcells = []
            for (x, y) in cells:
                sets = {set_types[l[y][x]] for l in in_set if l[y][x] in set_types}
                objs = {l[y][x] for l in in_obj if l[y][x]}
                if sets or objs:
                    rcells.append((x - x0, y - y0, sets or None, objs or None))
            alts, layers = [], set()
            for idx in sorted(outs):
                writes = []
                for lname, rows in outs[idx]:
                    layer = LAYERS.get(lname)
                    if not layer:
                        continue
                    layers.add(layer)
                    for (x, y) in cells:
                        if rows[y][x]:
                            writes.append((x - x0, y - y0, layer, rows[y][x]))
                alts.append(writes)
            alts = [a for a in alts if a] or [[]]
            if not rcells:
                continue
            rules.append({"cells": rcells, "alts": alts, "delete": delete, "layers": sorted(layers),
                          "region": [(x - x0, y - y0) for (x, y) in cells]})
    return set_types, rules


def automap(sets, w, h, rules, pick=None):
    """Applies rules to a set grid (list of rows of set types). Returns {layer: grid of tile ids}."""
    out = {l: [[0] * w for _ in range(h)] for l in (1, 2, 3, 4)}
    obj = out[3]
    for ri, r in enumerate(rules):
        cells = r["cells"]
        mx = max(c[0] for c in r["region"])
        my = max(c[1] for c in r["region"])
        hits = []
        for y in range(h - my):
            for x in range(w - mx):
                ok = True
                for dx, dy, ss, oo in cells:
                    if ss is not None and sets[y + dy][x + dx] not in ss:
                        ok = False
                        break
                    if oo is not None and obj[y + dy][x + dx] not in oo:
                        ok = False
                        break
                if ok:
                    hits.append((x, y))
        # Tiled collects every match of a rule first and then writes them all.
        for (x, y) in hits:
            alt = r["alts"][(pick(ri, x, y) if pick else 0) % len(r["alts"])]
            if r["delete"]:
                for dx, dy in r["region"]:
                    for l in r["layers"]:
                        out[l][y + dy][x + dx] = 0
            for dx, dy, l, t in alt:
                out[l][y + dy][x + dx] = t
    return out
