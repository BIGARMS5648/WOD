"""Renders the raw pieces of the interface skin with Blender, from Poly Haven assets (CC0).

Usage: blender -b --factory-startup -P tools/render_ui.py -- <packs dir> <out dir>

  frame.png      the gilded frame fancy_picture_frame_02 seen square on, its picture taken out: the
                 corners and the plain runs of moulding between them become every border, button
                 rim and slot rim (tools/build_ui_skin.py cuts them out)
  <texture>.png  a lit square of each surface texture (leather for panels and buttons), lit from
                 the upper left so that the grain shows

Nothing here is drawn: these are renders of photographed and scanned material.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
PACKS, OUT = ARGS[0], ARGS[1]
SURFACES = ["brown_leather", "fabric_leather_02"]


def reset(samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.3, 0.29, 0.27, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.25
    return sc


def frame():
    sc = reset(64)
    d = os.path.join(PACKS, "polyhaven", "fancy_picture_frame_02")
    gl = [f for f in os.listdir(d) if f.endswith(".gltf")][0]
    bpy.ops.import_scene.gltf(filepath=os.path.join(d, gl))
    for o in list(bpy.data.objects):
        if o.type == "MESH" and "canvas" in o.name:
            bpy.data.objects.remove(o, do_unlink=True)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    lo = Vector(map(min, *pts))
    hi = Vector(map(max, *pts))
    ctr = (lo + hi) / 2
    ext = hi - lo
    # The frame stands in the x-z plane; its face looks along -y.
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(ext.x, ext.z) * 1.02
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    cam.location = ctr + Vector((0, -10, 0))
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    px = 2048
    sc.render.resolution_x = int(px * ext.x / max(ext.x, ext.z) * 1.02)
    sc.render.resolution_y = int(px * ext.z / max(ext.x, ext.z) * 1.02)
    cam_data.sensor_fit = "AUTO"
    key = bpy.data.objects.new("key", bpy.data.lights.new("key", "AREA"))
    key.data.energy = 160            # a strong, small key light brings out the gilt's sheen
    key.data.size = 0.6
    sc.collection.objects.link(key)
    key.location = ctr + Vector((-0.8, -1.2, 0.9))
    key.rotation_euler = (ctr - key.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, "frame.png")
    bpy.ops.render.render(write_still=True)
    print("frame", sc.render.resolution_x, sc.render.resolution_y, tuple(round(v, 3) for v in ext))


def surface(tex):
    sc = reset(24)
    d = os.path.join(PACKS, "polyhaven", tex)
    m = bpy.data.materials.new(tex)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]

    def img(kind, nc):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(d, "%s_%s_2k.jpg" % (tex, kind)))
        if nc:
            n.image.colorspace_settings.name = "Non-Color"
        return n
    nt.links.new(img("diff", False).outputs["Color"], b.inputs["Base Color"])
    nt.links.new(img("rough", True).outputs["Color"], b.inputs["Roughness"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(img("nor_gl", True).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    bpy.ops.mesh.primitive_plane_add(size=1)
    bpy.context.object.data.materials.append(m)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1
    cam.location = (0, 0, 5)
    sc.camera = cam
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    sun.data.energy = 3
    sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), 0, math.radians(135))
    sc.render.resolution_x = sc.render.resolution_y = 1024
    sc.render.filepath = os.path.join(OUT, tex + ".png")
    bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    frame()
    for t in SURFACES:
        surface(t)


main()
