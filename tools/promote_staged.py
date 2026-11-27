#!/usr/bin/env python3
"""Convert every staged character sheet into a 192x192 GeminiArt roster sheet.

The staged files have wildly different layouts (4x4 grids, labelled grids,
horizontal strips, transparent/magenta/white backgrounds). This produces a
best-effort 4x4 sheet for each so they are all selectable; the user reviews
them in-game and tells us what to retouch. No source image is modified.
"""
import os
import re
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "assets", "new_assets", "characters")
DST = os.path.join(HERE, "..", "assets", "generated", "roster")
os.makedirs(DST, exist_ok=True)


def safe_name(filename):
    base = os.path.splitext(filename)[0]
    base = re.sub(r"[^a-zA-Z0-9]+", "_", base).strip("_").lower()
    base = re.sub(r"_+", "_", base)
    if base.startswith("gemini_generated_image_"):
        base = "gemini_" + base.replace("gemini_generated_image_", "")
    return base[:40]


def background_mask(a):
    """Return (mask, kind) where mask is True for background pixels."""
    r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
    magenta = (r > 170) & (b > 170) & (g < 120)
    white = (r > 232) & (g > 232) & (b > 232)
    if magenta.mean() > 0.15:
        return magenta, "magenta"
    if white.mean() > 0.25:
        return white, "white"
    dark = (r < 45) & (g < 45) & (b < 55)
    return dark, "dark"


def make_transparent(cell, mask_kind):
    a = np.asarray(cell).copy()
    r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
    if mask_kind == "magenta":
        m = (r > 165) & (b > 165) & (g < 125)
    elif mask_kind == "white":
        m = (r > 225) & (g > 225) & (b > 225)
    else:
        m = (r < 50) & (g < 50) & (b < 60)
    a[m, 3] = 0
    return Image.fromarray(a, "RGBA")


def frames_from_image(path):
    im = Image.open(path).convert("RGBA")
    if im.size == (192, 192):
        return [im.crop((c * 48, r * 48, c * 48 + 48, r * 48 + 48))
                for r in range(4) for c in range(4)]
    arr = np.asarray(im)
    mask, kind = background_mask(arr)
    coords = np.argwhere(~mask)
    if coords.size == 0:
        # fully "background" - fall back to the whole image
        ys, xs = np.arange(im.height), np.arange(im.width)
    else:
        ys, xs = coords[:, 0], coords[:, 1]
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    box = (x0, y0, x1, y1)
    content = im.crop(box)
    ratio = content.width / max(1.0, float(content.height))

    frames = []
    if ratio > 4.0:
        # Horizontal strip: 8 frames across, place first 4 on row 0 (down),
        # next 4 on row 1 (right). Other rows repeat so nothing is blank.
        count = 8
        for i in range(count):
            l = int(i * content.width / count)
            rr = int((i + 1) * content.width / count)
            frames.append(content.crop((l, 0, rr, content.height)))
        while len(frames) < 16:
            frames.append(frames[len(frames) % 8])
        return [make_transparent(f.resize((48, 48), Image.LANCZOS), kind) for f in frames]

    # Generic 4x4 grid over the detected content box.
    for r in range(4):
        for c in range(4):
            l = int(c * content.width / 4)
            t = int(r * content.height / 4)
            ri = int((c + 1) * content.width / 4)
            bi = int((r + 1) * content.height / 4)
            f = content.crop((l, t, ri, bi)).resize((48, 48), Image.LANCZOS)
            frames.append(make_transparent(f, kind))
    return frames


def main():
    files = [f for f in os.listdir(SRC)
             if f.lower().endswith((".png", ".jpg", ".jpeg"))
             and "menu" not in f.lower()]
    for fn in sorted(files):
        name = safe_name(fn)
        out_path = os.path.join(DST, name + ".png")
        if os.path.exists(out_path):
            print("skip", name)
            continue
        try:
            frames = frames_from_image(os.path.join(SRC, fn))
            sheet = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
            for i, f in enumerate(frames[:16]):
                sheet.paste(f, ((i % 4) * 48, (i // 4) * 48), f)
            sheet.save(out_path)
            print("promoted", fn, "->", name + ".png")
        except Exception as e:
            print("FAILED", fn, e)


if __name__ == "__main__":
    main()
