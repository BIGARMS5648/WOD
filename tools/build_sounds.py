#!/usr/bin/env python3
"""Converts the sound effects listed below to OGG (web/assets/sound) and writes web/lua/game/Sounds.lua.

Usage: python3 tools/build_sounds.py <sound packs dir> [<flare-game checkout>] [--only key,key...]

With the Flare checkout given, its soundtrack is re-encoded into web/assets/music as well.
With --only, just those sounds are converted again and every other file is left as it is.

<sound packs dir> holds the extracted packs listed in CREDITS.md under these folder names:
  x_rpg_sound_pack  RPG Sound Pack (HaelDB)
  x_rpg80           80 CC0 RPG SFX (NoirPhantom89)
  x_creature80      80 CC0 creature SFX (Chasersgaming)
  x_fantasy         Fantasy Sound Effects Library (WolfTech)
  x_kenney50        50 RPG sound effects (Kenney)
  x_vb_effort       Effort Sounds Male (VoiceBosch)
  x_vb_damage       Damage Sounds Male (VoiceBosch)
  x_vb_death        Death Sounds Male (VoiceBosch)
  x_fgrunt          Female Gruntwork 1 (PlumpDev): one recording, cut by start and length below
  x_fdying          Dying Voices - Female - RPG (Sky Rae for Galacti-Chron)
Needs ffmpeg with libvorbis. Nothing is synthesised: files are trimmed, levelled and re-encoded.
"""
import os
import subprocess
import sys

PACKS = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "web", "assets", "sound")
MUSIC_OUT = os.path.join(ROOT, "web", "assets", "music")
LUA = os.path.join(ROOT, "web", "lua", "game", "Sounds.lua")

R = "x_rpg_sound_pack/RPG Sound Pack/"
F = "x_fantasy/Fantasy Sound Library/Wav/"
N = "x_rpg80/"
C = "x_creature80/"
K = "x_kenney50/OGG/"
VE = "x_vb_effort/"
VD = "x_vb_damage/"
VX = "x_vb_death/"
FG = "x_fgrunt/FEMALE_Gruntwork_1.mp3"
FD = "x_fdying/"
FL = "@flare/"

# The pieces of the female grunt recording, by number: (start, length) in seconds.
FGP = {1: (0.19, 0.46), 2: (1.06, 0.65), 3: (2.15, 0.72), 4: (3.38, 0.47), 5: (4.33, 0.47), 8: (7.30, 0.50),
       9: (8.28, 0.52), 10: (9.39, 0.86), 12: (11.81, 0.84), 13: (13.29, 0.59), 14: (14.49, 0.38),
       15: (15.41, 0.43), 16: (16.29, 0.41), 18: (18.25, 1.26), 19: (20.42, 1.11), 20: (22.57, 0.96),
       21: (24.20, 0.83), 22: (25.88, 1.12), 25: (29.44, 0.29), 26: (30.10, 0.34), 27: (30.91, 0.28),
       28: (31.54, 0.30), 29: (32.15, 0.36), 32: (33.92, 0.24), 35: (35.34, 0.23), 36: (35.91, 0.28)}


def fg(*nums):
    return [(FG,) + FGP[n] for n in nums]          # files from the Flare checkout's soundfx (second argument), CC-BY-SA 3.0
FE = FL + "enemies/"

# key -> (variants, longest length kept in seconds, level in dB relative to the rest)
SOUNDS = {
    # the hero's own actions
    "swing":    ([R + "battle/swing.wav", R + "battle/swing2.wav", R + "battle/swing3.wav"], 0.6, -3),
    "hit":      ([K + "chop.ogg", K + "knifeSlice.ogg", K + "knifeSlice2.ogg", N + "blade_01.ogg"], 0.6, -2),
    "shoot":    ([K + "drawKnife1.ogg", K + "drawKnife2.ogg", K + "drawKnife3.ogg"], 0.6, -4),
    "cast":     ([R + "battle/magic1.wav", N + "spell_01.ogg", N + "spell_02.ogg"], 1.2, -4),
    "fire":     ([N + "spell_fire_01.ogg", N + "spell_fire_02.ogg", N + "spell_fire_03.ogg", N + "spell_fire_04.ogg"], 1.2, -4),
    "frost":    ([F + "Spell_01.wav", F + "Spell_04.wav"], 1.4, -5),
    "shock":    ([F + "Spell_00.wav", F + "Spell_03.wav"], 1.4, -5),
    "boom":     ([N + "spell_fire_05.ogg", N + "spell_fire_06.ogg", N + "spell_fire_07.ogg"], 1.4, -2),
    "quake":    ([N + "stones_01.ogg", N + "stones_02.ogg", N + "stones_03.ogg", N + "stones_04.ogg"], 1.2, -1),
    "buff":     ([F + "Spell_02.wav"], 1.6, -6),
    "curse":    ([R + "NPC/shade/shade3.wav", R + "NPC/shade/shade7.wav"], 1.4, -6),
    "heal":     ([R + "inventory/bubble2.wav", R + "inventory/bubble3.wav"], 1.2, -4),
    "blink":    ([R + "battle/spell.wav"], 0.9, -7),
    "summon":   ([R + "NPC/shade/shade1.wav", R + "NPC/shade/shade12.wav"], 1.4, -6),
    "trap":     ([F + "Trap_00.wav", F + "Trap_01.wav", F + "Trap_02.wav"], 1.0, -4),
    "block":    ([N + "metal_01.ogg", N + "metal_02.ogg", N + "metal_03.ogg"], 0.7, -4),
    "death":    ([F + "Jingle_Lose_00.wav"], 4.0, -5),
    # the hero's voice: a breath on a swing, a shout on a heavy blow, pain, and dying
    "effort":   ([VE + "%02d._effort_grunt_male.wav" % i for i in (1, 3, 6, 9, 10, 12, 22, 28)], 0.65, -7),
    "shout":    ([VE + "%02d._effort_grunt_male.wav" % i for i in (5, 8, 14, 20, 35)], 1.2, -5),
    "hurt":     ([VD + "%02d._damage_grunt_male.wav" % i for i in (1, 4, 10, 14, 15, 16, 18, 22)], 0.9, -6),
    "grunt":    ([VD + "%02d._damage_grunt_male.wav" % i for i in (3, 5, 7, 8, 9, 13, 20)], 1.0, -3),
    "dying":    ([VX + "%02d._death_groan_male.wav" % i for i in (1, 2, 5, 7, 8)], 2.6, -2),
    # ... and for the heroines (Emberweaver, Stalker, Nightblade)
    "effort_f": (fg(25, 26, 27, 28, 29, 32, 35, 36), 0.65, -7),
    "shout_f":  (fg(12, 18, 19, 22), 1.3, -5),
    "hurt_f":   (fg(2, 4, 5, 8, 13, 14, 15, 16), 0.9, -6),
    "grunt_f":  (fg(1, 3, 9, 21), 1.0, -3),
    "dying_f":  ([FD + "DEATH -- HIgh dying noise.mp3"] + fg(10, 20), 2.6, -2),
    # monsters
    "die_beast":  ([N + "creature_die_01.ogg", N + "creature_hurt_01.ogg", N + "creature_hurt_02.ogg"], 1.1, -5),
    "die_undead": ([R + "NPC/shade/shade2.wav", R + "NPC/shade/shade5.wav", R + "NPC/shade/shade9.wav"], 1.2, -7),
    "die_slime":  ([R + "NPC/slime/slime1.wav", R + "NPC/slime/slime4.wav", R + "NPC/slime/slime7.wav"], 1.0, -5),
    "die_goblin": ([F + "Goblin_00.wav", F + "Goblin_02.wav", F + "Goblin_04.wav"], 1.0, -5),
    "die_brute":  ([R + "NPC/ogre/ogre1.wav", R + "NPC/ogre/ogre3.wav", R + "NPC/giant/giant2.wav"], 1.3, -5),
    "die_bug":    ([C + "bug_01.ogg", C + "bug_03.ogg", R + "NPC/beetle/bite-small2.wav"], 0.9, -5),
    "roar":       ([C + "roar_01.ogg", C + "roar_02.ogg", C + "roar_03.ogg", N + "creature_roar_01.ogg"], 1.4, -3),
    "boss":       ([F + "Dragon_Growl_00.wav", F + "Dragon_Growl_01.wav"], 3.0, -2),
    # a monster's cry as it strikes, by kind (heard from where it stands)
    "atk_beast":  ([R + "NPC/gutteral beast/mnstr%d.wav" % i for i in (2, 4, 6, 8, 11, 13)], 0.8, -10),
    "atk_undead": ([R + "NPC/shade/shade%d.wav" % i for i in (4, 10, 11, 13, 14, 15)], 1.0, -11),
    "atk_slime":  ([R + "NPC/slime/slime%d.wav" % i for i in (2, 3, 5, 6, 8, 9)], 0.6, -10),
    "atk_goblin": ([C + "troll_01.ogg", C + "troll_02.ogg", C + "troll_03.ogg", C + "grunt_02.ogg", C + "grunt_04.ogg"], 0.8, -10),
    "atk_brute":  ([R + "NPC/ogre/ogre%d.wav" % i for i in (2, 4, 5)] + [R + "NPC/giant/giant%d.wav" % i for i in (1, 3, 4)], 0.8, -9),
    "atk_bug":    ([R + "NPC/beetle/bite-small.wav", R + "NPC/beetle/bite-small3.wav", C + "bug_02.ogg", C + "bug_04.ogg"], 0.6, -10),
    # loot and gear
    "coins":    ([R + "inventory/coin.wav", R + "inventory/coin2.wav", R + "inventory/coin3.wav", N + "item_coins_01.ogg"], 0.7, -5),
    "pick":     ([R + "inventory/cloth.wav", R + "inventory/wood-small.wav", R + "inventory/metal-small1.wav"], 0.7, -5),
    "gem":      ([N + "item_gem_01.ogg", N + "item_gem_02.ogg"], 0.9, -3),
    "prize":    ([N + "item_gem_03.ogg", N + "item_gem_04.ogg"], 1.2, 0),
    "potion":   ([R + "inventory/bottle.wav", R + "inventory/bubble.wav"], 0.9, -4),
    "equip":    ([R + "inventory/chainmail1.wav", R + "inventory/chainmail2.wav", R + "inventory/armor-light.wav"], 0.9, -4),
    "anvil":    ([R + "inventory/metal-ringing.wav"], 1.2, -4),
    # things landing on the ground, by what they are made of
    "drop_metal":  ([R + "inventory/metal-small1.wav", R + "inventory/metal-small2.wav", R + "inventory/metal-small3.wav", K + "metalPot1.ogg"], 0.6, -7),
    "drop_cloth":  ([K + "dropLeather.ogg", R + "inventory/cloth-heavy.wav", K + "handleSmallLeather.ogg"], 0.6, -7),
    "drop_ring":   ([R + "inventory/beads.wav", K + "metalClick.ogg"], 0.6, -7),
    "drop_potion": ([R + "inventory/bottle.wav"], 0.5, -8),
    "trade":    ([K + "handleCoins.ogg", K + "handleCoins2.ogg"], 0.9, -4),
    "chest":    ([N + "lock_01.ogg", N + "lock_02.ogg", K + "doorOpen_1.ogg"], 0.9, -3),
    # the wider game
    "level":    ([F + "Jingle_Achievement_00.wav"], 3.6, -4),
    "quest":    ([F + "Jingle_Win_00.wav"], 3.5, -6),
    "portal":   ([N + "misc_01.ogg", N + "misc_02.ogg"], 1.4, -5),
    "click":    ([R + "interface/interface1.wav", R + "interface/interface2.wav"], 0.4, -8),
    "open":     ([F + "Inventory_Open_00.wav", F + "Inventory_Open_01.wav"], 0.8, -7),
    "page":     ([K + "bookFlip1.ogg", K + "bookFlip2.ogg", K + "bookFlip3.ogg"], 0.7, -5),
    "learn":    ([K + "bookOpen.ogg", N + "book_01.ogg"], 0.9, -4),
    "deny":     ([R + "interface/interface6.wav"], 0.5, -8),
    # weight of blows: flesh struck, a heavy crit, a body torn apart, the hero's own grunt, steps
    "flesh":    ([FE + "zombie_hit.ogg", FE + "goblin_hit.ogg", FE + "minotaur_hit.ogg", FE + "antlion_hit.ogg"], 0.6, -3),
    "bone":     ([FE + "skeleton_hit.ogg", FE + "grave_hit.ogg"], 0.6, -3),
    "crit":     ([FL + "melee_attack_2.ogg", FL + "melee_attack_3.ogg", FL + "powers/block.ogg"], 0.7, 0),
    "gib":      ([FE + "zombie_critdie.ogg", FE + "minotaur_critdie.ogg", FE + "antlion_critdie.ogg"], 1.2, -2),
    "shatter":  ([FE + "skeleton_critdie.ogg"], 1.2, -2),
    "slam":     ([FL + "powers/quake.ogg"], 1.5, 0),
}


def convert(src, dst, keep, gain, start=0.0):
    # Mono, levelled to a common loudness and then offset, with a short fade so a trimmed tail does not click.
    fade = max(0.05, min(0.25, keep * 0.3))
    af = ("aformat=channel_layouts=mono,atrim=%.2f:%.2f,asetpts=PTS-STARTPTS,loudnorm=I=-18:TP=-2:LRA=11,volume=%ddB,"
          "afade=t=out:st=%.2f:d=%.2f") % (start, start + keep, gain, max(0, keep - fade), fade)
    cmd = ["ffmpeg", "-v", "error", "-y", "-i", src, "-map_metadata", "-1", "-vn", "-af", af, "-ar", "44100", "-c:a", "libvorbis", "-q:a", "3", dst]
    subprocess.run(cmd, check=True)


# Background music: key -> track of the Flare soundtrack (mods/fantasycore/music), CC-BY-SA 3.0.
MUSIC = {
    "title": "title_theme", "town": "town_theme", "wild": "overworld_theme", "cave": "cave_theme",
    "dungeon": "dungeon_theme", "boss": "boss_theme", "abyss": "unrest_theme",
}


def build_music(flare):
    out = MUSIC_OUT
    os.makedirs(out, exist_ok=True)
    total = 0
    for key in sorted(MUSIC):
        src = os.path.join(flare, "mods", "fantasycore", "music", MUSIC[key] + ".ogg")
        dst = os.path.join(out, key + ".ogg")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-af", "loudnorm=I=-23:TP=-2:LRA=11",
                        "-ar", "44100", "-ac", "2", "-c:a", "libvorbis", "-q:a", "1", dst], check=True)
        total += os.path.getsize(dst)
    print("%d music tracks, %.1f MB" % (len(MUSIC), total / 1048576))
    return sorted(MUSIC)


def main():
    only = None
    if "--only" in sys.argv:
        i = sys.argv.index("--only")
        only = set(sys.argv[i + 1].split(","))
        del sys.argv[i:i + 2]
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if only is None or any(f.startswith(k) and f[len(k):-4].isdigit() for k in only):
            os.remove(os.path.join(OUT, f))
    lines = ["-- Generated by tools/build_sounds.py. Do not edit by hand.",
             "-- Sound effects: key = number of variants (files are Sound\\\\<key><n>.ogg).",
             "local ADDON, ns = ...", "ns.SOUNDS = {"]
    total = 0
    for key in sorted(SOUNDS):
        files, keep, gain = SOUNDS[key]
        lines.append("    %s = %d," % (key, len(files)))
        if only is not None and key not in only:
            continue
        for i, rel in enumerate(files, 1):
            start, length = 0.0, keep
            if isinstance(rel, tuple):
                rel, start, length = rel[0], rel[1], min(keep, rel[2])
            if rel.startswith(FL):
                if len(sys.argv) < 3:
                    sys.exit("sound %s needs the Flare checkout as the second argument" % key)
                src = os.path.join(sys.argv[2], "mods", "fantasycore", "soundfx", rel[len(FL):])
            else:
                src = os.path.join(PACKS, rel)
            dst = os.path.join(OUT, "%s%d.ogg" % (key, i))
            convert(src, dst, length, gain, start)
            total += os.path.getsize(dst)
    lines += ["}"]
    music = None
    if len(sys.argv) > 2 and only is None:
        music = build_music(sys.argv[2])
    elif os.path.isdir(MUSIC_OUT):
        music = sorted(MUSIC)
    if music:
        lines += ["-- Background music (files are Music\\<key>.ogg).", "ns.MUSIC = {"]
        lines += ["    %s = true," % k for k in music]
        lines += ["}"]
    lines += [""]
    with open(LUA, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print("%d sounds, %d files, %.0f KB" % (len(SOUNDS), sum(len(v[0]) for v in SOUNDS.values()), total / 1024))


if __name__ == "__main__":
    main()
