#!/usr/bin/env python3
"""Generates the rusty wood-and-iron UI skin with roots growing over the corners.

Where the ChatGPT pack only has flat dark frames, this script builds weathered 9-slice
textures from the pack's own palette (bark browns and moss greens of the logo, the amber
and gold trims of the UI sheets). Output: art/ui/skin_*.png. Deterministic (fixed seeds).
Usage: python3 tools/make_ui_skin.py [repo_dir]
"""
import os, random, sys
from PIL import Image, ImageDraw

repo = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(repo, "art", "ui")

def hexc(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

OUTLINE = hexc("#1a110c")
RUST_D = hexc("#4a2c1c"); RUST_M = hexc("#7a4a2a"); RUST_L = hexc("#a8672f"); RUST_HI = hexc("#d79a52")
WOOD_D = hexc("#1f150f", 238); WOOD_M = hexc("#2b1d14", 238); WOOD_L = hexc("#37261a", 238)
BARK_D = hexc("#4a2e17"); BARK_M = hexc("#6b4423"); BARK_L = hexc("#8f5f2e")
MOSS_D = hexc("#3d6b22"); MOSS_M = hexc("#5f9a2e"); MOSS_L = hexc("#9ad04a")
GOLD = hexc("#e8b84a"); GREEN = hexc("#5ad06a")

def new(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))

def wood_fill(im, box, rng, alpha=238, plank=8):
    x0, y0, x1, y1 = box
    px = im.load()
    for y in range(y0, y1):
        band = ((y - y0) // plank) % 2
        for x in range(x0, x1):
            c = WOOD_M if band == 0 else WOOD_L
            r = rng.random()
            if r < 0.07:
                c = WOOD_D
            elif r < 0.10:
                c = WOOD_L if band == 0 else WOOD_M
            if (y - y0) % plank == 0:
                c = WOOD_D
            px[x, y] = c[:3] + (alpha,)
    # a few nail dots / knots
    for _ in range(max(1, (x1 - x0) * (y1 - y0) // 150)):
        x = rng.randrange(x0, x1); y = rng.randrange(y0, y1)
        px[x, y] = WOOD_D[:3] + (alpha,)

def rust_band(im, box, rng, thick=3, light_top_left=True):
    """Draws a rusty iron frame (outline + band) just inside `box` (inclusive coords)."""
    x0, y0, x1, y1 = box
    d = ImageDraw.Draw(im)
    d.rectangle([x0, y0, x1, y1], outline=OUTLINE)
    px = im.load()
    for t in range(1, thick + 1):
        for x in range(x0 + t, x1 - t + 1):
            for y in (y0 + t, y1 - t):
                px[x, y] = pick_rust(rng, t, thick, y == y0 + t and light_top_left)
        for y in range(y0 + t, y1 - t + 1):
            for x in (x0 + t, x1 - t):
                px[x, y] = pick_rust(rng, t, thick, x == x0 + t and light_top_left)
    d.rectangle([x0 + thick + 1, y0 + thick + 1, x1 - thick - 1, y1 - thick - 1], outline=hexc("#120a07", 230))

def pick_rust(rng, t, thick, lit):
    r = rng.random()
    if lit and t == 1:
        return RUST_HI if r < 0.3 else RUST_L
    if t == thick:
        return RUST_D if r < 0.7 else RUST_M
    base = RUST_M
    if r < 0.18: base = RUST_L
    elif r < 0.32: base = RUST_D
    elif r < 0.36: base = hexc("#c97b3a")  # fresh rust fleck
    return base

def rivet(im, x, y):
    px = im.load()
    for dx, dy, c in ((0, 0, hexc("#c9b08a")), (1, 0, hexc("#8a7556")), (0, 1, hexc("#8a7556")), (1, 1, hexc("#4a3a2a"))):
        px[x + dx, y + dy] = c

def line_pts(p0, p1):
    (x0, y0), (x1, y1) = p0, p1
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    return [(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n)) for i in range(n + 1)]

def root(im, pts, rng, width=2, leaves=True, bounds=None):
    """Draw a root along a polyline of points: bark with light top-left edge, moss patches, leaf buds."""
    px = im.load()
    W, H = im.size
    path = []
    for a, b in zip(pts, pts[1:]):
        path += line_pts(a, b)
    for i, (x, y) in enumerate(path):
        w = width if i < len(path) * 0.7 else max(1, width - 1)
        for dx in range(w):
            for dy in range(w):
                xx, yy = x + dx, y + dy
                if 0 <= xx < W and 0 <= yy < H:
                    c = BARK_M
                    if dx == 0 and dy == 0: c = BARK_L
                    elif dx == w - 1 and dy == w - 1: c = BARK_D
                    px[xx, yy] = c
        if rng.random() < 0.12 and 0 <= x < W and 0 <= y < H:
            px[x, y] = MOSS_M
    if leaves:
        for i in range(2, len(path) - 1, 5):
            x, y = path[i]
            for dx, dy, c in ((1, -1, MOSS_L), (2, -1, MOSS_M), (1, -2, MOSS_M), (2, -2, MOSS_D)):
                xx, yy = x + dx * rng.choice((1, -1)), y + dy
                if 0 <= xx < W and 0 <= yy < H:
                    px[xx, yy] = c

def moss_patch(im, x, y, rng, n=7):
    px = im.load(); W, H = im.size
    for _ in range(n):
        xx = x + rng.randrange(-3, 4); yy = y + rng.randrange(-2, 3)
        if 0 <= xx < W and 0 <= yy < H and px[xx, yy][3] > 0:
            px[xx, yy] = rng.choice((MOSS_D, MOSS_M, MOSS_M, MOSS_L))

def make_panel(name, size, border, seed, corner, roots=True, thick=3):
    rng = random.Random(seed)
    im = new(size, size)
    wood_fill(im, (1, 1, size - 1, size - 1), rng)
    rust_band(im, (0, 0, size - 1, size - 1), rng, thick=thick)
    # rivets in the corners and mid-edges of the iron band
    for (x, y) in ((2, 2), (size - 4, 2), (2, size - 4), (size - 4, size - 4)):
        rivet(im, x, y)
    # rust streaks running down from the top edge
    px = im.load()
    for _ in range(size // 4):
        x = rng.randrange(corner, size - corner); y0 = thick + 1
        for k in range(rng.randrange(2, 5)):
            if px[x, y0 + k][3] > 0:
                px[x, y0 + k] = hexc("#5a3a22", 240)
    if roots:
        c = corner
        # top-left: root curling in from outside, over the rim and into the panel
        root(im, [(0, c + 5), (2, c - 1), (5, c - 6), (10, c - 9), (c + 3, c - 10)], rng, 2)
        root(im, [(4, 0), (6, 5), (6, 10), (9, 13)], rng, 2)
        root(im, [(0, 4), (4, 6), (8, 7)], rng, 1)
        moss_patch(im, 8, 8, rng, 12)
        # bottom-right: heavier roots wrapping the corner
        s = size - 1
        root(im, [(s, s - c - 4), (s - 2, s - c + 3), (s - 5, s - 8), (s - 10, s - 5), (s - c - 5, s - 2)], rng, 2)
        root(im, [(s - 3, s), (s - 7, s - 4), (s - 7, s - 9)], rng, 2)
        moss_patch(im, s - 9, s - 5, rng, 12)
        # top-right and bottom-left: small tendrils and moss tufts
        root(im, [(s, 7), (s - 4, 5), (s - 7, 8)], rng, 1)
        moss_patch(im, s - 5, 3, rng, 8)
        root(im, [(0, s - 7), (4, s - 6), (7, s - 3)], rng, 1)
        moss_patch(im, 4, s - 4, rng, 8)
    im.save(os.path.join(OUT, name))

def make_button(name, hot, seed):
    w, h = 48, 20
    rng = random.Random(seed)
    im = new(w, h)
    px = im.load()
    for y in range(h):
        for x in range(w):
            base = hexc("#6a4426") if not hot else hexc("#8a5a2c")
            r = rng.random()
            c = base
            if r < 0.15: c = hexc("#563520") if not hot else hexc("#7a4c24")
            elif r < 0.22: c = hexc("#8a5a30") if not hot else hexc("#b0763a")
            px[x, y] = c
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], outline=OUTLINE)
    for x in range(1, w - 1):
        px[x, 1] = RUST_HI if hot else RUST_L
        px[x, h - 2] = RUST_D
    for y in range(1, h - 1):
        px[1, y] = RUST_L
        px[w - 2, y] = RUST_D
    for (x, y) in ((3, 3), (w - 5, 3), (3, h - 5), (w - 5, h - 5)):
        rivet(im, x, y)
    root(im, [(0, 10), (3, 12), (6, 15)], rng, 1)
    root(im, [(w - 1, 4), (w - 4, 6)], rng, 1, leaves=False)
    moss_patch(im, 6, 4, rng, 5)
    im.save(os.path.join(OUT, name))

def make_slot(name, rim, seed, glow=None, fill=None):
    s = 22
    rng = random.Random(seed)
    im = new(s, s)
    px = im.load()
    base = fill or hexc("#1c120c")
    for y in range(s):
        for x in range(s):
            r = rng.random()
            px[x, y] = base if r > 0.12 else hexc("#150d09")
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, s - 1, s - 1], outline=OUTLINE)
    for t, col in ((1, rim[0]), (2, rim[1])):
        d.rectangle([t, t, s - 1 - t, s - 1 - t], outline=col)
    # inner shadow: dark top/left, so the slot reads as recessed
    for i in range(3, s - 3):
        px[i, 3] = hexc("#0e0805"); px[3, i] = hexc("#0e0805")
    px[2, 2] = rim[0]; px[s - 3, s - 3] = rim[1]
    rivet(im, 0, 0) if False else None
    if glow:
        for i in range(2, s - 2):
            for (x, y) in ((i, 2), (2, i), (i, s - 3), (s - 3, i)):
                if rng.random() < 0.5:
                    px[x, y] = glow
    root(im, [(0, 6), (2, 4), (3, 1)], rng, 1, leaves=False)
    moss_patch(im, 2, 2, rng, 3)
    im.save(os.path.join(OUT, name))

def make_bar_frame(name, seed):
    w, h = 24, 12
    rng = random.Random(seed)
    im = new(w, h)
    px = im.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = hexc("#1a110c", 235)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], outline=OUTLINE)
    for t, col in ((1, RUST_L), (2, RUST_M)):
        d.rectangle([t, t, w - 1 - t, h - 1 - t], outline=col)
    for x in range(2, w - 2):
        px[x, 1] = RUST_HI if rng.random() < 0.3 else RUST_L
    root(im, [(0, 8), (3, 7), (5, 9)], rng, 1)
    moss_patch(im, 2, 3, rng, 4)
    im.save(os.path.join(OUT, name))

def make_divider(name, seed):
    """A 32 x 6 tileable vine strip used as a separator line."""
    rng = random.Random(seed)
    im = new(32, 6)
    pts = [(0, 3), (5, 2), (10, 4), (16, 3), (22, 2), (27, 4), (31, 3)]
    root(im, pts, rng, 2)
    im.save(os.path.join(OUT, name))

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    make_panel("skin_panel.png", 48, "rust", 11, 16)
    make_panel("skin_panel_small.png", 32, "rust", 12, 12)
    make_button("skin_button.png", False, 21)
    make_button("skin_button_hot.png", True, 22)
    make_slot("skin_slot.png", (RUST_M, RUST_D), 31)
    make_slot("skin_slot_selected.png", (GOLD, hexc("#a87a24")), 32, glow=hexc("#ffd860", 200), fill=hexc("#2a1c10"))
    make_slot("skin_slot_picked.png", (GREEN, hexc("#2a8a3a")), 33, glow=hexc("#8affa0", 200), fill=hexc("#10241a"))
    make_slot("skin_slot_pet.png", (hexc("#6ad07a"), hexc("#3a8a4a")), 34, fill=hexc("#10241a"))
    make_bar_frame("skin_bar.png", 41)
    make_divider("skin_vine.png", 51)
    print("ui skin written")
