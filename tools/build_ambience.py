#!/usr/bin/env python3
"""Re-encodes the browser version's ambient sound beds into web/assets/ambience.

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


def main():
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
