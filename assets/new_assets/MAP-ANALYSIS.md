# Reference map analysis (layout only, no copied art)

The seven `level xN.png` files are ~272x208 thumbnails. They are used **only**
as layout/palette references. No pixels from them are drawn in the game; the
large grids use our own CC0 tiles, so there is no stretching or distortion.

## Detected structure

- Uniform **32 px lattice** in every map (autocorrelation of edge energy:
  column period 32, row period 32 for x1/x2/x4/x7; x3/x5/x6 have a dominant
  32 px row period plus a secondary fine motif).
- Classic Bomberman-style crate grid: **6 columns x 5 rows** of crate centres,
  spaced 32 px apart (detected centres x = 55,87,119,151,183,215; y = 39,71,
  103,135,167).
- x1, x3, x5, x6: 30/30 crates (full lattice).
- x7: 24/30 crates (a few gaps).
- x2: crates are green, not red (different palette, same idea).
- x4: only a couple of red crates — much sparser, maze-like.

## Dominant palette samples (quantised, top 5)

| Map | Dominant colours | Feel |
|---|---|---|
| x1 | blue / cyan + grey stone | water / ice |
| x2 | dark green + grey stone | jungle / arena |
| x3 | steel blue + grey | castle / water |
| x4 | teal-grey + black + olive | dark dungeon |
| x5 | green + cyan-blue | flooded jungle |
| x6 | green + grey | overgrown arena |
| x7 | emerald green + gold + brown | royal / volcano |

## How this becomes a big map

The 32 px lattice scales to our `CELL = 40` grid as a repeating pattern:
`SOLID` wall ring, `SOLID` posts at even/even, `SOFT` crates on the odd/odd
lattice with a per-theme density, plus the 5x5 cleared spawn bubble. The world
becomes 48x32 (or 64x48 battle/boss), i.e. "more of what we had" — no image is
stretched, and the theme is carried by tile choice + a faint palette tint.

Implemented in `FaithfulData.MAP_THEMES` and the three grid builders in
`FaithfulMain.gd`.
