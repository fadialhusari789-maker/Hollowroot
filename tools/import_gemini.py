#!/usr/bin/env python3
"""Imports Gemini's "Sprite & Asset Catalog" PDF into the game (step 6c).

Usage: python3 tools/import_gemini.py <Sprite_Asset_Catalog.pdf | dir with img-*.jpg> [repo_dir]

What it does (reproducible, no network):
  1. pdfimages -all (poppler) pulls the 20 big JPEG sheets out of the PDF (the 14x16 PNGs are page icons).
  2. Keys out the magenta #FF00FF background (JPEG noise tolerant) and removes the pink fringe.
  3. Item icon strips are cut into one icon each (equal-width cells), scaled to 32 x 32
     (box filter on premultiplied colour, then a hard alpha edge so they stay crisp), and
     written to art/items/<icon_name>.png. Which game item uses which icon lives in
     data/items_step6c.json (the "sprite" key), NOT here.
  4. Everything else (NPCs, creatures, HUD, flora, fx, class and boss sheets) is cut into single
     frames under art/gemini/<sheet>/<name>.png at 1/4 scale, with art/gemini/index.json,
     so it is available for landmarks / biomes / future content.
  5. The Ranger frames become art/npc/warden_elm.png (4 idle frames).
Prints a quality report. Blank pages in the PDF (boss sheets, projectile strips) are listed.
"""
import json, os, subprocess, sys, tempfile, glob
import numpy as np
from PIL import Image, ImageFilter

src = sys.argv[1]
repo = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ART = os.path.join(repo, "art")

if src.lower().endswith(".pdf"):
    tmp = tempfile.mkdtemp(prefix="gemini_")
    subprocess.check_call(["pdfimages", "-all", src, os.path.join(tmp, "img")])
    src = tmp
sheets = [f for f in sorted(glob.glob(os.path.join(src, "img-*.jpg")))]
assert len(sheets) == 20, "expected 20 big JPEG sheets, found %d" % len(sheets)
NAMES = ["pickaxes", "swords", "shields", "helmets", "chestplates", "boots", "potions", "keys", "lights", "ranged",
         "npcs", "creatures1", "creatures2", "knight", "wizard", "archer", "archmage", "hud", "flora", "fx"]
S = dict(zip(NAMES, sheets))
report = []


def key_magenta(path):
    """Returns float RGBA array (alpha 0/1) with the magenta background removed."""
    a = np.asarray(Image.open(path).convert("RGB")).astype(np.int16)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g
    bg = (mag > 150) & (np.abs(r - b) < 70)
    # grow into the JPEG fringe: slightly pink pixels touching the background
    bgi = Image.fromarray((bg * 255).astype(np.uint8))
    near = np.asarray(bgi.filter(ImageFilter.MaxFilter(5))) > 0
    fringe = near & (mag > 55) & (np.abs(r - b) < 90)
    bg = bg | fringe
    near2 = np.asarray(Image.fromarray((bg * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))) > 0
    bg = bg | (near2 & (mag > 90) & (np.abs(r - b) < 90))
    out = np.zeros(a.shape[:2] + (4,), np.float32)
    out[..., :3] = a
    out[..., 3] = (~bg).astype(np.float32)
    # remove isolated specks (single stray pixels of keyed-out noise or leftover noise)
    al = Image.fromarray((out[..., 3] * 255).astype(np.uint8))
    al = al.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    out[..., 3] = np.asarray(al) / 255.0
    return out


def downscale(rgba, w, h):
    """Box filter on premultiplied colour, then hard alpha (>= 0.5) so pixel art stays crisp."""
    H, W = rgba.shape[:2]
    pm = rgba[..., :3] * rgba[..., 3:4]
    ims = []
    for c in range(3):
        ims.append(np.asarray(Image.fromarray(pm[..., c], "F").resize((w, h), Image.BOX)))
    al = np.asarray(Image.fromarray(rgba[..., 3], "F").resize((w, h), Image.BOX))
    rgb = np.stack(ims, -1) / np.maximum(al[..., None], 1e-4)
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(rgb, 0, 255)
    out[..., 3] = np.where(al >= 0.5, 255, 0)
    out[out[..., 3] == 0] = 0
    return Image.fromarray(out, "RGBA")


def bbox(rgba, pad=0):
    ys, xs = np.nonzero(rgba[..., 3] > 0.5)
    if len(xs) == 0:
        return None
    return (max(xs.min() - pad, 0), max(ys.min() - pad, 0), min(xs.max() + 1 + pad, rgba.shape[1]), min(ys.max() + 1 + pad, rgba.shape[0]))


def icon32(rgba, size=32, margin=1):
    bb = bbox(rgba)
    if bb is None:
        return None
    c = rgba[bb[1]:bb[3], bb[0]:bb[2]]
    h, w = c.shape[:2]
    k = (size - 2 * margin) / float(max(w, h))
    nw, nh = max(1, round(w * k)), max(1, round(h * k))
    small = downscale(c, nw, nh)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(small, ((size - nw) // 2, (size - nh) // 2))
    return out


def strip(sheet, names, fx_scale=None):
    rgba = key_magenta(S[sheet])
    W = rgba.shape[1]
    n = len(names)
    cw = W / n
    for i, nm in enumerate(names):
        cell = rgba[:, int(i * cw):int((i + 1) * cw)]
        ic = icon32(cell)
        if ic is None:
            report.append("EMPTY cell %s #%d" % (sheet, i))
            continue
        os.makedirs(os.path.join(ART, "items"), exist_ok=True)
        ic.save(os.path.join(ART, "items", nm + ".png"))
        report.append("icon %-22s from %s #%d" % (nm, sheet, i + 1))


# ---- 1. item icon strips ("g_" prefix = Gemini icon; data/items_step6c.json maps game items to them)
strip("pickaxes", ["g_pickaxe_wood", "g_pickaxe_stone", "g_pickaxe_iron", "g_pickaxe_gold", "g_pickaxe_crystal"])
strip("swords", ["g_sword_rusty", "g_sword_stone", "g_sword_steel", "g_sword_gold", "g_sword_coral"])
strip("shields", ["g_shield_round", "g_shield_iron", "g_shield_tome", "g_shield_coral"])
strip("helmets", ["g_helm_leather", "g_helm_knight", "g_helm_hood", "g_helm_coral"])
strip("chestplates", ["g_chest_tunic", "g_chest_chain", "g_chest_scholar", "g_chest_coral"])
strip("boots", ["g_boots_leather", "g_boots_steel", "g_boots_winged", "g_boots_coral"])
strip("potions", ["g_flask_empty", "g_flask_red", "g_flask_blue", "g_flask_green", "g_flask_purple"])
# lighter pink variant of the red flask = the "minor" health potion
_r = Image.open(os.path.join(ART, "items", "g_flask_red.png")).convert("RGBA")
_a = np.asarray(_r).astype(np.float32)
_a[..., :3] = _a[..., :3] * 0.62 + 255 * 0.38
Image.fromarray(np.clip(_a, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(ART, "items", "g_flask_pink.png"))
report.append("icon g_flask_pink (tinted from red flask)")
strip("keys", ["g_key_rusty", "g_key_gold", "g_wax_seal", "g_orb_teal", "g_medal_gold"])
strip("lights", ["g_torch", "g_lantern_iron", "g_lantern_rune", "g_lantern_coral"])
strip("ranged", ["g_bow_wood", "g_bow_steel", "g_crossbow", "g_arrow_quiver"])


# ---- 2. frame sheets -> art/gemini/<sheet>/<name>_<n>.png at 1/4 scale
index = {}


def frames(sheet, cols, rows, names, scale=4, canvas=None):
    """Cuts a regular grid. Each frame is trimmed to the union box of its row so that animation
    frames keep their relative position (feet line up). names[r] = row name."""
    rgba = key_magenta(S[sheet])
    H, W = rgba.shape[:2]
    cw, ch = W / cols, H / rows
    d = os.path.join(ART, "gemini", sheet)
    os.makedirs(d, exist_ok=True)
    meta = {}
    for r in range(rows):
        cells = [rgba[int(r * ch):int((r + 1) * ch), int(c * cw):int((c + 1) * cw)] for c in range(cols)]
        boxes = [bbox(c) for c in cells]
        boxes = [b for b in boxes if b]
        if not boxes:
            continue
        x0 = min(b[0] for b in boxes); y0 = min(b[1] for b in boxes)
        x1 = max(b[2] for b in boxes); y1 = max(b[3] for b in boxes)
        fw, fh = max(1, round((x1 - x0) / scale)), max(1, round((y1 - y0) / scale))
        n = 0
        for c, cell in enumerate(cells):
            if bbox(cell) is None:
                continue
            fr = downscale(cell[y0:y1, x0:x1], fw, fh)
            fr.save(os.path.join(d, "%s_%d.png" % (names[r], c)))
            n += 1
        meta[names[r]] = {"frames": n, "w": fw, "h": fh, "cols": cols}
    index[sheet] = meta
    report.append("sheet %-11s -> art/gemini/%s/ rows %s" % (sheet, sheet, list(meta)))


frames("npcs", 4, 4, ["scholar", "ranger", "blacksmith", "gatherer"], scale=4)
frames("creatures1", 6, 4, ["tome_mimic", "floating_spellbook", "skeleton_swordsman", "water_wisp"], scale=4)
frames("creatures2", 6, 4, ["bat", "slime", "viking_skeleton", "ant"], scale=4)
frames("fx", 6, 6, ["fire", "ice", "lightning", "light", "slash", "void"], scale=4)
for nm in ("knight", "wizard", "archer"):
    # the class sheets are 6 columns x 5-6 rows of action frames (names are generic)
    frames(nm, 6, 6, ["r%d" % i for i in range(6)], scale=4)
frames("archmage", 6, 6, ["r%d" % i for i in range(6)], scale=4)

# flora: 4 x 6 loose pieces (irregular rows), cut by connected grid cells
frames("flora", 4, 6, ["mushrooms_a", "mushrooms_b", "ferns", "vines", "flowers", "shrubs"], scale=3)

# ---- 3. Warden Elm = the Ranger (green hood, beard, staff); 4 idle frames -> art/npc/warden_elm.png
rgba = key_magenta(S["npcs"])
H, W = rgba.shape[:2]
ch, cw = H // 4, W // 4
cells = [rgba[1 * ch:2 * ch, c * cw:(c + 1) * cw] for c in range(4)]
boxes = [bbox(c) for c in cells]
x0 = min(b[0] for b in boxes); x1 = max(b[2] for b in boxes)
y0 = min(b[1] for b in boxes); y1 = max(b[3] for b in boxes)
FW, FH = 36, 56  # game pixels per frame (ranger is ~ 33 x 52 at 1/5)
sheet = Image.new("RGBA", (FW * 4, FH), (0, 0, 0, 0))
k = min((FW - 2) / float(x1 - x0), (FH - 2) / float(y1 - y0))
for c, cell in enumerate(cells):
    crop = cell[y0:y1, x0:x1]
    sw, sh = max(1, round((x1 - x0) * k)), max(1, round((y1 - y0) * k))
    fr = downscale(crop, sw, sh)
    sheet.paste(fr, (c * FW + (FW - sw) // 2, FH - 1 - sh))
os.makedirs(os.path.join(ART, "npc"), exist_ok=True)
sheet.save(os.path.join(ART, "npc", "warden_elm.png"))
report.append("npc warden_elm.png = Ranger, 4 frames of %dx%d" % (FW, FH))

# ---- 4. HUD pieces (slots, bars, dialogue frame, minimap frame, buttons), cropped by hand-measured boxes
hud = key_magenta(S["hud"])  # 1152 x 864
HUD = {
    "bar_health": (60, 62, 442, 128), "bar_mana": (60, 148, 370, 216), "bar_energy": (58, 232, 300, 302),
    "minimap_frame": (886, 56, 1100, 270),
    "slot_potion": (370, 320, 440, 390), "slot_empty": (370, 480, 440, 550),
    "equip_helm": (712, 282, 782, 352), "equip_chest": (712, 360, 782, 430),
    "equip_weapon": (712, 440, 782, 510), "equip_ring": (712, 520, 782, 590),
    "dialogue_frame": (316, 644, 836, 808), "portrait_frame": (230, 644, 306, 722),
    "btn_attack": (932, 648, 1010, 724), "btn_cast": (1018, 622, 1096, 698),
    "btn_dash": (904, 734, 982, 810), "btn_dpad": (1004, 718, 1096, 812),
    "buff_leaf": (654, 68, 704, 118), "buff_attack": (710, 68, 760, 118),
    "buff_shield": (766, 68, 816, 118), "buff_speed": (824, 68, 874, 118),
}
d = os.path.join(ART, "gemini", "hud")
os.makedirs(d, exist_ok=True)
hmeta = {}
for nm, (x0, y0, x1, y1) in HUD.items():
    c = hud[y0:y1, x0:x1]
    bb = bbox(c)
    if bb is None:
        report.append("EMPTY hud %s" % nm)
        continue
    c = c[bb[1]:bb[3], bb[0]:bb[2]]
    w, h = max(1, round(c.shape[1] / 4)), max(1, round(c.shape[0] / 4))
    downscale(c, w, h).save(os.path.join(d, nm + ".png"))
    hmeta[nm] = {"w": w, "h": h}
index["hud"] = hmeta
report.append("hud pieces: %d" % len(hmeta))

with open(os.path.join(ART, "gemini", "index.json"), "w") as f:
    json.dump(index, f, indent=1)

print("\n".join(report))
