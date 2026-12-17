#!/usr/bin/env python3
"""Imports Gemini's loose sprite images (second batch, step 6c) into art/gemini/.

Usage: python3 tools/import_gemini_png.py <dir with img_NN_*.jpg|png> [repo_dir] [--catalog <catalog.pdf>]

* With --catalog, every image is compared with the first catalog's sheets and duplicates are skipped.
* Cuts props (dungeon, library, vault/shrine/hut), bosses (Tome Guardian, Coral Golem), the Spider, the Fox,
  projectile / effect strips (water orb, arrow, web, rune coin, smoke, parchment, wave), the mushroom
  parallax background and the tile sample into art/gemini/<set>/<name>.png and updates art/gemini/index.json.
* Builds art/fx/ember_bolt.png (the Ember Staff bolt) from the Gemini fire sheet (needs tools/import_gemini.py run first).
Magenta #FF00FF is keyed out. img_07 (a phone screenshot) is ignored.
"""
import glob, json, os, subprocess, sys, tempfile
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gemini_lib import key_magenta, downscale, bbox

args = [a for a in sys.argv[1:]]
catalog = None
if "--catalog" in args:
    i = args.index("--catalog")
    catalog = args[i + 1]
    del args[i:i + 2]
src = args[0]
repo = args[1] if len(args) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ART = os.path.join(repo, "art")
files = {int(os.path.basename(f)[4:6]): f for f in glob.glob(os.path.join(src, "img_*"))}
report = []

# ---- duplicate check against catalog 1
if catalog:
    tmp = tempfile.mkdtemp(prefix="gemini_cat_")
    subprocess.check_call(["pdfimages", "-all", catalog, os.path.join(tmp, "img")])
    old = [f for f in sorted(glob.glob(os.path.join(tmp, "img-*.jpg"))) if Image.open(f).width > 500]

    def sig(f):
        return np.asarray(Image.open(f).convert("L").resize((64, 48), Image.BOX), np.float32)
    osig = {f: sig(f) for f in old}
    dups = set()
    for n, f in sorted(files.items()):
        s = sig(f)
        w, h = Image.open(f).size
        cand = [(np.abs(s - v).mean(), o) for o, v in osig.items() if abs(Image.open(o).width / Image.open(o).height - w / h) < 0.03]
        if not cand:
            continue
        best = min(cand, key=lambda t: t[0])
        if best[0] < 2.0:
            dups.add(n)
            report.append("DUP  img_%02d = catalog sheet %s (diff %.1f)" % (n, os.path.basename(best[1]), best[0]))
    files = {n: f for n, f in files.items() if n not in dups}
files.pop(7, None)  # phone screenshot

meta_path = os.path.join(ART, "gemini", "index.json")
index = json.load(open(meta_path)) if os.path.exists(meta_path) else {}


def cut(n, group, cols, rows, names, scale, mode="cell", skip=()):
    """names: list per cell (row-major, cell mode) or list per row (row mode: union box keeps frames aligned)."""
    if n not in files:
        report.append("skip img_%02d %s (duplicate or missing)" % (n, group))
        return
    rgba = key_magenta(files[n])
    H, W = rgba.shape[:2]
    cw, ch = W / cols, H / rows
    d = os.path.join(ART, "gemini", group)
    os.makedirs(d, exist_ok=True)
    meta = {}
    for r in range(rows):
        cells = [rgba[int(r * ch):int((r + 1) * ch), int(c * cw):int((c + 1) * cw)] for c in range(cols)]
        if mode == "row":
            boxes = [b for b in (bbox(c) for c in cells) if b]
            if not boxes:
                continue
            x0 = min(b[0] for b in boxes); y0 = min(b[1] for b in boxes)
            x1 = max(b[2] for b in boxes); y1 = max(b[3] for b in boxes)
            fw, fh = max(1, round((x1 - x0) / scale)), max(1, round((y1 - y0) / scale))
            k = 0
            for c, cell in enumerate(cells):
                if bbox(cell) is None:
                    continue
                downscale(cell[y0:y1, x0:x1], fw, fh).save(os.path.join(d, "%s_%d.png" % (names[r], c)))
                k += 1
            meta[names[r]] = {"frames": k, "w": fw, "h": fh}
        else:
            for c, cell in enumerate(cells):
                i = r * cols + c
                if i >= len(names) or names[i] is None:
                    continue
                bb = bbox(cell)
                if bb is None:
                    report.append("EMPTY %s %s" % (group, names[i]))
                    continue
                cc = cell[bb[1]:bb[3], bb[0]:bb[2]]
                w, h = max(1, round(cc.shape[1] / scale)), max(1, round(cc.shape[0] / scale))
                downscale(cc, w, h).save(os.path.join(d, names[i] + ".png"))
                meta[names[i]] = {"w": w, "h": h}
    index.setdefault(group, {}).update(meta)
    report.append("%-14s %3d entries  (img_%02d, 1/%d scale)" % (group, len(meta), n, scale))


# ---- props
cut(4, "props_dungeon", 4, 7, ["chest_wood", "chest_gold", "cell_door_closed", "cell_door_open", "shackles", "hanging_cage_skeleton",
    "hay_bed", "skull_pile", "bone_pile", "rubble", "urn_coins", "urn_broken_coins", "urn_cobweb", "coffin_closed", "coffin_open",
    "golden_sarcophagus", "altar_stone", "altar_fire", "candles", "banner", "hanging_chain", "knight_statue", "pressure_plate",
    "pressure_plate_lit", "lion_trap", "lion_trap_firing", "lever_off", "lever_on"], 8)
cut(15, "props_library", 4, 5, ["chest_iron", "reading_desk", "ladder", "lectern_book", "globe", "book_stack", "scroll_rack", "chandelier",
    "fireplace_cauldron", "map_table_lantern", "wall_map", "deer_trophy", "rug", "weapon_rack", "journal", "door_closed",
    "door_open", "bed", "stool", "log_basket"], 8)
cut(27, "props_shrine_hut_vault", 4, 6, ["vault_door_closed", "vault_door_open", "gold_hoard_crown", "crystal_pedestal", "rune_pillar",
    "rune_pillar_lit", "sunken_chest", "water_basin_altar", "maiden_statue", "seaweed", "hanging_lantern_teal", "shells",
    "mushroom_bed", "hut_door_closed", "hut_door_open", "cauldron", "jar_shelf", "herb_bundles", "glow_mushroom_tree",
    "pale_mushroom", "spore_vent_dormant", "spore_vent_active", "chest_small_gold", "glow_mushrooms"], 8)

# ---- bosses / creatures (row mode keeps frames aligned)
cut(26, "boss_tome_guardian", 6, 6, ["idle", "walk", "rage", "cast", "hurt", "death"], 4, "row")
cut(30, "boss_coral_golem", 6, 6, ["idle", "swim", "slam", "cast", "hurt", "death"], 4, "row")
cut(23, "spider", 6, 3, ["idle", "walk", "attack"], 8, "row")
cut(35, "fox", 4, 2, ["idle", "walk"], 4, "row")

# ---- projectile / effect strips
cut(8, "fx_water_orb", 4, 1, ["orb"], 16, "row")
cut(9, "fx_arrow", 2, 1, ["arrow"], 32, "row")
cut(10, "fx_web", 3, 1, ["web"], 16, "row")
cut(17, "fx_rune_coin", 4, 1, ["coin"], 16, "row")
cut(18, "fx_smoke", 5, 1, ["smoke"], 16, "row")
cut(22, "fx_parchment", 4, 1, ["pages"], 16, "row")
cut(29, "fx_wave", 5, 1, ["wave"], 12, "row")

# ---- background + tiles
if 36 in files:
    im = Image.open(files[36])
    rgba = key_magenta(files[36])
    out = downscale(rgba, im.width // 2, im.height // 2)
    os.makedirs(os.path.join(ART, "gemini", "bg"), exist_ok=True)
    out.save(os.path.join(ART, "gemini", "bg", "mushroom_parallax.png"))
    index.setdefault("bg", {})["mushroom_parallax"] = {"w": out.width, "h": out.height, "note": "sky is transparent"}
    report.append("bg mushroom_parallax %dx%d" % out.size)
if 37 in files:
    im = Image.open(files[37]).convert("RGBA")
    os.makedirs(os.path.join(ART, "gemini", "tiles"), exist_ok=True)
    for i, nm in enumerate(["grass_dirt_top", "dirt", "stone"]):
        pass
    # 512x384 sample = 32 x 24 art pixels (16 px each): dirt+grass band on top, stone strip below
    small = im.resize((32, 24), Image.NEAREST)
    small.save(os.path.join(ART, "gemini", "tiles", "sample_grass_dirt_stone.png"))
    index.setdefault("tiles", {})["sample_grass_dirt_stone"] = {"w": 32, "h": 24, "note": "reference sample, one art pixel = 1 px"}
    report.append("tiles sample 32x24")

# ---- Ember Staff bolt = Gemini fire ball / comet (4 frames of 32x16, head on the right)
fdir = os.path.join(ART, "gemini", "fx")
if os.path.exists(os.path.join(fdir, "fire_1.png")):
    sheet = Image.new("RGBA", (32 * 4, 16), (0, 0, 0, 0))
    for i, nm in enumerate(["fire_1", "fire_2", "fire_1", "fire_2"]):
        fr = Image.open(os.path.join(fdir, nm + ".png")).convert("RGBA")
        k = min(30.0 / fr.width, 14.0 / fr.height)
        fr = fr.resize((max(1, round(fr.width * k)), max(1, round(fr.height * k))), Image.NEAREST)
        sheet.alpha_composite(fr, (i * 32 + 31 - fr.width, (16 - fr.height) // 2))
    sheet.save(os.path.join(ART, "fx", "ember_bolt.png"))
    report.append("art/fx/ember_bolt.png rebuilt from Gemini fire frames (4 x 32x16)")

with open(meta_path, "w") as f:
    json.dump(index, f, indent=1)
print("\n".join(report))
