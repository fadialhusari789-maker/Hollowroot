#!/usr/bin/env python3
"""Step 8: import the Gemini round 2 + 3 art (JPG grids with a magenta background).

usage: python3 tools/import_gemini_round2.py [source dir] [repo root] [--only tiles,creatures,objects,items,fx,bg]

Source default: /mnt/project-files/hollowroot/gemini_round2 . Needs numpy, scipy, Pillow.
Mapping of every file to game ids: docs/GEMINI_ROUND2.md (same tables as the dicts below).

How it works (reusable for a later round):
  * the magenta background is keyed out with tolerance for JPG fuzz (gemini_lib.key_magenta)
  * tile sheets: the cell grid is calibrated from the full tiles (Gemini's pitch is never exact),
    each cell is box-downscaled to 16x16 and written as a 64x16 strip (4 variants; plain blocks
    get mirrored variants for free)
  * sprite sheets: every cell is cropped to its drawing; ONE scale per creature keeps the frames
    consistent; frames are anchored on the median foot / centre so animations do not jitter
  * objects / icons / fx: crop the drawing, fit it to its tile size (stretch if the aspect is close)
  * backgrounds: magenta sky -> transparent, mirrored for seamless tiling like the older layers
Writes art/*, data/sprites.json (creatures block) and data/gemini_round2_report.json.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(__file__))
from gemini_lib import key_magenta, downscale, icon32  # noqa: E402

SRC = "/mnt/project-files/hollowroot/gemini_round2"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
REPORT = {"warnings": [], "written": {}}


def warn(msg):
    REPORT["warnings"].append(msg)
    print("WARN", msg)


_cache = {}


def load(name):
    if name not in _cache:
        _cache[name] = key_magenta(os.path.join(SRC, name))
    return _cache[name]


# ---------------------------------------------------------------- tiles
# file -> rows of ids (None = not used by the game). ids are tile ids in data/tiles_step7.json.
TILE_SHEETS = {
    "r2_marsh_tiles.jpg": [
        ["marsh_mud", "marsh_grass", "peat", "grave_soil"],
        ["bog_water", None, "crypt_brick", "crypt_slab"],
        ["gravestone", "wisp_crystal_ore", "iron_fence", "dead_log"],
        ["dead_branch", "hanging_willow", "marsh_reeds", "wall_crypt"]],
    "r2_autumn_tiles.jpg": [
        ["autumn_grass", "leaf_dirt", "autumn_log", "birch_log"],
        ["leaves_orange", "leaves_red", "leaves_gold", "leaves_spirit"],
        ["fallen_leaves", "autumn_grass_tall", "spirit_amber_ore", "stone_path"],
        ["stone_lantern", "spirit_lantern_post", "shrine_wood", "wall_spirit"]],
    "r2_clock_tiles.jpg": [
        ["riveted_wall", "rust_plate", "brass_plate", "gear_block"],
        ["glass_pane", "conveyor_right", "steam_vent", "spring_pad"],
        ["cogstone_ore", "aether_ore", "brass_lamp", "pipe"],
        [None, None, None, "wall_clockwork"]],
    "r2_landmark_tiles_a.jpg": [
        ["shrine_stone", None, "hut_plank", None],
        [None, None, "cobweb", "iron_bars"],
        ["rubble", "crumble_floor", "water_still", None],
        ["library_plank", "seaglass", "trapdoor", "boss_gate"]],
    "r2_landmark_tiles_b.jpg": [
        ["skull_pile", "shackles", "straw", "hay"],
        ["treasure_pile", "hanging_herbs", "pressure_plate", "dart_trap_right"],
        ["rune_pillar", "spore_vent", "wall_dungeon", "wall_library"],
        ["wall_vault", "wall_shrine", "wall_hut", "wall_cabin"]],
}
# round 1 sheets (4 variants per row, no gaps): file -> {row: (tile id, [cell columns])}
TILE_STRIPS = {
    "lm_tiles_1.jpg": {0: "dungeon_brick", 3: "library_brick"},
    "lm_tiles_2.jpg": {1: "vault_brick", 3: "shrine_stone"},
}
TILE_RUNES = {"lm_tiles_2.jpg": {2: ["vault_rune_a", "vault_rune_b", "vault_rune_c", "rune_hint_c"]}}
# tiles that must keep their drawing as is (direction / transparent shapes): no mirrored variants
NO_FLIP = {"conveyor_right", "conveyor_left", "dart_trap_left", "dart_trap_right", "gravestone", "stone_lantern",
           "spirit_lantern_post", "brass_lamp", "iron_fence", "hanging_willow", "marsh_reeds", "dead_branch", "dead_log",
           "boss_gate", "trapdoor", "pipe", "steam_vent", "spring_pad", "pressure_plate", "shrine_stone", "wisp_crystal_ore",
           "gear_block", "spirit_amber_ore", "cogstone_ore", "aether_ore", "treasure_pile", "skull_pile", "shackles", "rune_pillar",
           "vault_rune_a", "vault_rune_b", "vault_rune_c", "rune_hint_a", "rune_hint_b", "rune_hint_c", "hanging_herbs",
           "iron_bars", "autumn_log", "birch_log", "straw", "hay"}


def blob_boxes(rgba, min_area=30):
    """Bounding boxes of the drawn pieces (tiny keying specks dropped)."""
    m = rgba[..., 3] > 0.5
    lab, n = ndimage.label(m)
    out = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        if (lab[sl] == i + 1).sum() >= min_area:
            out.append((sl[1].start, sl[0].start, sl[1].stop, sl[0].stop))
    return out


def tile_rects(rgba, rows, cols):
    """Calibrated ((slope, offset) for x, same for y, size) of the tile cells.
    Fitted on the separate full-size tiles (Gemini's pitch is never exact); sheets whose tiles touch
    (blobs merge) fall back to the rigid grid."""
    h, w = rgba.shape[:2]
    pw, ph = w / float(cols), h / float(rows)
    boxes = blob_boxes(rgba, 2000)
    full = [b for b in boxes if 0.8 * pw < (b[2] - b[0]) < 1.1 * pw and 0.8 * ph < (b[3] - b[1]) < 1.1 * ph
            and rgba[b[1]:b[3], b[0]:b[2], 3].mean() > 0.93]  # solid squares only (bushes etc. are not tiles)
    rigid = ((pw, 0.0), (ph, 0.0), int(min(pw, ph)))
    if len(full) < 3:
        return rigid
    cx = np.array([round(((b[0] + b[2]) / 2) / pw - 0.5) for b in full], float)
    cy = np.array([round(((b[1] + b[3]) / 2) / ph - 0.5) for b in full], float)
    if len(set(cx)) < 2 or len(set(cy)) < 2:
        return rigid
    fx = np.polyfit(cx, np.array([b[0] for b in full], float), 1)
    fy = np.polyfit(cy, np.array([b[1] for b in full], float), 1)
    size = int(np.median([b[2] - b[0] for b in full]))
    if not (0.8 * pw < fx[0] < 1.1 * pw):
        return rigid
    return (fx[0], fx[1]), (fy[0], fy[1]), size


def cell_image(rgba, fx, fy, size, r, c):
    x0 = int(round(fx[1] + fx[0] * c))
    y0 = int(round(fy[1] + fy[0] * r))
    x0, y0 = max(x0, 0), max(y0, 0)
    return rgba[y0:y0 + size, x0:x0 + size]


def boost_alpha(rgba):
    """thin pale line art (cobweb): the lines are narrower than a downscaled pixel, so keep them by raising alpha."""
    out = rgba.copy()
    out[..., 3] = 1.0 - np.clip((np.minimum(rgba[..., 0], rgba[..., 2]) - rgba[..., 1] - 60) / 120.0, 0, 1)
    return out


def downscale_soft(rgba, size=16):
    """like downscale but any pixel that is at least 15% covered becomes opaque (thin lines survive)."""
    img = downscale(rgba, size, size)
    pm = rgba[..., :3] * rgba[..., 3:4]
    al = np.asarray(Image.fromarray(rgba[..., 3], "F").resize((size, size), Image.BOX))
    rgb = np.stack([np.asarray(Image.fromarray(pm[..., c], "F").resize((size, size), Image.BOX)) for c in range(3)], -1) / np.maximum(al[..., None], 1e-4)
    out = np.zeros((size, size, 4), np.uint8)
    out[..., :3] = np.clip(rgb, 0, 255)
    out[..., 3] = np.where(al >= 0.15, 255, 0)
    return Image.fromarray(out, "RGBA")


def strip(tile, flip_variants):
    out = Image.new("RGBA", (64, 16), (0, 0, 0, 0))
    mir = tile.transpose(Image.FLIP_LEFT_RIGHT)
    for i in range(4):
        out.paste(mir if (flip_variants and i % 2 == 1) else tile, (i * 16, 0))
    return out


def write_png(img, rel):
    p = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    img.save(p)
    REPORT["written"].setdefault(rel.split("/")[1], []).append(os.path.basename(rel))


def do_tiles():
    for fname, rows in TILE_SHEETS.items():
        rgba = load(fname)
        fx, fy, size = tile_rects(rgba, len(rows), len(rows[0]))
        for r, row in enumerate(rows):
            for c, tid in enumerate(row):
                if tid is None:
                    continue
                cell = cell_image(rgba, fx, fy, size, r, c)
                if (cell[..., 3] > 0.5).sum() < 40:
                    warn("%s: empty cell for %s" % (fname, tid))
                    continue
                tile = downscale_soft(boost_alpha(cell)) if tid == "cobweb" else downscale(cell, 16, 16)
                write_png(strip(tile, tid not in NO_FLIP), "art/tiles/%s.png" % tid)
                if tid == "conveyor_right":
                    write_png(strip(tile.transpose(Image.FLIP_LEFT_RIGHT), False), "art/tiles/conveyor_left.png")
                if tid == "dart_trap_right":
                    write_png(strip(tile.transpose(Image.FLIP_LEFT_RIGHT), False), "art/tiles/dart_trap_left.png")
    # round 1: rows of 4 variants without gaps (rigid 4x4 grid)
    for fname, spec in TILE_STRIPS.items():
        rgba = load(fname)
        fx, fy, size = tile_rects(rgba, 4, 4)
        for row, tid in spec.items():
            out = Image.new("RGBA", (64, 16), (0, 0, 0, 0))
            for c in range(4):
                out.paste(downscale(cell_image(rgba, fx, fy, size, row, c), 16, 16), (c * 16, 0))
            write_png(out, "art/tiles/%s.png" % tid)
    for fname, spec in TILE_RUNES.items():
        rgba = load(fname)
        fx, fy, size = tile_rects(rgba, 4, 4)
        for row, ids in spec.items():
            for c, tid in enumerate(ids):
                cell = cell_image(rgba, fx, fy, size, row, c)
                write_png(strip(downscale(cell, 16, 16), False), "art/tiles/%s.png" % tid)
    # the hint runes use the same drawings as the puzzle runes (a/b/c)
    for a, b in [("vault_rune_a", "rune_hint_a"), ("vault_rune_b", "rune_hint_b")]:
        write_png(Image.open(os.path.join(ROOT, "art/tiles/%s.png" % a)), "art/tiles/%s.png" % b)


# ---------------------------------------------------------------- creatures
# file -> [(id, first row of its 2 rows, flip_x)], layout 4 columns, frames idle1 idle2 move1-4 atk1 atk2
CREATURE_SHEETS = {
    "r2_monsters_marsh_a.jpg": [("marsh_wisp", 0, False), ("grave_hound", 2, False)],
    "r2_monsters_marsh_b.jpg": [("bone_heron", 0, False), ("peat_lurker", 2, False)],
    "r2_monsters_autumn_a.jpg": [("spirit_fox", 0, False), ("chestnut_beetle", 2, False)],
    "r3_monsters_autumn_b.jpg": [("leaf_whirl", 0, False), ("scarecrow_stalker", 2, False)],
    "r3_monsters_clock_a.jpg": [("cog_beetle", 0, False), ("kettle_drone", 2, False)],
    "r3_monsters_clock_b.jpg": [("rust_automaton", 0, False), ("gear_mite", 2, False)],
}
MINIBOSS_SHEETS = {"r3_minibosses_a.jpg": [("gravedigger", 0), ("lantern_keeper", 2)]}
FLIP = set()  # creature ids whose drawing faces left (filled after the visual check)


def cell_origin(rgba, rows, cols, r, c):
    h, w = rgba.shape[:2]
    return (int(c * w / cols), int(r * h / rows))


def cell_boxes(rgba, rows, cols):
    """drawing bbox (x0,y0,x1,y1) per rigid cell, or None."""
    h, w = rgba.shape[:2]
    out = {}
    boxes = blob_boxes(rgba, 25)
    for r in range(rows):
        for c in range(cols):
            x0, x1, y0, y1 = c * w / cols, (c + 1) * w / cols, r * h / rows, (r + 1) * h / rows
            mine = [b for b in boxes if x0 <= (b[0] + b[2]) / 2 < x1 and y0 <= (b[1] + b[3]) / 2 < y1]
            out[(r, c)] = (min(b[0] for b in mine), min(b[1] for b in mine), max(b[2] for b in mine), max(b[3] for b in mine)) if mine else None
    return out


def place_sheet(frames_by_row, target, name, flip=False):
    """frames_by_row: list of rows, each a list of crops (<=4). Builds the grid sheet with 4 columns."""
    crops = [c for row in frames_by_row for c in row if c is not None]
    ws = [c["w"] for c in crops]
    hs = [c["h"] for c in crops]
    k = min(target[0] / max(ws), target[1] / max(hs))
    med_cx = float(np.median([c["cx"] for c in crops]))
    med_bot = float(np.median([c["bottom"] for c in crops]))
    left = max(med_cx - c["x0"] for c in crops) * k
    right = max(c["x1"] - med_cx for c in crops) * k
    top = max(med_bot - c["y0"] for c in crops) * k
    below = max(0.0, max(c["bottom"] - med_bot for c in crops) * k)
    half = int(np.ceil(max(left, right))) + 1
    fw, fh = 2 * half, int(np.ceil(top + below)) + 2
    sheet = Image.new("RGBA", (fw * 4, fh * len(frames_by_row)), (0, 0, 0, 0))
    for r, row in enumerate(frames_by_row):
        for c, cr in enumerate(row):
            if cr is None:
                continue
            nw, nh = max(1, round(cr["w"] * k)), max(1, round(cr["h"] * k))
            img = downscale(cr["img"], nw, nh)
            dx = (cr["x0"] - med_cx) * k
            if flip:
                img = img.transpose(Image.FLIP_LEFT_RIGHT)
                dx = -(cr["x1"] - med_cx) * k
            px = int(round(half + dx))
            py = int(round(fh - 1 - below + (cr["bottom"] - med_bot) * k - nh))
            px = max(0, min(px, fw - nw))
            py = max(0, min(py, fh - nh))
            cell = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
            cell.paste(img, (px, py))
            sheet.alpha_composite(cell, (c * fw, r * fh))
    return sheet, fw, fh


def crop_of(rgba, box, origin=(0, 0)):
    """origin = top-left of the sheet cell: positions are kept cell-relative so animation frames line up."""
    x0, y0, x1, y1 = box
    ox, oy = origin
    return {"img": rgba[y0:y1, x0:x1], "x0": x0 - ox, "x1": x1 - ox, "y0": y0 - oy, "y1": y1 - oy, "w": x1 - x0, "h": y1 - y0,
            "cx": (x0 + x1) / 2.0 - ox, "bottom": y1 - oy}


def creature_data():
    d = json.load(open(os.path.join(ROOT, "data/creatures_step7.json")))
    L = d.get("creatures")
    return {c["id"]: c for c in (L if isinstance(L, list) else L.values())}


def do_creatures():
    cd = creature_data()
    sp_path = os.path.join(ROOT, "data/sprites.json")
    sp = json.load(open(sp_path))
    for fname, specs in CREATURE_SHEETS.items():
        rgba = load(fname)
        boxes = cell_boxes(rgba, 4, 4)
        for cid, r0, _ in specs:
            def cr(r, c):
                b = boxes[(r, c)]
                return crop_of(rgba, b, cell_origin(rgba, 4, 4, r, c)) if b else None
            idle = [cr(r0, 0), cr(r0, 1)]
            move = [cr(r0, 2), cr(r0, 3), cr(r0 + 1, 0), cr(r0 + 1, 1)]
            atk = [cr(r0 + 1, 2), cr(r0 + 1, 3)]
            if any(x is None for x in idle + move + atk):
                warn("%s: missing frames, using code art for the gaps" % cid)
                move = [m or idle[0] for m in move]
                atk = [a or idle[0] for a in atk]
            sheet_rows = [idle + [None, None], move, atk + [None, None], atk + [None, None]]
            size = cd[cid]["size"]
            target = (max(16, size[0] * 1.35), max(16, size[1] * 1.3))
            sheet, fw, fh = place_sheet(sheet_rows, target, cid, cid in FLIP)
            write_png(sheet, "art/creatures/%s.png" % cid)
            sp["creatures"][cid] = {"w": fw, "h": fh, "cols": 4, "rows": [2, 4, 2, 2]}
    for fname, specs in MINIBOSS_SHEETS.items():
        rgba = load(fname)
        boxes = cell_boxes(rgba, 4, 4)
        for cid, r0 in specs:
            def cr(r, c):
                b = boxes[(r, c)]
                return crop_of(rgba, b, cell_origin(rgba, 4, 4, r, c)) if b else None
            rows = [[cr(r0, 0), cr(r0, 1), None, None], [cr(r0, 2), cr(r0, 3), None, None],
                    [cr(r0 + 1, 0), cr(r0 + 1, 1), None, None], [cr(r0 + 1, 2), cr(r0 + 1, 3), None, None]]
            size = cd[cid]["size"]
            sheet, fw, fh = place_sheet(rows, (size[0] * 1.5, size[1] * 1.3), cid, cid in FLIP)
            write_png(sheet, "art/creatures/%s.png" % cid)
            sp["creatures"][cid] = {"w": fw, "h": fh, "cols": 4, "rows": [2, 2, 2, 2]}
    rgba = load("r3_miniboss_overseer.jpg")
    boxes = cell_boxes(rgba, 4, 4)
    rows = [[crop_of(rgba, boxes[(r, c)], cell_origin(rgba, 4, 4, r, c)) if boxes[(r, c)] else None for c in range(4)] for r in range(4)]
    size = cd["brass_overseer"]["size"]
    sheet, fw, fh = place_sheet(rows, (size[0] * 1.5, size[1] * 1.3), "brass_overseer", "brass_overseer" in FLIP)
    write_png(sheet, "art/creatures/brass_overseer.png")
    sp["creatures"]["brass_overseer"] = {"w": fw, "h": fh, "cols": 4, "rows": [4, 4, 4, 4]}
    json.dump(sp, open(sp_path, "w"), indent=1)


# ---------------------------------------------------------------- objects
OBJECTS = {
    "r3_objects_a.jpg": (4, 4, [
        [("marsh_chest", 2, 2, "idle"), ("autumn_chest", 2, 2, "idle"), ("brass_chest", 2, 2, "idle"), ("library_chest", 2, 2, "idle")],
        [("hut_door", 1, 3, "closed"), ("crypt_door", 1, 3, "closed"), ("weapon_rack", 3, 2, "idle"), ("stag_trophy", 2, 2, "idle")],
        [("chandelier", 3, 2, "idle"), ("seaglass_lantern", 1, 2, "idle"), ("shrine_altar", 3, 2, "idle"), ("cell_bed", 3, 1, "idle")],
        [("vault_pedestal", 1, 2, "idle"), ("mushroom_bed", 3, 1, "idle"), ("jar_shelf", 3, 2, "idle"), ("spore_lamp", 1, 2, "idle")]]),
    "r3_objects_b.jpg": (3, 3, [
        [("rug", 4, 1, "idle"), ("tide_statue", 2, 4, "idle"), ("fox_statue", 2, 2, "idle")],
        [("autumn_shrine_altar", 3, 2, "idle"), ("broken_automaton", 3, 4, "idle"), ("giant_gear", 4, 4, "idle")],
        [("wall_clock", 2, 2, "idle"), ("steam_engine", 4, 3, "idle"), ("spirit_gate", 6, 5, "idle")]]),
}


def fit_object(crop_rgba, tw, th):
    h, w = crop_rgba.shape[:2]
    asp_src, asp_dst = w / float(h), tw / float(th)
    if abs(asp_src / asp_dst - 1.0) <= 0.3:
        return downscale(crop_rgba, tw, th)
    k = min(tw / float(w), th / float(h))
    nw, nh = max(1, round(w * k)), max(1, round(h * k))
    out = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    out.paste(downscale(crop_rgba, nw, nh), ((tw - nw) // 2, th - nh))
    return out


def do_objects():
    for fname, (rows, cols, grid) in OBJECTS.items():
        rgba = load(fname)
        boxes = cell_boxes(rgba, rows, cols)
        for r in range(rows):
            for c in range(cols):
                oid, tw, th, state = grid[r][c]
                b = boxes[(r, c)]
                if b is None:
                    warn("%s: empty cell for %s" % (fname, oid))
                    continue
                img = fit_object(rgba[b[1]:b[3], b[0]:b[2]], tw * 16, th * 16)
                write_png(img, "art/objects/%s__%s.png" % (oid, state))


# ---------------------------------------------------------------- items (32x32)
ITEMS = {
    "r3_items_1.jpg": ["gold_maple_leaf", "straw_bundle", "chestnut", "spirit_amber", "spirit_bar", "brass_cog", "brass_bar", "aether_shard",
                       "windup_key", "steam_core", "rust_scrap", "ectoplasm", "wisp_crystal", "wisp_bar", "grave_dust", "heron_feather"],
    "r3_items_2.jpg": ["peat_clump", "old_book", "cobweb_silk", "ancient_coin", "seaglass", "bone_blade", "leaf_blade", "cog_sword",
                       "jailers_dagger", "vault_broadsword", "rusty_spear", "heron_spear", "gravediggers_shovel", "tide_staff", "wisp_wand", "amber_staff"],
    "r3_items_3.jpg": ["brass_charm", "wisp_charm", "archivists_lens", "warden_tome", "tide_pearl", "shrine_charm", "jailers_ring", "vault_ring",
                       "hermits_charm", "wisp_lantern", "spirit_lantern_charm", "fox_tail_charm", "pocket_watch", "vault_key", "dungeon_key", "vault_gem"],
    "r3_items_4.jpg": ["spore_jar", "herb_bundle", "tide_scale", "note_archive_ledger", "note_warden_journal", "note_tide_carving", "note_prisoner",
                       "note_vault_inscription", "note_hermit_recipe", "note_gravedigger", "note_keeper", "note_overseer"],
}
# block items: icon = the 16px tile art scaled up (only when no better icon exists)


def do_items():
    for fname, ids in ITEMS.items():
        rgba = load(fname)
        boxes = cell_boxes(rgba, 4, 4)
        for i, iid in enumerate(ids):
            b = boxes[(i // 4, i % 4)]
            if b is None:
                warn("%s: empty cell for %s" % (fname, iid))
                continue
            ic = icon32(rgba[b[1]:b[3], b[0]:b[2]])
            if ic is None:
                warn("%s: no icon for %s" % (fname, iid))
                continue
            write_png(ic, "art/items/%s.png" % iid)


def do_block_icons():
    """Item icons for placeable tiles: the tile art itself (32x32, nearest) when the item has no icon yet."""
    items = json.load(open(os.path.join(ROOT, "data/items_step7.json")))
    L = items.get("items", items)
    L = L if isinstance(L, list) else list(L.values())
    for it in L:
        iid = it["id"]
        p = os.path.join(ROOT, "art/items/%s.png" % iid)
        tp = os.path.join(ROOT, "art/tiles/%s.png" % iid)
        if os.path.exists(p) or not os.path.exists(tp):
            continue
        t = Image.open(tp).convert("RGBA").crop((0, 0, 16, 16)).resize((32, 32), Image.NEAREST)
        write_png(t, "art/items/%s.png" % iid)


# ---------------------------------------------------------------- fx strips (4 frames, frame width fw, height 16)
FX = {
    "r3_fx_a.jpg": [("dart", 16, 8), ("steam_puff", 16, 24), ("spore_cloud_g", 24, 24), ("rune_glow", 16, 16)],
    "r3_fx_b.jpg": [("dust_poof", 32, 32), ("ghost_flame", 16, 16), ("leaf_blade_fx", 16, 8), ("saw_disc", 16, 16)],
}


def do_fx():
    for fname, rows in FX.items():
        rgba = load(fname)
        boxes = cell_boxes(rgba, 4, 4)
        for r, (name, fw, fh) in enumerate(rows):
            crops = [boxes[(r, c)] for c in range(4)]
            if any(c is None for c in crops):
                warn("%s: missing frames for %s" % (fname, name))
                continue
            mw = max(b[2] - b[0] for b in crops)
            mh = max(b[3] - b[1] for b in crops)
            k = min(fw / float(mw), fh / float(mh))
            cell_h = 16 if fh <= 16 else fh
            out = Image.new("RGBA", (fw * 4, cell_h), (0, 0, 0, 0))
            for c, b in enumerate(crops):
                nw, nh = max(1, round((b[2] - b[0]) * k)), max(1, round((b[3] - b[1]) * k))
                img = downscale(rgba[b[1]:b[3], b[0]:b[2]], nw, nh)
                out.paste(img, (c * fw + (fw - nw) // 2, (cell_h - nh) // 2))
            write_png(out, "art/fx/%s.png" % name)


# ---------------------------------------------------------------- backgrounds
BGS = {"r3_bg_marsh.jpg": ("g_marsh_mid", True), "r3_bg_autumn.jpg": ("g_autumn_mid", True), "r3_bg_clock.jpg": ("g_clockwork", False)}


def despill(a, band=6, everywhere=False):
    """pull magenta spill out of the colours of pixels near the keyed-out sky (purple fringes on branches / moss)."""
    gone = a[..., 3] < 0.5
    near = ndimage.binary_dilation(gone, iterations=band) & ~gone
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g
    bad = (near | (everywhere & (a[..., 3] > 0.5))) & (mag > (45 if everywhere else 20))
    out = a.copy()
    out[..., 3] = np.where(near & (mag > 70), 0.0, a[..., 3])  # left-over magenta pixels in the fringe
    out[..., 0] = np.where(bad, np.minimum(r, g + 12), r)
    out[..., 2] = np.where(bad, np.minimum(b, g + 12), b)
    return out


def do_bg():
    for fname, (out, sky) in BGS.items():
        im = Image.open(os.path.join(SRC, fname)).convert("RGB")
        a = key_magenta(im) if sky else np.dstack([np.asarray(im, np.float32), np.ones((im.height, im.width), np.float32)])
        # height 720 like the other layers, mirrored for seamless tiling
        if sky:
            a = despill(a, everywhere=(out == "g_marsh_mid"))  # the marsh art has no pink of its own
        k = 720.0 / im.height
        w = round(im.width * k)
        rgb = Image.fromarray(a[..., :3].astype(np.uint8)).resize((w, 720), Image.LANCZOS)
        al = Image.fromarray((a[..., 3] * 255).astype(np.uint8)).resize((w, 720), Image.BILINEAR)
        # hard-ish alpha so the sky edge stays clean
        alp = np.where(np.asarray(al) > 127, 255, 0).astype(np.uint8)
        one = Image.fromarray(np.dstack([np.asarray(rgb), alp]), "RGBA")
        wide = Image.new("RGBA", (w * 2, 720), (0, 0, 0, 0))
        wide.paste(one, (0, 0))
        wide.paste(one.transpose(Image.FLIP_LEFT_RIGHT), (w, 0))
        write_png(wide, "art/bg/%s.png" % out)


def main():
    global SRC, ROOT
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) > 0:
        SRC = args[0]
    if len(args) > 1:
        ROOT = args[1]
    only = None
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = a.split("=", 1)[1].split(",")
    steps = [("tiles", do_tiles), ("creatures", do_creatures), ("objects", do_objects), ("items", do_items), ("fx", do_fx), ("bg", do_bg)]
    for name, fn in steps:
        if only is None or name in only:
            print("==", name)
            fn()
    if only is None or "items" in only:
        do_block_icons()
    json.dump(REPORT, open(os.path.join(ROOT, "data/gemini_round2_report.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
