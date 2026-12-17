#!/usr/bin/env python3
"""Step 6d: cuts the Gemini 50-sheet pack (creatures, bosses, NPCs, props, VFX) into the repo.

Usage: python3 tools/import_gemini_creatures.py [sheet_dir] [repo_dir]
  sheet_dir defaults to /mnt/project-files/hollowroot/gemini_zip_v3/hollowroot_sprites/

Writes (all magenta-keyed, crisp box-downscaled):
  art/gemini/<group>/<name>_<i>.png      single frames, indexed in art/gemini/index.json (+ data/gemini_assets.json)
  art/gemini/boss/guardian_p1..3.png     Grove Guardian sheets from the Ancient Treant (same 4x4 x 288 px layout)
  art/gemini/creatures/<id>.png          game-format monster sheets (6 cols, rows idle/move/windup/act) + rare variants
  art/gemini/objects/<kind>__<state>.png furniture / chests / doors cut to the exact object footprint
  art/gemini/fx_game/*.png               projectile strips used by combat_view
and data/sprites.json gets "gemini_boss" / "gemini_creatures" groups.
"""
import colorsys, glob, json, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from gemini_lib import key_magenta, downscale, bbox
from gemini_sheets_lib import blobs, crop, fit, grid_cells

SRC = sys.argv[1] if len(sys.argv) > 1 else "/mnt/project-files/hollowroot/gemini_zip_v3/hollowroot_sprites/"
REPO = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..")
ART = os.path.join(REPO, "art")
G = os.path.join(ART, "gemini")
report = []
index_path = os.path.join(G, "index.json")
index = json.load(open(index_path)) if os.path.exists(index_path) else {}
assets = {}  # data/gemini_assets.json: id -> {group, frames, w, h, note}
_keyed = {}


def sheet(n):
    if n not in _keyed:
        f = glob.glob(os.path.join(SRC, "%02d_*.png" % n))[0]
        _keyed[n] = key_magenta(f)
    return _keyed[n]


def save(img, group, name):
    d = os.path.join(G, group)
    os.makedirs(d, exist_ok=True)
    img.save(os.path.join(d, name + ".png"))


def arr(img):
    a = np.asarray(img.convert("RGBA")).astype(np.float32)
    a[..., 3] = (a[..., 3] > 127).astype(np.float32)
    return a


def union_box(crops):
    return crops


def aligned_row(cells, scale):
    """cells: list of rgba arrays from one row. Returns frames cut with a union box (aligned) at 1/scale."""
    boxes = [b for b in (bbox(c) for c in cells) if b]
    if not boxes:
        return []
    x0 = min(b[0] for b in boxes); y0 = min(b[1] for b in boxes)
    x1 = max(b[2] for b in boxes); y1 = max(b[3] for b in boxes)
    fw, fh = max(1, round((x1 - x0) / scale)), max(1, round((y1 - y0) / scale))
    return [downscale(c[y0:y1, x0:x1], fw, fh) for c in cells if bbox(c)]


def dump_rows(n, group, cols, rows, names, scale=4, note=""):
    """Animation rows -> art/gemini/<group>/<name>_<i>.png (frames aligned per row)."""
    cells = grid_cells(sheet(n), cols, rows)
    meta = {}
    for r, nm in enumerate(names):
        if nm is None:
            continue
        frames = aligned_row(cells[r], scale)
        for i, fr in enumerate(frames):
            save(fr, group, "%s_%d" % (nm, i))
        if frames:
            meta[nm] = {"frames": len(frames), "w": frames[0].width, "h": frames[0].height, "cols": len(frames)}
    index.setdefault(group, {}).update(meta)
    for nm, m in meta.items():
        assets["%s/%s" % (group, nm)] = dict(m, group=group, sheet=n, note=note)
    report.append("%-22s %2d rows  (sheet %02d, 1/%d)" % (group, len(meta), n, scale))
    return meta


def dump_blobs(n, group, names, scale=4, note="", dil=14, min_area=900):
    """Free-form prop sheets: one file per blob, named in reading order."""
    bl = blobs(sheet(n), dil, min_area)
    meta = {}
    if len(bl) != len(names):
        report.append("WARN sheet %02d: found %d blobs, expected %d" % (n, len(bl), len(names)))
    for b, nm in zip(bl, names):
        if nm is None:
            continue
        c = crop(sheet(n), b)
        w, h = max(1, round(c.shape[1] / scale)), max(1, round(c.shape[0] / scale))
        save(downscale(c, w, h), group, nm)
        meta[nm] = {"w": w, "h": h}
    index.setdefault(group, {}).update(meta)
    for nm, m in meta.items():
        assets["%s/%s" % (group, nm)] = dict(m, group=group, sheet=n, note=note)
    report.append("%-22s %2d props  (sheet %02d)" % (group, len(meta), n))
    return bl


# ---------------------------------------------------------------- recolouring
def recolor(img, hue=0.0, sat=1.0, val=1.0, mul=(1, 1, 1)):
    a = np.asarray(img.convert("RGBA")).astype(np.float32) / 255.0
    rgb = a[..., :3]
    hsv = np.asarray(Image.fromarray((rgb * 255).astype(np.uint8), "RGB").convert("HSV")).astype(np.float32) / 255.0
    hsv[..., 0] = (hsv[..., 0] + hue / 360.0) % 1.0
    hsv[..., 1] = np.clip(hsv[..., 1] * sat, 0, 1)
    hsv[..., 2] = np.clip(hsv[..., 2] * val, 0, 1)
    out = np.asarray(Image.fromarray((hsv * 255).astype(np.uint8), "HSV").convert("RGB")).astype(np.float32) / 255.0
    out = np.clip(out * np.array(mul, np.float32), 0, 1)
    res = np.zeros(a.shape, np.uint8)
    res[..., :3] = (out * 255).astype(np.uint8)
    res[..., 3] = (a[..., 3] * 255).astype(np.uint8)
    return Image.fromarray(res, "RGBA")


# ---------------------------------------------------------------- Grove Guardian from the Ancient Treant
def build_guardian():
    cells = grid_cells(sheet(22), 3, 2)
    names = ["idle", "walk_a", "walk_b", "raise", "hunch", "swipe"]
    frames = [c for row in cells for c in row]
    boxes = [bbox(c) for c in frames]
    # frames share the cell baseline, so one union box keeps them aligned and at one scale
    x0 = min(b[0] for b in boxes); x1 = max(b[2] for b in boxes)
    y0 = min(b[1] for b in boxes); y1 = max(b[3] for b in boxes)
    # dump the raw frames (1/4 scale) for other uses
    for nm, c, b in zip(names, frames, boxes):
        cc = crop(c, b)
        save(downscale(cc, max(1, round(cc.shape[1] / 4)), max(1, round(cc.shape[0] / 4))), "boss_treant", nm)
    index["boss_treant"] = {nm: {"w": round((b[2] - b[0]) / 4), "h": round((b[3] - b[1]) / 4)} for nm, b in zip(names, boxes)}
    # game sheet: 4 x 4 cells of 288 x 288, hitbox bottom-centre at (144, 272)
    k = min(268.0 / (y1 - y0), 280.0 / max(b[2] - b[0] for b in boxes))
    sprites = {}
    for nm, c, b in zip(names, frames, boxes):
        # keep the feet on the common baseline, centre on the body of this frame
        cx = (b[0] + b[2]) / 2.0
        cc = c[b[1]:y1, int(cx - (x1 - x0) / 2):int(cx + (x1 - x0) / 2)] if False else c[b[1]:b[3]]
        w, h = max(1, round(cc.shape[1] * k)), max(1, round(cc.shape[0] * k))
        sprites[nm] = (downscale(cc, w, h), b[3] - y1)  # offset from the common baseline (source px)

    def place(sheet_img, cell, nm, dy=0, dx=0, shade=None, crop_bottom=0):
        im, off = sprites[nm]
        im = im.copy()
        if shade is not None:
            im = shade(im)
        if crop_bottom:
            im = im.crop((0, 0, im.width, im.height - crop_bottom))
        cx, cy = cell
        x = cx * 288 + 144 - im.width // 2 + dx
        y = cy * 288 + 272 - im.height + dy + round(off * k) + crop_bottom
        sheet_img.alpha_composite(im, (max(x, cx * 288), max(y, cy * 288)) if False else (x, y)) if False else paste_clip(sheet_img, im, x, y, cx * 288, cy * 288)

    def paste_clip(dst, im, x, y, bx, by):
        # clip to the 288 x 288 cell so a tall frame never bleeds into the cell above
        box = (bx, by, bx + 288, by + 288)
        tmp = Image.new("RGBA", dst.size, (0, 0, 0, 0))
        tmp.alpha_composite(im, (x, y)) if x >= 0 and y >= 0 else tmp.paste(im, (x, y))
        tmp = tmp.crop(box)
        dst.alpha_composite(tmp, (bx, by))

    def glow(im, rgb=(255, 190, 70), cx=0.5, cy=0.66, r=0.15, a=215):
        out = im.copy()
        px = out.load()
        w, h = out.size
        for yy in range(h):
            for xx in range(w):
                d = ((xx / w - cx) ** 2 + ((yy / h - cy)) ** 2) ** 0.5
                if d < r and px[xx, yy][3] > 0:
                    t = 1 - d / r
                    p = px[xx, yy]
                    px[xx, yy] = tuple(int(p[i] * (1 - t * a / 255) + rgb[i] * t * a / 255) for i in range(3)) + (p[3],)
        return out

    def desat(im):
        return recolor(im, 0, 0.45, 0.8)

    def phase_tint(p):
        if p == 1:
            return lambda im: im
        if p == 2:  # cracks flare amber, bark warms up
            return lambda im: recolor(im, -2, 1.1, 1.05, (1.06, 1.0, 0.93))
        return lambda im: recolor(im, 18, 0.9, 0.82, (1.0, 0.82, 1.1))  # Blight-touched: purple-brown, darker

    out_paths = []
    for p in (1, 2, 3):
        S = Image.new("RGBA", (1152, 1152), (0, 0, 0, 0))
        T = phase_tint(p)
        base = lambda im, T=T: T(im)
        bob = [0, -2, -3, -2]
        for i in range(4):
            place(S, (i, 0), "idle", dy=bob[i], shade=base)
        place(S, (0, 1), "raise", shade=base)                                  # slam wind-up
        place(S, (1, 1), "hunch", dy=4, shade=base)                            # slam lands
        place(S, (2, 1), "swipe", shade=base)                                  # vine sweep wind-up
        place(S, (3, 1), "raise", shade=base)                                  # summon / eruption wind-up
        place(S, (0, 2), "swipe", shade=base)                                  # seed volley wind-up
        place(S, (1, 2), "raise", shade=base)                                  # roar
        place(S, (2, 2), "walk_b", dx=6, shade=base)                           # charge
        place(S, (3, 2), "hunch", shade=lambda im, base=base: glow(base(im)))  # exposed core
        place(S, (0, 3), "hunch", dy=6, shade=lambda im, base=base: desat(base(im)))  # staggered
        place(S, (1, 3), "hunch", dy=14, shade=base, crop_bottom=0)           # burrow wind-up (sinks)
        place(S, (2, 3), "idle", shade=base)                                   # intro
        place(S, (3, 3), "raise", shade=base)
        path = os.path.join(G, "boss", "guardian_p%d.png" % p)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        S.save(path)
        out_paths.append(path)
    report.append("boss guardian_p1..3   from the Ancient Treant (scale %.3f, 288 px cells)" % k)
    return {"w": 288, "h": 288, "cols": 4, "rows": [4, 4, 4, 4]}


# ---------------------------------------------------------------- monsters in the game's sheet format
def to_img(a):
    return a if isinstance(a, Image.Image) else downscale(a, a.shape[1], a.shape[0])


def creature_sheet(frames, layout, cell, fit_box, maxk=None, flip=False):
    """frames: list of PIL RGBA (already aligned to one baseline & scale). layout: dict idle/move/windup/act -> frame idx list.
    Returns (sheet image, rows-used list)."""
    cw, ch = cell
    bw = max(f.width for f in frames); bh = max(f.height for f in frames)
    k = min(fit_box[0] / bw, fit_box[1] / bh)
    if maxk:
        k = min(k, maxk)
    prepared = []
    for f in frames:
        w, h = max(1, round(f.width * k)), max(1, round(f.height * k))
        g = f.resize((w, h), Image.BOX if k < 1 else Image.NEAREST)
        a = np.asarray(g).copy()
        a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
        prepared.append(Image.fromarray(a, "RGBA"))
    S = Image.new("RGBA", (cw * 6, ch * 4), (0, 0, 0, 0))
    used = []
    for r, key in enumerate(["idle", "move", "windup", "act"]):
        idx = layout.get(key, [])
        used.append(len(idx))
        for c, fi in enumerate(idx):
            g = prepared[fi]
            S.alpha_composite(g, (c * cw + (cw - g.width) // 2, r * ch + ch - g.height))
    return S, used


def aligned_frames(a_frames):
    """Frames (float rgba arrays from one sprite, one baseline) -> PIL frames sharing a union box at the same scale (scale 1)."""
    boxes = [bbox(c) for c in a_frames]
    x0 = min(b[0] for b in boxes); y0 = min(b[1] for b in boxes)
    x1 = max(b[2] for b in boxes); y1 = max(b[3] for b in boxes)
    return [downscale(c[y0:y1, x0:x1], x1 - x0, y1 - y0) for c in a_frames]


def row_arrays(n, cols, rows, r, count=None):
    cells = grid_cells(sheet(n), cols, rows)[r]
    return cells[:count] if count else cells


def build_creatures(sprites_json):
    out = {}
    specs = []

    def reg(name, sh, used, cell):
        save(sh, "creatures", name)
        out[name] = {"w": cell[0], "h": cell[1], "cols": 6, "rows": used}

    # slime (green, sheet 11 row 0) / hollowed = purple (row 2). frames: 0 idle round, 1 flat, 2 tall hop, 3 flat
    for name, row in (("slime", 0), ("slime__hollowed", 2)):
        fr = aligned_frames(row_arrays(11, 4, 3, row))
        sh, used = creature_sheet(fr, {"idle": [0, 1, 0, 1], "move": [1, 0, 2, 2, 0, 1], "windup": [1, 1, 1, 0]}, (32, 24), (30, 22))
        reg(name, sh, used, (32, 24))
    # bats (sheet 12 row 0): 0 wings up, 1 wings out, 2 dive, 3 wings mid
    bat = aligned_frames(row_arrays(12, 4, 3, 0))
    lay = {"idle": [0, 1, 3, 1], "move": [0, 1, 3, 2, 3, 1], "windup": [2, 2, 2, 2]}
    for name, rc in (("cave_bat", {}), ("cave_bat__hollowed", dict(hue=150, sat=0.7, val=1.25)),
                     ("crystal_bat", dict(hue=-95, sat=1.4, val=1.5)), ("crystal_bat__prism", dict(hue=50, sat=1.5, val=1.6))):
        fr = [recolor(f, **rc) if rc else f for f in bat]
        sh, used = creature_sheet(fr, lay, (40, 32), (38, 28))
        reg(name, sh, used, (40, 32))
    # fox (sheet 01: row 0 idle, row 1 walk)
    fox_i = row_arrays(1, 4, 2, 0); fox_w = row_arrays(1, 4, 2, 1)
    al = aligned_frames(fox_i + fox_w)
    lay = {"idle": [0, 1, 2, 3], "move": [4, 5, 6, 7, 4, 6], "windup": [0, 1, 2, 3], "act": [4, 5, 6, 7]}
    for name, rc in (("ember_fox", {}), ("ember_fox__sun", dict(hue=28, sat=0.85, val=1.12))):
        fr = [recolor(f, **rc) if rc else f for f in al]
        sh, used = creature_sheet(fr, lay, (48, 32), (46, 30))
        reg(name, sh, used, (48, 32))
    # moss elk = the saddled stag (sheet 38 row 1)
    stag = aligned_frames(row_arrays(38, 4, 3, 1))
    lay = {"idle": [0, 0, 1, 0], "move": [0, 1, 2, 3, 2, 1], "windup": [1, 1, 1, 1], "act": [1, 2, 3, 2]}
    for name, rc in (("moss_elk", dict(mul=(0.92, 1.05, 0.88))), ("moss_elk__moonlit", dict(hue=190, sat=0.45, val=1.3))):
        fr = [recolor(f, **rc) for f in stag]
        sh, used = creature_sheet(fr, lay, (64, 56), (62, 52))
        reg(name, sh, used, (64, 56))
    # grove sapling = stump with a sprout (sheet 40 row 1)
    stump = aligned_frames(row_arrays(40, 4, 3, 1))
    sh, used = creature_sheet(stump, {"idle": [0, 1, 0, 1], "move": [0, 1, 2, 3, 2, 1], "windup": [1, 2, 1, 2]}, (32, 40), (30, 38))
    reg("grove_sapling", sh, used, (32, 40))
    # hollow husk = skeleton swordsman (sheet 13 row 0)
    sk = aligned_frames(row_arrays(13, 4, 3, 0))
    lay = {"idle": [0, 1, 0, 1], "move": [0, 1, 2, 3, 2, 1], "windup": [1, 1, 1, 1]}
    for name, rc in (("hollow_husk", {}), ("hollow_husk__hollowed", dict(mul=(0.75, 0.6, 1.1), val=0.9))):
        fr = [recolor(f, **rc) if rc else f for f in sk]
        sh, used = creature_sheet(fr, lay, (40, 48), (36, 46))
        reg(name, sh, used, (40, 48))
    # moss crawler = stone beetle with moss tint (sheet 13 row 2)
    bt = aligned_frames(row_arrays(13, 4, 3, 2))
    lay = {"idle": [0, 1, 0, 1], "move": [0, 1, 2, 3, 2, 1], "windup": [1, 1, 1, 1]}
    for name, rc in (("moss_crawler", dict(mul=(0.78, 1.08, 0.72), val=1.1)), ("moss_crawler__hollowed", dict(mul=(1.05, 0.75, 1.2)))):
        fr = [recolor(f, **rc) for f in bt]
        sh, used = creature_sheet(fr, lay, (40, 24), (38, 22))
        reg(name, sh, used, (40, 24))
    # root crawler = spider (already cut by import_gemini_png.py: art/gemini/spider/{idle,walk,attack}_N.png)
    sp = lambda nm, c: Image.open(os.path.join(G, "spider", "%s_%d.png" % (nm, c))).convert("RGBA")
    sidle = [sp("idle", i) for i in range(4)]; swalk = [sp("walk", i) for i in range(6)]; satk = [sp("attack", i) for i in range(4)]
    allf = sidle + swalk + satk
    W = max(f.width for f in allf); H = max(f.height for f in allf)
    norm = []
    for f in allf:  # bottom-centre align into one box
        g = Image.new("RGBA", (W, H), (0, 0, 0, 0)); g.alpha_composite(f, ((W - f.width) // 2, H - f.height)); norm.append(g)
    lay = {"idle": [0, 1, 2, 3], "move": [4, 5, 6, 7, 8, 9], "windup": [10, 11, 12, 13], "act": [10, 11, 12, 13]}
    for name, rc in (("root_crawler", {}), ("root_crawler__crimson", dict(hue=105, sat=2.0, val=1.5, mul=(1.1, 0.8, 0.8)))):
        fr = [recolor(f, **rc) if rc else f for f in norm]
        sh, used = creature_sheet(fr, lay, (40, 32), (38, 30))
        reg(name, sh, used, (40, 32))
    sprites_json["gemini_creatures"] = out
    report.append("creatures (game sheets) %d: %s" % (len(out), ", ".join(sorted(out))))


# ---------------------------------------------------------------- objects at exact footprint
OBJ_MAP = {
    7: ["workbench", "furnace", "anvil", "chest", "table", "chair", "bed", ("door", "closed"), ("door", "open"), "alchemy_table",
        "cooking_pot", "sawmill", "iron_chest", "gold_chest", "mushroom_chest", ("iron_door", "closed"), ("iron_door", "open"),
        ("gold_door", "closed"), ("gold_door", "open")],
    8: [("mushroom_door", "closed"), ("mushroom_door", "open"), "stone_table", "mushroom_table", "stone_chair", "mushroom_chair",
        "blue_bed", "bookcase", "dresser", "grandfather_clock", "piano", "sofa", "bench", "stool", "candelabra", "lamp_post",
        "glow_lantern", "campfire", "amber_lamp"],
}
STRETCH = {"door", "iron_door", "gold_door", "mushroom_door"}


def object_sizes():
    sizes = {}
    for f in glob.glob(os.path.join(REPO, "data", "objects*.json")):
        for o in json.load(open(f))["objects"]:
            sizes[o["id"]] = o["size"]
    return sizes


# New decorations (step 6d): id -> (sheet, how to find the picture, footprint in tiles)
#   ("blob", index in reading order) or ("cell", cols, rows, col, row)
DECOR = {
    "barrel": (28, ("blob", 2), (1, 2)), "crate": (28, ("blob", 3), (2, 2)), "signpost": (28, ("blob", 0), (2, 3)),
    "well": (28, ("blob", 4), (3, 3)), "scarecrow": (28, ("blob", 7), (2, 3)), "firewood": (28, ("blob", 8), (2, 2)),
    "fence": (28, ("blob", 1), (3, 1)), "mailbox": (28, ("blob", 9), (1, 2)), "flower_box": (28, ("blob", 6), (2, 1)),
    "clay_pot": (30, ("cell", 4, 4, 0, 3), (1, 2)), "tent": (33, ("cell", 4, 3, 2, 1), (3, 2)),
    "minecart": (41, ("cell", 4, 3, 0, 1), (3, 2)), "crystal_altar": (41, ("cell", 4, 3, 3, 2), (2, 3)),
    "winch": (41, ("cell", 4, 3, 0, 0), (2, 3)), "wheelbarrow": (46, ("blob", 4), (3, 2)), "ore_crates": (46, ("blob", 6), (3, 2)),
    "mining_crane": (46, ("blob", 7), (3, 4)), "grindstone": (46, ("blob", 3), (2, 2)), "sluice": (46, ("blob", 2), (3, 2)),
    "tool_rack": (46, ("blob", 0), (3, 2)), "lantern_post": (46, ("blob", 8), (2, 3)),
}


def build_decor():
    n_done = 0
    for oid, (n, how, size) in DECOR.items():
        if how[0] == "blob":
            c = crop(sheet(n), blobs(sheet(n), 14, 900)[how[1]])
        else:
            cell = grid_cells(sheet(n), how[1], how[2])[how[4]][how[3]]
            c = crop(cell, bbox(cell))
        save(fit(c, size[0] * 16, size[1] * 16), "objects", "%s__idle" % oid)
        n_done += 1
    report.append("decorations (new objects) %d" % n_done)


def build_objects():
    sizes = object_sizes()
    n_done = 0
    for n, names in OBJ_MAP.items():
        bl = blobs(sheet(n), 14, 900)
        assert len(bl) == len(names), (n, len(bl), len(names))
        for b, nm in zip(bl, names):
            kind, state = nm if isinstance(nm, tuple) else (nm, "idle")
            w, h = sizes[kind][0] * 16, sizes[kind][1] * 16
            c = crop(sheet(n), b)
            if kind in STRETCH:
                img = downscale(c, w, h)
            else:
                img = fit(c, w, h)
            save(img, "objects", "%s__%s" % (kind, state))
            n_done += 1
    # the sheet-08 campfire is tiny in a 3 x 1 footprint: use the wider stone-ring campfire of sheet 33 instead
    cell = grid_cells(sheet(33), 4, 3)[0][1]
    save(fit(crop(cell, bbox(cell)), 48, 16), "objects", "campfire__idle")
    report.append("objects (exact footprint) %d states from sheets 07 + 08" % n_done)


# ---------------------------------------------------------------- projectile strips
def fx_strip(n, cols, rows, row, picks, name, w=32, h=16):
    cells = grid_cells(sheet(n), cols, rows)[row]
    out = Image.new("RGBA", (w * len(picks), h), (0, 0, 0, 0))
    ims = []
    for ci in picks:
        c = cells[ci]
        bb = bbox(c)
        if bb is None:
            ims.append(None)
            continue
        ims.append(crop(c, bb))
    kmax = min(min((w - 2) / im.shape[1], (h - 2) / im.shape[0]) for im in ims if im is not None)
    for i, im in enumerate(ims):
        if im is None:
            continue
        k = min(kmax * 1.0, 1.0) if False else kmax
        nw, nh = max(1, round(im.shape[1] * k)), max(1, round(im.shape[0] * k))
        small = downscale(im, nw, nh)
        out.alpha_composite(small, (i * w + w - 1 - nw, (h - nh) // 2))  # head on the right, like ember_bolt
    save(out, "fx_game", name)


def build_fx():
    fx_strip(31, 4, 4, 3, [1, 2, 1, 2], "spore_bolt")      # nature
    fx_strip(31, 4, 4, 1, [1, 2, 1, 2], "frost_bolt")
    fx_strip(31, 4, 4, 2, [1, 2, 1, 2], "spark_bolt")
    fx_strip(31, 4, 4, 0, [1, 2, 1, 2], "fire_bolt")
    # flame puff: grows over its life (16 x 16 frames: small -> big -> burst)
    cells = grid_cells(sheet(31), 4, 4)[0]
    out = Image.new("RGBA", (64, 16), (0, 0, 0, 0))
    for i, ci in enumerate([0, 1, 2, 3]):
        c = cells[ci]; bb = bbox(c); cc = crop(c, bb)
        k = min(14.0 / cc.shape[1], 14.0 / cc.shape[0])
        s = downscale(cc, max(1, round(cc.shape[1] * k)), max(1, round(cc.shape[0] * k)))
        out.alpha_composite(s, (i * 16 + (16 - s.width) // 2, (16 - s.height) // 2))
    save(out, "fx_game", "flame_puff")
    report.append("fx_game: spore_bolt frost_bolt spark_bolt fire_bolt flame_puff")


def main():
    sprites_path = os.path.join(REPO, "data", "sprites.json")
    sj = json.load(open(sprites_path))

    # ---- bosses (3 x 2 grids of 384 x 432 cells; boss frames dumped at 1/4)
    sj.setdefault("gemini_boss", {})
    gb = build_guardian()
    for p in ("guardian_p1", "guardian_p2", "guardian_p3"):
        sj["gemini_boss"][p] = gb
    sj["prefer_gemini"] = True
    for n, grp, cols, rows, nm in [
        (23, "boss_blight_golem", 3, 2, ["idle", "walk", "punch", "charge", "slam", "hurt"]),
        (37, "boss_brood_spider", 3, 2, ["idle", "walk_a", "walk_b", "spit", "bite_idle", "rear"]),
        (42, "boss_cave_troll", 3, 2, ["idle", "walk_a", "walk_b", "windup", "slam", "hurt"]),
        (43, "boss_blight_wyvern", 3, 2, ["perch", "fly_a", "fly_b", "charge", "breath_a", "breath_b"]),
    ]:
        cells = [c for row in grid_cells(sheet(n), cols, rows) for c in row]
        boxes = [bbox(c) for c in cells]
        meta = {}
        for name, c, b in zip(nm, cells, boxes):
            if b is None:
                continue
            cc = crop(c, b)
            w, h = max(1, round(cc.shape[1] / 4)), max(1, round(cc.shape[0] / 4))
            save(downscale(cc, w, h), grp, name)
            meta[name] = {"w": w, "h": h}
            assets["%s/%s" % (grp, name)] = dict(meta[name], group=grp, sheet=n, note="mini-boss / boss frame, single pose")
        index[grp] = meta
        report.append("%-22s %d poses (sheet %02d)" % (grp, len(meta), n))

    build_creatures(sj)

    # ---- NPCs (sheets 14, 15: 3 characters x 4 frames, rows = characters)
    dump_rows(14, "npcs", 4, 3, ["merchant", "blacksmith_b", "herbalist"], 4, "villager")
    dump_rows(15, "npcs", 4, 3, ["wizard", "ranger_b", "innkeeper"], 4, "villager")
    # ---- wildlife, mounts, small creatures
    dump_rows(20, "wildlife", 4, 3, ["bunny", "robin", "fawn"], 4, "ambient animal")
    dump_rows(35, "wildlife", 4, 3, ["fish", "turtle", "jellyfish"], 4, "water animal")
    dump_rows(40, "creatures3", 4, 3, ["fairy", "stump", "crystal_hedgehog"], 4, "spare creatures")
    dump_rows(38, "mounts", 4, 3, ["horse", "stag", "bird"], 4, "mounts (saddled)")
    dump_rows(11, "enemies", 4, 3, ["slime_green", "slime_blue", "slime_purple"], 4, "slimes")
    dump_rows(12, "enemies", 4, 3, ["bat", "mushroom_red", "mushroom_teal"], 4, "bat + walking mushrooms (spore area)")
    dump_rows(13, "enemies", 4, 3, ["skeleton", "wraith", "stone_beetle"], 4, "dungeon / cave enemies")
    dump_rows(1, "fox_sheet", 4, 2, ["idle", "walk"], 4, "orange fox")
    # ---- VFX (4 columns = stages)
    dump_rows(27, "vfx", 4, 3, ["slash", "explosion", "heal"], 4, "melee slash arcs / explosion / heal sparkles")
    dump_rows(31, "vfx", 4, 4, ["fire", "frost", "lightning", "nature"], 4, "elemental: charge, small, big projectile, impact")
    # ---- traps (rows = trap type; 4 states)
    dump_rows(32, "traps", 4, 4, ["spikes", "pendulum", "dart_gargoyle", "fire_grate"], 4, "traps with animation states")
    # ---- props
    dump_blobs(28, "props_village", ["signpost", "fence", "barrel", "crate", "well", "clothesline", "flower_box", "scarecrow", "firewood",
                                      "mailbox", "stepping_stones", "bridge"], 4, "outdoor / village")
    dump_blobs(29, "props_cave", ["vine_s", "vine_m", "vine_l", "stalactite_s", "stalactite_l", "cobweb_corner", "cobweb_span",
                                  "crystal_blue_s", "crystal_blue_m", "crystal_blue_l", "crystal_purple_s", "crystal_purple_l",
                                  "stalagmite_s", "stalagmite_l"], 4, "cave decoration")
    # pots (sheet 30 rows 0-2 chests: wood / iron / crystal x closed, open, loot, empty; row 3 pot: whole, cracked, breaking, shards)
    dump_rows(30, "props_chests", 4, 4, ["wood", "iron", "crystal", "pot"], 4, "chest states closed/opening/full/empty; pot states whole/crack/break/shards")
    dump_rows(33, "props_camp", 4, 3, ["fire", "bedroll_tent", "pack_boxes"], 4, "camp: unlit/lit/spit/pot fire; bedroll, sleeping bag, tent, lantern log; backpack, desk, supplies")
    dump_rows(34, "props_dungeon_ext", 4, 3, ["door", "gate", "torch_switch"], 4, "dungeon door states, portcullis states, wall torch / plate / lever")
    dump_rows(41, "props_machines", 4, 3, ["winch", "minecart", "crystal_altar"], 4, "winch cranks, crystal minecart, crystal altar charge-up")
    dump_blobs(46, "props_mining", ["tool_rack", "anvil_stump", "sluice", "grindstone", "wheelbarrow", "coal_cart", "ore_crates", "crane",
                                    "lantern_post", "torch_barrel", "tnt_crate", "water_barrel"], 4, "mining / forge")
    dump_blobs(45, "props_study", [f"item_{i}" for i in range(12)], 4, "instruments, tomes, astronomy desk (unsorted, see contact sheet)")

    build_objects()
    build_decor()
    build_fx()

    with open(index_path, "w") as f:
        json.dump(index, f, indent=1)
    with open(sprites_path, "w") as f:
        json.dump(sj, f, indent=1)
    ap = os.path.join(REPO, "data", "gemini_assets.json")
    with open(ap, "w") as f:
        json.dump({"_doc": "Index of cut Gemini art: id -> group dir under art/gemini, frame info, suggested use. Written by tools/import_gemini_creatures.py.",
                   "assets": assets}, f, indent=1, sort_keys=True)
    print("\n".join(report))


main()
