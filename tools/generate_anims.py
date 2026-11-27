#!/usr/bin/env python3
"""Generate short animation strips via PixelLab animate-with-text-v3.

Each call takes an existing 48x48 generated sprite as the first frame and
returns a strip of frames. Saves each frame as a separate PNG and writes an
animation manifest for Godot.
"""
import base64
import json
import os
import time

import pixellab_client as p

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "generated")
os.makedirs(OUT, exist_ok=True)

ANIMS = [
    ("anim_blast", "blast.png", "explosion expanding outward then fading, bright fire burst", 4),
    ("anim_player_walk", "player.png", "character walking in place, legs alternating, subtle arm swing", 4),
]


def b64(path):
    with open(path, "rb") as f:
        return base64.b64encode(f.read()).decode("ascii")


def generate(name, first_file, action, frames):
    dest_dir = os.path.join(OUT, name)
    if os.path.isdir(dest_dir) and os.listdir(dest_dir):
        print("skip (exists):", name)
        return
    payload = {
        "first_frame": {"type": "base64", "base64": b64(os.path.join(OUT, first_file))},
        "action": action,
        "frame_count": frames,
        "no_background": True,
    }
    r = p.request("/animate-with-text-v3", payload)
    job = r.get("job_id") or r.get("id")
    if job:
        print("job submitted:", name, job)
        r = p.poll(job)
    # Inspect result shape
    print(name, "result keys:", list(r.keys()))
    imgs = r.get("images") or r.get("frames") or []
    if not imgs and "image" in r:
        imgs = [r["image"]]
    os.makedirs(dest_dir, exist_ok=True)
    for i, img in enumerate(imgs):
        data = img.get("base64") if isinstance(img, dict) else None
        if data:
            with open(os.path.join(dest_dir, "frame_%02d.png" % i), "wb") as f:
                f.write(base64.b64decode(data))
        elif isinstance(img, str) and img.startswith("http"):
            p.save_url(img, os.path.join(dest_dir, "frame_%02d.png" % i))
    print(name, "saved", len(os.listdir(dest_dir)), "frames")


if __name__ == "__main__":
    for a in ANIMS:
        generate(*a)
