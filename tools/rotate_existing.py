#!/usr/bin/env python3
"""Use /generate-8-rotations-v3 on an existing front-facing sheet to produce
true directional views for 1 generation per character."""
import base64
import io
import os
import time
import urllib.request

from PIL import Image
import pixellab_client as p

SRC = r"D:\bomberman clone\game_faithful\assets\generated\roster"
OUT = r"D:\bomberman clone\game_faithful\assets\generated\directional"
os.makedirs(OUT, exist_ok=True)

# Best-looking front-only sheets to convert into true directional characters.
TARGETS = ["wizard", "dragon", "samurai", "vampire"]


def rotate(name):
    path = os.path.join(OUT, name + ".png")
    if os.path.exists(path):
        print("skip", name); return
    src = os.path.join(SRC, name + ".png")
    if not os.path.exists(src):
        print("missing source", name); return
    im = Image.open(src).convert("RGBA").crop((0, 0, 48, 48))
    buf = io.BytesIO(); im.save(buf, format="PNG")
    b64 = base64.b64encode(buf.getvalue()).decode()
    r = p.request("/generate-8-rotations-v3", {
        "first_frame": {"type": "base64", "base64": b64},
        "first_frame_direction": "south",
        "no_background": True,
    })
    jid = r.get("background_job_id") or r.get("id")
    print("submitted", name, jid)
    for i in range(90):
        st = p.request("/background-jobs/" + jid)
        status = str(st.get("status", "")).lower()
        if status in ("completed", "succeeded", "done"):
            urls = st["last_response"].get("storage_urls", st.get("storage_urls", {}))
            break
        if status in ("failed", "error"):
            print("FAILED", name, str(st)[:200]); return
        time.sleep(3)
    else:
        print("TIMEOUT", name); return
    sheet = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    for row, key in enumerate(["south", "west", "east", "north"]):
        if key not in urls:
            print("missing direction", key, list(urls.keys())); return
        req = urllib.request.Request(urls[key], headers={"User-Agent": "Mozilla/5.0"})
        data = urllib.request.urlopen(req, timeout=60).read()
        f = Image.open(io.BytesIO(data)).convert("RGBA").resize((48, 48), Image.LANCZOS)
        for col in range(4):
            sheet.paste(f, (col * 48, row * 48), f)
    sheet.save(path)
    print("saved", name)


if __name__ == "__main__":
    for name in TARGETS:
        try:
            rotate(name)
        except Exception as e:
            print("ERR", name, str(e)[:200])
            break
