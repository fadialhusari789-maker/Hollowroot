#!/usr/bin/env python3
"""Copy the procedural audio_v2 pack into res://audio and register it in data/audio.json.
usage: tools/import_audio_v2.py /mnt/project-files/hollowroot/audio_v2
Idempotent. Variant files name_1, name_2... become one event key with several variants.
Hand-written routing (maps) lives in data/audio.json under "maps" and is not touched here."""
import json, os, re, shutil, sys
src = sys.argv[1]
repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cfgp = os.path.join(repo, "data", "audio.json")
cfg = json.load(open(cfgp))
for sub in ("sfx", "ambient", "music"):
    os.makedirs(os.path.join(repo, "audio", sub), exist_ok=True)
    for f in sorted(os.listdir(os.path.join(src, sub))):
        if f.endswith(".ogg"):
            shutil.copy(os.path.join(src, sub, f), os.path.join(repo, "audio", sub, f))
            stem = f[:-4]
            if sub == "sfx":
                name = stem[4:]
                key = re.sub(r"_\d+$", "", name)
                lst = cfg["sfx"].setdefault(key, [])
                if name not in lst:
                    lst.append(name)
            elif sub == "ambient":
                cfg["ambient"].setdefault(stem[4:], {"file": "ambient/" + stem, "loop": True})
            else:
                cfg["music"].setdefault(stem[6:], {"file": "music/" + stem, "loop": True})
json.dump(cfg, open(cfgp, "w"), indent=1)
print("sfx keys", len(cfg["sfx"]), "ambient", len(cfg["ambient"]), "music", len(cfg["music"]))
