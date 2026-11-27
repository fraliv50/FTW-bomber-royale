# Public-figure roster generation

Script: `gen_famous_roster.py` (run from this `tools/` folder).

## What it does
Generates six stylised 16-bit pixel-art fighters inspired by well-known public
figures, using PixelLab's `/create-character-v3` endpoint:

| Sheet name | Inspiration |
|---|---|
| `einstein` | Albert Einstein — wild white hair, moustache, lab coat |
| `marie_curie` | Marie Curie — hair bun, lab coat, glowing flask |
| `bruce_lee` | Bruce Lee — yellow jumpsuit, black belt |
| `serena_williams` | Serena Williams — visor, tennis racket |
| `mozart` | Mozart — powdered wig, ornate coat, quill |
| `cleopatra` | Cleopatra — bob cut, gold headband, royal dress |

Each character is generated **twice** — once with the left leg forward and once
with the right — so the result has a genuine two-frame walk cycle instead of a
single repeated pose. That is 12 background jobs, 2 generations each.

**Completed 26 Nov 2026.** All 12 jobs finished and the six sheets were saved.
Trial balance is now **14/40 generations** remaining (24 for this run, 2 for the
earlier availability probe). Free-tier PixelLab allows only one concurrent job,
so `gen_famous_roster.py` submits and polls sequentially and checkpoints to
`famous_gen_state.json` for safe resume.

## Sheet layout
Output: `assets/generated/directional/<name>.png`, 192x192.

- row 0 = south / down
- row 1 = east / right
- row 2 = west / left
- row 3 = north / up
- columns = stride A, stride B, stride A, stride B

This matches `GeminiArt.src_row()` and `hero_frame()`, which cycles four frames.
Because `assets/generated/directional/` is a GeminiArt scan path, finished
sheets are picked up automatically and become selectable in the gallery and
character select. Run Godot once with `--editor --quit` to import new PNGs.

## Legal note
These are original, stylised pixel-art interpretations — no copyrighted artwork
from the reference game is used. Depicting a real person can still implicate
publicity/personality rights depending on jurisdiction and how the game is
distributed (especially commercially). This document is not legal advice; check
before shipping publicly.
