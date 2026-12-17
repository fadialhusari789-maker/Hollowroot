#!/usr/bin/env python3
"""Step 6b: turns the blue/teal/purple surface forest layers into green ones.
Usage: python3 tools/recolor_surface_bg.py <dir with bg_surface_*.png = the step 6 art/bg/surface_*.png (git show 85e1249:art/bg/surface_far.png ...)>
Hues in the blue..purple..rose range are squeezed into forest greens; warm sunbeams stay warm."""
import sys, colorsys
from PIL import Image

LAYERS = {  # file: (hue_from, hue_to, out_lo, out_hi, sat_mul, val_mul)
    "surface_far": (0.5, 1.0, 0.22, 0.34, 0.75, 1.08),
    "surface_mid": (0.45, 0.9, 0.27, 0.35, 1.15, 1.05),
    "surface_trees_back": (0.45, 0.9, 0.27, 0.36, 1.1, 1.08),
    "surface_trees_front": (0.45, 0.9, 0.27, 0.36, 1.1, 1.1),
}

def recolor(src, dst, cfg):
    lo, hi, olo, ohi, sm, vm = cfg
    im = Image.open(src).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if lo <= h <= hi and s > 0.08:
                h = olo + (h - lo) / (hi - lo) * (ohi - olo)
                s = min(1.0, s * sm)
                v = min(1.0, v * vm)
                r2, g2, b2 = colorsys.hsv_to_rgb(h, s, v)
                px[x, y] = (int(r2 * 255), int(g2 * 255), int(b2 * 255), a)
    im.save(dst)

if __name__ == "__main__":
    pack = sys.argv[1]
    for name, cfg in LAYERS.items():
        recolor(f"{pack}/bg_{name}.png", f"art/bg/{name}.png", cfg)
        print("recoloured", name)
