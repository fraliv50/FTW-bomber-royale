# Asset inventory

## CC0 packs downloaded (public domain — safe for commercial use)
| Pack | Source | Files | Use |
|---|---|---|---|
| Bombman 2D Resources (Drummyfish) | OpenGameArt, CC0 | 140 | 7 themed tile sets, 10-frame explosions, 4-dir player walk, 12 items, GUI, death/disease animations |
| DENZI CC0 | OpenGameArt, CC0 | 15 | 32×32 orthogonal monsters, ability icons, dungeon tiles |

Stored in `assets/cc0/` (inside Godot project at `game/assets/cc0/`).

## Integrated so far
- **7 themed environments** — floor/wall/block per level (`level % 7`)
- **10-frame explosion animation** — real frame sequence replaces procedural blast
- **12 power-up icons** — flame, bomb, speedup, multibomb, etc.
- Hand-designed `Renderer.gd` still draws all characters, shadows, boss, particles

## Available but not yet wired in
- `player_*_walk*.png` — 4-direction walk cycles (kept our animated hero instead)
- `animation_die*.png`, `animation_disease*.png` — death/status effects
- `skeleton*.png` — animated enemy
- `gui_menu_background.png`, `gui_info_board.png`, `gui_cursor.png` — UI
- `other_map_background.png` — level backdrop
- DENZI monster sheet — enemy variety (needs slicing)

## More CC0 sources found (not downloaded yet)
- 0x72 16×16 tilesets (dungeon, industrial, pirate, outdoors) — CC0
- Kenney 1-Bit Pack / Micro Roguelike / Tiny Dungeon — CC0
- PVFX Foundry — 253 pixel-art VFX — CC0
- Public Pixel Font — CC0
- The Game Creator's Pack — CC0 music + SFX

## Integrated since last update
- **Continuous held-key movement** — direction polled each frame (was tap-only)
- **4-direction character views** — front, back (with backpack), and side profiles
- **7-frame death animation** and **disease sparkles** from the CC0 pack
- **Title screen** with CC0 menu background (SPACE/tap to start)
- DENZI monsters sliced but **not used** — style didn't match, left in `assets/cc0/sliced/`

## Next priorities
1. Add CC0 music/SFX (you said hold off for now)
2. More themed tilesets (0x72, Kenney) for visual variety
3. Wire remaining CC0 animations (skeleton enemy, teleport, arrows)
4. Per-area hazard visuals (lava from volcano, water from sea)
