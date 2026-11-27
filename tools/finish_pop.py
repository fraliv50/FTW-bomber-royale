#!/usr/bin/env python3
"""Salvage the pop roster after the free-generation 402 cut the run short."""
import io
import json
import os

from PIL import Image
import gen_famous_roster as gen

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    with open(os.path.join(HERE, "pop_gen_state.json"), encoding="utf-8") as f:
        done = json.load(f)["done"]

    for name in ["elon_musk", "taylor_swift", "dwayne_johnson", "cristiano_ronaldo"]:
        gen.assemble(name, done)

    # Billie only got stride A - repeat it so the paid frames are usable.
    urls = done["billie_eilish_a"]
    sheet = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    for row, view in enumerate(["south", "east", "west", "north"]):
        img = Image.open(io.BytesIO(gen.download(urls[view]))).convert("RGBA")
        frame = img.resize((48, 48), Image.LANCZOS)
        for col in range(4):
            sheet.paste(frame, (col * 48, row * 48), frame)
    path = os.path.join(gen.OUT, "billie_eilish.png")
    sheet.save(path)
    print("saved single-frame sheet", path)

    print("not generated: keanu_reeves, streamer, superhero, cyberpunk_cop, idol_singer, billie stride B")


if __name__ == "__main__":
    main()
