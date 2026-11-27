# Full-game QA playthrough — 26 Nov 2026

## Method

God-mode harness (`test_playthrough.gd`) drove the real controller with
`lives = 9999`, permanent invincibility, and stage-time refills. It played all
35 arcade sections, forced each area boss through a real defeat, reached the
final boss, and beat it. A separate `test_systems_audit.gd` exercised the
crystal objective, all power-ups, all diseases, all mounts and a real boss
telegraph/attack/vulnerability cycle. `test_ai_zero.gd` investigated idle CPU
behaviour. `test_spawn_counts.gd` measured enemy density.

## Result

```
PLAYTHROUGH: frames=51 sections=35 bosses=16 final=victory
BATTLE: frames=2250 screen=gameover players=4
PLAYTHROUGH: NO ANOMALIES
CRYSTAL: distance from spawn=74 cells, 3 hits cleared=true
POWERUPS: applied 13 variants
DISEASES: 10 variants applied and cleared
MOUNTS: 5 variants attached and abilities fired
BOSS CYCLE: telegraph=true attack=true vulnerable=true hit=true
AI: waiting=20.8% stuck=0.0%
```

The game is completable: 5 areas x 3 stages, 15 area bosses + 1 final boss,
victory screen reached. Battle mode resolves by timeout. No runtime errors.

## Bug found and fixed

**Enemy spawns were being silently dropped.** `build_section()` picked a random
cell and `continue`d if it was blocked. On a dense 48x32 board most attempts
failed:

| Area | Intended enemies | Actual before fix |
|---|---|---|
| 1 | 11 | 4 |
| 2 | 13 | 8 |
| 3 | 15 | 4 |
| 4 | 17 | 4 |
| 5 | 19 | 2 |

Fixed by precomputing all genuinely free cells, shuffling them and taking the
first N. After the fix actual counts match intended exactly (11/13/15/17/19).

## Critique / recommendations (not yet changed)

1. **Navigation burden in arcade.** The crystal sits **74 Manhattan cells**
   from the spawn corner in a 48x32 world, and the minimap is OFF by default.
   New players will wander. Recommend: enable the minimap by default in arcade,
   or draw a crystal compass arrow/beacon at the screen edge.
2. **Map density is high.** Soft blocks range from ~422 (area 2) to ~776
   (area 3) out of ~1536 cells — roughly 28-50% of the board. Combined with a
   300s section timer this can feel maze-like and slow. Recommend 35-40% for
   large worlds, with guaranteed lanes from each corner.
3. **Final boss approach is long.** The final arena is 64x48 with Bagura at the
   centre and the player at (1,1). Consider starting closer or marking the boss
   on the minimap by default.
4. **Boss variety is thin.** All bosses share the same three-phase state
   machine; only HP and attack names differ. More per-boss patterns would help.
5. **Boss attacks are player-relative.** Volleys target the player's current
   row/column with an 11-cell span; if the player is far from the boss, beams
   can appear disconnected from the boss. Anchoring to the boss with visible
   telegraph tiles would read better.
6. **Arcade enemy AI is simple** (wander/chase/jump/phase). In a large world
   enemies are spread out and rarely converge. Consider area-based aggro,
   patrol routes, or spawning some near the player's path.
7. **Battle can stalemate.** With invincible players the match always ends in a
   timeout draw. Real matches may be fine, but a sudden-death phase after
   round_time expires would prevent passive draws.
8. **Gallery has 100 characters.** Scrolling works, but there is no search or
   category filter. With further additions, add a name filter or letter jump.
9. **Code hygiene:** `boss_entity` is not cleared by `build_section()`, so a
   dead boss reference can persist into the next section. It is harmless while
   `alive == false`, but should be reset for clarity.
10. **Presentation:** audio is still a stub (`AudioStub`); external APK/mobile
    behaviour and real window resizing were not part of this headless pass.

## Still-outstanding character quality

From the crop audit: `witch`, `vampire`, `gemini_90j2nr90j2nr90j2`,
`kangaroo_sprite`, `jake_dog_sprite_cutout`, `jesus_sprite_cutout`,
`trooper_polished`, `villain_1`, `alien` and a few Gemini sheets have limited
or reconstructed frames. See `CHARACTER-CROP-AUDIT.md`.

## Verification after fixes

- All test scripts pass
- APK rebuilt
- Full playthrough reaches victory with 16 bosses defeated
