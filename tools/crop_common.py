"""Shared helpers for sprite-crop audit (PIL/numpy)."""
from PIL import Image
import numpy as np

CELL = 48
SHEET = 192

def load(p):
    return Image.open(p).convert('RGBA')

def alpha_bbox(im, thr=8):
    a = np.array(im)
    al = a[:, :, 3]
    ys, xs = np.where(al > thr)
    if len(xs) == 0:
        return None
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)

def largest_component(im, thr=24, min_frac=0.05):
    """Keep only the largest connected opaque component (4-connectivity)."""
    from scipy import ndimage
    a = np.array(im)
    al = a[:, :, 3]
    mask = al > thr
    lab, n = ndimage.label(mask, structure=np.array([[0,1,0],[1,1,1],[0,1,0]]))
    if n == 0:
        return im
    sizes = ndimage.sum(mask, lab, range(1, n + 1))
    best = int(np.argmax(sizes)) + 1
    if sizes[best - 1] < mask.sum() * min_frac:
        return im
    keep = lab == best
    a[:, :, 3] = np.where(keep, al, 0).astype(np.uint8)
    return Image.fromarray(a, 'RGBA')

def tight(im, thr=8, pad=0):
    bb = alpha_bbox(im, thr)
    if bb is None:
        return im
    l, t, r, b = bb
    if pad:
        l = max(0, l - pad); t = max(0, t - pad)
        r = min(im.width, r + pad); b = min(im.height, b + pad)
    return im.crop((l, t, r, b))

def fit_cell(im, target=44, pad=None, resample=Image.NEAREST):
    """Scale tightly-cropped sprite into a 48x48 transparent cell."""
    if pad is None:
        pad = (CELL - target) // 2
    im = tight(im)
    w, h = im.size
    scale = min(target / w, target / h)
    nw = max(1, round(w * scale)); nh = max(1, round(h * scale))
    im = im.resize((nw, nh), resample)
    cell = Image.new('RGBA', (CELL, CELL), (0, 0, 0, 0))
    x = (CELL - nw) // 2; y = (CELL - nh) // 2
    cell.alpha_composite(im, (x, y))
    return cell

def sheet_from_cells(cells):
    out = Image.new('RGBA', (SHEET, SHEET), (0, 0, 0, 0))
    for i, c in enumerate(cells[:16]):
        out.alpha_composite(c, ((i % 4) * CELL, (i // 4) * CELL))
    return out

def save_sheet(cells, path):
    sheet_from_cells(cells).save(path)
    return path

def fill_thin_gaps(im, thr=8, max_gap=4):
    """Fill short transparent horizontal scars (e.g. a grid line drawn over a
    sprite) by interpolating the pixels directly above and below."""
    a = np.array(im).astype(np.int16)
    h, w = a.shape[:2]
    for x in range(w):
        al = a[:, x, 3]
        opaque = al > thr
        y = 0
        while y < h:
            if opaque[y]:
                y += 1
                continue
            y0 = y
            while y < h and not opaque[y]:
                y += 1
            gap = y - y0
            if 0 < gap <= max_gap and y0 > 0 and y < h:
                top = a[y0 - 1, x].astype(np.float32)
                bot = a[y, x].astype(np.float32)
                for k in range(gap):
                    t = (k + 1) / (gap + 1)
                    a[y0 + k, x] = np.round(top * (1 - t) + bot * t).astype(np.int16)
            # otherwise leave it transparent
    return Image.fromarray(a.astype(np.uint8), 'RGBA')

def colorkey(im, key, tol=30, feather=True):
    """Key out a background colour with tolerance; softens edges slightly."""
    a = np.array(im).astype(np.int16)
    d = np.abs(a[:, :, :3].astype(np.int16) - np.array(key, dtype=np.int16))
    dist = np.sqrt((d * d).sum(axis=2))
    alpha = a[:, :, 3].astype(np.float32)
    if feather:
        # fully remove pixels very close to key, ramp down to tol
        newa = np.clip((dist - tol * 0.35) / (tol * 0.65), 0, 1) * alpha
    else:
        newa = np.where(dist <= tol, 0, alpha).astype(np.float32)
    a[:, :, 3] = np.round(newa).astype(np.int16)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')
