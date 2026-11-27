#!/usr/bin/env python3
"""Salvage the trope run after the free balance hit zero.

Three archetypes have both strides; `survivor` only got its first stride before
HTTP 402. Build full 2-frame sheets for the complete ones and a single-frame
(repeated) sheet for survivor so the paid-for frames are not wasted.
"""
import io
import json
import os

from PIL import Image
import gen_famous_roster as gen

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    with open(os.path.join(HERE, "trope_gen_state.json"), encoding="utf-8") as f:
        state = json.load(f)
    done = state["done"]

    for name in ["netrunner", "royale_soldier", "space_marine"]:
        gen.assemble(name, done)

    # Survivor has stride A only: repeat it across all four columns.
    name = "survivor"
    path = os.path.join(gen.OUT, name + ".png")
    urls = done["survivor_a"]
    sheet = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    for row, view in enumerate(["south", "east", "west", "north"]):
        img = Image.open(io.BytesIO(gen.download(urls[view]))).convert("RGBA")
        frame = img.resize((48, 48), Image.LANCZOS)
        for col in range(4):
            sheet.paste(frame, (col * 48, row * 48), frame)
    sheet.save(path)
    print("saved single-frame sheet", path)

    print("not generated (balance exhausted): esports_pro, cyber_samurai, moba_mage")


if __name__ == "__main__":
    main()
