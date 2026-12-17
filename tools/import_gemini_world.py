#!/usr/bin/env python3
"""Step 6d: cut the Gemini world sheets into art/tiles/<id>.png (4 variants of 16x16 side by side).
usage: python3 tools/import_gemini_world.py <hollowroot_sprites dir> [repo root]
Sheets are 4 columns x N rows of equal cells; the row -> tile id map is below (data, edit to remap)."""
import sys, os
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from gemini_lib import key_magenta

T = 16
SHEETS = {  # file prefix -> list of row tile ids (None = skip)
    "02": ["dirt", "grass", "stone", "copper_ore", "iron_ore", "gold_ore", "lumen_ore", "torch"],
    "03": ["bedrock", "blight_root", "blight_grass", "blight_heart", "ancient_root", "ruin_brick", "root_stone", "guardian_seal"],
    "04": ["amber_lantern", "log", "leaves", "plank", "mush_stone", "mush_grass", "glow_mushroom", "mush_stalk"],
    "05": ["mush_cap", "silver_ore", "stone_brick", "mossy_brick", "copper_brick", "iron_brick", "silver_brick", "gold_brick"],
    "06": ["dark_plank", "pale_plank", "glow_plank", "amber_block", "lumen_brick", "slime_block", "spore_brick", "sunstone_block", "obsidian_brick", "bone_brick"],
}
TRIM = {"torch", "amber_lantern", "log", "leaves", "glow_mushroom", "mush_stalk"}  # magenta-keyed: fit to bbox
INSET = 0.04


def box(im, w, h):
    return im.resize((w, h), Image.BOX)


def cut(cell, tid):
    if tid in TRIM:
        a = key_magenta(cell)
        ys, xs = np.where(a[..., 3] > 0.5)
        if len(xs) == 0:
            return None
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        rgba = Image.fromarray(a.astype(np.uint8))
        rgba = Image.fromarray(np.dstack([a[..., :3], a[..., 3:] * 255]).astype(np.uint8), "RGBA").crop((x0, y0, x1, y1))
        if tid in ("log", "leaves", "mush_stalk"):
            return box(rgba, T, T)  # fill the tile so stacked trunks join up
        # torch / lantern / small mushroom: keep aspect, fit to 16 high, centre
        s = min(T / rgba.width, T / rgba.height)
        w, h = max(1, round(rgba.width * s)), max(1, round(rgba.height * s))
        out = Image.new("RGBA", (T, T), (0, 0, 0, 0))
        out.paste(box(rgba, w, h), ((T - w) // 2, T - h if tid in ("torch", "glow_mushroom") else 0))
        return out
    w, h = cell.size
    m = int(w * INSET)
    return box(cell.crop((m, m, w - m, h - m)).convert("RGBA"), T, T)


def main():
    src = sys.argv[1]
    root = sys.argv[2] if len(sys.argv) > 2 else "."
    n = 0
    for prefix, rows in SHEETS.items():
        f = [x for x in os.listdir(src) if x.startswith(prefix + "_")][0]
        im = Image.open(os.path.join(src, f)).convert("RGB")
        cw, ch = im.width // 4, im.height // len(rows)
        for r, tid in enumerate(rows):
            if tid is None:
                continue
            strip = Image.new("RGBA", (T * 4, T), (0, 0, 0, 0))
            ok = True
            for c in range(4):
                t = cut(im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)), tid)
                if t is None:
                    ok = False
                    break
                strip.paste(t, (c * T, 0))
            if ok:
                strip.save(os.path.join(root, "art/tiles", tid + ".png"))
                n += 1
    print("tiles written:", n)


main()
