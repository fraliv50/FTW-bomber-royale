#!/usr/bin/env python3
"""Generate ONE true-directional character at a time.

Usage: python gen_one.py <name> "<description>"
Uses /create-character-v3 (8 rotations, 2 generations). Assembles a 192x192
sheet: row0=front(south), row1=left(west), row2=right(east), row3=back(north).
"""
import base64
import io
import os
import sys
import time
import urllib.request

from PIL import Image
import pixellab_client as p

OUT = r"D:\bomberman clone\game_faithful\assets\generated\directional"
os.makedirs(OUT, exist_ok=True)


def main():
    if len(sys.argv) < 3:
        print('usage: python gen_one.py <name> "<description>"')
        sys.exit(1)
    name = sys.argv[1]
    desc = sys.argv[2]
    path = os.path.join(OUT, name + ".png")
    if os.path.exists(path):
        print("SKIP already exists:", name)
        return

    r = p.request("/create-character-v3", {
        "description": desc + ", pixel art, limited 16-color palette, transparent background",
        "image_size": {"width": 48, "height": 48},
        "no_background": True,
        "name": name,
    })
    jid = r.get("background_job_id")
    print("SUBMITTED", name, jid, flush=True)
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
        req = urllib.request.Request(urls[key], headers={"User-Agent": "Mozilla/5.0"})
        data = urllib.request.urlopen(req, timeout=60).read()
        f = Image.open(io.BytesIO(data)).convert("RGBA").resize((48, 48), Image.LANCZOS)
        for col in range(4):
            sheet.paste(f, (col * 48, row * 48), f)
    sheet.save(path)
    print("SAVED", path, flush=True)


if __name__ == "__main__":
    main()
