#!/usr/bin/env python3
"""Generate six public-figure pixel-art fighters via PixelLab /create-character-v3.

Free-tier PixelLab allows only ONE concurrent background job, so jobs are
submitted and polled strictly sequentially. Progress is checkpointed to
famous_gen_state.json so an interrupted run can resume.

Each character is generated twice (left-leg-forward and right-leg-forward),
giving a genuine two-frame walk cycle. Output is a 192x192 GeminiArt sheet:
    rows    = south, east, west, north
    columns = stride A, stride B, stride A, stride B
written to assets/generated/directional/.
"""
import io
import json
import os
import time
import urllib.request

from PIL import Image
import pixellab_client as p

OUT = r"D:\bomberman clone\game_faithful\assets\generated\directional"
STATE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "famous_gen_state.json")
os.makedirs(OUT, exist_ok=True)

CHARS = {
    "einstein": "stylized 16-bit pixel art depiction of Albert Einstein, wild white hair, bushy white mustache, cream lab coat, gentle clever expression",
    "marie_curie": "stylized 16-bit pixel art depiction of Marie Curie, dark hair in a bun, white lab coat, holding a small glowing green flask, determined expression",
    "bruce_lee": "stylized 16-bit pixel art depiction of Bruce Lee, yellow martial arts jumpsuit with black trim, black belt, confident fighting stance",
    "serena_williams": "stylized 16-bit pixel art depiction of Serena Williams, athletic tennis outfit, white visor, holding a tennis racket, focused expression",
    "mozart": "stylized 16-bit pixel art depiction of Wolfgang Amadeus Mozart, white powdered wig, ornate blue and gold 18th-century coat, holding a quill",
    "cleopatra": "stylized 16-bit pixel art depiction of Cleopatra, dark bob haircut with gold headband, royal blue and gold Egyptian dress, regal posture",
}

POSES = [
    ("a", "walking stride with left leg forward, arms swinging"),
    ("b", "walking stride with right leg forward, arms swinging the opposite way"),
]

STYLE = ("chunky 16-bit Sega Genesis arcade pixel art, full body, centered, "
         "transparent background, limited 16-color palette")

# The very first job was submitted before the concurrency limit was discovered.
ALREADY_SUBMITTED = {
    "einstein_a": "360e8581-830d-44d9-a2bb-39ab4ff1cef5",
}


def load_state():
    if os.path.exists(STATE):
        with open(STATE, "r", encoding="utf-8") as f:
            return json.load(f)
    return {"jobs": dict(ALREADY_SUBMITTED), "done": {}}


def save_state(st):
    with open(STATE, "w", encoding="utf-8") as f:
        json.dump(st, f, indent=1)


def label_of(cname, pose_key):
    return "%s_%s" % (cname, pose_key)


def submit_with_retry(label, desc):
    for attempt in range(20):
        try:
            r = p.request("/create-character-v3", {
                "description": desc + ", " + STYLE,
                "image_size": {"width": 48, "height": 48},
                "view": "low top-down",
                "no_background": True,
                "name": label,
            }, timeout=120)
            jid = r.get("background_job_id")
            if jid:
                return jid
            raise RuntimeError("no job id: " + str(r)[:200])
        except RuntimeError as e:
            text = str(e)
            if "429" in text or "concurrent" in text:
                print("rate limited, waiting 30s", flush=True)
                time.sleep(30)
                continue
            raise
    raise RuntimeError("could not submit " + label)


def wait_for(jid, label, timeout=900):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            st = p.request("/background-jobs/" + jid, timeout=90)
        except Exception as e:
            print("poll error", label, str(e)[:120], flush=True)
            time.sleep(8)
            continue
        status = str(st.get("status", "")).lower()
        if status in ("completed", "succeeded", "done"):
            return st["last_response"]["storage_urls"]
        if status in ("failed", "error"):
            print("FAILED", label, str(st)[:250], flush=True)
            return None
        time.sleep(8)
    print("TIMEOUT", label, flush=True)
    return None


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def assemble(cname, done):
    path = os.path.join(OUT, cname + ".png")
    if os.path.exists(path):
        print("skip existing", cname, flush=True)
        return
    stride_urls = {}
    for pose_key in ["a", "b"]:
        lab = label_of(cname, pose_key)
        if lab in done:
            stride_urls[pose_key] = done[lab]
    if set(stride_urls) != {"a", "b"}:
        print("incomplete frames for", cname, flush=True)
        return
    directions = ["south", "east", "west", "north"]  # GeminiArt row order
    sheet = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    for row, view in enumerate(directions):
        frames = []
        for pose_key in ["a", "b"]:
            img = Image.open(io.BytesIO(download(stride_urls[pose_key][view]))).convert("RGBA")
            frames.append(img.resize((48, 48), Image.LANCZOS))
        for col, frame in enumerate([frames[0], frames[1], frames[0], frames[1]]):
            sheet.paste(frame, (col * 48, row * 48), frame)
    sheet.save(path)
    print("saved", path, flush=True)


def main():
    st = load_state()
    jobs = dict(st["jobs"])
    done = dict(st["done"])

    # Finish any already-submitted job first.
    for lab, jid in list(jobs.items()):
        if lab in done:
            continue
        print("waiting on existing", lab, jid, flush=True)
        urls = wait_for(jid, lab)
        if urls:
            done[lab] = urls
            print("done", lab, flush=True)
        save_state({"jobs": jobs, "done": done})

    # Then submit the remaining jobs one at a time.
    for cname, desc in CHARS.items():
        for pose_key, pose in POSES:
            lab = label_of(cname, pose_key)
            if lab in done or lab in jobs:
                continue
            jid = submit_with_retry(lab, desc + ", " + pose)
            jobs[lab] = jid
            print("submitted", lab, jid, flush=True)
            save_state({"jobs": jobs, "done": done})
            urls = wait_for(jid, lab)
            if urls:
                done[lab] = urls
                print("done", lab, flush=True)
            save_state({"jobs": jobs, "done": done})

    for cname in CHARS:
        assemble(cname, done)

    print("balance:", p.request("/balance"), flush=True)
    print("DONE", flush=True)


if __name__ == "__main__":
    main()
