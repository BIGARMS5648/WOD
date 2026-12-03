"""Renders rigged Sketchfab models as eight-facing quarter-view sprite frames with Blender.

Usage: blender -b --factory-startup -P tools/render_actors.py -- <packs dir> <out dir> [job ...]

A job names a model (tools/fetch_sketchfab.py puts it under <packs>/sketchfab/<uid>/) and, for each
part of the sprite sequence, an animation clip. A clip is either the model's own, or one taken from
another rigged model and moved across to this one's skeleton (retargeted): both skeletons are read
into a common set of joints (hips, spine, neck, head, and each side's shoulder, arm, forearm, hand,
thigh, shin, foot and toe), and every frame each joint of the target is turned so that it points the
way the source's joint points, whatever the two skeletons' rest poses and bone rolls.

Frames are written as <out>/<job>/<row>_<frame>.png, with <out>/<job>/meta.json giving the canvas,
where the feet stand and how many pixels a metre is. The camera is the game's: orthographic,
30 degrees above the ground, looking down the (-1, -1) diagonal, as in render_props.py.
"""
import glob
import json
import math
import os
import re
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
PACKS, OUT = ARGS[0], ARGS[1]
ONLY = set(a for a in ARGS[2:] if not a.startswith("--"))
SAMPLES = 20
# QUICK=1 renders only two facings (a check of the retarget and framing, not for the game).
QUICK = bool(os.environ.get("QUICK"))
QUICK_ROWS = (6,)
SILHOUETTE = bool(os.environ.get("SILHOUETTE"))

# The sprite sequence every actor is rendered in, in order. Loops are sampled without repeating
# their first frame; the others end on their last.
SEQ = [("stance", 8, True), ("run", 10, True), ("attack", 12, False), ("die", 10, False), ("hit", 4, False)]

# Companions never die or flinch (they leave in a puff when dismissed): one frame each will do.
SEQ_PET = [("stance", 8, True), ("run", 10, True), ("attack", 12, False), ("die", 1, False), ("hit", 1, False)]

# Each game facing row and the direction (Blender ground plane) the actor faces in it. Row 0 looks
# left on screen, and the rows go round clockwise (up-left, up, up-right, right, ...).
ROW_DIR = [(1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0)]

SOLUS = "566d1224b48e4765acad9593bd9637b8"      # Solus The Knight: sword, shield, great-weapon and twin-blade clips
LUCILLE = "940ca0a626404fcd966a309c03ff2ad9"    # Lucille: sword combos, jog, death
CASTER = "0daac04aa3f04efbbf435423b5e3d257"     # Standing 2H Cast Spell 01
ARCHER = "a7556957754d428ea59f23f01c086e1f"     # Priestess: drawing and loosing a bow
WIZARD = "0561d94ddd46405aaea85043dbebbdaa"     # Old Wizard: a blow of the staff
# A part is a clip (model uid, clip name[, start fraction, end fraction]) or a list of clips played
# one after another; a clip without a uid is the model's own.
SHIELD = dict(stance=(SOLUS, "anim_idle_shield"), run=(SOLUS, "anim_run_shield"),
              attack=(LUCILLE, "SwordHeavy_1_g"), die=(SOLUS, "anim_back_attacked_fall"), hit=(SOLUS, "anim_hurt_front"))
MACE = dict(stance=(SOLUS, "anim_idle_shield"), run=(SOLUS, "anim_run_shield"),
            attack=(SOLUS, "anim_heavy_weapon_attack_3"), die=(SOLUS, "anim_front_attacked_fall"), hit=(SOLUS, "anim_hurt_front"))
TWIN = dict(stance=(SOLUS, "anim_idle_two_weapon"), run=(SOLUS, "anim_run_root"),
            attack=(SOLUS, "anim_two_weapon_attack", 0.0, 0.5), die=(SOLUS, "anim_left_attacked_fall"),
            hit=(SOLUS, "anim_hurt_left"))
CAST = dict(stance=(LUCILLE, "Idle_g"), run=(LUCILLE, "Jog_g", 0.0, 0.5), attack=(CASTER, "mixamo.com"),
            die=(LUCILLE, "Death_g"), hit=(LUCILLE, "Stun_Normal_g"))
CAST2 = dict(stance=(SOLUS, "anim_idle"), run=(SOLUS, "anim_run_root"), attack=(CASTER, "mixamo.com"),
             die=(SOLUS, "anim_front_attacked_fall"), hit=(SOLUS, "anim_hurt_front"))
BOW = dict(stance=(ARCHER, "Draw Idle"), run=(ARCHER, "Run"), attack=[(ARCHER, "Draw"), (ARCHER, "Fire")],
           die=(ARCHER, "Death"), hit=(SOLUS, "anim_hurt_front"))
STAFF = dict(stance=(SOLUS, "anim_idle_heavy_weapon"), run=(SOLUS, "anim_run_heavy_weapon_in_place"),
             attack=(WIZARD, "attack"), die=(SOLUS, "anim_right_attacked_fall"), hit=(SOLUS, "anim_hurt_right"))

# Rigs laid into sculpts that have none (see autorig): (bone, parent, head, tail), each point as
# fractions of the body's box (across from its right side, along from tail to snout, up from the
# feet); left-side bones are mirrored to the right.
BOAR_RIG = dict(weights="proxy", tris=36000, voxels=90, bones=[
    ("hips", None, (0.5, 0.16, 0.6), (0.5, 0.32, 0.62)),
    ("spine", "hips", (0.5, 0.32, 0.62), (0.5, 0.5, 0.64)),
    ("chest", "spine", (0.5, 0.5, 0.64), (0.5, 0.7, 0.66)),
    ("neck", "chest", (0.5, 0.7, 0.66), (0.5, 0.8, 0.7)),
    ("head", "neck", (0.5, 0.8, 0.7), (0.5, 1.0, 0.52)),
    ("tail", "hips", (0.5, 0.08, 0.62), (0.5, 0.0, 0.45)),
    ("thigh.L", "hips", (0.68, 0.22, 0.52), (0.7, 0.27, 0.33)),
    ("shin.L", "thigh.L", (0.7, 0.27, 0.33), (0.7, 0.14, 0.22)),
    ("foot.L", "shin.L", (0.7, 0.14, 0.22), (0.72, 0.21, 0.01)),
    ("arm.L", "chest", (0.68, 0.76, 0.5), (0.7, 0.74, 0.32)),
    ("forearm.L", "arm.L", (0.7, 0.74, 0.32), (0.73, 0.74, 0.12)),
    ("hand.L", "forearm.L", (0.73, 0.74, 0.12), (0.74, 0.77, 0.0)),
])
APE_RIG = dict(weights="heat", tris=40000, mirror=False, bones=[
    # crouched, the left hand raised palm out and the right low before it
    ("hips", None, (0.5, 0.25, 0.4), (0.5, 0.35, 0.55)),
    ("spine", "hips", (0.5, 0.35, 0.55), (0.5, 0.45, 0.7)),
    ("chest", "spine", (0.5, 0.45, 0.7), (0.5, 0.6, 0.82)),
    ("neck", "chest", (0.5, 0.6, 0.82), (0.5, 0.7, 0.88)),
    ("head", "neck", (0.5, 0.7, 0.88), (0.5, 0.86, 0.86)),
    ("shoulder.L", "chest", (0.58, 0.52, 0.78), (0.82, 0.48, 0.76)),
    ("arm.L", "shoulder.L", (0.82, 0.48, 0.76), (0.9, 0.45, 0.52)),
    ("forearm.L", "arm.L", (0.9, 0.45, 0.52), (0.82, 0.84, 0.66)),
    ("hand.L", "forearm.L", (0.82, 0.84, 0.66), (0.8, 0.95, 0.8)),
    ("shoulder.R", "chest", (0.42, 0.52, 0.78), (0.18, 0.48, 0.76)),
    ("arm.R", "shoulder.R", (0.18, 0.48, 0.76), (0.08, 0.45, 0.45)),
    ("forearm.R", "arm.R", (0.08, 0.45, 0.45), (0.16, 0.82, 0.3)),
    ("hand.R", "forearm.R", (0.16, 0.82, 0.3), (0.18, 0.95, 0.22)),
    ("thigh.L", "hips", (0.64, 0.3, 0.38), (0.82, 0.5, 0.36)),
    ("shin.L", "thigh.L", (0.82, 0.5, 0.36), (0.78, 0.25, 0.08)),
    ("foot.L", "shin.L", (0.78, 0.25, 0.08), (0.8, 0.4, 0.02)),
    ("toe.L", "foot.L", (0.8, 0.4, 0.02), (0.82, 0.5, 0.02)),
    ("thigh.R", "hips", (0.36, 0.3, 0.38), (0.18, 0.5, 0.36)),
    ("shin.R", "thigh.R", (0.18, 0.5, 0.36), (0.22, 0.25, 0.08)),
    ("foot.R", "shin.R", (0.22, 0.25, 0.08), (0.2, 0.4, 0.02)),
    ("toe.R", "foot.R", (0.2, 0.4, 0.02), (0.18, 0.5, 0.02)),
])
# Clip sources for them, and their joints (neither skeleton names its bones in a way canon() reads).
TROLL = "bceb1cb47186457c8571a23e6aff1b8e"      # the cave troll (mon_troll)
TROLL_JOINTS = {
    "hips": "cave_troll_Hub001_05",
    "spine": ["cave_troll_Spine1_027", "cave_troll_Spine2_028", "cave_troll_Spine3_029"],
    "neck": "cave_troll_Spine1_065", "head": "cave_troll_Hub003Bone001_068",
    "shoulder.L": "cave_troll_LArmCollarbone_031", "arm.L": "cave_troll_LArm1_032", "forearm.L": "_033",
    "hand.L": "cave_troll_LArmPalm_035",
    "shoulder.R": "cave_troll_RArmCollarbone_048", "arm.R": "cave_troll_RArm1_049", "forearm.R": "cave_troll_RArm21_050",
    "hand.R": "cave_troll_RArmPalm_052",
    "thigh.L": "cave_troll_LLeg1_06", "shin.L": "cave_troll_LLeg2_07", "foot.L": "cave_troll_LLegAnkle_08",
    "toe.L": "cave_troll_LLegDigit31_013",
    "thigh.R": "cave_troll_RLeg1_017", "shin.R": "cave_troll_RLeg2_018", "foot.R": "cave_troll_RLegAnkle_019",
    "toe.R": "cave_troll_RLegDigit31_023",
}
APE = "e69585d870ce4ae382fd071e87ae3b0e"        # a low gorilla whose clips are a gorilla's (knuckle idle, gallop)
APE_JOINTS = {
    "hips": "Bip01 Pelvis", "spine": ["Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2"], "neck": "Bip01 Neck",
    "head": "Bip01 Head",
    "shoulder.L": "Bip01 L Clavicle", "arm.L": "Bip01 L UpperArm", "forearm.L": "Bip01 L Forearm", "hand.L": "Bip01 L Hand",
    "shoulder.R": "Bip01 R Clavicle", "arm.R": "Bip01 R UpperArm", "forearm.R": "Bip01 R Forearm", "hand.R": "Bip01 R Hand",
    "thigh.L": "Bip01 L Thigh", "shin.L": "Bip01 L Calf", "foot.L": "Bip01 L Foot", "toe.L": "Bip01 L Toe0",
    "thigh.R": "Bip01 R Thigh", "shin.R": "Bip01 R Calf", "foot.R": "Bip01 R Foot", "toe.R": "Bip01 R Toe0",
}
BOAR_CLIPS = "a9dd958971ea462fbaab621410c30748"  # fantasy boar animation (its rest lies on its back)
BOAR_JOINTS = {
    "hips": "Pelvis_01", "spine": ["Spine_Lower_010", "Spine_Upper_011"], "neck": "Neck_018", "head": "Head_019",
    "thigh.L": "Leg_Lear_Upper_L_02", "shin.L": "Leg_Lear_Mid_L_03", "foot.L": "Leg_Lear_Lower_L_04",
    "thigh.R": "Leg_Rear_Upper_R_05", "shin.R": "Leg_Rear_Mid_R_06", "foot.R": "Leg_Rear_Lower_R_07",
    "arm.L": "Leg_Front_Upper_L_012", "forearm.L": "Leg_Front_Mid_L_013", "hand.L": "Leg_Front_Lower_L_014",
    "arm.R": "Leg_Front_Upper_R_015", "forearm.R": "Leg_Front_Mid_R_016", "hand.R": "Leg_Front_Lower_R_017",
}

# job: model uid, clips (as above), standing height in metres, turn (degrees, for a model whose front
# is not where its skeleton says), drop (mesh names to leave out), lift (metres above the ground)
JOBS = {
    "hero_vanguard": dict(model="1c7a83c0832a4ab28d9f1a46d282fcf9", clips=SHIELD, height=1.85, tris=24000),
    "hero_oath": dict(model="e318f536fd0249efae3b5e30c2a13159", clips=MACE, height=1.9, tris=24000),
    "hero_ember": dict(model="7aab96637055455297d158584b1602cd", clips=CAST, height=1.85),
    "hero_grave": dict(model="60f6f26ac2054b09a0b4757fbc771d18", clips=CAST2, height=1.85, drop=("smg",), up=2.35),
    "hero_stalker": dict(model="62acff8d004948b7b99ac714c99954d7", clips=BOW, height=1.8, tris=24000, tex=512),
    "hero_wild": dict(model="79321179bafb4d558f0cd6a4a014ba9a", clips=STAFF, height=1.85, tris=24000),
    "hero_night": dict(model="b5327e9137a04468a8d1ebce48383470", clips=TWIN, height=1.8),
    # The Wildcaller's companions, with their own clips. Heights are at the shoulder or the head.
    "pet_eagle": dict(model="ff6588d455f04291a033463925a449bf", height=0.9, lift=1.3, seq=SEQ_PET, half_width=1.3, up=2.75,
                      icon=("stance", 0.5), icon_view="top",
                      clips=dict(stance=("Fly_Flap",), run=("Fly_Glide",), attack=("Fly_Dive",), die=("Fly_Flap",), hit=("Fly_Flap",))),
    # A war boar (bristled, tusked; a sculpt with no skeleton): rigged here (BOAR_RIG), moving as a
    # boar's clips move another boar (BOAR_CLIPS).
    "pet_boar": dict(model="fda8a6f543a849a6bcceb442239c8529", height=1.0, seq=SEQ_PET, rig=BOAR_RIG,
                     half_width=1.4, up=1.4, down=1.05, icon_turn=90, src_joints={BOAR_CLIPS: BOAR_JOINTS},
                     src_ref={BOAR_CLIPS: ("idle", 0.0)},
                     clips=dict(stance=(BOAR_CLIPS, "idle"), run=(BOAR_CLIPS, "run"), attack=(BOAR_CLIPS, "Attack01"),
                                die=(BOAR_CLIPS, "idle"), hit=(BOAR_CLIPS, "idle"))),
    "pet_wolf": dict(model="5d55506494e5460eaadf04370e07cd5c", height=0.9, seq=SEQ_PET, half_width=1.3, down=1.0, up=1.7,
                     clips=dict(stance=("Wolf_Idle_", 0.0, 0.1), run=("Wolf_Run_Cycle_",), attack=("Wolf_creep_cycle",),
                                die=("Wolf_Idle_",), hit=("Wolf_Idle_",))),
    "pet_bear": dict(model="bffc3c87d2d148ff8533e1cc8a11c9f1", height=1.35, seq=SEQ_PET, half_width=2.1, up=2.6, down=1.4,
                     tone=0.5,  # (its fur is painted a pale cream: under the lantern it read as a polar bear)
                     clips=dict(stance=("Stand_Idle_01",), run=("Run",), attack=("Attack_StandAngry_01_High",),
                                die=("Stand_Idle_01",), hit=("Stand_Idle_01",))),
    "pet_tiger": dict(model="6b5d14b2de984ffcb00ee00e404ad208", height=1.05, seq=SEQ_PET, turn=-90, half_width=1.7, down=1.2, up=1.95,
                      clips=dict(stance=("Howl", 0.0, 0.3), run=("Run",), attack=("Attack",), die=("Howl",), hit=("Howl",))),
    # A black-furred gorilla (a sculpt with no skeleton): rigged here (APE_RIG), it idles and gallops on
    # its knuckles as a gorilla does, and rears up into the cave troll's overhead blow.
    "pet_gorilla": dict(model="109d9138ce904946bb7b76e3de822795", height=1.75, seq=SEQ_PET, rig=APE_RIG,
                        half_width=1.7, up=2.5, down=1.3, src_joints={APE: APE_JOINTS, TROLL: TROLL_JOINTS},
                        src_ref={APE: ("gorillaidle", 0.0)},
                        clips=dict(stance=(APE, "gorillaidle"), run=(APE, "gorillarun"), attack=(TROLL, "attack1"),
                                   die=(APE, "gorillaidle"), hit=(APE, "gorillaidle"))),
}


def strip_suffix(name):
    """Sketchfab's exporter appends _<number> to every node name."""
    return re.sub(r"_\d+$", "", name)


def canon(name):
    """Common joint name for a bone, or None. Returns e.g. 'hips', 'neck', 'arm.L'."""
    n = strip_suffix(name).lower()
    if "necktwist01" in n:                      # Character Creator's neck
        return "neck"
    if any(k in n for k in ("twist", "roll", "nub", "_end", "end_", "ik_", "pad", "slot", "mch", "ctrl", "_ctr")):
        return None
    rigify = n.startswith("def-")
    for p in ("mixamorig:", "mixamorig_", "cc_base_", "def-", "bip001_", "bip01_", "hunter_", "quickrigcharacter_"):
        if n.startswith(p):
            n = n[len(p):]
    if rigify and n.startswith("spine"):
        idx = int(n.split(".")[1]) if "." in n else 0
        return {0: "hips", 4: "neck", 6: "head"}.get(idx, "spine" if idx < 4 else None)
    side = None
    if n.startswith("left"):
        side, n = "L", n[4:]
    elif n.startswith("right"):
        side, n = "R", n[5:]
    else:
        m = re.match(r"^(.*)[._ ~]([lr])$", n)
        if m:
            side, n = m.group(2).upper(), m.group(1)
        else:
            m = re.match(r"^([lr])[._ ](.*)$", n)          # Character Creator: l_upperarm; others: l_knee
            if m:
                side, n = m.group(1).upper(), m.group(2)
    if "." in n and re.search(r"\.\d+$", n):         # rigify's extra segments: upper_arm.L.001
        return None
    k = re.sub(r"[^a-z]", "", n)
    table = {
        "hips": ("hips", "hip", "pelvis"),
        "neck": ("neck", "necktwist"),
        "head": ("head",),
        "shoulder": ("shoulder", "clavicle", "clavicule", "collar", "collarbone"),
        "arm": ("arm", "upperarm", "uparm"),
        "forearm": ("forearm", "lowerarm", "armfore", "elbow"),
        "hand": ("hand", "wrist"),
        "thigh": ("upleg", "thigh", "upperleg", "femur", "legupper"),
        "shin": ("leg", "calf", "shin", "lowerleg", "knee"),
        "foot": ("foot", "feet", "ankle"),
        "toe": ("toebase", "ball", "toes", "toe", "feettip"),
    }
    for key, names in table.items():
        if k in names:
            if key in ("hips", "neck", "head"):
                return key if side is None else None
            return (key + "." + side) if side else None
    if k in ("spine", "chest", "belly", "torax", "torso", "waist", "abdomen", "upperchest") or re.match(r"^spine\d*$", k):
        return "spine" if side is None else None
    return None


def ordered(arm):
    """The skeleton's bones, every parent before its children."""
    out = []

    def walk(b):
        out.append(b)
        for c in b.children:
            walk(c)
    for b in arm.data.bones:
        if b.parent is None:
            walk(b)
    return out


JOINT_OVERRIDES = {}      # armature object name -> {joint: bone name, with or without Sketchfab's suffix}
# (an override may also list the spine, hips upwards, where the chain between the hips and the neck
# is not one: a skeleton whose legs and spine hang from a root beside the pelvis)


def joints(arm):
    """Common joint -> bone name, plus the spine chain (hips up to the neck, exclusive)."""
    over = JOINT_OVERRIDES.get(arm.name)
    if over:
        by = {strip_suffix(b.name): b.name for b in arm.data.bones}

        def bone(v):
            return v if v in arm.data.bones else by[v]
        found = {k: bone(v) for k, v in over.items() if k != "spine"}
        if "spine" in over:
            found["spine"] = [bone(v) for v in over["spine"]]
            return found
        top = found.get("neck") or found.get("head")
        chain, b = [], arm.data.bones[top].parent
        while b and b.name != found["hips"]:
            chain.append(b.name)
            b = b.parent
        found["spine"] = list(reversed(chain))
        return found
    cand = {}
    for b in ordered(arm):
        c = canon(b.name)
        if c and c != "spine":
            cand.setdefault(c, []).append(b.name)
    for side in ("L", "R"):
        # leg -> knee naming: the first 'shin' is really the thigh.
        sh = cand.get("shin." + side, [])
        if "thigh." + side not in cand and len(sh) >= 2:
            cand["thigh." + side] = [sh[0]]
            cand["shin." + side] = sh[1:]
    found = {k: v[0] for k, v in cand.items()}
    if "hips" not in found:
        # (a Rigify metarig, not its generated rig: the root of the spine, "spine", is the pelvis,
        # the thighs hanging from it)
        for b in ordered(arm):
            if strip_suffix(b.name).lower() == "spine" and any(canon(c.name) in ("thigh.L", "thigh.R") for c in b.children):
                found["hips"] = b.name
                break
    top = found.get("neck") or found.get("head")
    if "hips" in found and top:
        chain = []
        b = arm.data.bones[top].parent
        while b and b.name != found["hips"]:
            chain.append(b.name)
            b = b.parent
        found["spine"] = list(reversed(chain))
    return found


def import_model(uid):
    d = os.path.join(PACKS, "sketchfab", uid)
    files = glob.glob(os.path.join(d, "*.glb")) + glob.glob(os.path.join(d, "**", "*.gltf"), recursive=True)
    before = set(bpy.data.objects)
    acts_before = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=files[0])
    objs = [o for o in bpy.data.objects if o not in before]
    # The importer adds a sphere to draw the bones with; some files bring their own lights and cameras.
    for o in list(objs):
        if (o.type == "MESH" and o.parent is None and o.name.startswith("Icosphere")) or o.type in ("LIGHT", "CAMERA"):
            objs.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)
    acts = [a for a in bpy.data.actions if a not in acts_before]
    # The skeleton: the one the most recognisable joints are read from (some files carry a second,
    # helper skeleton).
    arm = max((o for o in objs if o.type == "ARMATURE"), key=lambda o: (len(joints(o)), len(o.data.bones)), default=None)
    return objs, arm, acts


def mirror_bones(bones):
    """A rig's bones as given (left side only) and their right-side twins."""
    out = []
    for name, parent, head, tail in bones:
        out.append((name, parent, head, tail))
        if name.endswith(".L"):
            r = lambda p: (1.0 - p[0], p[1], p[2])
            out.append((name[:-2] + ".R", parent[:-2] + ".R" if parent and parent.endswith(".L") else parent, r(head), r(tail)))
    return out


def autorig(meshes, rig):
    """Gives a model sculpted without a skeleton one: the meshes are joined and brought to a triangle
    budget, a skeleton is laid in from rig["bones"] (each joint as fractions of the body's box: across
    from its right side, along from its tail to its snout, up from its feet, the body facing -Y as
    Sketchfab's sculpts do), and the skin is weighted to it by Blender's bone heat; with
    rig["weights"] = "proxy" the heat is worked out on a closed copy of the body (voxel-remeshed) and
    carried over, for a model of loose pieces (fur cards, armour, rings) that heat cannot reach."""
    vl = bpy.context.view_layer
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        if m.data.users > 1:
            m.data = m.data.copy()
        m.select_set(True)
    vl.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    body = vl.objects.active
    body.name = "body"
    # (sculpts often come as loose triangles: weld them first, or neither decimation nor heat can work)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(body.data)
    size = max(Vector(body.dimensions))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=size * 1e-5)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(body.data)
    bm.free()

    def ntris(o):
        return sum(len(f.vertices) - 2 for f in o.data.polygons)

    def decimate(o, budget):
        t = ntris(o)
        if t > budget:
            md = o.modifiers.new("dec", "DECIMATE")
            md.ratio = budget / t
            with bpy.context.temp_override(object=o, active_object=o):
                bpy.ops.object.modifier_apply(modifier=md.name)
    decimate(body, rig.get("tris", 40000))
    lo = Vector((min(v.co[i] for v in body.data.vertices) for i in range(3)))
    hi = Vector((max(v.co[i] for v in body.data.vertices) for i in range(3)))
    dim = hi - lo

    def at(p):
        across, along, up = p
        return Vector((lo.x + across * dim.x, hi.y - along * dim.y, lo.z + up * dim.z))
    data = bpy.data.armatures.new("beast")
    arm = bpy.data.objects.new("beast_rig", data)
    bpy.context.scene.collection.objects.link(arm)
    vl.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, head, tail in (mirror_bones(rig["bones"]) if rig.get("mirror", True) else rig["bones"]):
        eb = data.edit_bones.new(name)
        eb.head, eb.tail = at(head), at(tail)
        if parent:
            eb.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")

    def bind(o):
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        arm.select_set(True)
        vl.objects.active = arm
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    if rig.get("weights") == "proxy":
        proxy = body.copy()
        proxy.data = body.data.copy()
        proxy.modifiers.clear()
        bpy.context.scene.collection.objects.link(proxy)
        md = proxy.modifiers.new("vox", "REMESH")
        md.mode = "VOXEL"
        md.voxel_size = dim.z / rig.get("voxels", 80)
        with bpy.context.temp_override(object=proxy, active_object=proxy):
            bpy.ops.object.modifier_apply(modifier=md.name)
        decimate(proxy, 30000)
        bind(proxy)
        for g in proxy.vertex_groups:
            body.vertex_groups.new(name=g.name)
        md = body.modifiers.new("weights", "DATA_TRANSFER")
        md.object = proxy
        md.use_vert_data = True
        md.data_types_verts = {"VGROUP_WEIGHTS"}
        md.vert_mapping = "POLYINTERP_NEAREST"
        md.layers_vgroup_select_src = "ALL"
        md.layers_vgroup_select_dst = "NAME"
        with bpy.context.temp_override(object=body, active_object=body):
            bpy.ops.object.modifier_apply(modifier=md.name)
        bpy.data.objects.remove(proxy, do_unlink=True)
        body.parent = arm
        md = body.modifiers.new("Armature", "ARMATURE")
        md.object = arm
    else:
        bind(body)
    # Whatever the heat missed goes wholly to the nearest bone.
    segs = [(b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local) for b in data.bones]
    groups = {g.name: g for g in body.vertex_groups}
    loose = 0
    for v in body.data.vertices:
        if sum(g.weight for g in v.groups if body.vertex_groups[g.group].name in groups) > 1e-3:
            continue
        p = body.matrix_world @ v.co

        def dist(seg):
            a, b = seg[1], seg[2]
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / max(1e-9, ab.dot(ab))))
            return (a + ab * t - p).length
        name = min(segs, key=dist)[0]
        if name not in groups:
            groups[name] = body.vertex_groups.new(name=name)
        groups[name].add([v.index], 1.0, "REPLACE")
        loose += 1
    print("autorig: %d bones, %d triangles, %d vertices left by the heat" % (len(data.bones), ntris(body), loose), flush=True)
    return arm, [body]


def bake_rest(arm, meshes):
    """Makes the pose the model is shown in its skeleton's rest pose. Some exporters (Character
    Creator, for one) leave a rest pose that is nothing like the body, with the real one held in
    the default pose; retargeting needs the two to agree."""
    ad = arm.animation_data
    if ad:
        ad.action = None
        for t in ad.nla_tracks:
            t.mute = True
    bpy.context.view_layer.update()
    for m in meshes:
        mods = [md for md in m.modifiers if md.type == "ARMATURE" and md.object == arm]
        if not mods:
            continue
        if m.data.shape_keys:
            m.shape_key_clear()
        if m.data.users > 1:
            m.data = m.data.copy()
        bpy.context.view_layer.objects.active = m
        with bpy.context.temp_override(object=m, active_object=m, selected_objects=[m]):
            bpy.ops.object.modifier_apply(modifier=mods[0].name)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for m in meshes:
        if not any(md.type == "ARMATURE" for md in m.modifiers) and len(m.vertex_groups) and m.parent == arm:
            md = m.modifiers.new("Armature", "ARMATURE")
            md.object = arm
    bpy.context.view_layer.update()


def find_action(acts, clip):
    """The imported action for a clip name: the one that moves bones, matched on the name."""
    def moves_bones(a):
        return any(fc.data_path.startswith("pose.bones") for fc in a.fcurves)
    exact = [a for a in acts if moves_bones(a) and re.sub(r"_Object_\d+$|_GLTF_created_\d+$", "", a.name).split("|")[-1] == clip]
    if exact:
        return exact[0]
    loose = [a for a in acts if moves_bones(a) and clip in a.name]
    if not loose:
        raise SystemExit("no clip %s among %s" % (clip, [a.name for a in acts]))
    return min(loose, key=lambda a: len(a.name))


def use_action(arm, act):
    ad = arm.animation_data or arm.animation_data_create()
    for t in ad.nla_tracks:
        t.mute = True
    ad.action = act


def world_q(m):
    """Rotation of a matrix that may also scale (imported models often sit under a 0.01 scale)."""
    return m.to_3x3().normalized().to_quaternion()


def head_of(arm, name, posed=False):
    """A bone's head in the armature's space: at rest, or where the current pose has it."""
    return arm.pose.bones[name].head if posed else arm.data.bones[name].head_local


def facing(arm, j, posed=False):
    """Horizontal direction the skeleton's front looks, from its hips (left minus right)."""
    mw = arm.matrix_world
    if "thigh.L" in j and "thigh.R" in j:
        l, r = j["thigh.L"], j["thigh.R"]
    elif "arm.L" in j and "arm.R" in j:
        l, r = j["arm.L"], j["arm.R"]
    else:
        # A four-legged skeleton: from the pelvis to the head.
        def find(*keys):
            for b in ordered(arm):
                n = strip_suffix(b.name).lower()
                if any(k in n for k in keys):
                    return mw @ head_of(arm, b.name, posed)
            return None
        head, tail = find("head"), find("pelvis", "hip", "spine_base", "root")
        if head is None or tail is None:
            return Vector((0, -1, 0))
        f = head - tail
        f.z = 0
        return f.normalized()
    lat = (mw @ head_of(arm, l, posed)) - (mw @ head_of(arm, r, posed))
    f = lat.cross(Vector((0, 0, 1)))
    f.z = 0
    return f.normalized()


# The joint each joint's bone points at, for the frames below.
NEXT = {"shoulder": "arm", "arm": "forearm", "forearm": "hand", "thigh": "shin", "shin": "foot", "foot": "toe",
        "neck": "head"}


# Four-legged (or stooping) bodies: a spine that runs forward, not up, cannot take its frame's
# second axis from the front, so the body's frames take it from the side instead; and a leg whose
# last joint has no toe after it is framed along the joint above. Set per job (see prepare_job).
BEAST = [False]


def anatomy(arm, j, front, posed=False):
    """Per mapped bone, a frame built from where the joints are (not from the bone's own axes,
    which differ from one skeleton to the next): y along the limb or up the body, z to the front."""
    mw = arm.matrix_world
    pos = {}
    for key, b in j.items():
        if key != "spine":
            pos[key] = mw @ head_of(arm, b, posed)
    chain = [j["hips"]] + j.get("spine", []) + [j[k] for k in ("neck", "head") if k in j]
    up_of = {}
    for i, b in enumerate(chain):
        here = mw @ head_of(arm, b, posed)
        if i + 1 < len(chain):
            up_of[b] = (mw @ head_of(arm, chain[i + 1], posed)) - here
        else:
            up_of[b] = up_of.get(chain[i - 1], Vector((0, 0, 1))) if i else Vector((0, 0, 1))
    out = {}

    def frame(y, z):
        y = y.normalized()
        z = (z - y * z.dot(y)).normalized()
        x = y.cross(z)
        return Matrix((x, y, z)).transposed().to_quaternion()

    lateral = Vector((0, 0, 1)).cross(front)

    def body_frame(y):
        if not BEAST[0]:
            return frame(y, front)
        y = y.normalized()
        x = (lateral - y * lateral.dot(y)).normalized()
        return Matrix((x, y, x.cross(y))).transposed().to_quaternion()
    for key, b in j.items():
        if key == "spine":
            for sb in b:
                out[sb] = body_frame(up_of[sb])
            continue
        if b in up_of:
            out[b] = body_frame(up_of[b])
            continue
        part, side = key.split(".")
        nxt = NEXT.get(part)
        if nxt and (nxt + "." + side) in pos:
            y = pos[nxt + "." + side] - pos[key]
        elif part == "hand" and ("forearm." + side) in pos:
            y = pos[key] - pos["forearm." + side]
        elif part == "toe" and ("foot." + side) in pos:
            y = pos[key] - pos["foot." + side]
            y.z = 0
        elif BEAST[0] and part == "foot" and ("shin." + side) in pos:
            y = pos[key] - pos["shin." + side]
            if y.length > 1e-6:
                out[b] = frame(y, front)
            continue
        else:
            continue
        if y.length < 1e-6:
            continue
        out[b] = frame(y, front if part not in ("foot", "toe") else Vector((0, 0, 1)))
    return out


class Retarget:
    """Moves the source skeleton's pose onto the target's, joint by joint, in world space."""

    def __init__(self, src, tgt, ref=None):
        """ref: (action, frame) a source whose rest pose is nothing like its body in its clips is
        read in instead (one whose rest lies on its back, stood up by every clip's root)."""
        self.src, self.tgt = src, tgt
        posed = bool(ref)
        if ref:
            use_action(src, ref[0])
            bpy.context.scene.frame_set(int(ref[1]))
            bpy.context.view_layer.update()
        js, jt = joints(src), joints(tgt)
        self.map = {}
        for key, tb in jt.items():
            if key == "spine":
                continue
            if key in js:
                self.map[tb] = js[key]
        ts, ss = jt.get("spine", []), js.get("spine", [])
        for i, tb in enumerate(ts):
            if ss:
                self.map[tb] = ss[round(i * (len(ss) - 1) / max(1, len(ts) - 1))] if len(ts) > 1 else ss[-1]
        self.hips_t, self.hips_s = jt.get("hips"), js.get("hips")
        missing = [k for k in ("hips", "arm.L", "arm.R", "forearm.L", "hand.L", "thigh.L", "shin.L", "head") if k not in jt or k not in js]
        print("retarget %s <- %s: %d bones, missing %s" % (tgt.name, src.name, len(self.map), missing))
        # Turn the source to face the way the target does.
        ft, fs = facing(tgt, jt), facing(src, js, posed)
        yaw = math.atan2(ft.y, ft.x) - math.atan2(fs.y, fs.x)
        src.matrix_world = Matrix.Rotation(yaw, 4, "Z") @ src.matrix_world
        bpy.context.view_layer.update()
        # The target's placement now: poses are worked out against it, so moving or turning the
        # target afterwards (to stand it on the origin and face each way) changes nothing.
        mws, mwt = src.matrix_world.copy(), tgt.matrix_world.copy()
        self.mws, self.mt0_inv = mws, mwt.inverted()
        self.qobj_t = world_q(mwt)
        self.rest_s, self.rest_t, self.corr = {}, {}, {}
        fa_s, fa_t = anatomy(src, js, ft, posed), anatomy(tgt, jt, ft)
        for tb, sb in list(self.map.items()):
            if tb not in fa_t or sb not in fa_s:
                del self.map[tb]
                continue
            self.rest_s[sb] = world_q(mws @ (src.pose.bones[sb].matrix if posed else src.data.bones[sb].matrix_local))
            self.rest_t[tb] = world_q(mwt @ tgt.data.bones[tb].matrix_local)
            # Turns the target bone so that its joint frame lines up with the source's.
            self.corr[tb] = fa_s[sb] @ fa_t[tb].inverted()
        if self.hips_t:
            self.ht0 = mwt @ tgt.data.bones[self.hips_t].head_local
        self.order = ordered(tgt)
        rest = {bn.name: bn.matrix_local for bn in self.order}
        self.rest_low = min((mwt @ rest[bn].to_translation()).z for bn in self.map)

    def solve(self, lift):
        """Pose matrices (armature space) for every target bone, the hips raised by 'lift'."""
        src = self.src
        mws = self.mws
        pose = {}
        for b in self.order:
            rest = b.matrix_local
            if b.parent:
                chain = pose[b.parent.name] @ (b.parent.matrix_local.inverted() @ rest)
            else:
                chain = rest.copy()
            sb = self.map.get(b.name)
            if sb:
                sp = world_q(mws @ src.pose.bones[sb].matrix)
                q = sp @ self.rest_s[sb].inverted() @ self.corr[b.name] @ self.rest_t[b.name]
                q_arm = self.qobj_t.inverted() @ q
                loc = chain.to_translation()
                if b.name == self.hips_t:
                    loc = self.mt0_inv @ (self.ht0 + Vector((0, 0, lift)))
                m = Matrix.Translation(loc) @ q_arm.to_matrix().to_4x4()
            else:
                m = chain
            pose[b.name] = m
        return pose

    def ground(self, pose):
        """Height of the lowest joint, in world terms of the target's placement."""
        mt0 = self.mt0_inv.inverted()
        return min((mt0 @ pose[b].to_translation()).z for b in self.map)

    def apply(self):
        # Where the source's hips go up and down is not trusted (skeletons disagree on units and
        # root motion): instead the lowest joint is kept where it is at rest, on the ground.
        pose = self.solve(0.0)
        pose = self.solve(self.rest_low - self.ground(pose))
        tgt = self.tgt
        for b in self.order:
            m = pose[b.name]
            if b.parent:
                basis = (b.parent.matrix_local.inverted() @ b.matrix_local).inverted() @ pose[b.parent.name].inverted() @ m
            else:
                basis = b.matrix_local.inverted() @ m
            tgt.pose.bones[b.name].matrix_basis = basis


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = False          # this Blender build has no denoiser; frames are reduced instead
    sc.cycles.max_bounces = 4
    sc.render.use_persistent_data = True      # keep textures and geometry between the eight facings
    sc.cycles.sample_clamp_indirect = 2.0    # no fireflies off polished armour
    sc.cycles.blur_glossy = 1.0
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.33, 0.36, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    return sc


def mesh_bounds(meshes):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    dg = bpy.context.evaluated_depsgraph_get()
    for o in meshes:
        ev = o.evaluated_get(dg)
        mw = ev.matrix_world
        for v in ev.to_mesh().vertices:
            w = mw @ v.co
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
        ev.to_mesh_clear()
    return lo, hi


def join_skin(meshes, budget):
    """A sculpt cut into pieces of 65k vertices (as glTF's 16-bit indices left it): one mesh again,
    its seams welded, its spare UV sets dropped and brought down to `budget` triangles before it is
    posed (a million triangles posed for every frame of every clip would take hours)."""
    import bmesh
    skin = [o for o in meshes if any(md.type == "ARMATURE" for md in o.modifiers)]
    if not skin:
        return meshes
    gone = set(o.name for o in skin[1:])
    keep = [o for o in meshes if o.name not in gone]
    m = skin[0]
    if len(skin) > 1:
        with bpy.context.temp_override(active_object=m, object=m, selected_editable_objects=skin, selected_objects=skin):
            bpy.ops.object.join()
    while len(m.data.uv_layers) > 1:
        m.data.uv_layers.remove(m.data.uv_layers[-1])
    bm = bmesh.new()
    bm.from_mesh(m.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
    bm.to_mesh(m.data)
    bm.free()
    t = sum(len(p.vertices) - 2 for p in m.data.polygons)
    if budget and t > budget:
        md = m.modifiers.new("dec", "DECIMATE")
        md.ratio = budget / t
        with bpy.context.temp_override(object=m, active_object=m):
            bpy.ops.object.modifier_move_to_index(modifier="dec", index=0)
            bpy.ops.object.modifier_apply(modifier="dec")
    print("joined", len(skin), "pieces", t, "->", sum(len(p.vertices) - 2 for p in m.data.polygons), "triangles", flush=True)
    return keep


def prepare_job(key, job):
    """Imports a job's model and its clips' sources, stands it on the origin at its height, and
    returns what posing it needs (see render_job, and tools/web_models_blender.py)."""
    sc = reset()
    objs, arm, acts = import_model(job["model"])
    meshes = [o for o in objs if o.type == "MESH"]
    for o in list(meshes):
        if any(x in o.name for x in job.get("drop", ())):
            bpy.data.objects.remove(o, do_unlink=True)
            meshes.remove(o)
    if job.get("join"):
        meshes = join_skin(meshes, job.get("tris"))
    BEAST[0] = bool(job.get("rig") or job.get("beast"))
    if job.get("rig"):
        arm, meshes = autorig(meshes, job["rig"])
    if job.get("joints"):
        JOINT_OVERRIDES[arm.name] = job["joints"]
    skinned = [o for o in meshes if any(md.type == "ARMATURE" for md in o.modifiers)]
    native = all(not (len(c[0]) == 32 and len(c) > 1)
                 for spec in job["clips"].values() for c in (spec if isinstance(spec, list) else [spec]))
    if not native:
        bake_rest(arm, skinned)          # its own clips (if any) are not used, so its rest may change
    elif arm.animation_data:
        arm.animation_data.action = None
    # Clips from other models: import each source once, keep only its skeleton.
    sources, source_objs = {}, set()
    specs = [c for spec in job["clips"].values() for c in (spec if isinstance(spec, list) else [spec])]
    for clip in specs:
        uid = clip[0] if len(clip) > 1 and len(clip[0]) == 32 else None
        if uid and uid not in sources:
            sobjs, sarm, sacts = import_model(uid)
            for o in sobjs:
                if o.type == "MESH":
                    bpy.data.objects.remove(o, do_unlink=True)
                else:
                    source_objs.add(o.name)
            # (The source keeps its own rest pose: its clips are written against it.)
            if sarm.animation_data:
                sarm.animation_data.action = None
            if uid in job.get("src_joints", {}):
                JOINT_OVERRIDES[sarm.name] = job["src_joints"][uid]
            sources[uid] = (sarm, sacts)
    bpy.context.view_layer.update()

    def ref_of(uid, sacts):
        r = job.get("src_ref", {}).get(uid)
        if not r:
            return None
        act = find_action(sacts, r[0])
        return act, act.frame_range[0] + (act.frame_range[1] - act.frame_range[0]) * r[1]
    retargets = {uid: Retarget(sarm, arm, ref_of(uid, sacts)) for uid, (sarm, sacts) in sources.items()}
    jt = joints(arm)
    front = facing(arm, jt)
    turn = math.radians(job.get("turn", 0))
    FACING[job["model"]] = Vector((front.x * math.cos(turn) - front.y * math.sin(turn),
                                   front.x * math.sin(turn) + front.y * math.cos(turn), 0))

    def resolve(clip):
        """(skeleton the clip plays on, action, retarget uid or None, start, end frame)."""
        if len(clip[0]) == 32 and len(clip) > 1:
            uid, name, rest = clip[0], clip[1], clip[2:]
            sarm, sacts = sources[uid]
            act, skel = find_action(sacts, name), sarm
        else:
            uid, name, rest = None, clip[0], clip[1:]
            act, skel = find_action(acts, name), arm
        a, b = act.frame_range
        f0, f1 = (rest[0], rest[1]) if rest else (0.0, 1.0)
        return skel, act, uid, a + (b - a) * f0, a + (b - a) * f1

    drift, rest_mid = [Vector((0, 0, 0))], [None]

    def mid_in_root(pose):
        """Mean of the skeleton's joints, in the actor root's frame (rotation-free)."""
        inv = bpy.data.objects["actor_root"].matrix_world.inverted() @ arm.matrix_world
        pts = [inv @ (pb.head if pose else pb.bone.head_local) for pb in arm.pose.bones]
        return sum(pts, Vector((0, 0, 0))) / max(1, len(pts))

    def pose(part, i, n, loop):
        spec = job["clips"][part]
        clips = [resolve(c) for c in (spec if isinstance(spec, list) else [spec])]
        total = sum(max(1e-3, c[4] - c[3]) for c in clips)
        u = total * (i / n if loop else i / max(1, n - 1))
        for skel, act, uid, a, b in clips:
            if u <= (b - a) + 1e-6 or (skel, act, uid, a, b) == clips[-1]:
                break
            u -= (b - a)
        use_action(skel, act)
        t = min(b, a + u)
        sc.frame_set(int(math.floor(t)), subframe=t - math.floor(t))
        if uid:
            retargets[uid].apply()
        bpy.context.view_layer.update()
        # A model's own clips may carry it forward (root motion): a run that travels four metres
        # would leave the picture. Its skeleton's middle is held over where it stands at rest;
        # retargeted clips are already held at the hips.
        drift[0] = Vector((0, 0, 0))
        if not uid and rest_mid[0] is not None:
            m = mid_in_root(pose=True) - rest_mid[0]
            m.z = 0
            drift[0] = m
        if os.environ.get("DEBUG"):
            lo, hi = mesh_bounds(meshes)
            print("DEBUG", part, i, act.name, "t=%.1f" % t, "lo", tuple(round(x, 2) for x in lo), "hi", tuple(round(x, 2) for x in hi), flush=True)

    # Stand the actor on the origin, scaled to its height, from its first stance frame.
    pose("stance", 0, 1, True)
    lo, hi = mesh_bounds(meshes)
    k = job["height"] / max(0.01, hi.z - lo.z)
    root = bpy.data.objects.new("actor_root", None)
    sc.collection.objects.link(root)
    hips = arm.matrix_world @ arm.data.bones[jt["hips"]].head_local if "hips" in jt else (lo + hi) / 2
    for o in list(bpy.data.objects):
        if o.parent is None and o is not root and o.type in ("MESH", "EMPTY", "ARMATURE"):
            if o.name in source_objs:
                continue
            o.location -= Vector((hips.x, hips.y, lo.z))
            o.parent = root
    root.scale = (k, k, k)
    root.location.z = job.get("lift", 0.0)
    bpy.context.view_layer.update()
    rest_mid[0] = mid_in_root(pose=False)
    # Sources follow the target's scale and place so that world-space deltas stay comparable.
    bpy.context.view_layer.update()

    return dict(sc=sc, arm=arm, meshes=meshes, root=root, pose=pose, front=front, drift=drift,
                source_objs=source_objs, joints=jt)


def render_job(key, job):
    ctx = prepare_job(key, job)
    sc, meshes, root, pose, front, drift = ctx["sc"], ctx["meshes"], ctx["root"], ctx["pose"], ctx["front"], ctx["drift"]
    if SILHOUETTE:
        silhouette(key, job, sc, root, meshes, pose)
        return
    H = job["height"]
    px_per_m = job.get("ppm", 120)
    half_w = job.get("half_width", 0.85 * H + 0.2)
    up = job.get("up", (H + job.get("lift", 0.0)) * math.cos(math.radians(30)) + 0.35)
    down = job.get("down", 0.55 * H + 0.2)
    res_x = int(math.ceil(2 * half_w * px_per_m / 2)) * 2
    res_y = int(math.ceil((up + down) * px_per_m / 2)) * 2
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(res_x, res_y) / px_per_m
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    d = Vector((1, 1, 0)).normalized()
    elev = math.radians(30)
    cam.location = Vector((d.x * math.cos(elev), d.y * math.cos(elev), math.sin(elev))) * 60
    cam.rotation_euler = (-cam.location).to_track_quat("-Z", "Y").to_euler()
    # The feet (the origin) sit 'down' metres above the bottom edge.
    big = max(res_x, res_y)
    cam_data.shift_y = (res_y / 2 - down * px_per_m) / big
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res_x, res_y
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    bpy.context.object.is_shadow_catcher = True
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 3.4
    sun_data.angle = math.radians(6)
    sun = bpy.data.objects.new("sun", sun_data)
    sc.collection.objects.link(sun)
    # The props' sun direction, but high overhead: a long shadow would make every frame twice as
    # wide, and halve the resolution the atlases can afford.
    sun.rotation_euler = (math.radians(18), 0, math.radians(-160))
    rim_data = bpy.data.lights.new("rim", "SUN")
    rim_data.energy = 1.6
    rim_data.use_shadow = False
    rim = bpy.data.objects.new("rim", rim_data)
    sc.collection.objects.link(rim)
    rim.rotation_euler = (math.radians(60), 0, math.radians(35))     # from behind, picks out the edges

    out = os.path.join(OUT, key)
    os.makedirs(out, exist_ok=True)
    base_yaw = math.atan2(front.y, front.x)
    frame = 0
    seq = job.get("seq", SEQ)
    for part, n, loop in seq:
        for i in range(n):
            if QUICK and i % 2:
                frame += 1
                continue
            pose(part, i, n, loop)
            for row, (dx, dy) in enumerate(ROW_DIR):
                if QUICK and row not in QUICK_ROWS:
                    continue
                root.rotation_euler = (0, 0, math.atan2(dy, dx) - base_yaw + math.radians(job.get("turn", 0)))
                root.location = Vector((0, 0, job.get("lift", 0.0)))
                bpy.context.view_layer.update()
                root.location -= root.matrix_world.to_3x3() @ drift[0]
                sc.render.filepath = os.path.join(out, "%d_%02d.png" % (row, frame))
                bpy.ops.render.render(write_still=True)
            frame += 1
            print("frame", key, part, i, flush=True)
    meta = {"px_per_m": px_per_m, "height": H, "size": [res_x, res_y], "feet": [res_x / 2, res_y - down * px_per_m],
            "seq": [[p, n] for p, n, _ in seq], "lift": job.get("lift", 0.0)}
    json.dump(meta, open(os.path.join(out, "meta.json"), "w"), indent=1)


def silhouette(key, job, sc, root, meshes, pose):
    """The actor seen side on, as a white shape on nothing: the glyph its skill icon is cut from
    (tools/build_icons.py). The pose is the one named by the job's 'icon' (part, fraction)."""
    part, frac = job.get("icon", ("attack", 0.4))
    n = 100
    pose(part, int(frac * (n - 1)), n, False)
    root.rotation_euler = (0, 0, 0)
    bpy.context.view_layer.update()
    lo, hi = mesh_bounds(meshes)
    ctr = (lo + hi) / 2
    size = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    front = facing_of(job)
    a = math.radians(job.get("icon_turn", 0))
    front = Vector((front.x * math.cos(a) - front.y * math.sin(a), front.x * math.sin(a) + front.y * math.cos(a), 0))
    side = Vector((-front.y, front.x, 0))         # looking at the actor's left flank
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = size * 1.08
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    if job.get("icon_view") == "top":             # a bird is known by its spread wings
        cam.location = ctr + Vector((0, 0, size * 4)) - front * 0.001
    else:
        cam.location = ctr + side * (size * 4) + Vector((0, 0, size * 0.25))
    cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.resolution_x = sc.render.resolution_y = 256
    sc.cycles.samples = 4
    white = bpy.data.materials.new("white")
    for o in meshes:
        o.data.materials.clear()
        o.data.materials.append(white)
    out = os.path.join(OUT, key)
    os.makedirs(out, exist_ok=True)
    sc.render.filepath = os.path.join(out, "silhouette.png")
    bpy.ops.render.render(write_still=True)


FACING = {}


def facing_of(job):
    return FACING.get(job["model"], Vector((0, -1, 0)))


def main():
    for key, job in JOBS.items():
        if ONLY and key not in ONLY:
            continue
        render_job(key, job)


# Also imported by tools/web_models_blender.py, which reuses the jobs and the retargeting.
if __name__ == "__main__":
    main()
