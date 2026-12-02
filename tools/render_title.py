"""Renders the title screen's backdrop and logo with Blender, from Poly Haven and Sketchfab assets.

Usage: blender -b --factory-startup -P tools/render_title.py -- <packs dir> <out dir> [backdrop|logo]

  backdrop.png  a fortress gate at night, put together from Poly Haven's modular fort, iron gate,
                fire pits and mountainside, with dead trees, a grave angel and a tombstone from the
                Sketchfab packs in CREDITS.md; blue moonlight from behind, firelight at the gate,
                mist in the distance. title.json keeps where the fires are on the picture, for the
                game's flame effects.
  logo.png      the title, 잿빛 심연, as letters of the game's own font (Nanum Myeongjo, OFL) cut
                from blackened iron (Poly Haven's rusty_metal_04), lit from below as if by fire.

Nothing here is drawn: the pictures are renders of scanned and modelled assets.
"""
import json
import math
import os
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
PACKS, OUT = ARGS[0], ARGS[1]
ONLY = set(ARGS[2:])
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT = os.path.join(ROOT, "AshenAbyss", "Fonts", "NanumMyeongjoBold.ttf")
W, H = 2048, 1024


def reset(samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 4
    sc.cycles.sample_clamp_indirect = 3.0
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Filmic"
    sc.view_settings.look = "Medium High Contrast"
    return sc


def material(tex, scale=1.0, mul=1.0, bump=0.5):
    d = os.path.join(PACKS, "polyhaven", tex)
    m = bpy.data.materials.new(tex)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(coord.outputs["UV"], mapping.inputs["Vector"])

    def img(kind, nc):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(d, "%s_%s_2k.jpg" % (tex, kind)))
        if nc:
            n.image.colorspace_settings.name = "Non-Color"
        nt.links.new(mapping.outputs["Vector"], n.inputs["Vector"])
        return n
    mix = nt.nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MULTIPLY"
    mix.inputs["Fac"].default_value = 1
    mix.inputs["Color2"].default_value = (mul, mul, mul, 1)
    nt.links.new(img("diff", False).outputs["Color"], mix.inputs["Color1"])
    nt.links.new(mix.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(img("rough", True).outputs["Color"], b.inputs["Roughness"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = bump * 2
    nt.links.new(img("nor_gl", True).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    return m


def load(path, part=None):
    """Imports a glTF/glb and returns its meshes (only those whose name holds 'part', if given),
    each unparented with its world transform kept."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before]
    keep = []
    for o in objs:
        # (A second import of the same file names its objects name.001 and so on.)
        base = o.name.split(".")[0]
        if o.type == "MESH" and not o.name.startswith("Icosphere") and (part is None or part == base or
                                                                       (part.startswith("~") and part[1:] in o.name)):
            keep.append(o)
    if not keep:
        raise SystemExit("%s: nothing named %s among %s" % (path, part, [o.name for o in objs if o.type == "MESH"]))
    for o in keep:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in objs:
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    return keep


def ph(model, part=None):
    d = os.path.join(PACKS, "polyhaven", model)
    return load(os.path.join(d, [f for f in os.listdir(d) if f.endswith(".gltf")][0]), part)


def sf(uid, part=None):
    return load(os.path.join(PACKS, "sketchfab", uid, "model.glb"), part)


def place(objs, at, turn=0.0, height=None, scale=None):
    """Moves a group so that the middle of its footprint stands on 'at', turned, and scaled to a
    height (metres) or by a factor."""
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector(map(min, *pts))
    hi = Vector(map(max, *pts))
    k = (height / max(1e-6, hi.z - lo.z)) if height else (scale or 1.0)
    pivot = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    root = bpy.data.objects.new("grp", None)
    bpy.context.scene.collection.objects.link(root)
    root.location = pivot
    bpy.context.view_layer.update()
    for o in objs:
        mw = o.matrix_world.copy()
        o.parent = root
        o.matrix_parent_inverse = root.matrix_world.inverted()
        o.matrix_world = mw
    root.location = Vector(at)
    root.rotation_euler = (0, 0, math.radians(turn))
    root.scale = (k, k, k)
    return root


def fort_piece(name, at, turn=0.0):
    """One piece of the modular fort, the middle of its footprint on 'at'. The pieces run along y
    as imported: turned 90 degrees they run along x."""
    return place(ph("modular_fort_01", "modular_fort_01_" + name), at, turn)


def backdrop():
    quick = bool(os.environ.get("QUICK"))          # a small, noisy look at the composition
    sc = reset(16 if quick else 200)
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.resolution_percentage = 35 if quick else 100
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("night")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.006, 0.008, 0.017, 1)
    bg.inputs["Strength"].default_value = 1.0
    # Ground: forest floor, a cobbled road up to the gate.
    bpy.ops.mesh.primitive_plane_add(size=160, location=(0, 20, 0))
    ground = bpy.context.object
    ground.data.materials.append(material("forrest_ground_01", 24, 0.55))
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, -6, 0.01))
    road = bpy.context.object
    road.scale = (6, 30, 1)
    road.data.materials.append(material("cobblestone_floor_04", 8, 0.6))
    # The wall, along x at y = 10, with the gate in the middle and a round tower on the right.
    fort_piece("wall_thin_gate_01", (0, 10, 0), 90)
    fort_piece("wall_thin_straight_01", (-11.11, 10, 0), 90)
    fort_piece("wall_thin_straight_02", (11.11, 10, 0), 90)
    fort_piece("wall_thin_straight_04", (-22.22, 10, 0), 90)
    tower = ph("modular_fort_01", "modular_fort_01_tower_round")
    t = place(tower, (24, 13.5, 0), 0, scale=0.85)
    iron = ph("large_iron_gate")
    place(iron, (0, 11.3, 0), 0, height=4.4)
    # Mountains behind, in the mist.
    for x, y, k, turn in ((-40, 110, 9.0, 20), (25, 140, 12.0, 160), (80, 120, 8.0, 250), (-95, 130, 10.0, 80)):
        place(ph("mountainside"), (x, y, -2), turn, scale=k)
    # Fire pits either side of the gate, on the road.
    fires = []
    for x in (-4.6, 4.6):
        place(ph("stone_fire_pit"), (x, 6.5, 0), 0, scale=1.3)
        fires.append(Vector((x, 6.5, 0.45)))
        li = bpy.data.lights.new("fire", "POINT")
        li.energy = 650
        li.color = (1.0, 0.45, 0.15)
        li.shadow_soft_size = 0.4
        lo = bpy.data.objects.new("fire", li)
        sc.collection.objects.link(lo)
        lo.location = (x, 6.5, 1.0)
    # Torches on the wall beside the gate.
    for x in (-5.5, 5.5):
        li = bpy.data.lights.new("torch", "POINT")
        li.energy = 300
        li.color = (1.0, 0.5, 0.2)
        lo = bpy.data.objects.new("torch", li)
        sc.collection.objects.link(lo)
        lo.location = (x, 9.6, 4.2)
    # Dead trees, a grave angel and a tombstone in the foreground.
    CON, FIR, ANG, TOMB = ("240ce9cf0ad3474f809a59f9446e63cd", "e844586b21d04da9a7bfded2e1b55a10",
                           "8ac9f760bc7e4931a491d56a57986199", "805187f02f8e424cb11b4f7c3a63a1c3")
    place(sf(CON, "Object_13"), (-11.5, -4, 0), 30, height=9.5)
    place(sf(FIR, "Object_3"), (-17, 4, 0), 120, height=11)
    place(sf(CON, "Object_10"), (12.5, -2, 0), 200, height=8)
    place(sf(ANG, "Object_3"), (7.5, -8, 0), -150, height=2.1)
    place(sf(TOMB), (-6.5, -11, 0), 160, height=1.6)
    place(sf(CON, "Object_29"), (-8, 2, 0), 40, height=1.4)
    place(ph("namaqualand_boulder_05"), (9.5, 3, 0), 0, height=1.0)
    # Moonlight from behind and to the left: cold rims on everything.
    moon = bpy.data.objects.new("moon", bpy.data.lights.new("moon", "SUN"))
    moon.data.energy = 0.9
    moon.data.color = (0.55, 0.65, 1.0)
    moon.data.angle = math.radians(2)
    sc.collection.objects.link(moon)
    moon.rotation_euler = (math.radians(62), 0, math.radians(200))
    # Camera at a man's height down the road, looking up at the gate.
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 30
    cam.data.sensor_width = 36
    sc.collection.objects.link(cam)
    cam.location = (0, -26, 2.6)
    cam.rotation_euler = (Vector((0, 12, 4.5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    # Mist: the far away fades into the night.
    sc.view_layers[0].use_pass_mist = True
    world.mist_settings.start = 20
    world.mist_settings.depth = 110
    world.mist_settings.falloff = "QUADRATIC"
    sc.use_nodes = True
    nt = sc.node_tree
    rl = nt.nodes["Render Layers"]
    comp = nt.nodes["Composite"]
    mix = nt.nodes.new("CompositorNodeMixRGB")
    mix.inputs[2].default_value = (0.03, 0.04, 0.07, 1)
    nt.links.new(rl.outputs["Mist"], mix.inputs["Fac"])
    nt.links.new(rl.outputs["Image"], mix.inputs[1])
    nt.links.new(mix.outputs["Image"], comp.inputs["Image"])
    bpy.context.view_layer.update()
    spots = []
    for f in fires:
        p = world_to_camera_view(sc, cam, f)
        spots.append([round(p.x, 4), round(1 - p.y, 4)])
    for x in (-5.5, 5.5):
        p = world_to_camera_view(sc, cam, Vector((x, 9.6, 4.2)))
        spots.append([round(p.x, 4), round(1 - p.y, 4)])
    sc.render.filepath = os.path.join(OUT, "backdrop.png")
    bpy.ops.render.render(write_still=True)
    json.dump({"fires": spots[:2], "torches": spots[2:], "size": [W, H]}, open(os.path.join(OUT, "title.json"), "w"), indent=1)
    print("backdrop", spots)


def logo():
    sc = reset(96)
    sc.render.resolution_x, sc.render.resolution_y = 1024, 384
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.05, 0.06, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.4
    font = bpy.data.fonts.load(FONT)
    iron = material("rusty_metal_04", 1.5, 0.55, 0.8)
    nt = iron.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Metallic"].default_value = 0.6
    # Worn, not polished: the texture's roughness is lifted into the dull half.
    rough_link = b.inputs["Roughness"].links[0]
    rng = nt.nodes.new("ShaderNodeMapRange")
    rng.inputs["To Min"].default_value = 0.55
    rng.inputs["To Max"].default_value = 0.95
    nt.links.new(rough_link.from_socket, rng.inputs["Value"])
    nt.links.new(rng.outputs["Result"], b.inputs["Roughness"])
    # Text has no UVs: the iron is laid on by position instead.
    coord = next(n for n in nt.nodes if n.type == "TEX_COORD")
    mapping = next(n for n in nt.nodes if n.type == "MAPPING")
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])

    def text(body, size, y, extrude):
        cu = bpy.data.curves.new("t", "FONT")
        cu.body = body
        cu.font = font
        cu.size = size
        cu.align_x = "CENTER"
        cu.align_y = "CENTER"
        cu.extrude = extrude
        cu.bevel_depth = extrude * 0.35
        cu.bevel_resolution = 3
        ob = bpy.data.objects.new("t", cu)
        sc.collection.objects.link(ob)
        ob.location = (0, y, 0)
        ob.data.materials.append(iron)
        # UVs for the iron texture: generated coordinates are enough on flat letters.
        return ob
    text("잿빛 심연", 1.0, 0.18, 0.06)
    text("A S H E N   A B Y S S", 0.22, -0.66, 0.02)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 4.3
    cam.data.shift_y = -0.02
    sc.collection.objects.link(cam)
    cam.location = (0, 0, 10)
    sc.camera = cam
    # Firelight from below, a cold light from above, a little in front.
    for loc, energy, color, size in (((0, -2.2, 1.2), 900, (1.0, 0.42, 0.12), 3.0),
                                     ((-1.5, 2.5, 3.0), 250, (0.6, 0.7, 1.0), 2.0),
                                     ((0, 0, 4.0), 120, (1.0, 0.9, 0.8), 4.0)):
        li = bpy.data.lights.new("l", "AREA")
        li.energy = energy
        li.color = color
        li.size = size
        lo = bpy.data.objects.new("l", li)
        sc.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, "logo.png")
    bpy.ops.render.render(write_still=True)
    print("logo")


def main():
    os.makedirs(OUT, exist_ok=True)
    if not ONLY or "logo" in ONLY:
        logo()
    if not ONLY or "backdrop" in ONLY:
        backdrop()


main()
