#!/usr/bin/env python3
"""Import the ChatGPT art/audio pack into res://art and res://audio.

Usage: python3 tools/import_art.py <pack_dir> [repo_dir]

Reproducible: reads <pack_dir>/art.csv, tiles.csv and the per-batch CSVs, takes the
centre pixel of every scale x scale block (nearest-neighbour), keys out solid
RGB 255,0,255 (and near-magenta), and writes game-sized files. Prints a quality report.
"""
import csv, os, shutil, sys
from PIL import Image

pack = sys.argv[1]
repo = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(__file__), "..")
ART = os.path.join(repo, "art")
report = []

def load(rel):
    return Image.open(os.path.join(pack, rel)).convert("RGBA")

def key_magenta(im):
    px = im.load()
    w, h = im.size
    leftovers = 0
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if (r, g, b) == (255, 0, 255) or (r > 235 and b > 235 and g < 30):
                px[x, y] = (0, 0, 0, 0)
            elif r > 200 and b > 200 and g < 80:
                leftovers += 1
    return leftovers

def down(im, scale):
    """Nearest-neighbour reduction by an integer factor, sampling the block centre.
    Returns (image, fraction_of_non_uniform_blocks)."""
    if scale == 1:
        return im.copy(), 0.0
    w, h = im.size[0] // scale, im.size[1] // scale
    out = Image.new("RGBA", (w, h))
    src, dst = im.load(), out.load()
    c = scale // 2
    bad = 0
    for y in range(h):
        for x in range(w):
            p = src[x * scale + c, y * scale + c]
            dst[x, y] = p
            if scale > 1 and (src[x * scale, y * scale] != p or src[x * scale + scale - 1, y * scale + scale - 1] != p):
                bad += 1
    return out, bad / float(w * h)

def save(im, rel):
    path = os.path.join(ART, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, optimize=True)

def sheet(rel, scale):
    im = load(rel)
    left = key_magenta(im)
    out, bad = down(im, scale)
    # alpha cleanup after down-sampling: only 0 or 255
    px = out.load()
    for y in range(out.size[1]):
        for x in range(out.size[0]):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, 255 if a > 127 else 0) if a else (0, 0, 0, 0)
    if bad > 0.02 or left:
        report.append("%s: %.1f%% non-uniform blocks, %d near-magenta px" % (rel, bad * 100, left))
    return out

rows = list(csv.DictReader(open(os.path.join(pack, "art.csv"))))
tiles = list(csv.DictReader(open(os.path.join(pack, "tiles.csv"))))

# ---- tiles: 4 variants (columns) per row, 16 x 16 ----
for t in tiles:
    im = sheet("art/" + {"tiles_natural_1.png": "Batch_02", "tiles_natural_2.png": "Batch_02",
                         "tiles_nature_trees_mushroom.png": "Batch_03", "tiles_building_1.png": "Batch_03",
                         "tiles_building_2.png": "Batch_03"}[t["sheet"]] + "/" + t["sheet"], 8) \
        if t["sheet"] not in globals().setdefault("_c", {}) else globals()["_c"][t["sheet"]]
    globals()["_c"][t["sheet"]] = im
    r = int(t["row"]) - 1
    save(im.crop((0, r * 16, 64, r * 16 + 16)), "tiles/%s.png" % t["id"])

# ---- objects: crop table (native pixels, scale 6) ----
for n, sh in ((1, "objects_1.png"), (2, "objects_2.png")):
    im = sheet("art/Batch_04/" + sh, 6)
    for r in list(csv.reader(open(os.path.join(pack, "art/Batch_04/objects.csv"))))[1:]:
        if int(r[0]) != n:
            continue
        x, y, w, h = (int(v) for v in r[2:6])
        save(im.crop((x, y, x + w, y + h)), "objects/%s.png" % r[1])

# ---- sheets copied whole (downscaled) ----
def whole(rel, scale, dest):
    save(sheet(rel, scale), dest)

whole("art/Batch_05/player_body.png", 6, "player/body.png")
whole("art/Batch_05/player_arm.png", 16, "player/arm.png")
whole("art/Batch_06/warden_elm.png", 6, "npc/warden_elm.png")
for r in rows:
    f = r["file"]; sc = int(r["scale"]); b = int(r["batch"]); name = os.path.splitext(os.path.basename(f))[0]
    if 7 <= b <= 10:
        whole(f, sc, "creatures/%s.png" % name)
    elif b == 11:
        whole(f, sc, "boss/%s.png" % name)
    elif b == 15 and name == "logo":
        whole(f, sc, "ui/logo.png")
    elif b == 16:
        whole(f, sc, "fx/%s.png" % name)
    elif b == 17:
        whole(f, sc, ("sky/%s.png" if name in ("sun", "moon", "clouds", "stars") else "bg/%s.png") % name.replace("bg_", ""))

# ---- items: 6 columns x 4 rows of 32 x 32, ids from the CSVs ----
for n in range(1, 7):
    folder = {1: "Batch_12", 2: "Batch_12", 3: "Batch_13", 4: "Batch_13", 5: "Batch_14", 6: "Batch_14"}[n]
    im = sheet("art/%s/items_%d.png" % (folder, n), 4)
    for r in csv.DictReader(open(os.path.join(pack, "art/%s/items_%d.csv" % (folder, n)))):
        s = int(r["slot"]) - 1
        cx, cy = (s % 6) * 32, (s // 6) * 32
        save(im.crop((cx, cy, cx + 32, cy + 32)), "items/%s.png" % r["id"])

# ---- UI crops ----
cache = {}
for r in csv.DictReader(open(os.path.join(pack, "art/Batch_15/ui.csv"))):
    sh = r["file"] if r["file"].endswith(".png") else r["file"]
    key = r["file"]
    if key not in cache:
        cache[key] = sheet("art/Batch_15/%s.png" % key, int(r["scale"]))
    x, y, w, h = (int(r[k]) for k in ("x", "y", "w", "h"))
    save(cache[key].crop((x, y, x + w, y + h)), "ui/%s.png" % r["part"])

# ---- audio ----
for sub in ("music", "sfx", "ambient"):
    dst = os.path.join(repo, "audio", sub)
    os.makedirs(dst, exist_ok=True)
    for f in sorted(os.listdir(os.path.join(pack, sub))):
        if f.endswith(".ogg"):
            shutil.copy(os.path.join(pack, sub, f), os.path.join(dst, f))
shutil.copy(os.path.join(pack, "audio.csv"), os.path.join(repo, "audio", "audio_index.csv"))

# ---- data/sprites.json: frame sizes and used-frame counts per sheet (read by game/sprites.gd) ----
import json
sprites = {"creatures": {}, "boss": {}}
for r in rows:
    b = int(r["batch"]); name = os.path.splitext(os.path.basename(r["file"]))[0]
    if 7 <= b <= 10 or b == 11:
        entry = {"w": int(r["cell_width"]), "h": int(r["cell_height"]), "cols": int(r["columns"]),
                 "rows": [int(v) for v in r["used_per_row"].split()]}
        (sprites["boss"] if b == 11 else sprites["creatures"])[name] = entry
with open(os.path.join(repo, "data", "sprites.json"), "w") as fh:
    json.dump(sprites, fh, indent=1)

print("\n".join(report) if report else "no quality warnings")
