#!/usr/bin/env python3
"""Step 6d: build parallax layers art/bg/g_*.png from the Gemini background sheets (24,25,26,39,48,49).
usage: python3 tools/import_gemini_bg.py <hollowroot_sprites dir> [repo root]
Each layer is made seamless by mirroring (image + flipped image) and bottom-anchored on a 720 px high canvas."""
import sys, os
import numpy as np
from PIL import Image, ImageFilter
sys.path.insert(0, os.path.dirname(__file__))
from gemini_lib import key_magenta

H = 720


def find(src, prefix):
    return os.path.join(src, [x for x in os.listdir(src) if x.startswith(prefix + "_")][0])


def keyed(path):
    a = key_magenta(path)
    al = Image.fromarray((a[..., 3] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    rgb = a[..., :3].astype(np.uint8)
    return Image.fromarray(np.dstack([rgb, np.asarray(al)]), "RGBA")


def finish(im, scale, out, path):
    """scale the art, mirror for seamless tiling, bottom-anchor on a transparent 720 canvas."""
    w, h = round(im.width * scale), round(im.height * scale)
    im = im.resize((w, h), Image.LANCZOS)
    wide = Image.new("RGBA", (w * 2, h), (0, 0, 0, 0))
    wide.paste(im, (0, 0))
    wide.paste(im.transpose(Image.FLIP_LEFT_RIGHT), (w, 0))
    canvas = Image.new("RGBA", (w * 2, max(H, h)), (0, 0, 0, 0))
    canvas.paste(wide, (0, canvas.height - h))
    if canvas.height > H:
        canvas = canvas.crop((0, canvas.height - H, canvas.width, canvas.height))
    canvas.save(os.path.join(out, path))
    print(path, canvas.size)


def main():
    src = sys.argv[1]
    root = sys.argv[2] if len(sys.argv) > 2 else "."
    out = os.path.join(root, "art/bg")
    # far: only the blue mountain band at the bottom of the sky sheet (the sky itself is drawn by the game).
    sky = Image.open(find(src, "24")).convert("RGB")
    band = sky.crop((0, int(sky.height * 0.84), sky.width, sky.height))
    a = np.asarray(band).astype(np.int16)
    mountain = (a[..., 2] > a[..., 0] + 4)
    al = Image.fromarray((mountain * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    far = Image.fromarray(np.dstack([a.astype(np.uint8), np.asarray(al)]), "RGBA")
    finish(far, 1.9, out, "g_surface_far.png")
    finish(keyed(find(src, "25")), 0.55, out, "g_surface_mid.png")  # green forest hills, top is transparent
    finish(Image.open(find(src, "26")).convert("RGBA"), H / 756, out, "g_cave.png")
    finish(Image.open(find(src, "49")).convert("RGBA"), H / 756, out, "g_mushroom_cavern.png")
    finish(keyed(find(src, "39")), 0.8, out, "g_ruins.png")
    finish(keyed(find(src, "48")), 0.9, out, "g_deep_canopy.png")


main()
