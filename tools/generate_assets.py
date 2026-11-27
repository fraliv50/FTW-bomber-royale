#!/usr/bin/env python3
"""Generate the full original asset set via PixelLab. Saves PNGs + manifest.

Each sprite is generated at 48x48 with a transparent background so it maps
1:1 onto a 48px grid cell in Godot. Total budget: ~20 of the 40 generations.
"""
import base64
import json
import os
import sys
import time

import pixellab_client as p

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "generated")
os.makedirs(OUT, exist_ok=True)


def gen(name, description, size=48, retries=2):
    path = os.path.join(OUT, name + ".png")
    if os.path.exists(path):
        print("skip (exists):", name)
        return path
    payload = {
        "description": description,
        "image_size": {"width": size, "height": size},
        "no_background": True,
    }
    for attempt in range(retries):
        try:
            r = p.request("/create-image-pixflux", payload)
            img = r.get("image", {})
            if img.get("type") == "base64":
                data = base64.b64decode(img["base64"])
                with open(path, "wb") as f:
                    f.write(data)
                print("generated:", name, len(data), "bytes")
                return path
            if "image_url" in r:
                return p.save_url(r["image_url"], path)
            raise RuntimeError("unknown response: " + str(r)[:200])
        except Exception as e:
            print("retry", name, "attempt", attempt + 1, ":", str(e)[:160])
            time.sleep(3)
    raise RuntimeError("failed: " + name)


SPECS = {
    # Core objects
    "bomb": "pixel art round black bomb with a short lit fuse and orange spark, centered, transparent background, crisp 16-bit game sprite",
    "blast": "pixel art explosive fireball burst, bright orange and yellow flames with white hot center, centered, transparent background, game sprite",
    "power_bomb": "pixel art icon of a black bomb with a plus sign, item pickup, bright outline, centered, transparent background",
    "power_fire": "pixel art icon of an orange flame, fire power-up item, bright outline, centered, transparent background",
    "power_speed": "pixel art icon of a winged boot, speed power-up, bright outline, centered, transparent background",
    "power_vest": "pixel art icon of a blue protective vest shield, invincibility power-up, centered, transparent background",
    "power_life": "pixel art icon of a pink heart, extra life pickup, centered, transparent background",
    "crystal": "pixel art glowing cyan crystal gem, faceted, floating objective item, centered, transparent background",
    "fragment": "pixel art small golden star fragment, shiny collectible, centered, transparent background",
    "coin": "pixel art gold coin, simple round coin with shine, centered, transparent background",
    "egg": "pixel art white egg with spots, mount item, centered, transparent background",
    # Tiles
    "tile_solid": "pixel art solid stone wall block, grey bricks with dark mortar, top-down game wall tile, seamless square, fills the whole image",
    "tile_soft": "pixel art destructible crate block, wooden box with cross planks, top-down game tile, seamless square, fills the whole image",
    "tile_floor": "pixel art grass floor tile, green with subtle texture, top-down game tile, seamless square, fills whole image",
    # Characters
    "player": "pixel art cute hero robot bomber, white and blue armor, big eyes, front facing, standing idle, centered, transparent background, 16-bit game character",
    "enemy_wander": "pixel art slow green slug-like creature, cute but goofy, front facing, centered, transparent background, game enemy sprite",
    "enemy_chase": "pixel art small red imp creature with big eyes, front facing, centered, transparent background, game enemy sprite",
    "enemy_jump": "pixel art purple robot with spring legs, front facing, centered, transparent background, game enemy sprite",
    "boss": "pixel art large menacing dark purple robot boss with glowing red eye and horns, front facing, centered, transparent background, game boss sprite",
    "mount": "pixel art small friendly green lizard creature, cute animal companion, side view, centered, transparent background",
}

if __name__ == "__main__":
    names = sys.argv[1:] or list(SPECS)
    for n in names:
        if n not in SPECS:
            print("unknown spec:", n)
            continue
        gen(n, SPECS[n])
    print("done. files:", len(os.listdir(OUT)))
