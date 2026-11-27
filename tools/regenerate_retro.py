#!/usr/bin/env python3
"""Regenerate key sprites with a forced 16-colour Sega-style palette and
flat, low-detail rendering. Overwrites the modern-looking versions.

Uses 12 of the remaining 18 generations.
"""
import base64
import os
import time

import pixellab_client as p

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "generated")
PALETTE = os.path.join(HERE, "..", "assets", "sega_palette.png")

STYLE = (
    "16-bit Sega Mega Drive / Genesis era pixel art sprite, "
    "chunky blocky pixels, strictly limited 16-color palette, flat shading, "
    "no anti-aliasing, no gradients, no soft edges, crisp black outlines, "
    "1990s console game aesthetic, centered, solid dark outline"
)

# 12 highest-impact sprites. The small collectibles keep their existing art.
TARGETS = {
    "player": "heroic cartoon bomber robot, white and blue armor, big expressive eyes, front facing, standing idle",
    "enemy_wander": "slow goofy green blob creature with tiny eyes, front facing",
    "enemy_chase": "small angry red imp creature with big eyes, front facing",
    "enemy_jump": "purple hopping robot with spring feet, front facing",
    "boss": "large menacing dark purple horned robot with glowing red eyes, front facing",
    "bomb": "round black bomb with a short lit fuse and single orange spark",
    "blast": "explosive fire burst, bright orange and yellow flames with white center",
    "tile_solid": "solid stone wall block, grey brick pattern, square, fills image",
    "tile_soft": "destructible wooden crate block with cross planks, square, fills image",
    "tile_floor": "grass floor tile, simple green texture, square, fills image",
    "power_fire": "flame icon, fire power-up item",
    "power_bomb": "bomb icon with a plus sign, bomb power-up item",
}


def b64(path):
    with open(path, "rb") as f:
        return base64.b64encode(f.read()).decode("ascii")


def gen(name, desc):
    dest = os.path.join(OUT, name + ".png")
    payload = {
        "description": STYLE + ". Subject: " + desc + ". Transparent background.",
        "image_size": {"width": 48, "height": 48},
        "no_background": True,
        "detail": "low detail",
        "shading": "flat shading",
        "outline": "single color black outline",
        "text_guidance_scale": 10,
        "color_image": {"type": "base64", "base64": b64(PALETTE)},
    }
    for attempt in range(2):
        try:
            r = p.request("/create-image-pixflux", payload)
            img = r.get("image", {})
            data = base64.b64decode(img["base64"])
            with open(dest, "wb") as f:
                f.write(data)
            print("retro-generated:", name, len(data))
            return
        except Exception as e:
            print("retry", name, str(e)[:120])
            time.sleep(3)
    raise RuntimeError("failed " + name)


if __name__ == "__main__":
    for n, d in TARGETS.items():
        gen(n, d)
    print("done")
