#!/usr/bin/env python3
"""Generate a large, wildly diverse character roster as 4-direction sheets.

Each call produces a 192x192 sheet (4x4 of 48px frames):
rows = front(down), LEFT-facing, RIGHT-facing, back(up).
"""
import base64
import os
import sys
import time

import pixellab_client as p

OUT = r"D:\bomberman clone\game_faithful\assets\generated\roster"
os.makedirs(OUT, exist_ok=True)

STYLE = (
    "Pixel-art character sprite sheet, 16-bit Sega Genesis arcade style, "
    "chunky square pixels, flat shading, no anti-aliasing, no gradients, "
    "crisp black outlines, limited 16-color palette, centered in each cell, "
    "fully transparent background, no text, no logos, no grid lines, "
    "consistent 48x48 frame size and ground alignment. "
    "Layout: exactly a 4x4 grid of 48x48 pixel cells (192x192 total). "
    "Row 1 = character facing FORWARD/toward viewer (front). "
    "Row 2 = character facing RIGHT (right-side profile, nose pointing right). "
    "Row 3 = character facing LEFT (left-side profile, nose pointing left). "
    "Row 4 = character facing AWAY (back view). "
    "Each row: idle, walk-1, idle, walk-2. No empty cells."
)

CHARACTERS = {
    "knight": "a noble steel knight with a plumed helmet and a small shield",
    "wizard": "a wise old wizard with a pointed hat, beard and glowing staff",
    "pirate": "a swashbuckling pirate with a tricorn hat and eye patch",
    "ninja": "a sleek shadow ninja with a mask and scarf",
    "cyborg": "a half-robot cyborg with glowing blue eye and metal limbs",
    "alien": "a little green alien with big eyes and an antenna",
    "ghost": "a friendly translucent white ghost with a wavy tail",
    "robot": "a rounded retro robot with a TV-screen face and antenna",
    "cowboy": "a western cowboy with a big hat and bandana",
    "samurai": "a samurai warrior with armor and a katana",
    "vampire": "a pale vampire with a cape and fangs",
    "zombie": "a stumbling green zombie with torn clothes",
    "dragon": "a small friendly dragon with wings and horns",
    "frog": "a cheerful frog warrior with a tiny spear",
    "cat": "a cool cat adventurer with a hoodie",
    "dino": "a tiny dinosaur with a spiky back",
    "astronaut": "a bulky white astronaut with a reflective visor",
    "witch": "a green witch with a floppy hat and broom",
    "skeleton": "a comical skeleton with a ribcage and big eyes",
    "mushroom": "a whimsical mushroom person with a spotted cap",
    "penguin": "a tuxedo penguin with a tiny top hat",
    "bee": "a yellow striped bee hero with tiny wings",
    "shark": "a cartoon shark with a fin and sharp teeth",
    "slime": "a bouncy blue gelatinous slime with eyes",
    "golem": "a stone golem with cracked rock body",
    "fairy": "a tiny glowing fairy with butterfly wings",
    "musketeer": "a dashing musketeer with a feathered hat and rapier",
    "detective": "a sharp detective in a trench coat and fedora",
    "boxer": "a tough little boxer with red gloves",
    "scientist": "a quirky scientist with wild hair and a lab coat",
}


def gen(name, desc):
    path = os.path.join(OUT, name + ".png")
    if os.path.exists(path):
        print("skip", name)
        return
    payload = {
        "description": STYLE + " Subject: " + desc + ".",
        "image_size": {"width": 192, "height": 192},
        "no_background": True,
        "text_guidance_scale": 11,
    }
    for attempt in range(3):
        try:
            r = p.request("/create-image-pixflux", payload)
            img = r.get("image", {})
            if img.get("type") == "base64":
                data = base64.b64decode(img["base64"])
                with open(path, "wb") as f:
                    f.write(data)
                print("generated", name, len(data))
                return
            raise RuntimeError(str(r)[:150])
        except Exception as e:
            print("retry", name, str(e)[:100])
            time.sleep(3)
    raise RuntimeError("failed " + name)


if __name__ == "__main__":
    names = sys.argv[1:] or list(CHARACTERS)
    for n in names:
        if n in CHARACTERS:
            gen(n, CHARACTERS[n])
    print("done")
