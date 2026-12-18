#!/usr/bin/env python3
"""QA helper: python3 tools/contact_sheet.py <out.png> <scale> <files...>  (checkerboard-free grey bg, labelled by file name)."""
import sys
from PIL import Image, ImageDraw
out, scale, files = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
ims = [(f, Image.open(f).convert("RGBA")) for f in files]
W = 1600
x = y = rowh = 0
placed = []
for f, im in ims:
    im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
    if x + im.width + 8 > W:
        x, y, rowh = 0, y + rowh + 14, 0
    placed.append((f, im, x, y))
    x += im.width + 8
    rowh = max(rowh, im.height)
sheet = Image.new("RGBA", (W, y + rowh + 14), (70, 70, 90, 255))
d = ImageDraw.Draw(sheet)
for f, im, px, py in placed:
    sheet.alpha_composite(im, (px, py + 12))
    d.text((px, py), f.split("/")[-1][:22], fill=(255, 255, 255, 255))
sheet.convert("RGB").save(out)
