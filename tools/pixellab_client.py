#!/usr/bin/env python3
"""PixelLab API helper. Reads token from tools/.pixellab_key (never printed).

Endpoints are taken from the official OpenAPI spec, not guessed.
"""
import json
import os
import sys
import time
import urllib.request
import urllib.error

BASE = "https://api.pixellab.ai/v2"
KEYFILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".pixellab_key")


def token():
    with open(KEYFILE, "r", encoding="utf-8") as f:
        return f.read().strip()


def request(path, payload=None, timeout=300):
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(
        BASE + path,
        data=data,
        headers={
            "Authorization": "Bearer " + token(),
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        method="POST" if data else "GET",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            body = r.read().decode("utf-8")
            return json.loads(body) if body else {}
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        raise RuntimeError("HTTP %d on %s: %s" % (e.code, path, body[:500]))


def poll(job_id, path=None, interval=5, tries=120):
    p = path or "/background-jobs/" + job_id
    for i in range(tries):
        r = request(p)
        status = str(r.get("status", "")).lower()
        if status in ("completed", "succeeded", "done"):
            return r
        if status in ("failed", "error"):
            raise RuntimeError("job failed: " + json.dumps(r)[:500])
        time.sleep(interval)
    raise TimeoutError("job " + job_id + " did not finish")


def save_url(url, dest):
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=120) as r, open(dest, "wb") as f:
        f.write(r.read())
    return dest


if __name__ == "__main__":
    print("token loaded:", bool(token()))
    spec = request("/openapi.json") if False else None
    print("client ready")
