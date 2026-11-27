# New assets (staged 26 Nov 2026)

Source: PNG/JPEG files placed on `D:\` and dated **25–26 November 2026**.
They are staged here, **not wired into the game yet**. Nothing in this folder is
loaded by `GeminiArt.gd` (which only scans `assets/generated/`,
`assets/generated/directional/` and `assets/generated/roster/`), so the current
roster and rendering are unchanged.

All entries are **PENDING RETOUCH**. Per your note, most character sheets are
imperfect: several show only one walking direction, some have a first stride but
no second, several still have magenta/white backgrounds, and some embed text
labels. Fix those up near the end of the project, then promote the good ones
into `assets/generated/roster/` at **192x192** so `GeminiArt` can use them.

## characters/ (30)

| File | Size | Notes / caveats |
|---|---|---|
| Jordan Peterson Pixel Sprite Sheet.png | 1536x1024 | Multi-character grid, dark background, small sprites. |
| Generated Image November 25, 2026 - 5_16PM.png | 1408x768 | 4 columns of heroes on transparency, low pixel density. |
| give_me_a_sprite_sheet_of_stewie_idle_and_walking_in_all_4_d.jpg | 1248x832 | White background; claims 4 directions, verify stride count. |
| give_me_a_sprite_sheet_of_bart_simpson_idle_and_walking_in_a.jpg | 1248x832 | White background; likely one direction only. |
| bender_normal_v2.png | 1920x1280 | 4x4 grid on magenta; needs keying, check directions. |
| trooper_polished.png | 1920x1280 | 4x4 grid on magenta; polished but verify 2nd stride. |
| nick_fuentes_spritesheet_cutout.png | 1600x1600 | 4x4 cutout grid on magenta. |
| jordan_peterson_spritesheet_cutout.png | 1600x1600 | 4x4 cutout grid on magenta. |
| joe_rogan_sprite_cutout.png | 1600x1600 | 4x4 cutout grid on magenta. |
| neil_proper_spritesheet.png | 1600x1600 | 4x4 grid on magenta. |
| hillary_spritesheet.png | 1600x1600 | 4x4 grid on magenta. |
| hillary_older_spritesheet.png | 1600x1600 | Alternate version, 4x4 grid on magenta. |
| jesus_sprite_cutout.png | 1600x1600 | 4x4 cutout grid on magenta. |
| jake_dog_sprite_cutout.png | 1600x1600 | 4x4 cutout grid on magenta. |
| Generated Image November 25, 2026 - 8_41PM.png | 1408x768 | Large roster-style grid on white; individual frames small. |
| Gemini_Generated_Image_90j2nr90j2nr90j2.jpg | 1024x1024 | Grid with embedded text labels; labels must be cropped out. |
| Gemini_Generated_Image_irdqgvirdqgvirdq.jpg | 1376x768 | Grid of characters; verify direction rows. |
| Gemini_Generated_Image_4id84s4id84s4id8.jpg | 1376x768 | Grid of characters, light background. |
| Gemini_Generated_Image_wptmgrwptmgrwptm.jpg | 1408x768 | 4-direction grid, pale blue background. |
| Gemini_Generated_Image_fyb8ykfyb8ykfyb8.jpg | 1024x1024 | Blue characters on white; labels embedded. |
| Gemini_Generated_Image_bw9ui0bw9ui0bw9u.jpg | 1408x768 | Red characters, labelled rows; multiple strides present. |
| Gemini_Generated_Image_5215mj5215mj5215.jpg | 1376x768 | Large direction grid on grey. |
| Gemini_Generated_Image_amiieramiieramii.jpg | 768x1376 | Tall labelled sheet, many small frames. |
| Gemini_Generated_Image_q4lo07q4lo07q4lo.jpg | 1408x768 | Labelled direction/stride rows on pale background. |
| villain 1.png | 388x56 | Thin horizontal strip of enemies — likely ONE direction only. |
| player.png | 600x100 | Thin horizontal strip of player frames — likely ONE direction only. |
| kangaroo sprite.png | 211x306 | Tiny low-res sheet with embedded instructions; salvage only. |
| Gemini_Generated_Image_5b3jyh5b3jyh5b3j.png | 1024x1024 | Labelled run/down/left/... sheet; text must be cropped. |
| among_us_spritesheet_fixed.png | 1920x1280 | 9 labelled rows (walk/run per direction) on green; good coverage once cleaned. |
| pixellab_probe_slime.png | 192x192 | Generated 26 Nov as an availability probe. True south/east/west/north rotations, but each row repeats one frame 4x (no real stride). Assembled in `GeminiArt` row order (down, right, left, up). |

## maps/ (7)

`level x1.png` … `level x7.png` — each ~272x208, palette images. These look like
**arena/maps**, not characters: grid of soft blocks, stone borders and themed
floors (blue, green, grey, water, hazard stripes). They are thumbnails/previews,
so they are **not** stretched or drawn. Instead, `MAP-ANALYSIS.md` documents how
their 32px crate lattice and palettes were converted into seven theme
descriptors in `FaithfulData.MAP_THEMES`, which drive crate density and a faint
screen-space colour wash on the 48x32/64x48 worlds. No reference pixels are used.

## items/ (1)

`Generated Image November 25, 2026 - 5_24PM.png` (1408x768) — labelled sheet of
special bombs / explosion variants on a dark checker background. Crop the
labels and key out the checker before use as power-up or bomb art.

## ui/ (1)

`Bomb Royale_ Pixel Arena Menu.png` (1672x941) — original source of the landing
menu. The in-game copy is `assets/landing_menu_1280.png` (resized to 1280x660 to
avoid the AMD GL blank-canvas bug). Keep this original for provenance.

## No dated PDFs

There were no PDFs on `D:\` dated 25–26 Nov 2026.

## Promotion into the game (26 Nov 2026)

All 30 staged character files were converted to 192x192 sheets by
`tools/promote_staged.py` and copied into `assets/generated/roster/`. GeminiArt
now loads **75 sheets** (45 previously playable + 30 promoted), and the gallery
uses a 10x8 grid so all 75 are visible at once.

The conversion is deliberately **best-effort**: the sources have mismatched
layouts, embedded text, magenta/white backgrounds and one-direction strips.
Expect several rough entries (the Gemini jpgs with labels, `among_us_*`,
`kangaroo_sprite`, `bender_normal_v2`, `jordan_peter*`). They are selectable so
each can be reviewed one by one and fixed, as requested. Original source files
in this folder are untouched.

## PixelLab status (checked 26 Nov 2026)

PixelLab is **available again**. The earlier `HTTP 402 — free generations
temporarily unavailable` condition is gone:

- `/balance` → trial plan, **38 of 40 generations remaining** (one probe used 2).
- `/create-character-v3` submitted successfully (`background_job_id` returned,
  no 402) and the job completed after ~80 s with all 8 rotations.
- The probe result is staged above as `pixellab_probe_slime.png`.

No source files were changed by the asset import; the staged folder is not in
any `GeminiArt` scan path.
