"""Renders quarter-view wall blocks from Poly Haven textures (CC0) with Blender.

Usage: blender -b --factory-startup -P tools/render_walls.py -- <packs dir> <out dir> [style ...]

A wall square of the map is drawn as one block standing on its cell, as tall as the style says.
The texture is laid on in world space (box projection), so the blocks of a 4 x 4 group meet without
a seam, as the floors do: each style is rendered sixteen times, once for each cell of the group,
and the game picks the block for map square (x, y) as (y % 4, x % 4). Rock styles are given a low,
lumpy relief so that a run of blocks reads as one cliff rather than as a row of boxes. The camera,
sun and sky are the floors'. Walls throw no shadow of their own: it would fall over neighbours.

One world unit is one map cell. Each image is cropped later by build_props.py; walls.json keeps
where the cell's centre falls in it.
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
N = 4
PX = 288             # cell width in the render (1.5 x the tile's 192), as for props

# style: side texture, top texture, top brightness, height (cells), relief (cells), texture repeat
# (cells per image), side colour multiplier
STYLES = {
    "cave": ("rock_face_03", "rocks_ground_02", 0.12, 2.4, 0.7, 2.0, 0.8),
    "dungeon": ("castle_wall_slates", "medieval_blocks_05", 0.13, 2.6, 0.0, 2.0, 0.85),
    "cliff": ("cliff_side", "forrest_ground_01", 0.9, 2.2, 0.45, 2.5, 0.85),
    "snowcliff": ("rock_face_04", "snow_02", 0.95, 2.2, 0.45, 2.5, 0.8),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 64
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


def material(tex, mul, repeat, name):
    d = os.path.join(PACKS, "polyhaven", tex)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    s = 1.0 / repeat
    mapping.inputs["Scale"].default_value = (s, s, s)
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])

    def img(kind, non_color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(d, "%s_%s_2k.jpg" % (tex, kind)))
        n.projection = "BOX"
        n.projection_blend = 0.15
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
    disp = img("disp", True)
    bmp = nt.nodes.new("ShaderNodeBump")
    bmp.inputs["Strength"].default_value = 0.8
    bmp.inputs["Distance"].default_value = 0.05
    nt.links.new(disp.outputs["Color"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.2
    return m


def block(i, j, height, relief, side, top):
    """A wall block on cell (i, j), its vertices in world space (so the texture runs on across
    neighbouring blocks), finely divided so that relief can push it about."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
    ob = bpy.context.object
    me = ob.data
    for v in me.vertices:
        v.co = Vector((i + 0.5 + v.co.x, j + 0.5 + v.co.y, (v.co.z + 0.5) * height))
    me.materials.append(side)
    me.materials.append(top)
    for p in me.polygons:
        p.material_index = 1 if p.normal.z > 0.5 else 0
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.subdivision_type = "SIMPLE"
    sub.levels = sub.render_levels = 5
    if relief > 0:
        # Rock: every vertex is pushed in 3D by a noise read at its world position, so that where
        # two blocks meet they are pushed alike and no crack opens; only the foot stays put, on
        # the floor. Tops become lumpy and the run of blocks an uneven rock face.
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="sub")
        # Sideways the whole block moves, the foot a little less (it may not open a gap onto the
        # dark under the wall); up and down only above the foot, which stays on the floor.
        side = ob.vertex_groups.new(name="side")
        up = ob.vertex_groups.new(name="up")
        for v in ob.data.vertices:
            t = max(0.0, min(1.0, v.co.z / height))
            side.add([v.index], 0.35 + 0.65 * min(1.0, t * 3.0), "REPLACE")
            up.add([v.index], min(1.0, t * 4.0), "REPLACE")
        for axis, basis, scale, group in (("X", "BLENDER_ORIGINAL", 0.45, "side"), ("Y", "ORIGINAL_PERLIN", 0.41, "side"),
                                          ("Z", "IMPROVED_PERLIN", 0.5, "up")):
            tx = bpy.data.textures.new("lumps" + axis, "CLOUDS")
            tx.noise_basis = basis
            tx.noise_scale = scale
            tx.noise_depth = 3
            dsp = ob.modifiers.new("lumps" + axis, "DISPLACE")
            dsp.texture = tx
            dsp.texture_coords = "GLOBAL"
            dsp.direction = axis
            dsp.strength = relief
            dsp.mid_level = 0.5
            dsp.vertex_group = group
    if relief > 0:
        bpy.ops.object.shade_smooth()
    return ob


def render_style(key):
    side_tex, top_tex, top_mul, height, relief, repeat, side_mul = STYLES[key]
    meta = {}
    for i in range(N):
        for j in range(N):
            sc = reset()
            side = material(side_tex, side_mul, repeat, "side")
            top = material(top_tex, top_mul, repeat, "top")
            block(i, j, height, relief, side, top)
            px_per = PX / math.sqrt(2)
            reach = 0.75 + relief * 0.6
            res_x = int(math.ceil((2 * reach * PX + 40) / 2)) * 2
            up = (height + relief) * math.cos(math.radians(30)) * px_per + reach * PX / 2 + 20
            down = reach * PX / 2 + 20
            res_y = int(math.ceil((up + down) / 2)) * 2
            cam_data = bpy.data.cameras.new("cam")
            cam_data.type = "ORTHO"
            cam_data.ortho_scale = max(res_x, res_y) / px_per
            cam = bpy.data.objects.new("cam", cam_data)
            sc.collection.objects.link(cam)
            target = Vector((i + 0.5, j + 0.5, 0))
            d = Vector((1, 1, 0)).normalized()
            elev = math.radians(30)
            cam.location = target + Vector((d.x * math.cos(elev), d.y * math.cos(elev), math.sin(elev))) * 60
            cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
            cam_data.shift_y = (res_y / 2 - down) / max(res_x, res_y)
            sc.camera = cam
            sc.render.resolution_x, sc.render.resolution_y = res_x, res_y
            sun_data = bpy.data.lights.new("sun", "SUN")
            sun_data.energy = 3.2
            sun_data.angle = math.radians(8)
            sun = bpy.data.objects.new("sun", sun_data)
            sc.collection.objects.link(sun)
            sun.rotation_euler = (math.radians(50), 0, math.radians(-160))
            bpy.context.view_layer.update()
            p = world_to_camera_view(sc, cam, target)
            name = "%s_%d%d" % (key, i, j)
            sc.render.filepath = os.path.join(OUT, name + ".png")
            bpy.ops.render.render(write_still=True)
            meta[name] = {"style": key, "texture": side_tex, "top": top_tex, "px": PX,
                          "anchor": [p.x * res_x, (1 - p.y) * res_y], "cell": [i, j]}
            print("rendered", name, res_x, res_y, flush=True)
    return meta


def main():
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "walls.json")
    meta = json.load(open(path)) if os.path.exists(path) else {}
    for key in STYLES:
        if ONLY and key not in ONLY:
            continue
        meta.update(render_style(key))
        json.dump(meta, open(path, "w"), indent=1)


main()
