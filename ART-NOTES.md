# Art and animation notes

## Look
The generated sprites were re-made with a **forced 16-colour Sega-style
palette** (`assets/sega_palette.png`), flat shading, low detail and black
outlines. The generator script is `tools/regenerate_retro.py`. The earlier
"modern mobile" versions were replaced. 5 generations remain on the account.

## Animation technique (ported, not copied)
From the decompile we learned the original's animation *system*:
- an actor has an animation index, tile base, frame-data pointer and flags
  (0x10 = animating, 0x08 = frame changed);
- frame data is a list of records `[duration, tile_offset, …]` ending at 0;
- a global frame-delay counter drives advancement;
- a bounded 64-entry sprite buffer is filled once per frame.

`scripts/AnimPlayer.gd` is an original implementation of that idea: a list of
`{duration, tile}` records, a global counter, and a "frame changed" flag.
`Main.gd` drives three players (walk, blast, bomb flicker) and derives small
offset/scale variants from the single-frame retro sprites.

The PixelLab animation endpoint was attempted but the trial plan only allows
one concurrent background job and the result could not be retrieved cleanly.
The procedural frame-variant approach keeps the look consistent and costs no
extra generations.

## Files
- `assets/generated/*.png` — 20 retro sprites (48×48, 1:1 with grid cells)
- `assets/generated/anim_*` — reserved for real animation strips if generated later
- `assets/sega_palette.png` — the forced 16-colour palette
- `scripts/GameArt.gd` — texture loader with graceful fallback
- `scripts/AnimPlayer.gd` — original frame-list animation player
