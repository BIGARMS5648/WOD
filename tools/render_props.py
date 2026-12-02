"""Renders Poly Haven models (CC0) as quarter-view props with Blender, matching the floor renders.

Usage: blender -b --factory-startup -P tools/render_props.py -- <packs dir> <out dir> [job ...]

Each job puts one model (or one named part of it) at the origin, turned and scaled, and renders it
from the game's 2:1 quarter view with its shadow caught on the ground. Its image is cropped later by
build_props.py; props.json keeps where the origin (the cell's centre) falls in the image.
One world unit is one map cell (CELL metres).
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
PACKS, OUT = ARGS[0], ARGS[1]
ONLY = set(ARGS[2:])
CELL = 0.9           # metres per map cell
PX = 288             # cell width in the render (1.5 x the tile's 192)

# job: model, part (substring of an object name, or None for the whole model), turn (degrees), scale
JOBS = {
    # Poly Haven's dead trunks lie on the ground: fallen logs and leaning snags, not standing trees.
    "log1": ("dead_tree_trunk", None, 0, 0.75),
    "log2": ("dead_tree_trunk", None, 120, 0.7),
    "snag1": ("dead_tree_trunk_02", None, 30, 0.75),
    "snag2": ("dead_tree_trunk_02", None, 200, 0.7),
    "pine1": ("pine_tree_01", None, 0, 0.42),
    "pine2": ("pine_tree_01", None, 90, 0.36),
    "pine3": ("pine_tree_01", None, 200, 0.46),
    "pine4": ("pine_tree_01", None, 300, 0.4),
    "boulder1": ("boulder_01", None, 0, 0.55),
    "boulder2": ("namaqualand_boulder_02", None, 40, 0.7),
    "boulder3": ("namaqualand_boulder_03", None, 120, 0.7),
    "boulder4": ("namaqualand_boulder_05", None, 200, 0.7),
    "rock1": ("rock_moss_set_01", "001", 0, 1.0),
    "rock2": ("rock_moss_set_01", "002", 60, 1.0),
    "rock3": ("rock_moss_set_02", "001", 0, 1.0),
    "rock4": ("rock_moss_set_02", "002", 90, 1.0),
    "stump1": ("tree_stump_01", None, 0, 0.9),
    "stump2": ("tree_stump_02", None, 70, 0.9),
    "firepit": ("stone_fire_pit", None, 0, 0.9),
    "crate1": ("wooden_crate_01", None, 20, 1.0),
    "crate2": ("wooden_crate_02", None, -15, 1.0),
    "barrel1": ("wine_barrel_01", None, 0, 0.95),
    "barrel2": ("barrel_03", None, 30, 1.0),
    "barrels": ("wooden_barrels_01", None, 0, 0.9),
    "chest": ("treasure_chest", None, -45, 1.1),
    "statue": ("gothic_statue", None, -45, 0.55),
    "horse": ("horse_statue_01", None, -30, 0.5),
    "pot": ("ceramic_pot", None, 0, 1.2),
    "vase": ("antique_ceramic_vase_01", None, 0, 1.4),
    "bucket": ("wooden_bucket_02", None, 0, 1.0),
    "lantern": ("Lantern_01", None, 0, 1.6),
    "fern": ("fern_02", None, 0, 1.0),
    "shrub1": ("shrub_01", None, 0, 0.6),
    "shrub2": ("shrub_04", None, 60, 0.7),
    "branches": ("dry_branches_medium_01", None, 0, 0.9),
    "roots": ("root_cluster_01", None, 0, 0.8),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48              # the image is reduced to two thirds afterwards
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.33, 0.36, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    return sc


def load_model(model, part):
    d = os.path.join(PACKS, "polyhaven", model)
    gl = [f for f in os.listdir(d) if f.endswith(".gltf")][0]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(d, gl))
    objs = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in objs if o.type == "MESH"]
    if part:
        keep = [o for o in meshes if part in o.name]
        if not keep:
            raise SystemExit("%s: no part %s in %s" % (model, part, [o.name for o in meshes]))
        for o in meshes:
            if o not in keep:
                bpy.data.objects.remove(o, do_unlink=True)
        meshes = keep
    return meshes


def main():
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "props.json")
    meta = json.load(open(path)) if os.path.exists(path) else {}
    for key, (model, part, turn, scale) in JOBS.items():
        if ONLY and key not in ONLY:
            continue
        if not os.path.isdir(os.path.join(PACKS, "polyhaven", model)):
            print("skip", key)
            continue
        sc = reset()
        meshes = load_model(model, part)
        # Gather the model under one empty at the origin: centred on its footprint, resting on the ground.
        root = bpy.data.objects.new("root", None)
        sc.collection.objects.link(root)
        bpy.context.view_layer.update()
        lo = Vector((1e9, 1e9, 1e9))
        hi = Vector((-1e9, -1e9, -1e9))
        for o in meshes:
            for c in o.bound_box:
                w = o.matrix_world @ Vector(c)
                lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
                hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
        centre = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
        for o in bpy.data.objects:
            if o.parent is None and o is not root and o.type in ("MESH", "EMPTY"):
                o.location -= centre
                o.parent = root
        k = scale / CELL
        root.scale = (k, k, k)
        root.rotation_euler = (0, 0, math.radians(turn))
        bpy.context.view_layer.update()
        size = Vector(((hi.x - lo.x) * k, (hi.y - lo.y) * k, (hi.z - lo.z) * k))
        # The shadow falls on an invisible ground.
        bpy.ops.mesh.primitive_plane_add(size=max(size.x, size.y, size.z) * 4 + 6, location=(0, 0, 0))
        bpy.context.object.is_shadow_catcher = True
        # Camera as for the floors: 30 degrees up, looking down the (-1, -1) diagonal.
        # Picture size: the footprint reaches 'reach' cells from the origin; the height rises above it.
        reach = max(size.x, size.y) * 0.75 + 0.6
        px_per = PX / math.sqrt(2)                       # pixels per unit across the view
        res_x = int(math.ceil((2 * reach * PX + 40) / 2)) * 2
        up = size.z * math.cos(math.radians(30)) * px_per + reach * PX / 2 + 20
        down = reach * PX / 2 + 20
        res_y = int(math.ceil((up + down) / 2)) * 2
        cam_data = bpy.data.cameras.new("cam")
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = max(res_x, res_y) / px_per
        cam = bpy.data.objects.new("cam", cam_data)
        sc.collection.objects.link(cam)
        d = Vector((1, 1, 0)).normalized()
        elev = math.radians(30)
        cam.location = Vector((d.x * math.cos(elev), d.y * math.cos(elev), math.sin(elev))) * 60
        cam.rotation_euler = (-cam.location).to_track_quat("-Z", "Y").to_euler()
        # The origin (the cell's centre) sits 'down' pixels above the bottom edge.
        cam_data.shift_y = (res_y / 2 - down) / max(res_x, res_y)
        sc.camera = cam
        sc.render.resolution_x, sc.render.resolution_y = res_x, res_y
        sun_data = bpy.data.lights.new("sun", "SUN")
        sun_data.energy = 3.2
        sun_data.angle = math.radians(6)
        sun = bpy.data.objects.new("sun", sun_data)
        sc.collection.objects.link(sun)
        sun.rotation_euler = (math.radians(50), 0, math.radians(-160))
        sc.render.filepath = os.path.join(OUT, key + ".png")
        bpy.ops.render.render(write_still=True)
        meta[key] = {"model": model, "px": PX, "anchor": [res_x / 2, res_y - down]}
        json.dump(meta, open(path, "w"), indent=1)
        print("rendered", key, res_x, res_y)


main()
