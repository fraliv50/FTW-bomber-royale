"""Background removal helpers for reference sheets."""
import numpy as np
from PIL import Image
from scipy import ndimage

def flood_key(im, key, tol=26, connectivity=1, keep_islands=False):
    """Remove background pixels connected to the image border whose colour is
    within `tol` Euclidean distance of `key`. Keeps enclosed same-colour areas."""
    a = np.array(im).astype(np.int16)
    rgb = a[:, :, :3]
    diff = rgb.astype(np.float32) - np.array(key, dtype=np.float32)
    d = np.sqrt((diff * diff).sum(axis=2))
    near = d <= tol
    structure = np.ones((3, 3), int) if connectivity == 2 else np.array([[0,1,0],[1,1,1],[0,1,0]])
    lab, n = ndimage.label(near, structure=structure)
    if n == 0:
        return im
    border = set(lab[0, :].tolist()) | set(lab[-1, :].tolist()) | \
             set(lab[:, 0].tolist()) | set(lab[:, -1].tolist())
    border.discard(0)
    remove = np.isin(lab, list(border))
    alpha = a[:, :, 3].astype(np.float32)
    # soften edge: partial alpha for pixels near threshold within removed region
    alpha[remove] = np.clip((d[remove] - tol * 0.55) / (tol * 0.45), 0, 1) * alpha[remove]
    a[:, :, 3] = np.round(alpha).astype(np.uint8)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')

def score_key(im, dark_max=180, bright_min=222, sat_min=16, sat_from=None):
    """Keep pixels that are colourful, dark, or very bright; drop neutral grey."""
    a = np.array(im).astype(np.int16)
    rgb = a[:, :, :3]
    mx = rgb.max(axis=2); mn = rgb.min(axis=2)
    sat = mx - mn
    br = rgb.mean(axis=2)
    keep = (sat >= sat_min) | (br <= dark_max) | (br >= bright_min)
    alpha = a[:, :, 3].astype(np.float32)
    # smooth alpha near boundaries
    soft = np.clip((sat - sat_min + 6) / 12, 0, 1)
    soft = np.maximum(soft, np.clip((dark_max + 8 - br) / 16, 0, 1))
    soft = np.maximum(soft, np.clip((br - bright_min + 8) / 16, 0, 1))
    a[:, :, 3] = np.round(alpha * np.maximum(keep.astype(np.float32), soft)).astype(np.uint8)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')
