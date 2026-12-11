"""Makes the browser version's 3D models (glTF binary) with Blender.

Usage: blender -b --factory-startup -P tools/web_models_blender.py -- <packs dir> <out dir> [name ...]
(run by tools/build_web_assets.py --models)

- Heroes and companions (Sketchfab, CC-BY): the jobs of tools/render_actors.py, posed by the same
  retargeting, baked into five clips named as the game names them (stance, run, attack, die, hit),
  facing +Z, feet on the origin, scaled to their height. Textures shrunk to 1024 pixels.
- Scenery (Poly Haven CC0; some Sketchfab CC-BY packs): decimated to a triangle budget, standing
  on the origin, scaled to a height that suits the game's scale (1 unit = 1 tile = 1 metre).
"""
import math
import os
import sys

import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
PACKS, OUT = ARGS[0], ARGS[1]
ONLY = set(a for a in ARGS[2:] if not a.startswith("--"))
# Shrunk textures are written here before export (WEB_MODELS_TMP, default: the system's temp dir).
TMP = os.environ.get("WEB_MODELS_TMP") or os.path.join(__import__("tempfile").gettempdir(), "web_models_tmp")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

# Scenery: name -> (source, target height in metres, triangle budget, texture size).
# A source is a Poly Haven id, or ("sketchfab", uid, object index or None for the largest).
CONIFER = "240ce9cf0ad3474f809a59f9446e63cd"      # Coniferous Forest Assets Pack (Dari)
FIRS = "e844586b21d04da9a7bfded2e1b55a10"         # 4 Dead Firs Trees pack (Sereib)
ANGELS = "8ac9f760bc7e4931a491d56a57986199"       # Scanned Angel Statue Collection (That's Cool Jack)
HUTS = "377413861d004cd6b33680a948904b51"         # Medieval Houses Asset (UgurYksk)
SCENERY = {
    "noble_fir": (("sketchfab", CONIFER, {"parent": "NobleFirTree_2"}), 5.4, 4200, 1024),
    "conifer_shrub": (("sketchfab", CONIFER, {"parent": "ConiferousShrub_3"}), 3.2, 6000, 1024),
    "conifer_sapling": (("sketchfab", CONIFER, {"parent": "Coniferous Sapling_4"}), 2.0, 2000, 512),
    "dead_conifer": (("sketchfab", CONIFER, {"parent": "Coniferous Dead Tree_6"}), 5.2, 2000, 1024),
    "dead_conifer_2": (("sketchfab", CONIFER, {"parent": "Coniferous Dead Tree 2_7"}), 4.4, 1500, 1024),
    "conifer_log": (("sketchfab", CONIFER, {"parent": "Coniferous Dead Log_5"}), 0.6, 800, 512),
    # (scanned mossy boulders: the forest pack's own were heaps of round lumps, like a cauliflower)
    "mossy_boulder": (("polyhaven", "rock_moss_set_01", {"objects": ("rock_moss_set_01_rock04",)}), 1.8, 4000, 512),
    "mossy_boulder_m": (("polyhaven", "rock_moss_set_02", {"objects": ("rock_moss_set_02_rock11",)}), 1.4, 3000, 512),
    # (the two dead firs as shipped were cut down again, from these builds to 3600 triangles, by
    # decimating the built files: built afresh today they come out at 27000, their twigs loose)
    "dead_fir": (("sketchfab", FIRS, {"objects": ["Object_2"]}), 4.8, 6000, 1024),
    "dead_fir_2": (("sketchfab", FIRS, {"objects": ["Object_4"]}), 5.4, 6000, 1024),
    "angel_statue": (("sketchfab", ANGELS, {"objects": ["Object_3"]}), 2.1, 3000, 1024),
    "angel_statue_2": (("sketchfab", ANGELS, {"objects": ["Object_6"]}), 1.7, 3000, 1024),
    "tombstone": (("sketchfab", "805187f02f8e424cb11b4f7c3a63a1c3", None), 1.3, 3000, 1024),
    # (the marks over a townsperson with a task to give, and with one done to hand in)
    "quest_mark": (("sketchfab", "5acb7e740824474ba133653ee5c5bfc1", {"parent": "quest_0"}), 0.62, 800, 256),
    "quest_done": (("sketchfab", "5acb7e740824474ba133653ee5c5bfc1", {"parent": "complete_1"}), 0.62, 800, 256),
    "dead_tree_trunk_02": ("dead_tree_trunk_02", 3.6, 4000, 1024),
    "dead_quiver_trunk": ("dead_quiver_trunk", 3.0, 4000, 1024),
    "shrub_01": ("shrub_01", 1.0, 3000, 512),
    "shrub_02": ("shrub_02", 0.9, 3000, 512),
    "shrub_03": ("shrub_03", 0.9, 3000, 512),
    "root_cluster_01": ("root_cluster_01", 1.4, 4000, 1024),
    "fern_02": ("fern_02", 0.7, 2000, 512),
    # (dry branches for the beach)
    "dry_branches_medium_01": ("dry_branches_medium_01", 0.35, 2500, 512),
    "namaqualand_boulder_02": ("namaqualand_boulder_02", 1.2, 1400, 1024),
    "namaqualand_boulder_04": ("namaqualand_boulder_04", 1.1, 1400, 1024),
    "namaqualand_boulder_05": ("namaqualand_boulder_05", 1.3, 1400, 1024),
    "rock_07": ("rock_07", 0.8, 1500, 512),
    "rock_09": ("rock_09", 0.7, 1500, 512),
    "stone_01": ("stone_01", 0.6, 1500, 512),
    "gothic_statue": ("gothic_statue", 2.3, 5000, 1024),
    "horse_statue_01": ("horse_statue_01", 1.8, 4000, 1024),
    "marble_bust_01": ("marble_bust_01", 0.7, 3000, 512),
    "lion_head": ("lion_head", 0.9, 3000, 512),
    "wooden_barrels_01": ("wooden_barrels_01", 1.1, 4000, 1024),
    "wine_barrel_01": ("wine_barrel_01", 1.0, 2000, 512),
    "wooden_crate_01": ("wooden_crate_01", 0.8, 1500, 512),
    "wooden_crate_02": ("wooden_crate_02", 0.8, 1500, 512),
    "GothicCabinet_01": ("GothicCabinet_01", 2.0, 3000, 512),
    "brass_candleholders": ("brass_candleholders", 1.3, 3000, 512),
    "wooden_candlestick": ("wooden_candlestick", 1.0, 2000, 512),
    "stone_fire_pit": ("stone_fire_pit", 0.45, 3000, 1024),
    "tree_stump_01": ("tree_stump_01", 0.6, 2000, 512),
    "tree_stump_02": ("tree_stump_02", 0.6, 2000, 512),
    "wooden_lantern_01": ("wooden_lantern_01", 0.7, 1500, 512),
    "treasure_chest": ("treasure_chest", 0.8, 3000, 1024),
    "ceramic_pot": ("ceramic_pot", 0.7, 1500, 512),
    "antique_ceramic_vase_01": ("antique_ceramic_vase_01", 0.8, 1500, 512),
    "wicker_basket_01": ("wicker_basket_01", 0.5, 1500, 512),
    "wooden_bucket_02": ("wooden_bucket_02", 0.5, 1500, 512),
    "large_iron_gate": ("large_iron_gate", 3.2, 3000, 1024),
    # The camp (Sketchfab, CC-BY; see CREDITS.md).
    "tent_big": (("sketchfab", "acb06bbe35f44700800638b2ff657c24", None), 4.2, 9000, 1024),
    "tent_arched": (("sketchfab", "eaa80cf29ceb4c0099698a5f5c7aea8d", {"parents": ["ClothArched_4", "PolesArched_5"]}), 2.6, 3000, 1024),
    "tent_closed": (("sketchfab", "eaa80cf29ceb4c0099698a5f5c7aea8d", {"parents": ["ClothClosed_7", "PolesClosed_6"]}), 2.4, 3000, 1024),
    "canopy": (("sketchfab", "eaa80cf29ceb4c0099698a5f5c7aea8d", {"parents": ["ClothFlat_1", "PolesFlat_2"]}), 2.6, 2000, 1024),
    "palisade_a": (("sketchfab", "a3b7b68a79c143d39568def5f74bfa6a", {"parent": "SM_Palisade_lv1"}), 2.9, 3000, 1024),
    "palisade_b": (("sketchfab", "a3b7b68a79c143d39568def5f74bfa6a", {"parent": "SM_Palisade_lv3"}), 3.2, 3000, 1024),
    "palisade_c": (("sketchfab", "a3b7b68a79c143d39568def5f74bfa6a", {"parent": "SM_Palisade_lv4"}), 3.4, 3000, 1024),
    "wagon": (("sketchfab", "8e92e18ae53d484ab334eede6421f0d5", None), 2.2, 3200, 1024),
    "cart": (("sketchfab", "5dedd347d77943729475486f0d1d05e8", None), 1.6, 4000, 1024),
    "market_stall": (("sketchfab", "b5d87398b87a4e7ab8959da2c6a47056", None), 2.9, 9000, 1024),
    "merchant_cart": (("sketchfab", "841287177d964568b360109e70ed7a4b", None), 3.0, 9000, 1024),
    "brazier": (("sketchfab", "cff29e533e3a4298a5d112cf7bb2558c", None), 1.15, 1200, 1024),
    "brazier_iron": (("sketchfab", "2666e5fcd7a34fc78fa5faea0e0ba78c", None), 1.3, 1500, 1024),
    # (the towns' torches: an iron torch on a pole, driven into the ground; the torch stand before
    # it was a wall torch on its plate, and out in the open the plate stood beside it like a board)
    "torch_post": (("sketchfab", "4b7940a19c0f48858d2bc088392f28aa", {"upright": True}), 2.4, 2000, 512),
    "well": (("sketchfab", "d8442bc92f224f0ebfa8446a1bca836d", None), 2.6, 6000, 1024),
    # (a standard on its own pole and feet: the hanging banner before it, out in a room or a camp
    # with no wall behind it, hung from nothing)
    "banner_standard": (("sketchfab", "7f742a2262414dfe9b72cac6a804eaf1", None), 3.2, 4000, 1024),
    "hay_bales": (("sketchfab", "6b775049e57e4d9da87977905493ebfb", None), 1.1, 3300, 1024),
    "anvil": (("sketchfab", "e63f1154ee0b41f8a797db683526142a", None), 0.8, 4500, 1024),
    "smith_set": (("sketchfab", "fddb4946ae574427a2d4ccc1fb17e33a", None), 1.0, 2100, 1024),
    # The towns' houses (Sketchfab, CC-BY; see CREDITS.md).
    "house_timber": (("sketchfab", "2b269ad0b8634437b84d98897615e196", None), 7.5, 9000, 1024),
    "house_stone": (("sketchfab", "a8ad9d2723444b1b8ac054c232e61f12", None), 6.5, 16000, 1024),
    "house_balcony": (("sketchfab", "a13b6ace269945a78918518d69378eef", {"without": ["Ground"]}), 6.5, 9000, 1024),
    "house_plaster": (("sketchfab", "0596a274ff554e5c90c3f19bb8271572", None), 6.5, 6000, 1024),
    "hut_log": (("sketchfab", HUTS, {"under": ["House_01.001", "House_01_Props.001", "House_01_Windows.001"]}), 5.5, 4000, 1024),
    "hut_tall": (("sketchfab", HUTS, {"under": ["BaseBody.002", "Door...001", "Door...003", "Skeleton.001"]}), 7.0, 4000, 1024),
    "hut_shed": (("sketchfab", HUTS, {"under": ["BaseSkeleton.001", "OutSkeleton.001", "Props.001", "Props_02.001", "Windows.001"]}),
                 4.5, 9000, 1024),
    # Landmarks and the dressing of caves and dungeons (Sketchfab, CC-BY; see CREDITS.md).
    "stalagmite": (("sketchfab", "976ebf9b96ea4fdaa83746eed3272513", None), 2.6, 2500, 1024),
    "cave_pillar": (("sketchfab", "736323ad07334c49be26da6f44f0c609", None), 3.6, 2500, 1024),
    "ice_cluster": (("sketchfab", "4d2271f8bf7f400e9a5c8f10812a32de", None), 1.1, 1900, 512),
    "ice_cluster_4": (("sketchfab", "5f4edcd6f22242c197bb58405c6063ac", None), 1.6, 3000, 1024),
    # (remains on the ground: a scanned cow skull rested on its palate, and a whole skeleton laid
    # on its back, its clean ivory dulled to old bone)
    "cow_skull": (("sketchfab", "f653d706fd184c329148f6b23b0183bc", {"turn": (("Y", 90),), "tone": (0.8, 0.75, 0.66)}), 0.22, 4000, 1024),
    "skeleton_remains": (("sketchfab", "b8e05af2837d483190d196928b2bd9dc", {"lay": 90, "floor": 0.9, "tone": (0.82, 0.88, 0.97)}), 0.3, 12000, 1024),
    "amanita": (("sketchfab", "e5964d20519f41afba07e01cf1aa96a4", None), 1.4, 4000, 1024),
    "boletus": (("sketchfab", "d4ce6c6ce6e5449485936f9efb46a97c", None), 1.2, 3000, 1024),
    # (the waypoints' dais: a round platform of carved stone, its rings of runes; about 3.7 m across)
    "waystone_dais": (("sketchfab", "fb327bafd02e4b8d8f58e713e8299866", {"no_glow": True}), 0.21, 9000, 1024),
    "menhir_marz": (("sketchfab", "2b663b9f273b4d3087a52916c4957005", {"objects": ["tmp.o.001_menhir_0"], "drop_grass": True}), 2.6, 3000, 1024),
    "pillar_broken": (("sketchfab", "fa6b7acf284041428b8a0fbe9fd5e762", {"tone": (0.58, 0.56, 0.53)}), 3.0, 3000, 1024),
    # (a scanned tomb with a knight lying on its lid; the low one before was near black)
    "sarcophagus": (("sketchfab", "4f3d8c87a8614490bb616649d14fd27e", {"bake": True}), 0.95, 5000, 1024),
    "wall_torch": (("sketchfab", "77db436da2844cbfb4dde0bb9b396835", None), 0.75, 1800, 512),
    "stone_altar": (("sketchfab", "3d4f2edb18e4424cabb41b60aa160cb5", None), 1.0, 3200, 1024),
    "tower_damaged": (("sketchfab", "f213359c6cbb4c29bf8880764faa0fb8", {"objects": ["Object_2"]}), 7.0, 5000, 1024),
    "tower_ruined": (("sketchfab", "f213359c6cbb4c29bf8880764faa0fb8", {"objects": ["Object_4"]}), 5.0, 4000, 1024),
    "stone_arch": (("sketchfab", "4a9698dc1922414bae070ad6ad9c4591", {"objects": ["lp_Material_0"]}), 4.2, 2000, 1024),
    "door_panel": (("sketchfab", "c31f74412c884fe0b3d92faadaec3356", None), 2.3, 1500, 1024),
    # The ways down and up between areas: a crypt's door, a mine's mouth.
    "crypt_gate": (("sketchfab", "9595297ceeb8487c847e6dba9f875d95", None), 3.4, 7000, 1024),
    "mine_gate": (("sketchfab", "3610d41ccd0e4b8e834ec73cb61a70f6", None), 3.0, 7000, 1024),
    "column_broken_2": (("sketchfab", "962ed874cf9a4db5bc5405584c29b664", {"parent": "round pillar 4 low", "tone": (0.7, 0.68, 0.64)}), 3.2, 1000, 1024),
    "old_boat": (("sketchfab", "a9ce4ca0cac14f448c72bb94ad193437", None), 1.0, 4000, 1024),
    "shipwreck": (("sketchfab", "dc14bf79a89042b097f04ab83102e856", {"objects": ["Cube.002_0", "Cube.006_0"], "drop_sand": True}), 3.6, 4500, 1024),
}
# Kits: pieces cut out of a pack's models, written together into one file (one copy of their
# pictures): name -> (Sketchfab uid, texture size, scale, {piece: (object, crop box or None,
# triangle budget)}). A crop box (x0, x1, y0, y1, z0, z1) is in the pack's own metres, as imported;
# every piece is scaled alike, stood on its own origin (centred across, its foot at 0), its front
# (the pack's -Y) facing +Z in the game, and named as its piece.
# The dungeons' masonry (web/js/render/dungeonwalls.js): a wall block of sculpted stone courses with
# quoined corners, its face cut into three slices of one tile each (full height, and the lowest
# courses for the walls cut down in front of a room); a doorway's jamb of quoins, standing as a
# pilaster; the whole doorway, its arch of voussoirs over the corridors' mouths; a loose block, as
# the capstone on the pilasters; a coarser slice of the courses, laid as the crowns of the walls.
# The broken walls of the landmarks' ruins (web/js/render/terrain.js): a length of drystone wall
# knocked down to a ragged top, whole for runs of three tiles or more, and three short lengths of
# it, cut between its stones (its tall end, its middle, its low end), for one or two; the blocks
# fallen at its foot, strewn beside it.
RUIN = "75833c484d4c42a48f0593f443d16e4e"         # Broken Stone Wall (Dennis)
SEWER = "5a5ae221432444f898336627dc192567"        # Sewer Brick Walls Set 2 (MightyPinecone)
CASTLE = "97fbe997261748ce984e8a7bafae7bed"       # Modular Medieval Wall Set (Andrei.D)
KITS = {
    "ruin_kit": (RUIN, 1024, 1.0, {
        "wall": ("Wall_Broken Wall Wall_0", None, 7000),
        "end_a": ("Wall_Broken Wall Wall_0", (-2.2, -0.75, -1, 1, -1, 3), 2600, {"stones": True}),
        "end_b": ("Wall_Broken Wall Wall_0", (-0.75, 0.6, -1, 1, -1, 3), 2600, {"stones": True}),
        "end_c": ("Wall_Broken Wall Wall_0", (0.6, 2.2, -1, 1, -1, 3), 2600, {"stones": True}),
        "rubble": ("Pieces_Broken Wall Pieces_0", None, 3500),
    }),
    "dungeon_kit": (SEWER, 1024, 1 / 0.92, {
        "wall_a": ("Cube_01", (-1.38, -0.46, -1.7, -1.40, -0.1, 3.1), 900),
        "wall_b": ("Cube_01", (-0.46, 0.46, -1.7, -1.40, -0.1, 3.1), 900),
        "wall_c": ("Cube_01", (0.46, 1.38, -1.7, -1.40, -0.1, 3.1), 900),
        "low_a": ("Cube_01", (-1.38, -0.46, -1.7, -1.40, -0.1, 0.90), 450),
        "low_b": ("Cube_01", (-0.46, 0.46, -1.7, -1.40, -0.1, 0.90), 450),
        "low_c": ("Cube_01", (0.46, 1.38, -1.7, -1.40, -0.1, 0.90), 450),
        "pilaster": ("Arch_Door_01", (-5.2, -4.56, -0.3, 0.3, -0.1, 3.1), 1000),
        "pilaster_low": ("Arch_Door_01", (-5.2, -4.56, -0.3, 0.3, -0.1, 0.90), 400),
        "arch": ("Arch_Door_01", None, 4000),
        "cap": ("Brick_01", None, 120),
        "crown": ("Cube_01", (-0.46, 0.46, -1.7, -1.40, -0.1, 0.90), 160),
    }),
    # The cold and burnt halls (acts 2, 4, 5): the same pieces from a castle's rubble curtain wall,
    # its outer face cut into slices and stood upright (a plinth ledge low, a cornice at the top), a
    # buttress for the pilasters, the gatehouse's pointed arch over the doorways, the buttress's top
    # as the capstone.
    "dungeon_kit_keep": (CASTLE, 1024, 1 / 3.0, {
        "wall_a": ("wall_large001_wall_large_0", (23.7, 26.7, -6.1, -5.0, -0.1, 10.2), 1400, {"plumb": True}),
        "wall_b": ("wall_large001_wall_large_0", (26.7, 29.7, -6.1, -5.0, -0.1, 10.2), 1400, {"plumb": True}),
        "wall_c": ("wall_large001_wall_large_0", (29.7, 32.7, -6.1, -5.0, -0.1, 10.2), 1400, {"plumb": True}),
        "low_a": ("wall_large001_wall_large_0", (23.7, 26.7, -6.1, -5.0, -0.1, 3.0), 500, {"plumb": True}),
        "low_b": ("wall_large001_wall_large_0", (26.7, 29.7, -6.1, -5.0, -0.1, 3.0), 500, {"plumb": True}),
        "low_c": ("wall_large001_wall_large_0", (29.7, 32.7, -6.1, -5.0, -0.1, 3.0), 500, {"plumb": True}),
        "pilaster": ("wall_buttress003_wall_buttress_0", (8.5, 10.7, -17.95, -15.9, -0.1, 8.7), 1200),
        "pilaster_low": ("wall_buttress003_wall_buttress_0", (8.5, 10.7, -17.95, -15.9, -0.1, 3.0), 500),
        "arch": ("small_gate001_gate_0", (-31.0, -25.6, -6.9, -4.4, -0.1, 6.0), 3000),
        "cap": ("wall_buttress003_wall_buttress_0", (8.5, 10.7, -16.9, -16.0, 7.7, 8.7), 200),
        "crown": ("wall_large001_wall_large_0", (26.7, 29.7, -6.1, -5.0, 3.0, 6.0), 300),
        # (the towns' walls: a tile's length of the curtain wall's parapet, its merlons standing
        # along the wall's outer edge)
        "merlon": ("wall_large001_wall_large_0", (26.7, 29.7, -6.1, -4.3, 10.2, 12.5), 700),
    }),
}
# Things in flight (web/js/render/missiles.js), in one file: name -> (Sketchfab uid, the model's long
# axis as imported, length in metres, triangle budget). Each is laid along +X (an arrow's head
# forward), centred on the origin, its pictures shrunk to 256 pixels.
MISSILES = {
    "arrow": ("8a85003c1d604fc5a3b1d298e88a9d2b", "x", 0.95, 1200),     # Arrow (BeerPuls)
    "knife": ("1b310216444145debe023e30e43449f0", "x", 0.5, 800),       # Throwing Knife (Verus3d Assets)
    "axe": ("8d7f22fb1a76409587eaa6d7262ccb33", "z", 0.55, 900),        # Medieval Throwing Axe (Michael Makivic)
    "hammer": ("4f63e20880f9424faea2da13e73d23ba", "z", 0.62, 1000),    # War Hammer (oksana_grym)
    "bone": ("a09c27fc914c4cd8baa338e0e7f33a54", "z", 0.78, 700),       # Old Human Femur (ProfMusanches)
    # (the cluster's largest crystal alone, its point forward)
    "shard": ("5f4edcd6f22242c197bb58405c6063ac", "tip", 0.5, 500),     # Ice crystal (the cave's ice_cluster_4)
}


def largest_piece(obj):
    """Keeps the largest connected piece of a mesh (by faces)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.faces.ensure_lookup_table()
    seen, pieces = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        piece, todo = [], [f]
        seen.add(f.index)
        while todo:
            g = todo.pop()
            piece.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        todo.append(h)
        pieces.append(piece)
    pieces.sort(key=len)
    drop = [g for piece in pieces[:-1] for g in piece]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def missile_kit(name):
    from mathutils import Matrix
    clear()
    made = []
    for piece, (uid, axis, length, budget) in MISSILES.items():
        before = set(bpy.data.objects)
        import_any(("sketchfab", uid, None))
        meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH" and len(o.data.polygons)]
        normalize_materials(meshes)
        bpy.ops.object.select_all(action="DESELECT")
        for o in meshes:
            o.select_set(True)
        with bpy.context.temp_override(selected_editable_objects=meshes, active_object=meshes[0], selected_objects=meshes):
            bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            if len(meshes) > 1:
                bpy.ops.object.join()
        obj = meshes[0]
        for o in [o for o in bpy.data.objects if o not in before and o is not obj]:
            bpy.data.objects.remove(o, do_unlink=True)
        obj.name = piece
        obj.data.name = piece
        if axis == "z":
            obj.data.transform(Matrix.Rotation(math.radians(90), 4, "Y"))
        elif axis == "tip":
            # (one crystal: from its middle to its farthest point is laid along +X)
            largest_piece(obj)
            vs = obj.data.vertices
            mid = sum((v.co for v in vs), Vector()) / len(vs)
            tip = max(vs, key=lambda v: (v.co - mid).length).co - mid
            obj.data.transform(Matrix.Translation(-mid))
            obj.data.transform(tip.normalized().rotation_difference(Vector((1, 0, 0))).to_matrix().to_4x4())
        t = tris(obj)
        if t > budget * 1.15:
            md = obj.modifiers.new("dec", "DECIMATE")
            md.ratio = budget / t
            with bpy.context.temp_override(object=obj, active_object=obj):
                bpy.ops.object.modifier_apply(modifier="dec")
        me = obj.data
        lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in me.vertices) for i in range(3)])
        k = length / max(0.001, hi.x - lo.x)
        for v in me.vertices:
            v.co = (v.co - (lo + hi) / 2) * k
        me.update()
        made.append(obj)
        print("missile", piece, "tris", tris(obj), flush=True)
    shrink_images(256, os.path.join(TMP, name))
    export(os.path.join(OUT, name + ".glb"), made)
    print("kit", name, "exported", flush=True)


# Townsfolk and the camp's guards: only an idle, retargeted where the model has none of its own.
LUCILLE = "940ca0a626404fcd966a309c03ff2ad9"
SOLUS = "566d1224b48e4765acad9593bd9637b8"
ARCHER = "a7556957754d428ea59f23f01c086e1f"
NPC_JOBS = {
    "npc_oldwizard": dict(model="0561d94ddd46405aaea85043dbebbdaa", clips=dict(stance=("idle",)), height=1.8),
    "npc_plague": dict(model="41f7a1dfd6984135b876f334908e3ca4", clips=dict(stance=("Take 001",)), height=1.8),
    "npc_witch": dict(model="2a7672475d514543b618b5a82fd5582b", clips=dict(stance=("Take 001",)), height=1.6),
    # (her crossbow held up at the shoulder: the idle's movement only, added to her own pose; see below)
    "npc_crossbow": dict(model="9b48ece66abf43219f23065e1636f18e", clips=dict(stance=(LUCILLE, "Idle_g")), height=1.72,
                         src_ref={LUCILLE: ("Idle_g", 0.0)}, additive=True, frames=dict(stance=84), tex=512),
}
# Townsfolk sculpted standing, with no skeleton: each is cut down and its picture baked as scenery is,
# then a skeleton is laid through its joints (render_actors.humanrig; the joints read off front and
# side views of the sculpt, in its own metres) and an idle's movement is added to its own pose
# (additive: a hand on the belly, a fist on a staff, stays there). The idle is kept at its own
# length, not pressed into a soldier's 48 frames: a breath at 1.7 times speed reads as panting.
FOLK_SCULPTS = {
    "npc_woman": (("sketchfab", "3b6553e6af11465e97bbd8b4fdfee91c", {"bake": True}), 1.68, 16000, 1024),
    "npc_innkeeper": (("sketchfab", "a8398472667f4b1a816ef2f402915bd7", {"bake": True}), 1.8, 10000, 1024),
    "npc_smith": (("sketchfab", "312d59262c3b4477abf4ef046f7b5706", {"noweld": True}), 1.82, 9000, 1024),
    "npc_villager": (("sketchfab", "1154cacb04ef4057ba379138532bcb51", None), 1.78, 9000, 1024),
}
FOLK_JOINTS = {
    "npc_woman": {
        "pelvis": (0, -0.052, 0.89), "spine": (0, 0.048, 1.042), "chest": (0, 0.052, 1.193),
        "neck": (0, 0.095, 1.378), "head": (0, 0.072, 1.47), "top": (0, 0.08, 1.68),
        "clav.L": (0.042, 0.1, 1.352), "shoulder.L": (0.124, 0.1, 1.336), "elbow.L": (0.146, 0.082, 1.05),
        "wrist.L": (0.171, -0.035, 0.823), "knuckle.L": (0.165, -0.019, 0.739), "hip.L": (0.118, -0.037, 0.84),
        "knee.L": (0.134, -0.058, 0.479), "ankle.L": (0.151, -0.054, 0.084), "ball.L": (0.151, -0.171, 0.02),
        "tiptoe.L": (0.151, -0.255, 0.013), "elbow.R": (-0.175, 0.085, 1.05), "wrist.R": (-0.16, -0.06, 0.98),
        "knuckle.R": (-0.1, -0.12, 0.91),       # (her right hand rests on her belly)
    },
    "npc_innkeeper": {
        "pelvis": (0, 0.01, 0.954), "spine": (0, 0, 1.116), "chest": (0, -0.015, 1.278),
        "neck": (0, 0.031, 1.476), "head": (0, -0.021, 1.575), "top": (0, -0.02, 1.8),
        "clav.L": (0.045, -0.04, 1.449), "shoulder.L": (0.153, -0.057, 1.431), "elbow.L": (0.254, 0.07, 1.125),
        "wrist.L": (0.302, -0.004, 0.882), "knuckle.L": (0.305, -0.014, 0.792), "hip.L": (0.126, 0.01, 0.9),
        "knee.L": (0.182, 0.02, 0.513), "ankle.L": (0.244, 0.024, 0.09), "ball.L": (0.244, -0.102, 0.022),
        "tiptoe.L": (0.244, -0.192, 0.014), "elbow.R": (-0.254, 0.074, 1.125),
        "wrist.R": (-0.309, -0.002, 0.882), "knuckle.R": (-0.307, -0.018, 0.792),
    },
    "npc_smith": {
        "pelvis": (0, 0, 0.965), "spine": (0, 0, 1.128), "chest": (0, 0.015, 1.292),
        "neck": (0, 0.017, 1.492), "head": (0, 0, 1.593), "top": (0, 0.01, 1.82),
        "clav.L": (0.046, 0.047, 1.465), "shoulder.L": (0.169, 0.044, 1.447), "elbow.L": (0.42, -0.059, 1.138),
        "wrist.L": (0.465, -0.137, 0.892), "knuckle.L": (0.465, -0.101, 0.801), "hip.L": (0.12, 0, 0.91),
        "knee.L": (0.134, 0, 0.519), "ankle.L": (0.15, 0.035, 0.091), "ball.L": (0.15, -0.092, 0.022),
        "tiptoe.L": (0.15, -0.183, 0.015), "elbow.R": (-0.475, -0.064, 1.138),
        "wrist.R": (-0.525, -0.135, 0.892), "knuckle.R": (-0.503, -0.127, 0.801),
    },
    "npc_villager": {
        "pelvis": (0, 0.02, 0.943), "spine": (0, 0.05, 1.104), "chest": (0, 0.05, 1.264),
        "neck": (0, 0.011, 1.46), "head": (0, 0.035, 1.558), "top": (0, 0.035, 1.78),
        "clav.L": (0.045, 0.044, 1.433), "shoulder.L": (0.213, 0.062, 1.415), "elbow.L": (0.245, -0.037, 1.123),
        "wrist.L": (0.22, -0.17, 0.878), "knuckle.L": (0.19, -0.22, 0.792), "hip.L": (0.13, 0.02, 0.89),
        "knee.L": (0.148, -0.03, 0.507), "ankle.L": (0.168, -0.061, 0.089), "ball.L": (0.168, -0.186, 0.021),
        "tiptoe.L": (0.168, -0.275, 0.014), "elbow.R": (-0.152, 0.092, 1.086), "wrist.R": (-0.289, 0.102, 1.159),
        "knuckle.R": (-0.34, 0.029, 1.165),     # (his right fist on a staff)
    },
}
FOLK_HOLD = {"npc_villager": {"hand.R": ((-1.0, -0.305), (-1.0, 1.0), (-0.1, 2.0))}}    # (the staff)
for _k, (_src, _h, _tris, _tex) in FOLK_SCULPTS.items():
    # (pictures at 512: a townsman covers a hundred pixels or so of the screen, as a prop does)
    NPC_JOBS[_k] = dict(model=None, sculpt=True, height=_h, tris=_tris, tex=512,
                        rig=dict(pts=FOLK_JOINTS[_k], tris=_tris, hold=FOLK_HOLD.get(_k, {})),
                        clips=dict(stance=(LUCILLE, "Idle_g")), src_ref={LUCILLE: ("Idle_g", 0.0)},
                        additive=True, frames=dict(stance=84))
# The monsters: rigged and animated models from Sketchfab (CC-BY; see CREDITS.md), each with stance,
# run, attack, die and hit clips: their own where they have them, otherwise a person's clips moved
# across skeletons. Several kinds of monster share a model, told apart by colour and size (world.js).
def _own(stance, run, attack, die, hit):
    return dict(stance=(stance,), run=(run,), attack=(attack,), die=(die,), hit=hit if isinstance(hit, tuple) else (hit,))
from render_actors import SOLUS, LUCILLE, CASTER, ARCHER, TROLL, TROLL_JOINTS, WALK  # noqa: E402  (clip sources)
# (each with a walk too, for an idle monster's amble about its ground: Monsters.lua, wanderFrom)
_MELEE = dict(stance=(SOLUS, "anim_idle_shield"), run=(SOLUS, "anim_run_shield"), attack=(LUCILLE, "SwordHeavy_1_g"),
              die=(SOLUS, "anim_back_attacked_fall"), hit=(SOLUS, "anim_hurt_front"), walk=WALK)
_HEAVY = dict(stance=(SOLUS, "anim_idle_heavy_weapon"), run=(SOLUS, "anim_run_heavy_weapon_in_place"),
              attack=(SOLUS, "anim_heavy_weapon_attack"), die=(SOLUS, "anim_front_attacked_fall"), hit=(SOLUS, "anim_hurt_front"),
              walk=(SOLUS, "anim_walk_heavy_weapon_root"))  # (the greatsword held two-handed: in the plain walk it swung like a pendulum)
_BOW = dict(stance=(ARCHER, "Draw Idle"), run=(ARCHER, "Run"), attack=[(ARCHER, "Draw"), (ARCHER, "Fire")],
            die=(ARCHER, "Death"), hit=(SOLUS, "anim_hurt_front"), walk=WALK)
_CAST = dict(stance=(LUCILLE, "Idle_g"), run=(LUCILLE, "Jog_g", 0.0, 0.5), attack=(CASTER, "mixamo.com"),
             die=(LUCILLE, "Death_g"), hit=(LUCILLE, "Stun_Normal_g"), walk=WALK)
_CAST2 = dict(stance=(SOLUS, "anim_idle"), run=(SOLUS, "anim_run_root"), attack=(CASTER, "mixamo.com"),
              die=(SOLUS, "anim_front_attacked_fall"), hit=(SOLUS, "anim_hurt_front"), walk=WALK)
def _ue(pre):
    """Joints of an Unreal-style skeleton whose bones carry a name prefix (pelvis, upperarm_l, calf_l...)."""
    j = {"hips": pre + "pelvis", "neck": pre + "neck_01", "head": pre + "head"}
    for s in ("l", "r"):
        S = s.upper()
        j.update({"shoulder." + S: pre + "clavicle_" + s, "arm." + S: pre + "upperarm_" + s, "forearm." + S: pre + "lowerarm_" + s,
                  "hand." + S: pre + "hand_" + s, "thigh." + S: pre + "thigh_" + s, "shin." + S: pre + "calf_" + s,
                  "foot." + S: pre + "foot_" + s, "toe." + S: pre + "ball_" + s})
    return j
ZOMBIE_CLIPS = "73ef58af341e46afba1da53366ed79cf"     # (the first zombie: its clips, and its joints)
ZOMBIE_JOINTS = {"hips": "Base HumanPelvis", "neck": "Base HumanNeck", "head": "Base HumanHead",
                 "spine": ["Base HumanSpine1", "Base HumanSpine2", "Base HumanRibcage"],
                 "thigh.R": "Base HumanRThigh", "shin.R": "Base HumanRCalf", "foot.R": "Base HumanRFoot", "toe.R": "Base HumanRDigit11",
                 "thigh.L": "Base HumanLLegThigh", "shin.L": "Base HumanLLegCalf", "foot.L": "Base HumanLLegFoot", "toe.L": "Base HumanLLegDigit11",
                 **{k + "." + s: "Base Human" + s + "Arm" + v for s in ("L", "R") for k, v in (
                     ("shoulder", "Collarbone"), ("arm", "Upperarm"), ("forearm", "Forearm"), ("hand", "Palm"))}}
MONSTER_JOBS = {
    # (a rotting corpse; it moves as the plainer zombie it replaced did, whose clips are made for it:
    # its lurching run, not its shuffle, whose short steps slid over the ground at a drowned
    # thrall's pace. Its normal maps kept: without them its ribs and sinews were lost in the
    # lantern's light, and the first monsters met stood as smooth grey mannequins)
    "mon_zombie": dict(model="131688807ad444609ed9b2ed572dc4aa", height=1.8, tone=(0.6, 0.58, 0.55), normalize=True,
                       clips=dict(stance=(ZOMBIE_CLIPS, "Idle"), run=(ZOMBIE_CLIPS, "Run_InPlace"), attack=(ZOMBIE_CLIPS, "Attack"),
                                  die=(ZOMBIE_CLIPS, "FallingBack"), hit=(ZOMBIE_CLIPS, "FallingBack", 0.0, 0.18),
                                  walk=(ZOMBIE_CLIPS, "Walk_InPlace")),
                       joints={"hips": "root.x", "neck": "neck.x", "head": "head.x",
                               "spine": ["spine_01.x", "spine_02.x", "spine_03.x", "spine_04.x", "spine_05.x", "c_subneck_1.x"],
                               **{k + "." + s.upper(): v + "." + s for s in ("l", "r") for k, v in (
                                   ("shoulder", "shoulder"), ("arm", "arm_stretch"), ("forearm", "forearm_stretch"), ("hand", "hand"),
                                   ("thigh", "thigh_stretch"), ("shin", "leg_stretch"), ("foot", "foot"), ("toe", "toes_01"))}},
                       src_joints={ZOMBIE_CLIPS: ZOMBIE_JOINTS}),
    # (the drowned captain: a sea captain in his long coat and tricorn, a knight's stride (the
    # drowned's shuffle slid at his pace, and their run over-ran it at his size) and a swordsman's
    # blow, his hook in his hand; a 3ds Max CAT skeleton, its joints named here: two of
    # its bones share a name once Sketchfab's numbers are cut, so the full names are given; its one
    # material came blended, which in the browser drew the shirt over the coat: made solid. Its first
    # spine bone starts where the pelvis does, which left the pelvis no up to be turned by, and the
    # coat's skirt, hung on it, swung out like a wing: that bone is left to follow the pelvis)
    "mon_captain": dict(model="bae2223031094f629ad86242e26a37e6", height=1.9, drop=("Icosphere",), normalize=True,
                        clips=dict(stance=(ZOMBIE_CLIPS, "Idle"), run=(SOLUS, "anim_walk_in_place"), attack=(LUCILLE, "SwordHeavy_1_g"),
                                   die=(ZOMBIE_CLIPS, "FallingBack"), hit=(ZOMBIE_CLIPS, "FallingBack", 0.0, 0.18)),
                        joints={"hips": "CATRigHub001_00", "neck": "CATRigSpine1_056", "head": "CATRigHub003_058",
                                "spine": ["CATRigSpine2_016", "CATRigHub002_017"],
                                **{k + "." + s: v for s, d in (("L", dict(shoulder="CATRigLArmCollarbone_018", arm="CATRigLArm1_019",
                                                                         forearm="CATRigLArm2_020", hand="CATRigLArmPalm_021",
                                                                         thigh="CATRigLLeg1_01", shin="CATRigLLeg2_02",
                                                                         foot="CATRigLLegAnkle_03", toe="CATRigLLegDigit11_07")),
                                                               ("R", dict(shoulder="CATRigRArmCollarbone_037", arm="CATRigRArm1_038",
                                                                         forearm="CATRigRArm2_039", hand="CATRigRArmPalm_040",
                                                                         thigh="CATRigRLeg1_08", shin="CATRigRLeg2_09",
                                                                         foot="CATRigRLegAnkle_010", toe="CATRigRLegDigit11_011")))
                                   for k, v in d.items()}},
                        src_joints={ZOMBIE_CLIPS: ZOMBIE_JOINTS},
                        hold=dict(model="b883b0b1190f4c5f9617ae20d3d3fad9", object="Object_39", length=0.75, flip=True)),
    "mon_ghoul": dict(model="9fb509d207d744babeb5d87a486f7de1", height=1.75,
                      clips=dict(_own("idle", "Run", "attack_1", "death_1", "hit_1"), walk=("walk",))),
    "mon_skeleton": dict(model="f07677875193492592aa45a6f5b61836", height=1.8, clips=_MELEE, tris=9000, join=True, drop=("Icosphere",),
                         hold=dict(model="24c257d9f3ed4a1db7b757b86adf5f8e", crop=(-0.03, 0.03, -0.1, 0.1, -1, 1), length=0.9)),
    "mon_mummy": dict(model="250d1e5c12ae413884813bb25860ef9d", height=1.85, clips=_MELEE),
    "mon_crab": dict(model="881ccf6cf2854014808058025e713e70", height=0.9,
                     clips=_own("idle", "walkRight", "ClawAttackLeft", "death", ("idle", 0.0, 0.12))),
    "mon_scorpion": dict(model="651c17e0a3784c0386790e5b7c565f1a", height=0.9,
                         clips=_own("idle", "walkForward", "stingerAttack", "death", ("idle", 0.0, 0.12))),
    "mon_scorpion2": dict(model="4c0fd62d33ab4d2592ee0a1d985a480d", height=0.75,
                          clips=_own("Idle", "Walk", "Area Attack", "Death", "Defend")),
    "mon_spider": dict(model="af87017501fc44e39a33c220f2435100", height=0.9,
                       clips=dict(_own("idle", "run", "attack", "die", ("idle", 0.0, 0.12)), walk=("walk",))),
    "mon_archer": dict(model="b2e39de76b834d978adee5716aec814d", height=1.8, clips=_BOW,
                       # (its feet hang from IK handles at the root: hung from the shins, they run)
                       reparent={"Foot.R_89": "Knee.R_23", "Foot.L_92": "Knee.L_15"},
                       drop=("Object_10", "Object_12", "Object_14", "Object_16", "Object_4", "Object_6", "Object_8")),
    # (the hexer runs as the caller does: the jog's short quick steps pattered at its pace)
    "mon_caster": dict(model="850e1fc0ac024525867b890b6a49b863", height=1.85, clips=dict(_CAST, run=_CAST2["run"]), joints=_ue("Kharon:")),
    "mon_caster2": dict(model="10f3f71732b444649971826fe526a340", height=1.8, clips=_CAST2, joints=_ue("Skorn:")),
    "mon_blob": dict(model="6357bbc094d54cf5ba150ef2951b3750", height=1.1,
                     clips=dict(stance=("ArmatureAction", 0.0, 0.5), run=("ArmatureAction",), attack=("ArmatureAction", 0.5, 1.0),
                                die=("ArmatureAction", 0.0, 0.3), hit=("ArmatureAction", 0.0, 0.15))),
    "mon_troll": dict(model="bceb1cb47186457c8571a23e6aff1b8e", height=2.3,
                      clips=_own("idle", "walk", "attack1", "death", "take_damage")),
    "mon_hound": dict(model="2b661389de024343b17cab26e75c108f", height=1.1,
                      clips=dict(_own("idle01", "run_fast", "attack01", "death_1_1", "hit01"), walk=("walk_7",))),
    # (a hulking, long-armed brute in shackles; it lumbers and pounds as the cave troll does)
    "mon_minotaur": dict(model="df87cbf6beff47439f6ca24aca651caf", height=2.5, tris=36000, tex=512, normalize=True, src_joints={TROLL: TROLL_JOINTS},
                         clips=dict(stance=(TROLL, "idle"), run=(TROLL, "walk"), attack=(TROLL, "attack1"),
                                    die=(TROLL, "death"), hit=(TROLL, "take_damage"))),
    "mon_warlord": dict(model="ad34cf21d5a94d2594784b65c9c79985", height=2.5, clips=_HEAVY),
    # (a knight of the dead sun's legion in plate, his greatsword taken from beside him into his hand)
    "mon_legion": dict(model="0a795ae613f2496e955974ca37bf1e94", height=2.0, clips=_HEAVY, drop=("Icosphere", "Object_7"),
                       hold=dict(model="0a795ae613f2496e955974ca37bf1e94", object="Object_7", length=1.6)),
    "mon_revenant": dict(model="a781a2803d8e4da9af2a1a1c95077399", height=2.5, clips=_CAST2),
}
# The hirelings: men and women of the camps (the gate guards, the captains' soldiers, a hedge
# wizard), each with a fighter's clips; a hireling drawn as one of the heroes stood beside a hero of
# that class as a twin.
MERC_JOBS = {
    # (a nomad marksman in black rags and goggles, rigged by his maker; his rifle left out and the
    # Stalker's horn bow put in his fist. The crossbow lady before him was a posed statue, her skin
    # bound to no bone)
    # (he keeps up with the hero, five metres a second: on the bow run, a jog, his legs churned at
    # five steps a second; the great-weapon run strides as the heroes' does)
    "merc_archer": dict(model="aa3d08c56cc84d308e36920d3bcbe122", height=1.78, clips=dict(_BOW, run=_HEAVY["run"]),
                        drop=("Icosphere", "Object_31", "Object_35", "Object_37", "Object_83"),
                        hold=dict(model="596e833e014a4723994664bd5432d80d", bow=True, length=1.3, hand="hand.L", tris=4000)),
    # (his sword and shield stood beside him and his cloak hung stiff from no bone: the sword and
    # shield are put in his hands, the cloak left off; the surcoat is part of his skin)
    "merc_guard": dict(model="e57edad1bb8e4dbd8573f85695ceecde", height=1.85, clips=_MELEE,
                       drop=("Cylinder", "Object001", "Object003", "Object004"),
                       hold=dict(model="e57edad1bb8e4dbd8573f85695ceecde", object="Object004_templar_0", length=1.05),
                       shield=dict(model="e57edad1bb8e4dbd8573f85695ceecde", object="Object001_templar_0", height=0.78, square=True)),
    "merc_mystic": dict(model="0561d94ddd46405aaea85043dbebbdaa", height=1.8,
                        clips=_own("idle", "run", "attack", "death", ("idle", 0.0, 0.12))),
}
ACTORS = list(MONSTER_JOBS) + list(NPC_JOBS) + list(MERC_JOBS) + ["hero_vanguard", "hero_oath", "hero_ember", "hero_grave", "hero_stalker", "hero_wild", "hero_night",
          "pet_wolf", "pet_bear", "pet_boar", "pet_tiger", "pet_eagle", "pet_gorilla"]


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def shrink_images(size, tmp):
    os.makedirs(tmp, exist_ok=True)
    for i, img in enumerate(list(bpy.data.images)):
        if img.size[0] == 0:
            continue
        w, h = img.size
        if max(w, h) > size:
            k = size / max(w, h)
            img.scale(max(4, int(w * k)), max(4, int(h * k)))
        # Re-encoded as JPEG unless it carries transparency (leaves, cut-outs).
        px = img.pixels[:] if img.channels == 4 else ()
        alpha = any(px[j] < 0.99 for j in range(3, len(px), 4 * 97))
        ext = "png" if alpha else "jpg"
        path = os.path.join(tmp, "img%03d.%s" % (i, ext))
        img.filepath_raw = path
        img.file_format = "PNG" if alpha else "JPEG"
        img.save()
        img.source = "FILE"
        if img.packed_file:
            # (a picture packed in by a .gltf import would go out as packed, whole size)
            img.unpack(method="REMOVE")
            img.filepath_raw = path
            img.reload()


def place_uvs(objs, mat, tnode):
    """Writes the placing of a picture node (a Mapping node, a UV Map node) into the UVs of the
    faces wearing mat, on the layer the exporter takes (active for rendering)."""
    vin = tnode.inputs["Vector"]
    if not vin.is_linked:
        return
    node = vin.links[0].from_node
    mp, uvname = None, None
    if node.type == "MAPPING":
        mp = node
        if node.inputs["Vector"].is_linked and node.inputs["Vector"].links[0].from_node.type == "UVMAP":
            uvname = node.inputs["Vector"].links[0].from_node.uv_map
    elif node.type == "UVMAP":
        uvname = node.uv_map
    if mp is not None:
        loc = mp.inputs["Location"].default_value
        rot = mp.inputs["Rotation"].default_value[2]
        scl = mp.inputs["Scale"].default_value
        c, s = math.cos(rot), math.sin(rot)
    done = set()
    for o in objs:
        if o.type != "MESH" or o.data.name in done:
            continue
        me = o.data
        idx = [i for i, sl in enumerate(o.material_slots) if sl.material is mat]
        if not idx or not me.uv_layers:
            continue
        done.add(me.name)
        dst = next((u for u in me.uv_layers if u.active_render), me.uv_layers[0])
        src = me.uv_layers.get(uvname) if uvname else dst
        src = src or dst
        if mp is None and src is dst:
            continue
        sd, dd = src.data, dst.data
        for p in me.polygons:
            if p.material_index not in idx:
                continue
            for li in p.loop_indices:
                x, y = sd[li].uv
                if mp is not None:
                    x, y = x * scl[0], y * scl[1]
                    x, y = c * x - s * y + loc[0], s * x + c * y + loc[1]
                dd[li].uv = (x, y)
    print("placed uvs for", mat.name, "mapping" if mp else "", uvname or "", flush=True)


def normalize_materials(objs):
    """Rebuilds each material as a plain Principled BSDF from its pictures (diffuse, normal), so the
    glTF exporter writes them: some packs come in older forms (specular-glossiness) whose textures
    it would leave out. Pictures with transparency (leaves) are cut out (alpha clip)."""
    seen = set()
    for o in objs:
        if o.type != "MESH":
            continue
        for slot in o.material_slots:
            m = slot.material
            if not m or m.name in seen or not m.use_nodes:
                continue
            seen.add(m.name)
            imgs = [n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image]
            if not imgs:
                continue
            def is_normal(img):
                return any(k in img.name.lower() for k in ("normal", "nrm", "_nor", "bump"))
            def is_rough(img):
                return any(k in img.name.lower() for k in ("rough", "gloss", "spec", "metal", "ao", "occlusion", "height", "disp"))
            # The pictures wired to the surface's colour and glow, where the material says so.
            def source(name):
                for n in m.node_tree.nodes:
                    if n.type == "BSDF_PRINCIPLED" and name in n.inputs and n.inputs[name].is_linked:
                        node = n.inputs[name].links[0].from_node
                        for _ in range(3):
                            if node.type == "TEX_IMAGE":
                                return node.image
                            ins = [i for i in node.inputs if i.is_linked]
                            if not ins:
                                break
                            node = ins[0].links[0].from_node
                return None
            glow = source("Emission Color")
            diffuse = source("Base Color") or next((i for i in imgs if not is_normal(i) and not is_rough(i) and i is not glow), None)
            # (the picture wired into a normal-map node, where the pictures' names do not say)
            def normal_source():
                for n in m.node_tree.nodes:
                    if n.type == "NORMAL_MAP" and n.inputs["Color"].is_linked:
                        node = n.inputs["Color"].links[0].from_node
                        if node.type == "TEX_IMAGE" and node.image:
                            return node.image
                return None
            normal = normal_source() or next((i for i in imgs if is_normal(i)), None)
            if not diffuse:
                continue
            has_alpha = False
            try:
                px = diffuse.pixels[:] if diffuse.channels == 4 else ()
                has_alpha = any(px[j] < 0.5 for j in range(3, len(px), 4 * 61))
            except Exception:
                pass
            nt = m.node_tree
            # (a picture placed through a texture transform, as glTF's KHR_texture_transform comes
            # in, or through another UV layer: the placing is written into the UVs it goes on with)
            tnode = next((n for n in nt.nodes if n.type == "TEX_IMAGE" and n.image is diffuse), None)
            if tnode is not None:
                place_uvs(objs, m, tnode)
            nt.nodes.clear()
            out = nt.nodes.new("ShaderNodeOutputMaterial")
            bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
            bsdf.inputs["Roughness"].default_value = 0.85
            nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = diffuse
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
            if has_alpha:
                nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
                m.blend_method = "CLIP"
                m.alpha_threshold = 0.5
            else:
                m.blend_method = "OPAQUE"
            if glow and glow is not diffuse:
                tg = nt.nodes.new("ShaderNodeTexImage")
                tg.image = glow
                nt.links.new(tg.outputs["Color"], bsdf.inputs["Emission Color"])
                bsdf.inputs["Emission Strength"].default_value = 1.0
            if normal:
                nt2 = nt.nodes.new("ShaderNodeTexImage")
                nt2.image = normal
                normal.colorspace_settings.name = "Non-Color"
                nm = nt.nodes.new("ShaderNodeNormalMap")
                nt.links.new(nt2.outputs["Color"], nm.inputs["Color"])
                nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def export(path, objects, animations=False):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_image_format="AUTO", export_animations=animations,
                              export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=1,
                              export_skins=animations, export_morph=False, export_lights=False, export_cameras=False)


def import_any(src):
    before = set(bpy.data.objects)
    if isinstance(src, tuple):
        kind, uid, index = src
        d = os.path.join(PACKS, "polyhaven" if kind == "polyhaven" else "sketchfab", uid)
        files = [os.path.join(d, f) for f in os.listdir(d) if f.endswith(".glb")]
        if not files:
            files = [os.path.join(dp, f) for dp, _, fs in os.walk(d) for f in fs if f.endswith(".gltf")]
        bpy.ops.import_scene.gltf(filepath=files[0])
    else:
        d = os.path.join(PACKS, "polyhaven", src)
        files = [f for f in os.listdir(d) if f.endswith(".gltf")]
        bpy.ops.import_scene.gltf(filepath=os.path.join(d, files[0]))
    objs = [o for o in bpy.data.objects if o not in before]
    for o in list(objs):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o, do_unlink=True)
            objs.remove(o)
    return objs


def scenery(name, spec):
    src, height, budget, tex = spec
    clear()
    objs = import_any(src)
    meshes = [o for o in objs if o.type == "MESH" and len(o.data.polygons)]
    sel = src[2] if isinstance(src, tuple) else None
    if sel and any(key in sel for key in ("parent", "parents", "under", "without", "objects")):
        # One piece of a pack: by its parent's name, or by object names.
        if "parent" in sel:
            keep = [o for o in meshes if o.parent is not None and o.parent.name == sel["parent"]]
        elif "parents" in sel:
            keep = [o for o in meshes if o.parent is not None and o.parent.name in sel["parents"]]
        elif "under" in sel or "without" in sel:
            # (one building of a scene by the groups it is made of; or the scene less some of them:
            # the ground plate it was modelled on)
            def line(o):
                while o is not None:
                    yield o.name
                    o = o.parent
            keep = [o for o in meshes if ("under" not in sel or any(n in sel["under"] for n in line(o)))
                    and not any(n in sel.get("without", ()) for n in line(o))]
        else:
            keep = [o for o in meshes if o.name in sel["objects"]]
        for o in meshes:
            if o not in keep:
                bpy.data.objects.remove(o, do_unlink=True)
        meshes = keep
    elif isinstance(src, tuple) and len(meshes) > 1 and False:
        # A pack: keep the biggest piece (one tree of a set, one statue of a collection), with its
        # siblings sharing its parent when they are parts of it.
        def size(o):
            lo, hi = bounds([o])
            return (hi - lo).length
        big = max(meshes, key=size)
        keep = [o for o in meshes if o is big or (o.parent is not None and o.parent == big.parent and size(o) > size(big) * 0.6
                                                  and (o.matrix_world.translation - big.matrix_world.translation).length < 0.5)]
        for o in meshes:
            if o not in keep:
                bpy.data.objects.remove(o, do_unlink=True)
        meshes = keep
    if isinstance(src, tuple):
        normalize_materials(meshes)
    for o in meshes:
        if o.data.shape_keys:
            with bpy.context.temp_override(object=o, active_object=o):
                o.shape_key_clear()
    # Flatten into world space and join.
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    with bpy.context.temp_override(selected_editable_objects=meshes, active_object=meshes[0], selected_objects=meshes):
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if len(meshes) > 1:
            bpy.ops.object.join()
    obj = meshes[0]
    for o in list(bpy.data.objects):
        if o is not obj:
            bpy.data.objects.remove(o, do_unlink=True)
    if sel and sel.get("lay"):
        # (a figure modelled standing, laid down on its back: a skeleton as the remains on the ground)
        from mathutils import Matrix
        obj.data.transform(Matrix.Rotation(math.radians(sel["lay"]), 4, "X"))
        obj.data.update()
    if sel and sel.get("turn"):
        # (a scan saved standing on end: turned about the given axes, in order, to rest as it would)
        from mathutils import Matrix
        for ax, deg in sel["turn"]:
            obj.data.transform(Matrix.Rotation(math.radians(deg), 4, ax))
        obj.data.update()
    if sel and sel.get("upright"):
        # (a pole modelled leaning, as a thing held in the hand: stood on end along its longest
        # line, the end that spreads wider (a torch's cage) up)
        vs = [v.co.copy() for v in obj.data.vertices]
        c = sum(vs, Vector()) / len(vs)
        cov = [[sum((v - c)[i] * (v - c)[j] for v in vs) for j in range(3)] for i in range(3)]
        ax = Vector((0.3, 0.5, 0.8))
        for _ in range(60):
            ax = Vector([sum(cov[i][j] * ax[j] for j in range(3)) for i in range(3)]).normalized()
        obj.data.transform(ax.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4())
        vs = [v.co for v in obj.data.vertices]
        c = sum(vs, Vector()) / len(vs)
        def spread(top):
            return max(((v.x - c.x) ** 2 + (v.y - c.y) ** 2) for v in vs if (v.z > c.z) == top)
        if spread(False) > spread(True):
            from mathutils import Matrix
            obj.data.transform(Matrix.Rotation(math.pi, 4, "X"))
        obj.data.update()
    if sel and sel.get("colour"):
        # (a sculpt with no picture, only a flat glossy colour: given a matte one)
        for m in obj.data.materials:
            b = m and m.use_nodes and next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if b:
                b.inputs["Base Color"].default_value = (*sel["colour"], 1.0)
                b.inputs["Roughness"].default_value = 0.85
                b.inputs["Metallic"].default_value = 0.0
    if sel and sel.get("no_glow"):
        # (an emission picture that is black throughout: a download for nothing)
        for m in obj.data.materials:
            if m and m.use_nodes:
                for lk in list(m.node_tree.links):
                    if lk.to_socket.name in ("Emission Color", "Emission"):
                        sock = lk.to_socket
                        m.node_tree.links.remove(lk)
                        sock.default_value = (0, 0, 0, 1)
    if sel and sel.get("floor"):
        # (a picture whose scraps lie in dark gaps: far off, its smaller copies blend the dark in and
        # thin bones go speckled; nothing is let fall below the given share of its mean)
        floor_base_colour([obj], sel["floor"])
    if sel and sel.get("tone"):
        # (a colour factor for a sculpt painted too pale or too clean: bones as white as plaster)
        tone_base_colour([obj], sel["tone"])
    if sel and sel.get("drop_sand"):
        # A ground plate the model was made standing on (sand under a wreck): faces whose picture is
        # sand-coloured go.
        import bmesh
        img = next((n.image for m in obj.data.materials if m and m.use_nodes for n in m.node_tree.nodes
                    if n.type == "TEX_IMAGE" and n.image), None)
        if img:
            W, H = img.size
            px = img.pixels[:]
            ch = img.channels
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            uvl = bm.loops.layers.uv.active
            gone = []
            def sand(u, v):
                x, y = int((u % 1) * (W - 1)), int((v % 1) * (H - 1))
                k = (y * W + x) * ch
                r, g, b = px[k], px[k + 1], px[k + 2]
                return r > 0.4 and g > 0.2 and b < 0.35 and r > g * 1.08 and g > b * 1.2
            for f in bm.faces:
                pts = [(l[uvl].uv.x, l[uvl].uv.y) for l in f.loops]
                pts.append((sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)))
                if sum(1 for p in pts if sand(*p)) * 2 >= len(pts):
                    gone.append(f)
            bmesh.ops.delete(bm, geom=gone, context="FACES")
            bm.to_mesh(obj.data)
            bm.free()
            print("dropped sand faces", len(gone), flush=True)
    if sel and sel.get("drop_grass"):
        # A scanned stone keeps the patch of turf it was scanned on, and stray specks about it: the
        # green faces about its foot go, and every loose piece but the largest.
        import bmesh
        img = next((n.image for m in obj.data.materials if m and m.use_nodes for n in m.node_tree.nodes
                    if n.type == "TEX_IMAGE" and n.image), None)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        zs = [v.co.z for v in bm.verts]
        z0, z1 = min(zs), max(zs)
        gone = []
        if img:
            W, H = img.size
            px = img.pixels[:]
            ch = img.channels
            uvl = bm.loops.layers.uv.active
            def green(u, v):
                x, y = int((u % 1) * (W - 1)), int((v % 1) * (H - 1))
                k = (y * W + x) * ch
                r, g, b = px[k], px[k + 1], px[k + 2]
                # green turf, or dry yellow grass (the stone itself is grey)
                return (g > r * 1.04 and g > b * 1.15) or (r > b * 1.3 and g > b * 1.3)
            for f in bm.faces:
                if f.calc_center_median().z > z0 + (z1 - z0) * 0.15:
                    continue
                pts = [(l[uvl].uv.x, l[uvl].uv.y) for l in f.loops]
                pts.append((sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)))
                if sum(1 for p in pts if green(*p)) * 2 >= len(pts):
                    gone.append(f)
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        # Pieces of a few faces (specks the scan caught about the stone) go; the stone's own
        # pieces, however many, stay. (Welded first: the scan comes cut along its picture's seams
        # into scraps, which counted as specks left the standing stone full of holes.)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002 * max(obj.dimensions))
        bm.faces.ensure_lookup_table()
        seen, drop = set(), []
        for f in bm.faces:
            if f.index in seen:
                continue
            part, stack = [], [f]
            seen.add(f.index)
            while stack:
                g = stack.pop()
                part.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h.index not in seen:
                            seen.add(h.index)
                            stack.append(h)
            if len(part) < 60:
                drop.extend(part)
        bmesh.ops.delete(bm, geom=drop, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(obj.data)
        bm.free()
        print("dropped turf faces", len(gone), "specks", len(drop), flush=True)
    # (a model whose picture is cut into thousands of scraps, a generated or scanned one, smears
    # under decimation: its picture is baked afresh onto the cut-down mesh from a full copy)
    hi = None
    if sel and sel.get("bake"):
        hi = obj.copy()
        hi.data = obj.data.copy()
        obj.users_collection[0].objects.link(hi)
    t = tris(obj)
    # (a scan cut into chunks keeps their seams through one pass: it takes a few, welded first)
    if t > budget * 4 and not (sel and sel.get("noweld")):
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002 * max(obj.dimensions))
        bm.to_mesh(obj.data)
        bm.free()
        t = tris(obj)
    for _ in range(4):
        if t <= budget * 1.15:
            break
        md = obj.modifiers.new("dec", "DECIMATE")
        md.ratio = budget / t
        with bpy.context.temp_override(object=obj, active_object=obj):
            bpy.ops.object.modifier_apply(modifier="dec")
        t = tris(obj)
    if hi is not None:
        bake_onto(obj, hi, tex)
        bpy.data.objects.remove(hi, do_unlink=True)
    lo, hi = bounds([obj])
    k = height / max(0.01, hi.z - lo.z)
    centre = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for v in obj.data.vertices:
        v.co = (v.co - centre) * k
    obj.data.update()
    shrink_images(tex, os.path.join(TMP, name))
    export(os.path.join(OUT, name + ".glb"), [obj])
    print("scenery", name, "tris", tris(obj), flush=True)


def bake_onto(lo, hi, size):
    """Gives lo fresh UVs and a picture of hi's colours, baked across from hi (lo being hi cut down)."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 4
    # (with no device to denoise on, a denoised bake comes out black)
    sc.cycles.use_denoising = False
    me = lo.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    # (rays go in from a shell pushed out along the normals: they must all face out)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(lo.name + "_baked", size, size)
    mat = bpy.data.materials.new(lo.name + "_baked")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.85
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    nt.nodes.active = tn
    me.materials.clear()
    me.materials.append(mat)
    hi.select_set(True)
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    reach = 0.03 * max(lo.dimensions)
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                        cage_extrusion=reach, max_ray_distance=0.0, margin=6)
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    img.pack()
    print("baked colours onto", lo.name, flush=True)


def cut(bm, crop, pad):
    """Keeps the part of a bmesh inside a box (x0, x1, y0, y1, z0, z1), grown by pad on every side
    but the floor."""
    import bmesh
    x0, x1, y0, y1, z0, z1 = crop
    for co, no in (((x0 - pad, 0, 0), (-1, 0, 0)), ((x1 + pad, 0, 0), (1, 0, 0)), ((0, y0 - pad, 0), (0, -1, 0)),
                   ((0, y1 + pad, 0), (0, 1, 0)), ((0, 0, z0), (0, 0, -1)), ((0, 0, z1 + pad), (0, 0, 1))):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no,
                               clear_outer=True)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")


def keep_stones(bm, crop):
    """Keeps the stones of a bmesh (its pieces, once the copies of vertices along its UV seams are
    welded) whose middles lie inside a box (x0, x1, y0, y1, z0, z1)."""
    import bmesh
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    x0, x1, y0, y1, z0, z1 = crop
    bm.faces.ensure_lookup_table()
    seen, drop = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stone, todo = [], [f]
        seen.add(f.index)
        while todo:
            g = todo.pop()
            stone.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        todo.append(h)
        vs = {v for g in stone for v in g.verts}
        c = sum((v.co for v in vs), Vector()) / len(vs)
        if not (x0 <= c.x <= x1 and y0 <= c.y <= y1 and z0 <= c.z <= z1):
            drop += stone
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")


def plumb(bm, step=0.25):
    """Stands a battered face upright: every height's median depth is moved onto the depth of the
    face's upper part, keeping the stones' relief (a curtain wall leans back from a flared foot, which
    would sink the face of a slice behind the block it dresses)."""
    bins = {}
    for v in bm.verts:
        bins.setdefault(int(math.floor(v.co.z / step)), []).append(v.co.y)
    med = {k: sorted(ys)[len(ys) // 2] for k, ys in bins.items() if len(ys) >= 8}
    keys = sorted(med)
    top = keys[len(keys) // 2:]
    ref = sorted(med[k] for k in top)[len(top) // 2]

    def depth(z):
        # (between the bins' middles, so that the face bends without steps)
        t = z / step - 0.5
        k0 = int(math.floor(t))
        a = med.get(k0, med.get(k0 + 1, ref))
        b = med.get(k0 + 1, a)
        f = t - k0
        return a * (1 - f) + b * f
    for v in bm.verts:
        v.co.y += ref - depth(v.co.z)


def kit(name, spec):
    """The pieces of a kit (see KITS), cut, decimated and set on their origins, in one file."""
    import bmesh
    uid, tex, k, pieces = spec
    clear()
    objs = import_any(("sketchfab", uid, None))
    normalize_materials([o for o in objs if o.type == "MESH"])
    made = []
    for piece, (src, crop, budget, *opts) in pieces.items():
        top = bpy.data.objects[src]
        parts = [o for o in [top] + list(top.children_recursive) if o.type == "MESH" and len(o.data.polygons)]
        # A copy of the source's meshes, in world space, as one mesh.
        bm = bmesh.new()
        for o in parts:
            me = o.data.copy()
            me.transform(o.matrix_world)
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
        # (cut a little wide, thinned, then cut again to the box: thinning moves the vertices
        # along the cut, which would leave spikes along the slices' edges; a wall of loose stones
        # is cut between its stones instead, each kept whole where its middle lies in the box)
        whole = bool(opts and opts[0].get("stones"))
        if crop and whole:
            keep_stones(bm, crop)
        elif crop:
            cut(bm, crop, 0.04)
        if opts and opts[0].get("plumb"):
            plumb(bm)
        me = bpy.data.meshes.new(piece)
        bm.to_mesh(me)
        bm.free()
        for m in parts[0].data.materials:
            me.materials.append(m)
        # (the copies keep their material slots in the order of the first part's; the kit's pieces
        # come from single-material models)
        obj = bpy.data.objects.new(piece, me)
        bpy.context.scene.collection.objects.link(obj)
        t = tris(obj)
        if t > budget:
            md = obj.modifiers.new("dec", "DECIMATE")
            md.ratio = budget / t
            with bpy.context.temp_override(object=obj, active_object=obj):
                bpy.ops.object.modifier_apply(modifier="dec")
        me = obj.data
        if crop and not whole:
            bm = bmesh.new()
            bm.from_mesh(me)
            cut(bm, crop, 0)
            bm.to_mesh(me)
            bm.free()
            me.update()
        # (from the vertices: an object's bounds wait for the scene's next update)
        lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in me.vertices) for i in range(3)])
        centre = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
        for v in me.vertices:
            v.co = (v.co - centre) * k
        me.update()
        made.append(obj)
        print("kit piece", piece, "tris", tris(obj), "size", tuple(round(v * k, 3) for v in (hi - lo)), flush=True)
    for o in list(bpy.data.objects):
        if o not in made:
            bpy.data.objects.remove(o, do_unlink=True)
    shrink_images(tex, os.path.join(TMP, name))
    export(os.path.join(OUT, name + ".glb"), made)
    print("kit", name, "exported", flush=True)


def bounds(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    return lo, hi


# ------------------------------------------------------------------------ heroes and companions
CLIP_FRAMES = {"stance": 48, "run": 24, "attack": 24, "die": 30, "hit": 10, "walk": 32, "block": 12}


def mats_nodes_using(img):
    return [n for m in bpy.data.materials if m.use_nodes for n in m.node_tree.nodes
            if n.type == "TEX_IMAGE" and n.image == img]


def base_colour_images(meshes):
    """The pictures that give the meshes their colour (not their normal or roughness maps)."""
    out = []
    for m in meshes:
        for slot in m.material_slots:
            mat = slot.material
            if not (mat and mat.use_nodes):
                continue
            for n in mat.node_tree.nodes:
                if n.type != "BSDF_PRINCIPLED":
                    continue
                stack = [l.from_node for l in n.inputs["Base Color"].links]
                while stack:
                    src = stack.pop()
                    if src.type == "TEX_IMAGE" and src.image:
                        if src.image not in out:
                            out.append(src.image)
                    else:
                        stack.extend(l.from_node for inp in src.inputs for l in inp.links)
    return out


def floor_base_colour(meshes, f):
    """Lifts every texel of the colour pictures darker than f times the picture's mean up to that
    level, keeping its hue: the dark between a scan's scraps no longer bleeds in from afar."""
    import numpy as np
    for img in base_colour_images(meshes):
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(-1, 4)
        lum = px[:, :3] @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
        mean = px[:, :3].mean(axis=0)
        least = f * float(mean @ np.array([0.299, 0.587, 0.114], dtype=np.float32))
        low = lum < least
        # (lifted toward the mean's colour as well, so a black gap comes up bone, not grey)
        share = np.clip(lum[low] / max(least, 1e-4), 0, 1)[:, None]
        px[low, :3] = px[low, :3] * share + (mean * f)[None, :] * (1 - share)
        lifted = bpy.data.images.new(img.name + "_floored", w, h, alpha=True)
        lifted.pixels.foreach_set(px.ravel())
        for user in mats_nodes_using(img):
            user.image = lifted
        print("floored", img.name, "texels", int(low.sum()), "of", w * h, flush=True)


def tone_base_colour(meshes, k):
    """Darkens the pictures that give a model its colour (not its normal or roughness maps) by k: a
    sculpt painted pale reads as bleached under the hero's lantern."""
    done = set()
    for m in meshes:
        for slot in m.material_slots:
            mat = slot.material
            if not (mat and mat.use_nodes):
                continue
            for n in mat.node_tree.nodes:
                if n.type != "BSDF_PRINCIPLED":
                    continue
                stack = [l.from_node for l in n.inputs["Base Color"].links]
                while stack:
                    src = stack.pop()
                    if src.type == "TEX_IMAGE" and src.image and src.image.name not in done:
                        img = src.image
                        px = list(img.pixels[:])
                        kr, kg, kb = (k, k, k) if isinstance(k, (int, float)) else k
                        for i in range(0, len(px), 4):
                            px[i] *= kr
                            px[i + 1] *= kg
                            px[i + 2] *= kb
                        # (into a new picture: a packed one keeps, and exports, its file's bytes
                        # whatever is done to its pixels)
                        toned = bpy.data.images.new(img.name + "_toned", img.size[0], img.size[1], alpha=True)
                        toned.pixels[:] = px
                        for user in mats_nodes_using(img):
                            user.image = toned
                        done.add(img.name)
                        done.add(toned.name)
                    else:
                        stack.extend(l.from_node for inp in src.inputs for l in inp.links)
    print("toned", sorted(done), k, flush=True)


def matte(meshes, spec):
    """Takes the mirror off painted faces: spec = {material name part: (least roughness, most
    metal)}, applied to the picture that gives those materials their roughness (green) and metal
    (blue). A kite shield whose painted face was left as polished chrome (roughness 0, metal 1)
    shows only the dark of the dungeon in it, a black slab."""
    import numpy as np
    done = set()
    for m in meshes:
        for slot in m.material_slots:
            mat = slot.material
            if not (mat and mat.use_nodes):
                continue
            hit = next((v for k, v in spec.items() if k in mat.name), None)
            if not hit:
                continue
            rough, metal = hit
            for n in mat.node_tree.nodes:
                if n.type != "BSDF_PRINCIPLED":
                    continue
                if not n.inputs["Roughness"].links:
                    n.inputs["Roughness"].default_value = max(n.inputs["Roughness"].default_value, rough)
                if not n.inputs["Metallic"].links:
                    n.inputs["Metallic"].default_value = min(n.inputs["Metallic"].default_value, metal)
                # (a roughness factor of 0 makes a mirror of any picture: the importer's multiply)
                walk = [l.from_node for l in n.inputs["Roughness"].links]
                while walk:
                    src = walk.pop()
                    if src.type == "MATH" and src.operation == "MULTIPLY":
                        for inp in src.inputs:
                            if not inp.links and inp.default_value < 1.0:
                                inp.default_value = 1.0
                    if src.type != "TEX_IMAGE":
                        walk.extend(l.from_node for inp in src.inputs for l in inp.links)
                stack = [l.from_node for name in ("Roughness", "Metallic") for l in n.inputs[name].links]
                while stack:
                    src = stack.pop()
                    if src.type == "TEX_IMAGE" and src.image and src.image.name not in done:
                        img = src.image
                        px = np.empty(len(img.pixels), dtype=np.float32)
                        img.pixels.foreach_get(px)
                        px = px.reshape(-1, 4)
                        px[:, 1] = np.maximum(px[:, 1], rough)
                        px[:, 2] = np.minimum(px[:, 2], metal)
                        # (into a new picture, as tone_base_colour does)
                        out = bpy.data.images.new(img.name + "_matte", img.size[0], img.size[1], alpha=True)
                        out.colorspace_settings.name = img.colorspace_settings.name
                        out.pixels.foreach_set(px.ravel())
                        for user in mats_nodes_using(img):
                            user.image = out
                        done.add(img.name)
                        done.add(out.name)
                    elif src.type != "TEX_IMAGE":
                        stack.extend(l.from_node for inp in src.inputs for l in inp.links)
    print("matte", sorted(done), spec, flush=True)


def hold_weapon(arm, spec):
    """A weapon in the actor's hand: spec = dict(model=Sketchfab uid, crop=(x0, x1, y0, y1, z0, z1)
    keeping one of a pack's weapons by its pieces, or object=the name of the one mesh to keep,
    length=metres, hand="hand.R"). The weapon is
    modelled upright (pommel up, along +Z); it is parented to the hand bone, its blade out past the
    index finger, its edge along the knuckles."""
    import bmesh
    import render_actors as RA
    from mathutils import Matrix
    before = set(bpy.data.objects)
    import_any(("sketchfab", spec["model"], None))
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH" and len(o.data.polygons)]
    if spec.get("object"):
        # (a weapon that is one mesh of a model that also holds its wielder)
        meshes = [o for o in meshes if o.name.split(".")[0] == spec["object"]]
    normalize_materials(meshes)
    with bpy.context.temp_override(selected_editable_objects=meshes, active_object=meshes[0], selected_objects=meshes):
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if len(meshes) > 1:
            bpy.ops.object.join()
    w = meshes[0]
    for o in [o for o in bpy.data.objects if o not in before and o is not w]:
        bpy.data.objects.remove(o, do_unlink=True)
    w.name = w.data.name = "weapon"
    if spec.get("crop"):
        bm = bmesh.new()
        bm.from_mesh(w.data)
        keep_stones(bm, spec["crop"])
        bm.to_mesh(w.data)
        bm.free()
    if spec.get("flip"):
        # (a weapon modelled head up - a gaff hook, its handle below: turned over, the handle up as a hilt is)
        w.data.transform(Matrix.Rotation(3.141592653589793, 4, "X"))
    if spec.get("auto"):
        # (a blade modelled lying any way: its length stood up along Z, then its guard - the widest
        # slice - turned to the upper half, the pommel up)
        vs = [v.co for v in w.data.vertices]
        size = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)]
        long_ax = max(range(3), key=lambda i: size[i])
        if long_ax == 0:
            w.data.transform(Matrix.Rotation(-3.141592653589793 / 2, 4, "Y"))
        elif long_ax == 1:
            w.data.transform(Matrix.Rotation(3.141592653589793 / 2, 4, "X"))
        vs = [v.co for v in w.data.vertices]
        z0, z1 = min(v.z for v in vs), max(v.z for v in vs)
        bins = {}
        for v in vs:
            b = min(39, int((v.z - z0) / max(1e-6, z1 - z0) * 40))
            lo, hi = bins.get(b, (1e9, -1e9))
            bins[b] = (min(lo, v.x, v.y), max(hi, v.x, v.y))
        if max(bins, key=lambda b: bins[b][1] - bins[b][0]) < 20:
            w.data.transform(Matrix.Rotation(3.141592653589793, 4, "X"))
    vs = [v.co.copy() for v in w.data.vertices]
    z0, z1 = min(v.z for v in vs), max(v.z for v in vs)
    # (the guard: the widest slice in the upper half; the grip halfway from it to the pommel)
    bins = {}
    for v in vs:
        b = int((v.z - z0) / max(1e-6, z1 - z0) * 40)
        lo, hi = bins.get(b, (1e9, -1e9))
        bins[b] = (min(lo, v.x), max(hi, v.x))
    gb = max((b for b in bins if b >= 20), key=lambda b: bins[b][1] - bins[b][0])
    zg = z0 + (gb + 0.5) / 40 * (z1 - z0)
    cx = (min(v.x for v in vs) + max(v.x for v in vs)) / 2
    cy = (min(v.y for v in vs) + max(v.y for v in vs)) / 2
    grip = Vector((cx, cy, zg + 0.45 * (z1 - zg)))
    w.data.transform(Matrix.Translation(-grip))
    # The hand: where the grip sits, which way the blade and the edge point (armature rest space).
    J = RA.joints(arm)
    hand = arm.data.bones[J[spec.get("hand", "hand.R")]]
    idx = RA.knuckle(hand, "index")
    pinky = RA.knuckle(hand, "pinky", "little") or RA.knuckle(hand, "ring")
    mid = RA.knuckle(hand, "middle", "mfinger")
    h = hand.head_local
    knuck = mid.head_local if mid else hand.tail_local
    g = (h + knuck) / 2
    if idx and pinky:
        d = (idx.head_local - pinky.head_local).normalized()
    else:
        # (a hand without fingers: the blade out of the thumb's side of the fist, which in the rest
        # pose, arms out and palms down, looks the way the body does)
        fw = (arm.matrix_world.inverted().to_3x3() @ RA.facing(arm, J)).normalized()
        along = (knuck - h).normalized()
        d = (fw - along * fw.dot(along)).normalized()
    f = (knuck - h)
    f = (f - d * f.dot(d)).normalized()
    rot = Matrix((f, (-d).cross(f), -d)).transposed()      # columns: x -> f, z -> -d
    k = spec.get("length", 0.9) / arm.matrix_world.to_scale().z / max(1e-6, z1 - z0)
    want = Matrix.Translation(g) @ rot.to_4x4() @ Matrix.Diagonal((k, k, k, 1))
    tail = hand.matrix_local @ Matrix.Translation((0, hand.length, 0))
    w.parent = arm
    w.parent_type = "BONE"
    w.parent_bone = hand.name
    w.matrix_parent_inverse = Matrix.Identity(4)
    w.matrix_basis = tail.inverted() @ want
    if spec.get("tris"):
        thin_out(w, spec["tris"])
    print("weapon in", hand.name, "tris", tris(w), flush=True)
    return w


def thin_out(o, most):
    """A held thing over its triangle budget: decimated on export."""
    t = tris(o)
    if t > most:
        o.modifiers.new("dec", "DECIMATE").ratio = most / t


def hold_bow(arm, spec):
    """A bow in the fist: spec = dict(model=Sketchfab uid, object=the one mesh to keep, length=metres,
    hand="hand.L", tris). Its grip (the bulk of its middle) sits in the palm, its limbs run along the
    knuckles (out by the index finger and the little finger), its back looks the way the knuckles
    do and its string lies towards the wrist, as a bow held out at arm's length."""
    import render_actors as RA
    from mathutils import Matrix
    before = set(bpy.data.objects)
    import_any(("sketchfab", spec["model"], None))
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH" and len(o.data.polygons)]
    if spec.get("object"):
        meshes = [o for o in meshes if o.name.split(".")[0] == spec["object"]]
    normalize_materials(meshes)
    with bpy.context.temp_override(selected_editable_objects=meshes, active_object=meshes[0], selected_objects=meshes):
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if len(meshes) > 1:
            bpy.ops.object.join()
    w = meshes[0]
    for o in [o for o in bpy.data.objects if o not in before and o is not w]:
        bpy.data.objects.remove(o, do_unlink=True)
    w.name = w.data.name = "bow"
    vs = [v.co.copy() for v in w.data.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    size = hi - lo
    thin, deep, tall = sorted(range(3), key=lambda i: size[i])
    mid = (lo + hi) / 2
    # The grip: the middle tenth of its length, where the thin string is outweighed by the handle.
    grip_vs = [v for v in vs if abs(v[tall] - mid[tall]) < 0.05 * size[tall]]
    back = 1 if sum(v[deep] for v in grip_vs) / max(1, len(grip_vs)) > mid[deep] else -1
    grip_vs = [v for v in grip_vs if (v[deep] - mid[deep]) * back > 0] or grip_vs
    grip = sum(grip_vs, Vector((0, 0, 0))) / len(grip_vs)
    U, B = Vector((0, 0, 0)), Vector((0, 0, 0))
    U[tall], B[deep] = 1, back
    to_local = Matrix((B, U.cross(B), U))        # rows: its own axes -> (x, y, z) = (back, side, up)
    w.data.transform(Matrix.Translation(-grip))
    w.data.transform(to_local.to_4x4())
    J = RA.joints(arm)
    hand = arm.data.bones[J[spec.get("hand", "hand.L")]]
    idx = RA.knuckle(hand, "index")
    little = RA.knuckle(hand, "pinky", "little") or RA.knuckle(hand, "ring")
    mid_f = RA.knuckle(hand, "middle", "mfinger")
    h = hand.head_local
    knuck = mid_f.head_local if mid_f else hand.tail_local
    g = (h + knuck) / 2
    d = (idx.head_local - little.head_local).normalized()
    f = knuck - h
    f = (f - d * f.dot(d)).normalized()
    rot = Matrix((f, d.cross(f), d)).transposed()          # columns: x (its back) -> f, z (its top) -> d
    k = spec.get("length", 1.3) / arm.matrix_world.to_scale().z / max(1e-6, size[tall])
    want = Matrix.Translation(g) @ rot.to_4x4() @ Matrix.Diagonal((k, k, k, 1))
    tail = hand.matrix_local @ Matrix.Translation((0, hand.length, 0))
    w.parent = arm
    w.parent_type = "BONE"
    w.parent_bone = hand.name
    w.matrix_parent_inverse = Matrix.Identity(4)
    w.matrix_basis = tail.inverted() @ want
    thin_out(w, spec.get("tris", 6000))
    print("bow in", hand.name, "tris", tris(w), "back", back, flush=True)
    return w


def hold_shield(arm, spec):
    """A shield strapped to the forearm: spec = dict(model=Sketchfab uid, object=the one mesh to keep,
    height=metres, side="L", front=+1/-1 to say which way the shield's face looks along its thinnest
    side when the bulge of its middle does not tell, up=+1/-1 likewise for its top, along=where on
    the forearm (0 the elbow, 1 the wrist)). Its face looks the way the back of the hand does, its top
    the way the thumb does (a heater shield held upright, the forearm across its back)."""
    import render_actors as RA
    from mathutils import Matrix
    before = set(bpy.data.objects)
    import_any(("sketchfab", spec["model"], None))
    meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH" and len(o.data.polygons)]
    if spec.get("object"):
        meshes = [o for o in meshes if o.name.split(".")[0] == spec["object"]]
    normalize_materials(meshes)
    with bpy.context.temp_override(selected_editable_objects=meshes, active_object=meshes[0], selected_objects=meshes):
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if len(meshes) > 1:
            bpy.ops.object.join()
    s = meshes[0]
    for o in [o for o in bpy.data.objects if o not in before and o is not s]:
        bpy.data.objects.remove(o, do_unlink=True)
    s.name = s.data.name = "shield"
    if spec.get("square"):
        # (a shield left leaning against something: turned square to its own axes first, so that its
        # box tells its face, its breadth and its height)
        import numpy as np
        P = np.array([tuple(v.co) for v in s.data.vertices])
        _, vecs = np.linalg.eigh(np.cov((P - P.mean(0)).T))
        R = Matrix([tuple(vecs[:, i]) for i in range(3)])
        if R.determinant() < 0:
            R[0] = -R[0]
        s.data.transform(R.to_4x4())
    vs = [v.co.copy() for v in s.data.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    size = hi - lo
    order = sorted(range(3), key=lambda i: size[i])
    thin, wide, tall = order[0], order[1], order[2]
    mid = (lo + hi) / 2
    # Its face: the middle of a shield (the boss, the curve) stands out past its rim.
    centre = [v for v in vs if abs(v[wide] - mid[wide]) < 0.2 * size[wide] and abs(v[tall] - mid[tall]) < 0.2 * size[tall]]
    face = spec.get("front") or (1 if sum(v[thin] for v in centre) / max(1, len(centre)) > mid[thin] else -1)
    # Its top: a heater shield is wider at the top than at its point.
    def width(z0, z1):
        sl = [v[wide] for v in vs if z0 <= v[tall] <= z1]
        return (max(sl) - min(sl)) if sl else 0.0
    top = spec.get("up") or (1 if width(hi[tall] - 0.25 * size[tall], hi[tall]) >= width(lo[tall], lo[tall] + 0.25 * size[tall]) else -1)
    N, U = Vector((0, 0, 0)), Vector((0, 0, 0))
    N[thin], U[tall] = face, top
    W = U.cross(N)
    to_local = Matrix((W, U, N))                 # rows: the shield's own axes -> (x, y, z) = (side, up, face)
    s.data.transform(Matrix.Translation(-mid))
    s.data.transform(to_local.to_4x4())
    # The forearm at rest: along it, the thumb side, the back of the hand (away from the thumb's root).
    side = spec.get("side", "L")
    J = RA.joints(arm)
    fore, hand = arm.data.bones[J["forearm." + side]], arm.data.bones[J["hand." + side]]
    y = (hand.head_local - fore.head_local).normalized()
    idx = RA.knuckle(hand, "index")
    little = RA.knuckle(hand, "pinky", "little") or RA.knuckle(hand, "ring")
    thumb = RA.knuckle(hand, "thumb")
    t = (idx.head_local - little.head_local)
    t = (t - y * t.dot(y)).normalized()
    p = thumb.head_local - (idx.head_local + little.head_local) / 2
    back = -(p - y * p.dot(y) - t * p.dot(t)).normalized()
    up = t
    face_dir = back
    rot = Matrix((up.cross(face_dir), up, face_dir)).transposed()     # columns: x, y = up, z = face
    k = spec.get("height", 0.85) / arm.matrix_world.to_scale().z / max(1e-6, size[tall])
    radius = spec.get("offset", 0.07) / arm.matrix_world.to_scale().z
    at = fore.head_local.lerp(hand.head_local, spec.get("along", 0.55)) + face_dir * (radius + 0.5 * size[thin] * k)
    want = Matrix.Translation(at) @ rot.to_4x4() @ Matrix.Diagonal((k, k, k, 1))
    tail = fore.matrix_local @ Matrix.Translation((0, fore.length, 0))
    s.parent = arm
    s.parent_type = "BONE"
    s.parent_bone = fore.name
    s.matrix_parent_inverse = Matrix.Identity(4)
    s.matrix_basis = tail.inverted() @ want
    print("shield on", fore.name, "tris", tris(s), "face", face, "top", top, flush=True)
    return s


def arm_actor(arm, job):
    """The job's weapons (its "hold": one, or a list, a bow among them) and shield, hung on the
    hands of its skeleton."""
    for spec in ([job["hold"]] if isinstance(job.get("hold"), dict) else job.get("hold") or []):
        (hold_bow if spec.get("bow") else hold_weapon)(arm, spec)
    if job.get("shield"):
        hold_shield(arm, job["shield"])


def actor(key):
    import render_actors as RA
    job = RA.JOBS.get(key) or NPC_JOBS.get(key) or MERC_JOBS.get(key) or MONSTER_JOBS[key]
    if job.get("sculpt"):
        # (the sculpt cut down and baked first, as scenery, into the scratch folder)
        global OUT
        out, OUT = OUT, TMP
        os.makedirs(TMP, exist_ok=True)
        try:
            scenery(key, FOLK_SCULPTS[key])
        finally:
            OUT = out
        job = dict(job, model=os.path.join(TMP, key + ".glb"))
    ctx = RA.prepare_job(key, job)
    sc, arm, meshes, root, pose, front, drift = ctx["sc"], ctx["arm"], ctx["meshes"], ctx["root"], ctx["pose"], ctx["front"], ctx["drift"]
    if job.get("normalize") or any(s.material and s.material.use_nodes and not any(
            n.type == "BSDF_PRINCIPLED" for n in s.material.node_tree.nodes) for m in meshes for s in m.material_slots):
        # Older material forms (specular-glossiness) whose pictures the exporter would leave out.
        normalize_materials(meshes)
    if job.get("tone"):
        tone_base_colour(meshes, job["tone"])
    if job.get("matte"):
        matte(meshes, job["matte"])
    # Face the model down Blender's -Y, which the glTF exporter turns into +Z.
    base_yaw = math.atan2(front.y, front.x)
    root.rotation_euler = (0, 0, -math.pi / 2 - base_yaw + math.radians(job.get("turn", 0)))
    bpy.context.view_layer.update()
    seq = dict((p, n) for p, n, _ in job.get("seq", RA.SEQ))
    actions = []
    sc.render.fps = 30
    parts = ("stance",) if key in NPC_JOBS else ("stance", "run", "attack", "die", "hit")
    # (a hero's walk too: see render_actors.WALK)
    if key not in NPC_JOBS and "walk" in job["clips"]:
        parts += ("walk",)
    # (and a shield-bearer's block)
    if key not in NPC_JOBS and "block" in job["clips"]:
        parts += ("block",)
    for part in parts:
        loop = part in ("stance", "run", "walk")
        n = job.get("frames", {}).get(part) or CLIP_FRAMES[part]
        if seq.get(part, 0) <= 1 and part in ("die", "hit"):
            n = 2
        act = bpy.data.actions.new(part)
        samples = []
        for i in range(n):
            pose(part, i, n, loop)
            # Hold the model over its feet (root motion out), as the sprites were.
            root.location = Vector((0, 0, job.get("lift", 0.0)))
            bpy.context.view_layer.update()
            root.location -= root.matrix_world.to_3x3() @ drift[0]
            bpy.context.view_layer.update()
            frame = []
            for pb in arm.pose.bones:
                m = arm.convert_space(pose_bone=pb, matrix=pb.matrix, from_space="POSE", to_space="LOCAL")
                frame.append((pb.name, m.to_translation(), m.to_quaternion(), m.to_scale()))
            samples.append((frame, root.location.copy()))
        # Write the samples as keyframes on the target's own skeleton.
        ad = arm.animation_data or arm.animation_data_create()
        for t in ad.nla_tracks:
            t.mute = True
        ad.action = act
        for i, (frame, rl) in enumerate(samples):
            for name, loc, rot, scl in frame:
                pb = arm.pose.bones[name]
                pb.location, pb.rotation_mode, pb.rotation_quaternion, pb.scale = loc, "QUATERNION", rot, scl
                pb.keyframe_insert("location", frame=i + 1, group=name)
                pb.keyframe_insert("rotation_quaternion", frame=i + 1, group=name)
                pb.keyframe_insert("scale", frame=i + 1, group=name)
        act.use_fake_user = True
        actions.append(act)
        print("baked", key, part, n, flush=True)
    # (a skeleton deep among a file's empties, an FBX's 0.01 scale on one of them and maybe a helper
    # skeleton about to be dropped, is hung straight from the root where it stands: the exporter
    # leaves out the empties it is not sent, and a dropped parent takes its scale with it)
    bpy.context.view_layer.update()
    for o in [arm] + [m for m in meshes if m.parent is not arm]:
        if o.parent is not root:
            mw = o.matrix_world.copy()
            o.parent = root
            o.matrix_world = mw
    bpy.context.view_layer.update()
    # Only the target's own clips go out; the sources' skeletons are dropped.
    for a in list(bpy.data.actions):
        if a not in actions:
            bpy.data.actions.remove(a)
    for o in list(bpy.data.objects):
        if o.name in ctx["source_objs"] or (o.type == "ARMATURE" and o is not arm):
            bpy.data.objects.remove(o, do_unlink=True)
    ad = arm.animation_data
    ad.action = None
    for a in actions:
        tr = ad.nla_tracks.new()
        tr.name = a.name
        tr.strips.new(a.name, 1, a)
        tr.mute = True
    root.location = Vector((0, 0, job.get("lift", 0.0)))
    arm_actor(arm, job)
    # (each piece at most 30000 triangles, and the whole at most the job's "tris", where it gives one.
    # Hair and fur cut out of cards by their pictures' alpha are left whole: cut down, the cards
    # fold into specks, a beard into scattered black dots. The rest is cut down the more for them.)
    cards = [m for m in meshes if any(s.material and s.material.blend_method in ("CLIP", "HASHED")
                                      for s in m.material_slots)]
    cards = [m for m in cards if tris(m) <= 30000]
    total = sum(tris(m) for m in meshes if m not in cards) or 1
    budget = max(job.get("tris", total + sum(tris(m) for m in cards)) - sum(tris(m) for m in cards), job.get("tris", total) // 2)
    for m in meshes:
        if m in cards:
            print("cards kept whole:", m.name, tris(m), flush=True)
            continue
        t = tris(m)
        r = min(1.0, 30000 / max(t, 1), budget / total)
        if r < 1.0:
            # (shape keys stop the exporter from applying the modifier: a sculpt's face controls
            # would send out a million triangles, slowly)
            if m.data.shape_keys:
                with bpy.context.temp_override(object=m, active_object=m):
                    bpy.ops.object.shape_key_remove(all=True, apply_mix=False)
            md = m.modifiers.new("dec", "DECIMATE")
            md.ratio = r
    shrink_images(job.get("tex", 1024), os.path.join(TMP, key))
    keep = [root, arm] + [m for m in meshes if m.name in bpy.data.objects]
    keep += [o for o in bpy.data.objects if o.parent in keep and o not in keep]
    export(os.path.join(OUT, key + ".glb"), keep, animations=True)
    print("actor", key, "exported", flush=True)


def main():
    names = list(SCENERY) + list(KITS) + ["missile_kit"] + ACTORS
    if "--list" in ARGS:
        print("NAMES " + " ".join(names), flush=True)
        return
    for name in names:
        if ONLY and name not in ONLY:
            continue
        if os.path.exists(os.path.join(OUT, name + ".glb")) and not ONLY:
            continue
        try:
            if name in SCENERY:
                scenery(name, SCENERY[name])
            elif name in KITS:
                kit(name, KITS[name])
            elif name == "missile_kit":
                missile_kit(name)
            else:
                actor(name)
        except Exception as e:      # one bad model should not stop the rest
            print("FAILED", name, repr(e), flush=True)


# (the weapons and shields in the heroes' hands)
if __name__ == "__main__":
    main()
