"""Helpers for the Gemini sheet importers: blob finding, grid cells, fitting into a footprint."""
import numpy as np
from PIL import Image
from scipy import ndimage
from gemini_lib import key_magenta, downscale, bbox

D = "/mnt/project-files/hollowroot/gemini_zip_v3/hollowroot_sprites/"


def blobs(rgba, dil=14, min_area=900):
    """Connected pieces of a sheet as (x0, y0, x1, y1), ordered into rows (top to bottom) then left to right."""
    m = rgba[..., 3] > 0.5
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=dil))
    boxes = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        ys, xs = sl
        sub = m[sl] & (lab[sl] == i + 1)
        if sub.sum() < min_area:
            continue
        yy, xx = np.nonzero(sub)
        boxes.append((xs.start + xx.min(), ys.start + yy.min(), xs.start + xx.max() + 1, ys.start + yy.max() + 1))
    boxes.sort(key=lambda b: (b[1] + b[3]) / 2)
    rows, cur = [], []
    for b in boxes:
        if cur and (b[1] + b[3]) / 2 - np.mean([(c[1] + c[3]) / 2 for c in cur]) > 0.6 * np.mean([c[3] - c[1] for c in cur]):
            rows.append(cur)
            cur = []
        cur.append(b)
    if cur:
        rows.append(cur)
    out = []
    for r in rows:
        out += sorted(r, key=lambda b: b[0])
    return out


def crop(rgba, b):
    return rgba[b[1]:b[3], b[0]:b[2]]


def fit(rgba_crop, w, h, valign="bottom"):
    """Scales a crop to fit inside w x h (contain, aspect kept), centred, bottom aligned."""
    ch, cw = rgba_crop.shape[:2]
    k = min(w / cw, h / ch)
    nw, nh = max(1, round(cw * k)), max(1, round(ch * k))
    small = downscale(rgba_crop, nw, nh)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.paste(small, ((w - nw) // 2, h - nh if valign == "bottom" else (h - nh) // 2))
    return out


def grid_cells(rgba, cols, rows):
    H, W = rgba.shape[:2]
    cw, ch = W / cols, H / rows
    return [[rgba[int(r * ch):int((r + 1) * ch), int(c * cw):int((c + 1) * cw)] for c in range(cols)] for r in range(rows)]
