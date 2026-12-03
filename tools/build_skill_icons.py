#!/usr/bin/env python3
"""Builds the browser's skill icons (web/assets/img/sk_icons.webp and web/gen/skill_icons.js) from
painted icon packs.

Usage: python3 tools/build_skill_icons.py <painterly> <craftpix> <hunting> <sons of welder> <dustychest>

<painterly> holds the four parts of J. W. Bjerk's (eleazzaar) Painterly Spell Icons, unpacked anywhere
below it (files named <motif>-<colour>-<variant>.png). <craftpix> holds craftpix.net's free skill
icon sets as posted on OpenGameArt, each unpacked into its own folder: Free-RPG-Skill-Icons-for-Knight,
free-rpg-night-elf-skill-icons and rpg-warlock-skill-icons (each with a PNG folder). <hunting> is
craftpix.net's RPG Hunting Icons (rpg-hunting-game-512x512-icons.zip) unpacked. <sons of welder> is
the "Free sample" folder of Sons of Welder's RPG Fantasy icons (free_sample.zip), and <dustychest>
the Icons folder of DustyChest's Skill, Item and Spell Icons (icons.7z).

Each skill names its picture below. Nothing is drawn: every icon is a picture from those packs,
scaled to a cell and graded so the packs sit together, as Diablo II's icons of one tree share one
colour. Each is toned (its brightness laid on one of the ramps in TONES, so it is shown in that one
colour: its tree's, or its element's) and darkened toward the corners. The hunting icons come
without their backgrounds and are set on a dimmed picture from the Painterly Spell Icons;
DustyChest's lose the bevel they were framed in.
"""
import glob
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_IMG = os.path.join(ROOT, "web", "assets", "img", "sk_icons.webp")
OUT_JS = os.path.join(ROOT, "web", "gen", "skill_icons.js")
CELL = 96
COLS = 16

# Ramps a toned picture's brightness is laid on: dark to light.
TONES = {
    "fire": [(0, 0, 0), (70, 12, 2), (190, 70, 14), (250, 180, 80), (255, 244, 210)],
    "cold": [(0, 0, 0), (8, 24, 58), (40, 108, 176), (150, 208, 242), (240, 250, 255)],
    "light": [(0, 0, 0), (12, 16, 52), (72, 92, 200), (172, 192, 255), (255, 255, 255)],
    "poison": [(0, 0, 0), (12, 30, 6), (62, 120, 22), (170, 218, 82), (240, 255, 200)],
    "holy": [(0, 0, 0), (46, 26, 6), (168, 118, 40), (244, 212, 118), (255, 250, 226)],
    "bone": [(0, 0, 0), (32, 28, 24), (112, 100, 84), (206, 194, 168), (250, 244, 228)],
    "shadow": [(0, 0, 0), (22, 12, 36), (82, 52, 120), (172, 142, 202), (242, 232, 255)],
    "blood": [(0, 0, 0), (46, 2, 2), (140, 18, 12), (220, 92, 70), (255, 222, 204)],
    "nature": [(0, 0, 0), (22, 26, 6), (82, 110, 36), (182, 200, 112), (246, 250, 216)],
    "steel": [(0, 0, 0), (26, 26, 30), (96, 96, 106), (186, 186, 196), (250, 250, 255)],
    "spirit": [(0, 0, 0), (6, 30, 36), (30, 118, 128), (142, 220, 220), (236, 255, 255)],
    "earth": [(0, 0, 0), (34, 22, 10), (112, 78, 40), (200, 162, 106), (246, 232, 200)],
}

# skill -> picture: p:<painterly name>, k:<knight file>, e:<night elf number>, l:<warlock number>,
# h:<hunting number>, s:<Sons of Welder file>, q:<DustyChest number>; then @<tone>, the one colour it
# is shown in (its tree's, or its element's), and for a hunting icon |<picture> to set it on.
ICONS = {
    "basic_melee": "k:active1@steel", "basic_ranged": "e:28@steel", "basic_magic": "l:3@fire",
    "recall": "e:27@spirit", "class_vanguard": "k:passive2@blood", "class_stalker": "e:9@earth",
    "class_ember": "e:42@fire", "class_grave": "l:39@bone", "class_night": "e:22@shadow",
    "class_oath": "k:active14@holy", "class_wild": "e:13@nature",
    # Ember: fire, frost, storm
    "e_bolt": "p:fireball-red-2@fire", "e_attune": "e:42@fire", "e_wave": "p:fire-arrows-2@fire",
    "e_ground": "p:fog-orange-2@fire", "e_pillar": "l:6@fire", "e_pyre": "p:enchant-red-2@fire",
    "e_star": "p:rock-orange-3@fire", "e_rain": "e:49@fire", "e_sun": "p:light-air-fire-3@fire",
    "e_phoenix": "p:haste-fire-3@fire", "e_shard": "p:ice-blue-2@cold", "e_ring": "p:air-burst-sky-2@cold",
    "e_ward": "p:protect-sky-2@cold", "e_lance": "p:beam-sky-2@cold", "e_brittle": "p:evil-eye-eerie-2@cold",
    "e_rime": "p:enchant-sky-2@cold", "e_blizzard": "p:fog-sky-2@cold", "e_orb": "e:38@cold",
    "e_comet": "p:rock-sky-3@cold", "e_zero": "p:explosion-sky-3@cold", "e_dart": "p:needles-blue-2@light",
    "e_arc": "p:lighting-sky-2@light", "e_step": "p:wind-grasp-sky-2@light",
    "e_overload": "p:runes-blue-2@light", "e_burst": "p:light-blue-3@light",
    "e_tempest": "p:enchant-blue-2@light", "e_cell": "e:29@light", "e_thunder": "p:lighting-royal-3@light",
    "e_conduit": "p:link-blue-2@light", "e_maelstrom": "p:wind-blue-3@light",
    # Gravecaller: bone, hexes, the dead
    "g_marrow": "l:41@bone", "g_shard": "l:14@bone", "g_teeth": "l:5@bone", "g_ward": "p:protect-eerie-2@bone",
    "g_spear": "p:beam-sky-3@bone", "g_cage": "l:46@bone", "g_splinter": "p:needles-sky-3@bone",
    "g_spirit": "l:8@cold", "g_storm": "l:12@bone", "g_reaper": "p:slice-spirit-3@bone",
    "g_frail": "l:38@shadow", "g_rot": "p:fireball-acid-2@poison", "g_dim": "l:36@shadow",
    "g_siphon": "l:13@blood", "g_pest": "p:fog-acid-2@poison", "g_dread": "p:horror-eerie-2@shadow",
    "g_ruin": "l:27@shadow", "g_hexlore": "l:40@shadow", "g_pact": "p:rip-magenta-3@blood",
    "g_wither": "l:37@poison", "g_shade": "l:49@bone", "g_command": "l:19@bone", "g_archer": "e:45@bone",
    "g_magus": "l:39@cold", "g_feast": "l:50@blood", "g_colossus": "l:34@bone", "g_legion": "l:47@bone",
    "g_frenzy": "l:17@blood", "g_revenant": "l:48@fire", "g_army": "l:30@bone",
    # Nightblade: blades, shadow, venom
    "n_finesse": "k:passive1@steel", "n_cut": "e:37@steel", "n_flurry": "k:active3@steel",
    "n_fan": "k:active4@steel", "n_dance": "k:active10@steel", "n_gash": "p:rip-sky-2@blood",
    "n_riposte": "e:30@steel", "n_heart": "e:24@steel", "n_craft": "p:enchant-eerie-2@steel",
    "n_thousand": "p:slice-sky-3@steel", "n_lunge": "e:26@shadow", "n_ambush": "e:41@shadow",
    "n_shroud": "e:11@shadow", "n_after": "p:wind-grasp-eerie-2@shadow", "n_backstab": "k:active5@shadow",
    "n_mark": "p:evil-eye-red-2@shadow", "n_twin": "p:link-eerie-2@shadow", "n_instinct": "e:13@shadow",
    "n_nightfall": "e:4@shadow", "n_coup": "e:39@shadow", "n_coat": "p:enchant-acid-2@poison",
    "n_toxic": "l:45@poison", "n_dart": "p:needles-acid-2@poison", "n_smoke": "p:fog-air-2@shadow",
    "n_caltrop": "l:46@steel", "n_cloud": "p:fog-acid-3@poison", "n_virulence": "p:horror-acid-2@poison",
    "n_hamstring": "e:12@blood", "n_burst": "l:4@poison", "n_trap": "p:slice-acid-2@steel",
    # Oathknight: judgment, oaths, radiance
    "o_devotion": "k:passive2@holy", "o_smite": "k:active2@holy", "o_rush": "k:active7@holy",
    "o_zeal": "k:passive1@holy", "o_hammer": "p:fire-arrows-royal-2@holy",
    "o_vengeance": "p:enchant-royal-2@holy", "o_judgment": "p:beam-royal-3@holy",
    "o_wrath": "p:slice-orange-3@holy", "o_crusade": "k:active11@holy", "o_heavens": "p:rock-royal-3@holy",
    "o_guard": "k:active6@holy", "o_might": "k:passive4@holy", "o_thorns": "p:vines-jade-2@holy",
    "o_swift": "p:haste-royal-2@holy", "o_mend": "e:25@holy", "o_fire": "p:light-air-fire-2@holy",
    "o_warding": "p:protect-royal-2@holy", "o_oathkeeper": "k:passive5@holy", "o_sanctuary": "e:15@holy",
    "o_zealot": "k:active14@holy", "o_bolt": "p:fireball-sky-3@holy", "o_ward": "k:active13@holy",
    "o_bless": "p:heal-royal-2@holy", "o_consecrate": "p:runes-royal-2@holy", "o_grace": "e:3@holy",
    "o_rebuke": "k:active9@holy", "o_brand": "k:active15@holy", "o_lance": "p:needles-royal-3@holy",
    "o_martyr": "p:explosion-orange-3@holy", "o_dawn": "p:light-royal-3@holy",
    # Stalker: the bow, traps, shadow
    "s_keen": "e:41@steel", "s_shot": "e:45@steel", "s_ricochet": "e:50@steel",
    "s_fan": "p:fire-arrows-sky-2@steel", "s_pierce": "p:beam-blue-2@steel",
    "s_rapid": "p:needles-blue-3@steel", "s_rain": "e:43@steel", "s_snipe": "p:evil-eye-eerie-2@steel",
    "s_storm": "e:49@steel", "s_volley": "p:needles-royal-2@steel", "s_caltrop": "l:46@steel",
    "s_snare": "p:vines-plain-2@earth", "s_venom": "p:needles-acid-2@poison", "s_cloud": "p:fog-acid-2@poison",
    "s_toxin": "l:45@poison", "s_bola": "e:18@steel", "s_turret": "k:active4@steel",
    "s_blast": "p:explosion-orange-2@fire", "s_plague": "p:fire-arrows-jade-2@poison",
    "s_mines": "p:explosion-red-3@fire", "s_light": "e:12@shadow", "s_step": "e:26@shadow",
    "s_mark": "l:42@shadow", "s_veil": "e:40@shadow", "s_smoke": "p:fog-sky-3@shadow",
    "s_blades": "p:slice-spirit-2@steel", "s_double": "p:link-spirit-2@shadow", "s_focus": "e:2@shadow",
    "s_predator": "e:13@shadow", "s_doom": "l:50@shadow",
    # Vanguard: weapons, the ground, war cries
    "v_mastery": "k:passive1@steel", "v_strike": "p:slice-orange-2@steel", "v_cleave": "p:slice-sky-2@steel",
    "v_twin": "k:active3@steel", "v_whirl": "k:active10@steel", "v_bleed": "p:rip-sky-2@blood",
    "v_execute": "k:active5@blood", "v_rend": "p:rip-water-2@blood", "v_frenzy": "p:haste-fire-2@blood",
    "v_storm": "k:active4@steel", "v_bash": "k:active2@earth", "v_charge": "k:active7@earth",
    "v_heavy": "k:passive4@earth", "v_throw": "e:46@earth", "v_slam": "l:29@earth",
    "v_momentum": "p:haste-sky-2@earth", "v_leap": "e:26@earth", "v_shatter": "k:active8@earth",
    "v_quake": "p:beam-orange-2@earth", "v_avalanche": "p:rock-plain-3@earth", "v_hide": "k:passive2@blood",
    "v_roar": "k:active11@blood", "v_taunt": "p:horror-red-2@blood", "v_guard": "k:active6@blood",
    "v_thorn": "p:vines-plain-2@blood", "v_wind": "p:heal-jade-2@blood", "v_break": "k:active9@blood",
    "v_undying": "k:active14@blood", "v_last": "k:active13@blood", "v_aegis": "p:protect-red-2@blood",
    # Wildcaller: storm, beast, pack
    "w_skybreath": "p:wind-grasp-air-2@cold", "w_gust": "p:air-burst-sky-2@cold",
    "w_bolt": "p:lightning-blue-2@light", "w_hail": "p:ice-sky-2@cold", "w_twister": "p:wind-blue-2@cold",
    "w_squall": "p:shielding-spirit-2@cold", "w_fork": "p:lighting-sky-2@light", "w_eye": "e:16@cold",
    "w_stormcraft": "e:19@light", "w_thunderhead": "e:14@light", "w_rake": "p:rip-jade-2@blood",
    "w_hide": "h:31@earth|p:fog-orange-1", "w_bear": "h:10@earth|p:wild-orange-1",
    "w_maul": "p:explosion-orange-2@earth", "w_roar": "k:active9@earth", "w_feral": "p:horror-red-3@earth",
    "w_pounce": "e:26@earth", "w_swipe": "p:slice-acid-3@earth", "w_primal": "k:passive4@earth",
    "w_shaker": "p:rock-acid-2@earth", "w_kin": "p:link-royal-2@nature", "w_bramble": "p:vines-acid-2@nature",
    "w_mend": "p:leaf-jade-2@nature", "w_swarm": "p:fire-arrows-jade-2@poison", "w_bark": "e:30@nature",
    "w_howl": "e:13@earth", "w_stampede": "p:wild-eerie-2@earth", "w_warden": "e:25@poison",
    "w_eagle": "h:48@earth|p:wind-sky-1", "w_wolf": "s:p19@earth",
    "w_boar": "h:38@earth|p:fog-air-1", "w_bearpal": "h:36@earth|p:wild-jade-1",
    "w_tiger": "h:42@earth|p:fog-orange-1", "w_gorilla": "s:mobiszon997@earth",
    # The four more every class but the Wildcaller gained
    "v_berserk": "q:59@blood", "v_axes": "q:52@earth", "v_orders": "s:sztandar wojenny@blood",
    "v_warcry": "s:moooob28@blood",
    "o_fist": "q:2@holy", "o_meditation": "e:5@holy", "o_salvation": "s:odpornosc na magie@holy", "o_dawnline": "q:12@holy",
    "e_brazier": "l:44@fire", "e_spike": "q:99@cold", "e_ball": "l:33@light", "e_mantle": "e:48@light",
    "g_burst": "h:13@bone|p:fog-blue-1", "g_decay": "l:1@shadow", "g_ghoul": "s:mobiszon999@bone",
    "g_knight": "s:mobeK1S@cold",
    "s_vital": "q:95@steel", "s_shock": "q:5@light", "s_tough": "s:a10@shadow", "s_shadowfall": "q:85@cold",
    "n_tiger": "q:98@steel", "n_firedance": "l:16@fire", "n_daze": "e:35@shadow", "n_viper": "q:13@poison",
}
CPX = {"k": "Free-RPG-Skill-Icons-for-Knight", "e": "free-rpg-night-elf-skill-icons",
       "l": "rpg-warlock-skill-icons"}


def painterly_index(root):
    out = {}
    for f in glob.glob(os.path.join(root, "**", "*.png"), recursive=True):
        if "__MACOSX" not in f:
            out[os.path.basename(f)[:-4]] = f
    return out


def tone(rgb, name):
    ramp = np.array(TONES[name], np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32) / 255
    # (stretched so every picture uses the whole ramp)
    lo, hi = np.percentile(lum, 2), np.percentile(lum, 99.5)
    # (and the middle tones lowered, so a bright ground stays behind what it shows)
    t = np.clip((lum - lo) / max(hi - lo, 1e-3), 0, 1) ** 1.3 * (len(ramp) - 1)
    i = np.minimum(t.astype(int), len(ramp) - 2)
    f = (t - i)[..., None]
    mapped = ramp[i] * (1 - f) + ramp[i + 1] * f
    return mapped


def grade(rgb):
    lum = (rgb @ np.array([0.299, 0.587, 0.114], np.float32))[..., None]
    rgb = lum + (rgb - lum) * 0.8
    n = rgb.shape[0]
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / (n - 1) * 2 - 1
    r = np.sqrt(xx ** 2 + yy ** 2) / np.sqrt(2)
    rgb = rgb * (1 - 0.45 * np.clip((r - 0.45) / 0.55, 0, 1) ** 1.6)[..., None] * 0.94
    return np.clip(rgb, 0, 255)


def load(src, packs):
    """A picture (RGB, CELL square, as floats) and its cover (0..1)."""
    kind, name = src.split(":")
    if kind == "p":
        im = Image.open(packs["p"][name])
    elif kind in CPX:
        im = Image.open(os.path.join(packs["c"], CPX[kind], "PNG", name + ".png"))
    elif kind == "h":
        # (a little smaller than the cell, so the picture it is set on shows round it)
        g = Image.open(os.path.join(packs["h"], "PNG", "without background", name + ".png")).convert("RGBA")
        k = round(g.width * 0.84)
        im = Image.new("RGBA", g.size, (0, 0, 0, 0))
        im.alpha_composite(g.resize((k, k), Image.LANCZOS), ((g.width - k) // 2, (g.height - k) // 2))
    elif kind == "s":
        im = Image.open(os.path.join(packs["s"], name + ".jpg"))
    else:
        im = Image.open(os.path.join(packs["q"], name + ".png"))
        w, h = im.size
        im = im.crop((round(w * 0.09), round(h * 0.09), round(w * 0.91), round(h * 0.91)))
    im = im.convert("RGBA").resize((CELL, CELL), Image.LANCZOS)
    a = np.asarray(im, np.float32)
    return a[..., :3], a[..., 3:] / 255


def picture(spec, packs):
    src, _, under = spec.partition("|")
    src, _, tn = src.partition("@")
    rgb, cover = load(src, packs)
    if under:
        # (a hunting icon on a dimmed painterly one)
        back = load(under, packs)[0] * 0.42
        rgb = rgb * cover + back * (1 - cover)
    return grade(tone(rgb, tn))


def main():
    packs = {"p": painterly_index(sys.argv[1]), "c": sys.argv[2], "h": sys.argv[3], "s": sys.argv[4],
             "q": sys.argv[5]}
    cells = {k: picture(v, packs) for k, v in ICONS.items()}
    keys = list(cells)
    rows = (len(keys) + COLS - 1) // COLS
    atlas = np.zeros((rows * CELL, COLS * CELL, 3), np.float32)
    index = {}
    for i, k in enumerate(keys):
        x, y = i % COLS, i // COLS
        atlas[y * CELL:(y + 1) * CELL, x * CELL:(x + 1) * CELL] = cells[k]
        index[k] = i
    Image.fromarray(atlas.astype(np.uint8)).save(OUT_IMG, "WEBP", quality=86, method=6)
    with open(OUT_JS, "w") as f:
        f.write("// Generated by tools/build_skill_icons.py. Do not edit by hand.\n")
        f.write("export const SKILL_ICONS = %s;\n" % json.dumps(
            {"img": "sk_icons", "cell": CELL, "cols": COLS, "w": COLS * CELL, "h": rows * CELL, "at": index},
            separators=(",", ":")))
    print("skill icons:", len(keys), OUT_IMG)


if __name__ == "__main__":
    main()
