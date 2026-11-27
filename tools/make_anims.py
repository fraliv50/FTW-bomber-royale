#!/usr/bin/env python3
"""Generate 4-frame walk / blast strips from the retro sprites, then quantize
every frame to the fixed 16-colour Sega-style palette so the look stays 16-bit.
"""
import base64
import io
import json
import os
import time

from PIL import Image
import pixellab_client as p

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "generated")
PALETTE = os.path.join(HERE, "..", "assets", "sega_palette.png")

ANIMS = [
    ("anim_player_walk", "player.png", "walking in place, legs stepping forward and back, arms swinging gently, 16-bit pixel art", 4),
    ("anim_blast", "blast.png", "explosion expanding outward then fading, bright fire burst, 16-bit pixel art", 4),
]


def b64(path):
    with open(path, "rb") as f:
        return base64.b64encode(f.read()).decode("ascii")


def retro_palette():
    im = Image.open(PALETTE).convert("RGB")
    cols = []
    for x in range(16):
        c = im.getpixel((x * 16 + 8, 8))
        if c not in cols:
            cols.append(c)
    return cols


def quantize(data, path):
    im = Image.open(io.BytesIO(data)).convert("RGBA")
    pal = retro_palette()
    # Build a PIL palette image: 16 colors + transparency index 16.
    pal_img = Image.new("P", (1, 1))
    flat = []
    for c in pal:
        flat.extend(c)
    flat.extend([0, 0, 0])
    pal_img.putpalette(flat)
    rgb = im.convert("RGB").quantize(colors=16, palette=pal_img, dither=Image.Dither.NONE)
    out = rgb.convert("RGBA")
    alpha = im.getchannel("A")
    out.putalpha(alpha)
    out.save(path)


def extract_images(r):
    images = r.get("images") or r.get("frames") or []
    if not images and isinstance(r.get("image"), dict):
        images = [r["image"]]
    if not images and isinstance(r.get("image_url"), str):
        return [("url", r["image_url"])]
    return images


def generate(name, first_file, action, frames):
    dest = os.path.join(OUT, name)
    os.makedirs(dest, exist_ok=True)
    if [f for f in os.listdir(dest) if f.endswith(".png")]:
        print("skip:", name)
        return
    payload = {
        "first_frame": {"type": "base64", "base64": b64(os.path.join(OUT, first_file))},
        "action": action,
        "frame_count": frames,
        "no_background": True,
        "drift_threshold": 0.1,
    }
    r = p.request("/animate-with-text-v3", payload)
    job = r.get("job_id") or r.get("id")
    if job:
        print("submitted", name, "job", job)
        r = p.poll(job)
    imgs = extract_images(r)
    if not imgs:
        # Some responses nest the result under 'result' or 'output'.
        for key in ("result", "output", "data"):
            if key in r and isinstance(r[key], dict):
                imgs = extract_images(r[key])
                if imgs:
                    break
    print(name, "result keys:", list(r.keys()), "images:", len(imgs))
    for i, img in enumerate(imgs):
        if isinstance(img, dict) and img.get("base64"):
            quantize(base64.b64decode(img["base64"]), os.path.join(dest, "frame_%02d.png" % i))
        elif isinstance(img, str) and img.startswith("http"):
            tmp = os.path.join(dest, "_tmp.png")
            p.save_url(img, tmp)
            quantize(open(tmp, "rb").read(), os.path.join(dest, "frame_%02d.png" % i))
            os.remove(tmp)
    print(name, "saved", len([f for f in os.listdir(dest) if f.endswith(".png")]), "frames")


if __name__ == "__main__":
    for a in ANIMS:
        generate(*a)
