#!/usr/bin/env python3
"""Generate TRUE directional characters via /create-character-v3.

Each character costs 2 generations and yields 8 directional frames. We take
south/west/east/north and assemble a 192x192 4x4 sheet:
  row0 = down(front), row1 = left, row2 = right, row3 = up(back)
Each row repeats the frame 4x (idle/walk placeholders) so our loader works.
"""
import io
import os
import sys
import time
import urllib.request

from PIL import Image
import pixellab_client as p

OUT = r"D:\bomberman clone\game_faithful\assets\generated\directional"
os.makedirs(OUT, exist_ok=True)

CHARACTERS = {
    "robot_hero": "cute pixel art robot bomber, white dome helmet, blue suit, big expressive eyes, 16-bit Sega Genesis arcade style",
    "space_pirate": "space pirate with a purple helmet, eye patch and a laser blaster, chunky 16-bit pixel art arcade character",
    "frog_knight": "brave frog knight with a tiny sword and green armor, chunky 16-bit pixel art arcade character",
    "cyber_witch": "cybernetic witch with a neon purple hat and glowing staff, chunky 16-bit pixel art arcade character",
}


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def make(name, desc):
    path = os.path.join(OUT, name + ".png")
    if os.path.exists(path):
        print("skip", name)
        return
    r = p.request("/create-character-v3", {
        "description": desc + ", transparent background, limited 16-color palette",
        "image_size": {"width": 48, "height": 48},
        "view": "low top-down",
        "no_background": True,
        "name": name,
    })
    jid = r.get("background_job_id")
    print("submitted", name, jid)
    for i in range(90):
        st = p.request("/background-jobs/" + jid)
        status = str(st.get("status", "")).lower()
        if status in ("completed", "succeeded", "done"):
            urls = st["last_response"]["storage_urls"]
            break
        if status in ("failed", "error"):
            print("FAILED", name, str(st)[:300]); return
        time.sleep(3)
    else:
        print("TIMEOUT", name); return
    sheet = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    for row, key in enumerate(["south", "west", "east", "north"]):
        data = download(urls[key])
        frame = Image.open(io.BytesIO(data)).convert("RGBA").resize((48, 48), Image.LANCZOS)
        for col in range(4):
            sheet.paste(frame, (col * 48, row * 48), frame)
    sheet.save(path)
    print("saved", name, "from", [urls[k] for k in ["south", "west", "east", "north"]][0][:60])


if __name__ == "__main__":
    for n, d in CHARACTERS.items():
        make(n, d)
    print("done")
