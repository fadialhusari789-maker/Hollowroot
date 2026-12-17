#!/usr/bin/env python3
"""Rebuilds data/audio.json (event key -> variant files) from audio/ after import_art.py.
Usage: python3 tools/make_audio_map.py [repo_dir]"""
import os, re, json, csv, sys
repo = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..")
os.chdir(repo)
sfx = {}
for f in sorted(x for x in os.listdir("audio/sfx") if x.endswith(".ogg")):
    n = f[4:-4]
    sfx.setdefault(re.sub(r"_\d+$", "", n), []).append(n)
loops = {r["file"]: r["loop"] == "yes" for r in csv.DictReader(open("audio/audio_index.csv"))}
music = {f[6:-4]: {"file": "music/" + f[:-4], "loop": loops.get("music/" + f, False)} for f in sorted(x for x in os.listdir("audio/music") if x.endswith(".ogg"))}
amb = {f[4:-4]: {"file": "ambient/" + f[:-4], "loop": True} for f in sorted(x for x in os.listdir("audio/ambient") if x.endswith(".ogg"))}
old = json.load(open("data/audio.json")) if os.path.exists("data/audio.json") else {}
d = {"_doc": old.get("_doc", ""), "volumes_db": old.get("volumes_db", {"music": -8.0, "ambient": -16.0, "blight_layer": -14.0, "sfx": -4.0}),
     "music": music, "ambient": amb, "sfx": sfx}
json.dump(d, open("data/audio.json", "w"), indent=1)
