#!/usr/bin/env python3
"""Cuts ChatGPT's worn-armour sheets into art/armor/worn_<set>_<head|body|legs>.png.
Usage: python3 tools/import_worn_armor.py <dir with worn_<set>.png> [cell_w cell_h]
Each input sheet = 3 panels side by side (head, body, legs); each panel = 6 columns x 5 rows of frames
(same layout as player_body.png: 32 x 48 game pixels per frame). Magenta #FF00FF becomes transparent.
Frames are scaled (nearest) to 32 x 48 per frame."""
import sys, glob, os
from PIL import Image

src = sys.argv[1]
os.makedirs("art/armor", exist_ok=True)
for f in sorted(glob.glob(os.path.join(src, "worn_*.png"))):
    name = os.path.basename(f)[:-4]
    im = Image.open(f).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if r > 235 and g < 30 and b > 235:
                px[x, y] = (0, 0, 0, 0)
    pw = im.width // 3
    for i, slot in enumerate(["head", "body", "legs"]):
        panel = im.crop((i * pw, 0, (i + 1) * pw, im.height)).resize((32 * 6, 48 * 5), Image.NEAREST)
        out = f"art/armor/{name}_{slot}.png"
        panel.save(out)
        print("wrote", out)
