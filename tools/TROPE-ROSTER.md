# Modern video-game trope roster

Script: `gen_trope_roster.py` (run from `tools/`). It reuses the sequential,
checkpointed pipeline in `gen_famous_roster.py`; state is in
`trope_gen_state.json`.

## Archetypes (original, generic — no specific game IP)

| Sheet | Trope |
|---|---|
| `netrunner` | Cyberpunk hacker: hood, glowing visor, neon cables |
| `royale_soldier` | Battle-royale paratrooper: tactical helmet, camo, backpack |
| `space_marine` | Looter-shooter marine: power armour, blue visor, rifle |
| `survivor` | Survival-crafting survivor: goggles, patched jacket, wrench |
| `esports_pro` | Modern esports competitor: team jersey, headset, controller |
| `cyber_samurai` | Cyberpunk samurai: neon armour, katana, red visor |
| `moba_mage` | Mobile MOBA mage: pointed hat, ornate robes, glowing staff |

Each was meant to get two walking poses, but the trial balance hit zero after
14 generations. Result:

- **Complete, two-frame stride:** `netrunner`, `royale_soldier`, `space_marine`
- **Single-frame (stride A repeated):** `survivor` — the second job was rejected
  with `HTTP 402: Insufficient resources (2 generations required)`.
- **Not generated:** `esports_pro`, `cyber_samurai`, `moba_mage`

`finish_tropes.py` salvaged the paid-for frames into sheets. They land in
`assets/generated/directional/` as 192x192, in GeminiArt's down/right/left/up
row order, with `[A,B,A,B]` stride columns for the complete ones. Balance is
now **0/40**; further generations require credits or a subscription.

Verified after import: `GeminiArt: loaded 45 hero sheets`, roster test passes,
`FAITHFUL TEST PASSED`, APK rebuilt.
