# Character crop audit — 26 Nov 2026

Comprehensive, one-by-one review of all **75** selectable character sheets.
Scope was strictly **cropping/extraction quality**: no direction changes,
no mirroring, no frame reordering within a direction. Eight agents inspected
every sheet at 4x sheet zoom and 8-12x individual-cell zoom; original sources
were read from `assets/new_assets/characters/` where available, otherwise the
existing 192x192 sheet was the only source.

Result: all 75 sheets are 192x192 RGBA, 4x4 of 48px cells, every cell non-empty,
characters tightly cropped and centred (~44-46px) on transparent backgrounds.

## What was actually wrong

Three broad defect classes dominated:

1. **Split sprites** — a single character was sliced across two or more cells
   (head in one cell, legs in the next; or left/right halves across columns).
2. **Baked-in junk** — text labels, direction headers, watermarks, grid lines,
   graph paper, magenta/grey/white mats, palette strips and neighbouring-frame
   fragments left inside the cells.
3. **Bad scale/placement** — tiny characters floating in oversized empty cells,
   uneven padding, or figures cut off at cell edges.

## Per-character results

### Original roster / PixelLab sheets (45)

| Sheet | Finding / fix |
|---|---|
| `alien` | Only 4 real frames in row 0; stray dark bar/dashes removed, 4 frames repeated across rows. |
| `among_us_spritesheet_fixed` | Large text block ignored; walk-down/up/left/right rows extracted, wrong-facing transition frames skipped. |
| `astronaut` | Every frame split bust/legs across two rows; recombined into full figures. |
| `bee` | Bees split across column boundaries plus stray wing/fist fragments; merged and cleaned (faint centre seam). |
| `boxer` | Grey ground-line dashes baked into rows 1-2; removed via component filtering. |
| `bruce_lee` | Clean; tightened and re-centred only. |
| `cat` | Rows 0-1 were bust/legs halves; rows 2-3 broken, rebuilt from clean row-3 frames. |
| `cleopatra` | Clean; tightened and re-centred only. |
| `cowboy` | Clean; uniform scale and padding applied. |
| `cyborg` | Upper/lower halves stacked; row 2/3 inverted, rebuilt using head from row 2 + body from row 3; stray dashes removed. |
| `detective` | Bust/legs split across row pairs; recombined. |
| `dino` | Clean; uniform scale and padding applied. |
| `dragon` | Wing/fleck fragments bleeding from neighbours in 6 cells; removed. Two alpha-connected wing tips left. |
| `einstein` | Under-filled cells; retightened. Walk columns duplicated (source). |
| `fairy` | Wings near cell edges; retightened and centred. |
| `frog` | Inconsistent padding/scale; standardised. |
| `frog_knight` | Heavily under-filled; recropped and enlarged. All walk columns identical (source). |
| `ghost` | **Worst original sheet** — every cell had a second ghost fragment. Kept one coherent ghost per cell. |
| `golem` | Clean; padding/scale normalised. |
| `hero_human` | Tiny figures in large cells, fragmented feet; enlarged, feet preserved. |
| `hero_knight` | Tiny figures in large cells; enlarged. |
| `knight` | Clean; periodic detached shield preserved (source pose). |
| `marie_curie` | Hair touched cell top; recut with 1px padding. |
| `mozart` | Uneven placement; recut and centred. |
| `mushroom` | Lopsided margins; recut at 46px, antialiasing preserved. |
| `musketeer` | Rows 0/1 and 2/3 were top/bottom halves; rejoined into complete figures. |
| `netrunner` | Duplicated walk columns preserved; recut and centred. |
| `ninja` | Every character spread over a 2x2 cell block; rejoined all blocks. |
| `penguin` | Tiny figures in oversized cells; recut and enlarged (agent re-review after an initial pass). |
| `pirate` | Narrow figures; scaled to 46px tall and centred. |
| `pixellab_probe_slime` | Hard-alpha recut, scaled and centred. |
| `robot` | Recut with premultiplied-alpha scaling, antialiasing kept. |
| `robot_hero` | Stray specks and uneven padding; recut to 46px. |
| `royale_soldier` | Clean; recut and centred, 4 distinct poses kept. |
| `samurai` | 3 full sprites per column split across 4 rows; rejoined into complete figures. |
| `scientist` | Two sprites per column split head/torso vs legs; rejoined. One oversized head kept (source). |
| `serena_williams` | Clean; rackets and limbs intact, recut and centred. |
| `shark` | Columns 1-2 were half-shark fragments; replaced with clean copies, scaled and centred. |
| `skeleton` | Head/torso and leg halves across row pairs plus a stray pixel; rejoined. |
| `slime` | Foot fragments bleeding into neighbours removed; pale variants kept (source colour). |
| `space_marine` | Clean; recut and centred, gun/limbs intact. |
| `space_pirate` | Clean; duplicate columns kept, recut and centred. |
| `survivor` | Clean; 4 identical columns per row (source), crop normalised. |
| `vampire` | Characters wrapped across cells; partially reassembled, gap remains in row 0. **Stubborn.** |
| `witch` | Parts and broom pieces scattered; best-effort stitching, many cells still fragments. **Stubborn.** |
| `wizard` | Torch slivers from neighbours removed, staff retained, tight-cropped. |
| `zombie` | Partial extra zombies bleeding at edges removed, tight-cropped. |

### Promoted staged sheets (30)

| Sheet | Finding / fix |
|---|---|
| `bender_normal_v2` | Magenta matte keyed, 3x4 robot grid cropped; only one front frame exists. |
| `gemini_4id84s4id84s4id8` | 4x6 grid, grey background + grid lines keyed, text ignored, frames selected per direction. |
| `gemini_5215mj5215mj5215` | Grey matte keyed, two-character cells reduced to one connected component; no true left views. |
| `gemini_5b3jyh5b3jyh5b3j` | Labelled Kakashi sheet: labels and grey keyed out, walk rows remapped. |
| `gemini_90j2nr90j2nr90j2` | Near-white keyed, 19 sprites extracted; no back/side views in source. **Stubborn.** |
| `gemini_amiieramiieramii` | Text and empty grid ignored; grid line crossing walk-left repaired by interpolation (minor smudge). |
| `gemini_bw9ui0bw9ui0bw9u` | Direction blocks cropped, headings ignored, grey keyed, 4 frames per direction. |
| `gemini_fyb8ykfyb8ykfyb8` | White keyed with enclosed white eyes preserved; front/right/left/back rows selected. |
| `gemini_irdqgvirdqgvirdq` | 5x5 white grid cropped to first 4 columns/rows; near-white keyed; 5th row dropped. |
| `gemini_q4lo07q4lo07q4lo` | Teal background, grid lines and numbered labels removed; empty column skipped. |
| `gemini_wptmgrwptmgrwptm` | Grey keyed, 4 of 6 columns used; only 3 source rows so row 3 repeats row 2. |
| `generated_image_november_25_2026_5_16pm` | Checkerboard removed, 4x3 grid used; side frames inherently very thin. |
| `generated_image_november_25_2026_8_41pm` | Graph paper and text removed; only one idle pose exists. |
| `give_me_a_sprite_sheet_of_bart_simpson_i` | White keyed, "Made with AI" watermark removed. |
| `give_me_a_sprite_sheet_of_stewie_idle_an` | Grey keyed, watermark removed; only 2 source rows. |
| `hillary_older_spritesheet` | Magenta keyed, all text labels removed, 1:1 grid. |
| `hillary_spritesheet` | Magenta keyed, text removed, 1:1 grid. |
| `jake_dog_sprite_cutout` | 16 sprites cropped, front/side/back regrouped; no left set. **Stubborn.** |
| `jesus_sprite_cutout` | Magenta matte removed, poses regrouped; no distinct left set. **Stubborn.** |
| `joe_rogan_sprite_cutout` | Magenta keyed, black cell borders removed; tall/thin figures, 3 rows only. |
| `jordan_peterson_pixel_sprite_sheet` | IDLE/WALK headers, grid lines, labels and grey wash removed; 20 frames extracted. |
| `jordan_peterson_spritesheet_cutout` | 19 sprites extracted by component, limbs protected at borders. |
| `kangaroo_sprite` | Green background, border, "Louies ripped..." text, logo and non-blue characters removed; no left-facing blue kangaroo. **Stubborn.** |
| `neil_proper_spritesheet` | Faint IDLE/WALK labels removed, frames regrouped by printed labels. |
| `nick_fuentes_spritesheet_cutout` | 16 sprites cropped, source rows remapped to down/right/left/up. |
| `player` | Sliced at true sprite boundaries (fixed 50px cells had clipped arms); 3 unique frames per direction. |
| `trooper_polished` | 12 frames cropped and matte keyed; side rows repeat available frames. **Stubborn.** |
| `villain_1` | Caption and palette strip removed, tiny sprites extracted at true boundaries; no true side views. **Stubborn.** |

## Stubborn cases — need your decision

These are **cropped as cleanly as the source allows**, but cannot be made into a
complete 4-direction x 4-frame set without either inventing frames, mirroring,
or redrawing. No mirroring was done, per your instruction.

| Character | Limitation |
|---|---|
| `witch` | Parts and broom pieces scattered; many cells remain fragments/props. |
| `vampire` | Characters wrapped across cells; visible torso/leg gap in row 0. |
| `gemini_90j2nr90j2nr90j2` | Every frame is front/three-quarter — no back or true side views. |
| `kangaroo_sprite` | No left-facing blue kangaroo exists (all side poses face right). |
| `jake_dog_sprite_cutout` | Only back and right-facing poses; left row repeats right frames. |
| `jesus_sprite_cutout` | No distinct left-facing set; left row reuses other side frames. |
| `trooper_polished` | Only 12 frames; right/left rows repeat the two available side frames. |
| `villain_1` | Source sprites ~15x24px with no true side views. |
| `alien` | Only 4 real frames total; rows 1-3 repeat row 0. |
| `gemini_5215mj5215mj5215`, `bender_normal_v2`, `gemini_amiieramiieramii`, `generated_image_november_25_2026_5_16pm` | Smaller caveats: no true left views / single front frame / interpolation smudge / inherently squashed side poses. |

Also note: several sheets have duplicate walk columns because the source only
provided 2-3 unique frames per direction (`einstein`, `frog_knight`, `survivor`,
`netrunner`, `player`, `samurai`, `scientist`, `skeleton`, etc.). That is a
source limitation, not a crop defect.

## Verification

- All 75 sheets: 192x192, 16/16 non-empty cells, no blank/near-empty cells.
- `GeminiArt: loaded 75 hero sheets`
- `ROSTER: 75 sheets, new fighters OK`
- `FAITHFUL TEST PASSED`
- APK rebuilt
- Contact sheets reviewed after the fixes: `audit_final_1..3.png`
