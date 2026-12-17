#!/usr/bin/env python3
"""Step 6d: cut the Gemini explorer sheets (09 body, 10 arm) into art/player/body.png (6x5 frames of 32x48)
and art/player/arm.png (16x8).
Usage: python3 tools/import_gemini_player.py <hollowroot_sprites dir> [out_root]
Row layout (what game/player_view.gd expects): 0 idle x2, 1 run x6, 2 jump up, 3 fall, 4 hurt/dead.
Needs numpy + PIL."""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gemini_lib import key_magenta, downscale


def runs(mask1d, gap):
    """[start, stop) runs of True, merging runs closer than `gap`."""
    idx = np.nonzero(mask1d)[0]
    out = []
    for i in idx:
        if out and i - out[-1][1] <= gap:
            out[-1][1] = i + 1
        else:
            out.append([i, i + 1])
    return out


def frames_of(a):
    al = a[..., 3] > 0.5
    res = []
    for y0, y1 in runs(al.sum(1) > 2, 8):
        band = al[y0:y1]
        cols = [(x0, x1) for x0, x1 in runs(band.sum(0) > 1, 10) if band[:, x0:x1].sum() > 300]
        tight = []
        for x0, x1 in cols:  # tighten each frame vertically too
            ys = np.nonzero(band[:, x0:x1].sum(1) > 0)[0]
            tight.append((y0 + ys.min(), y0 + ys.max() + 1, x0, x1))
        res.append(tight)
    return res


def main():
    src = sys.argv[1]
    root = sys.argv[2] if len(sys.argv) > 2 else "."
    a = key_magenta(os.path.join(src, "09_explorer_character_spritesheet.png"))
    fr = frames_of(a)
    assert [len(r) for r in fr] == [2, 6, 1, 1, 1], [len(r) for r in fr]
    idle_h = max(y1 - y0 for y0, y1, _, _ in fr[0])
    scale = 44.0 / idle_h  # same on-screen size as the old 32 x 48 cells (about 44 px tall)
    sheet = Image.new("RGBA", (192, 240), (0, 0, 0, 0))
    for ri, row in enumerate(fr):
        for ci, (y0, y1, x0, x1) in enumerate(row):
            crop = a[y0:y1, x0:x1]
            ys, xs = np.nonzero(crop[..., 3] > 0.5)
            cx = xs.mean()  # centroid keeps the body steady while the scarf flutters
            w, h = max(1, round(crop.shape[1] * scale)), max(1, round(crop.shape[0] * scale))
            im = downscale(crop, w, h)
            px = int(round(16 - cx * scale))
            py = 48 - h
            cell = Image.new("RGBA", (32, 48), (0, 0, 0, 0))
            px = min(max(px, 0), 32 - w) if w <= 32 else 0
            cell.paste(im.crop((0, 0, min(w, 32), h)), (px, py))
            sheet.paste(cell, (ci * 32, ri * 48))
    out = os.path.join(root, "art/player")
    os.makedirs(out, exist_ok=True)
    sheet.save(os.path.join(out, "body.png"))

    # arm: the 4th pose points right; shoulder pivot at (3, 4) of a 16 x 8 image
    b = key_magenta(os.path.join(src, "10_explorer_right_arm_swing.png"))
    y0, y1, x0, x1 = frames_of(b)[0][3] if len(frames_of(b)[0]) == 4 else (None,) * 4
    crop = b[y0:y1, x0:x1]
    aw = 15
    ah = max(2, round(crop.shape[0] * aw / crop.shape[1]))
    arm = downscale(crop, aw, ah)
    cell = Image.new("RGBA", (16, 8), (0, 0, 0, 0))
    cell.paste(arm, (1, max(0, 4 - ah // 2)))
    cell.save(os.path.join(out, "arm.png"))
    print("ok scale", round(scale, 3), "arm", arm.size)


if __name__ == "__main__":
    main()
