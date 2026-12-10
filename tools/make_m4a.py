#!/usr/bin/env python3
"""Writes an AAC (.m4a) copy beside every OGG sound of the web game, for Safari.

Safari on iPhones and iPads before iOS 17.4 cannot decode Ogg Vorbis at all, and up to 18.3 only in
part: there the game played in silence. web/js/audio.js asks for the .m4a copy where the browser
says it cannot play Vorbis, or where decoding the .ogg fails.

Usage: python3 tools/make_m4a.py [--force]
Needs ffmpeg (its own AAC encoder). Only re-encodes: same sounds, same length, same level. The MP4
edit list ffmpeg writes trims the encoder's lead-in and tail, so the loops (music, ambience) still
join without a gap. A copy newer than its .ogg is left as it is unless --force is given.
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIRS = {"sound": "96k", "steps": "96k", "ambience": "80k", "music": "96k"}
force = "--force" in sys.argv

made = kept = 0
for d, rate in DIRS.items():
    base = os.path.join(ROOT, "web", "assets", d)
    for name in sorted(os.listdir(base)):
        if not name.endswith(".ogg"):
            continue
        src = os.path.join(base, name)
        dst = src[:-4] + ".m4a"
        if not force and os.path.exists(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
            kept += 1
            continue
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-map_metadata", "-1", "-vn",
                        "-c:a", "aac", "-b:a", rate, "-movflags", "+faststart", dst], check=True)
        made += 1
print(f"m4a: {made} written, {kept} already current")
