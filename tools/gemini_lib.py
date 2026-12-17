"""Shared helpers for the Gemini importers (magenta keying, crisp downscaling, trimming)."""
import numpy as np
from PIL import Image, ImageFilter


def key_magenta(path):  # path or PIL image
    """Returns float RGBA array (alpha 0/1) with the magenta background removed."""
    im = path if isinstance(path, Image.Image) else Image.open(path)
    a = np.asarray(im.convert("RGB")).astype(np.int16)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.minimum(r, b) - g
    bg = (mag > 150) & (np.abs(r - b) < 70)
    # grow into the JPEG fringe: slightly pink pixels touching the background
    bgi = Image.fromarray((bg * 255).astype(np.uint8))
    near = np.asarray(bgi.filter(ImageFilter.MaxFilter(5))) > 0
    fringe = near & (mag > 55) & (np.abs(r - b) < 90)
    bg = bg | fringe
    near2 = np.asarray(Image.fromarray((bg * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))) > 0
    bg = bg | (near2 & (mag > 90) & (np.abs(r - b) < 90))
    out = np.zeros(a.shape[:2] + (4,), np.float32)
    out[..., :3] = a
    out[..., 3] = (~bg).astype(np.float32)
    # remove isolated specks (single stray pixels of keyed-out noise or leftover noise)
    al = Image.fromarray((out[..., 3] * 255).astype(np.uint8))
    al = al.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    out[..., 3] = np.asarray(al) / 255.0
    return out


def downscale(rgba, w, h):
    """Box filter on premultiplied colour, then hard alpha (>= 0.5) so pixel art stays crisp."""
    H, W = rgba.shape[:2]
    pm = rgba[..., :3] * rgba[..., 3:4]
    ims = []
    for c in range(3):
        ims.append(np.asarray(Image.fromarray(pm[..., c], "F").resize((w, h), Image.BOX)))
    al = np.asarray(Image.fromarray(rgba[..., 3], "F").resize((w, h), Image.BOX))
    rgb = np.stack(ims, -1) / np.maximum(al[..., None], 1e-4)
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(rgb, 0, 255)
    out[..., 3] = np.where(al >= 0.5, 255, 0)
    out[out[..., 3] == 0] = 0
    return Image.fromarray(out, "RGBA")


def bbox(rgba, pad=0):
    ys, xs = np.nonzero(rgba[..., 3] > 0.5)
    if len(xs) == 0:
        return None
    return (max(xs.min() - pad, 0), max(ys.min() - pad, 0), min(xs.max() + 1 + pad, rgba.shape[1]), min(ys.max() + 1 + pad, rgba.shape[0]))


def icon32(rgba, size=32, margin=1):
    bb = bbox(rgba)
    if bb is None:
        return None
    c = rgba[bb[1]:bb[3], bb[0]:bb[2]]
    h, w = c.shape[:2]
    k = (size - 2 * margin) / float(max(w, h))
    nw, nh = max(1, round(w * k)), max(1, round(h * k))
    small = downscale(c, nw, nh)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(small, ((size - nw) // 2, (size - nh) // 2))
    return out
