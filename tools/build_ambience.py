#!/usr/bin/env python3
"""Re-encodes the browser version's ambient sound beds into web/assets/ambience, and the hero's
footsteps on each kind of ground into web/assets/steps.

Usage: python3 tools/build_ambience.py <downloads dir>

<downloads dir> holds the files listed below as downloaded from OpenGameArt (all CC0; see
CREDITS.md). Nothing is synthesised: each file is made mono, levelled to the same loudness and
re-encoded to OGG Vorbis. Loops are kept whole so that their seams still meet.
Needs ffmpeg with libvorbis.
"""
import os
import subprocess
import sys

SRC = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "web", "assets", "ambience")

# name -> (source file, loudness in LUFS)
BEDS = {
    "rain": ("amb_rain_loop_1.ogg", -30),          # AMB Rain Loop 1 (kresiek-the-furry)
    "cave": ("dungeon_ambient_1_0.ogg", -30),      # Loopable Dungeon Ambience (jaggedstone)
    "wind": ("wind%20woosh%20loop.ogg", -30),      # wind whoosh loop (sketchman3)
    "fire": ("fire.wav", -27),                     # Fireplace Sound loop (pagdev)
    "wave1": ("wave_01_cc0-18363__jasinski__alkaibeach.flac", -29),   # Beach Ocean Waves (qubodup)
    "wave2": ("wave_02_cc0-18363__jasinski__alkaibeach.flac", -29),
}


# Footsteps: surface -> source files (in <downloads dir>), each written as <surface><n>.ogg.
FZ = "fantozzi/Fantozzi-footsteps/ogg/Fantozzi-"     # Fantozzi's Footsteps (qubodup)
SN = "snow/Corsica_S-Walking_in_Snow/Corsica_S-Walking_on_snow_covered_gravel_"   # 42 Snow and Gravel Footsteps (qubodup)
KD = "kdd/"                                          # Different steps on wood, stone, leaves, gravel and mud (tinyworlds)
STEPS = {
    "stone": [FZ + n + ".ogg" for n in ("StoneL1", "StoneR1", "StoneL2", "StoneR2", "StoneL3", "StoneR3")],
    "sand": [FZ + n + ".ogg" for n in ("SandL1", "SandR1", "SandL2", "SandR2", "SandL3", "SandR3")],
    "snow": [SN + "%02d.flac" % i for i in (1, 2, 3, 4, 5, 6)],
    "leaves": [KD + "leaves01.ogg", KD + "leaves02.ogg", KD + "mud02.ogg"],
}
STEPS_OUT = os.path.join(ROOT, "web", "assets", "steps")


def main():
    os.makedirs(STEPS_OUT, exist_ok=True)
    for surface, files in STEPS.items():
        for i, fn in enumerate(files, 1):
            dst = os.path.join(STEPS_OUT, f"{surface}{i}.ogg")
            # One step: the first 0.45 s, faded out, peaks brought to the same height.
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(SRC, fn), "-ac", "1", "-ar", "32000",
                            "-af", "atrim=0:0.45,afade=t=out:st=0.33:d=0.12,loudnorm=I=-22:TP=-3",
                            "-c:a", "libvorbis", "-q:a", "2", dst], check=True)
        print(surface, len(files), "steps")
    os.makedirs(OUT, exist_ok=True)
    for name, (fn, lufs) in BEDS.items():
        src = os.path.join(SRC, fn)
        dst = os.path.join(OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-ac", "1", "-ar", "32000",
                        "-af", f"loudnorm=I={lufs}:TP=-3:LRA=11",
                        "-c:a", "libvorbis", "-q:a", "0", dst], check=True)
        print(name, os.path.getsize(dst) // 1024, "KB")


if __name__ == "__main__":
    main()
