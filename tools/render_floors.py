"""Renders quarter-view floor tiles from Poly Haven ground textures (CC0) with Blender.

Usage: blender -b --factory-startup -P tools/render_floors.py -- <packs dir> <out dir> [set ...]

For each floor set this lays the texture on a 4 x 4 cell plane (it repeats twice across it, so the
4 x 4 block tiles seamlessly), looks at it from the game's 2:1 quarter view and renders it once.
build_floors.py cuts the sixteen cells out of that image. Cell (i, j) is written to the JSON as the
pixel position of its centre; the game picks the cell for map square (x, y) as (y % 4, x % 4).
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

ARGS = sys.argv[sys.argv.index("--") + 1:]
PACKS, OUT = ARGS[0], ARGS[1]
ONLY = set(ARGS[2:])

# set key: Poly Haven texture, colour multiplier, bump strength
SETS = {
    "sand": ("coast_sand_rocks_02", 1.0, 0.6),
    "mud": ("brown_mud_leaves_01", 1.0, 0.6),
    "forest": ("forrest_ground_01", 1.0, 0.6),
    "snow": ("snow_02", 1.0, 0.5),
    "snowfield": ("snow_field_aerial", 1.0, 0.5),
    "cave": ("rocks_ground_02", 1.0, 0.8),
    "grayrock": ("gray_rocks", 1.0, 0.8),
    "monastery": ("monastery_stone_floor", 1.0, 0.7),
    "blocks": ("medieval_blocks_05", 1.0, 0.8),
    "cobble": ("cobblestone_floor_04", 1.0, 0.8),
    "leaves": ("forest_leaves_02", 1.0, 0.6),
    "dryrock": ("dry_ground_rocks", 1.0, 0.7),
    "boulder": ("rock_boulder_dry", 1.0, 0.8),
    "grasscobble": ("grassy_cobblestone", 1.0, 0.7),
    "lichen": ("lichen_rock", 1.0, 0.7),
    "aerial": ("aerial_rocks_02", 1.0, 0.7),
}
N = 4                  # cells per side of the block
REPEAT = 2             # texture repeats across the block
PX = 384               # cell width in the render (twice the tile's 192; build_floors halves it)
W, H = N * PX + 64, N * PX // 2 + 64


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    # The Ubuntu build has no denoiser: more samples instead, and the render is halved afterwards.
    sc.cycles.samples = 96
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = W, H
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


def material(tex, mul, bump):
    d = os.path.join(PACKS, "polyhaven", tex)
    m = bpy.data.materials.new(tex)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (REPEAT, REPEAT, 1)
    nt.links.new(coord.outputs["UV"], mapping.inputs["Vector"])

    def img(name, non_color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(d, "%s_%s_2k.jpg" % (tex, name)))
        if non_color:
            n.image.colorspace_settings.name = "Non-Color"
        nt.links.new(mapping.outputs["Vector"], n.inputs["Vector"])
        return n

    diff = img("diff", False)
    tint = nt.nodes.new("ShaderNodeMixRGB")
    tint.blend_type = "MULTIPLY"
    tint.inputs["Fac"].default_value = 1.0
    tint.inputs["Color2"].default_value = (mul, mul, mul, 1)
    nt.links.new(diff.outputs["Color"], tint.inputs["Color1"])
    nt.links.new(tint.outputs["Color"], bsdf.inputs["Base Color"])
    rough = img("rough", True)
    nt.links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
    nor = img("nor_gl", True)
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nor.outputs["Color"], nmap.inputs["Color"])
    disp = img("disp", True)
    bmp = nt.nodes.new("ShaderNodeBump")
    bmp.inputs["Strength"].default_value = bump
    bmp.inputs["Distance"].default_value = 0.04
    nt.links.new(disp.outputs["Color"], bmp.inputs["Height"])
    nt.links.new(nmap.outputs["Normal"], bmp.inputs["Normal"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.25
    return m


def scene_for(key):
    tex, mul, bump = SETS[key]
    sc = reset()
    bpy.ops.mesh.primitive_plane_add(size=N, location=(N / 2, N / 2, 0))
    plane = bpy.context.object
    plane.data.materials.append(material(tex, mul, bump))
    # Camera: orthographic, 30 degrees above the ground, looking down the (-1, -1) diagonal.
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = W / PX * math.sqrt(2)
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    target = Vector((N / 2, N / 2, 0))
    d = Vector((1, 1, 0)).normalized()
    elev = math.radians(30)
    cam.location = target + Vector((d.x * math.cos(elev), d.y * math.cos(elev), math.sin(elev))) * 30
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    # Light from the upper left of the screen, low enough to bring out the relief.
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 3.2
    sun_data.angle = math.radians(8)
    sun = bpy.data.objects.new("sun", sun_data)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), 0, math.radians(-160))
    return sc, cam


def main():
    os.makedirs(OUT, exist_ok=True)
    meta = {}
    for key in SETS:
        if ONLY and key not in ONLY:
            continue
        if not os.path.isdir(os.path.join(PACKS, "polyhaven", SETS[key][0])):
            print("skip", key, "(texture not downloaded)")
            continue
        sc, cam = scene_for(key)
        bpy.context.view_layer.update()
        centres = {}
        for i in range(N):
            for j in range(N):
                p = world_to_camera_view(sc, cam, Vector((i + 0.5, j + 0.5, 0)))
                centres["%d,%d" % (i, j)] = (p.x * W, (1 - p.y) * H)
        sc.render.filepath = os.path.join(OUT, key + ".png")
        bpy.ops.render.render(write_still=True)
        meta[key] = {"texture": SETS[key][0], "px": PX, "centres": centres}
        print("rendered", key)
    path = os.path.join(OUT, "floors.json")
    old = json.load(open(path)) if os.path.exists(path) else {}
    old.update(meta)
    json.dump(old, open(path, "w"), indent=1)


main()
