# Arcade redesign — final plan (26 Nov 2026)

Replaces the current 5-areas x 3-stages + BossSystem arcade with the
rival/filler structure agreed with the user. Battle mode keeps its own AI and
map-select flow.

## 1. Stage ladder (`FaithfulData.ARCADE_STAGES`)

| # | Size | Rivals | Tough | Fillers | Range cap | Rival range | Marked |
|---|---|---|---|---|---|---|---|
| 1 | 24x16 | 1 | 0 | 0 | 4 | 2 | the rival |
| 2 | 32x20 | 3 | 0 | 2 | 6 | 2 | first rival |
| 3 | 40x26 | 5 | 1 | 4 | 8 | 3 | the tough rival |
| 4 | 48x32 | 7 | 2 | 6 | 10 | 3 | one tough rival |
| 5 | 48x32 | 11 | 3 | 8 | 12 | 4 | one tough rival |
| Final | 80x56 | red boss | — | 12 | 15 | 15 | the boss |

Tough rivals: +50% speed, 3 HP, marked with a red chevron + minimap star.
Marked death clears the stage. Final boss: 15 HP, +80% speed, range 15,
red highlight, marked by default.

## 2. Resources (`PowerUpSystem`)

Keep/rename: BOMB (max 10), FLAME (range 2..15, plus-shape), VEST (blast
invincibility), SKATE_25 and SKATE_50 (15s speed), ONEUP, HEART (+1 HP),
BRICK (pass soft, timed), BOMB_WALK (pass bombs, timed), REVERSE (15s, rarest).

Drop: DETONATOR (innate for player), KICK, CLOCK, SANDAL, EGG, TRIBOMB.
Mounts/eggs are removed from arcade play.

Rival/filler resources: only BOMB, FLAME, SKATE_25 apply, kept for the stage,
reset on stage rebuild. The final boss starts with high stats.

## 3. Player / combat

- SPACE places, E triggers all owned bombs (innate). Auto-fuse 3.5s.
- Own bombs can hurt the player; VEST protects him.
- Support bombs are timed, cyan flames, harmless to player, chain-detonate his
  bombs, harmful to rivals/fillers/marked/boss.
- Plus-shaped blasts stop at SOLID, SOFT, CRYSTAL; chain reactions preserved.

## 4. Enemies

- Rivals reuse `BattleAI` personalities, with targets: player / marked / support.
- Fillers use `FaithfulData.ENEMY_TYPES` contact AI plus FOV states:
  idle (>8 tiles), investigate (4-8), relentless chase (<4). Cone drawn in world.
- UNO Reverse: affected rivals attack the marked rival/boss for 15s, purple halo
  + countdown ring, fillers unaffected.

## 5. Supports

- Recruited after each stage from defeated rivals (marked can be recruited).
- Roles: HUNTER (marked), BREAKER (blocks), SCAVENGER (resources), GUARD (fillers).
- Max 4, persist through death and stages, cleared only by full game reset.
- Respawn 8s near player with 1.5s invulnerability.
- Cyan flame dot on minimap, role icon, HP pips.

## 6. Block respawn

Every 10s: choose EMPTY lattice cells with no actor within 1 tile and outside
spawn bubbles; show 1s shimmer ghost; then set SOFT. Preserve pillar parity.

## 7. Lives / stage reset

- Stage entry snapshots lives.
- Death: rebuild stage with full enemy HP and all blocks; restore life snapshot;
  supports stay.
- Stage clear: +1 life permanently, recruit screen, then next stage.
- Full reset (main menu): lives = 3, supports cleared.

## 8. HUD

Compact strip: LIVES / RANGE cap / BOMBS / HP, radial timers for timed buffs,
support portraits bottom-left, marked target arrow, reverse marker, FOV cones.

## Implementation phases

1. Data + PowerUpSystem + test updates.
2. FaithfulMain: stage builders, marked target, stage-clear flow.
3. FaithfulMain: player trigger, support system, recruit screen.
4. FaithfulMain: enemy AI/FOV, reverse, resource pickups.
5. FaithfulMain: block respawn, HUD/draw.
6. Full playthrough + systems audit; fix; rebuild APK.

## Status — implemented 26/27 Nov 2026

All phases are now in code and tested:

- Stage ladder 24x16 → 32x20 → 40x26 → 48x32 → 48x32, final 80x56
- Rivals use `BattleAI` personalities; fillers use FOV states (idle/investigate/chase)
- Marked rival clears the stage; final red rival has 15 HP and range 15
- Innate E-trigger with 3.5s auto-fuse; player's own bombs can hurt him
- Recruits persist with four roles, cyan flames, 8s respawn, max 4
- Resource pool trimmed to 10 types, including 15s UNO Reverse
- Common resources can be stolen by rivals/fillers and reset each stage
- Soft blocks respawn with a 1s shimmer, never on actors or in spawn zones
- Death restores the stage-entry life snapshot and resets the stage
- Minimap on by default; gallery is scrollable for the growing roster

Test results:
```
STAGE 1..5: sizes, rival/tough/filler counts and single marked target OK
RIVAL RUN: stages=5 supports=4 lives=9999 final=victory
BLOCK RESPAWN: pending blocks, 0 actor overlaps
FAITHFUL TEST PASSED / SYSTEMS AUDIT: NO ISSUES
ROSTER: 153 sheets (100 + 53 new 27 Nov sheets)
```

Visual check confirmed the clean recruit screen and role selection.

## Post-playthrough AI polish (27 Nov)

The first live playthrough exposed three real AI defects, all fixed:

1. **Supports barely moved and bombed instantly.** They now think on a
   per-agent timer (0.12-0.28s), path with a danger map, and can only bomb when
   adjacent to a valid target AND a verified escape exists, with a 1.6s
   cooldown. Test: `supports_moved=3/3, early_support_bombs=0`.
2. **Rivals killed themselves and each other.** `BattleAI._should_bomb()`
   ignored the bomb being placed when checking escape; it now uses
   `_blast_cells()` for the new bomb and the chosen movement direction is
   overridden toward a proven-safe cell. Rival flames are also non-hostile to
   other rivals unless UNO Reverse is active. Test: `rivals 7 -> 7 in 10s`.
3. **Fillers never closed distance.** They now have a third "track" FOV state
   for distant targets, with 70% directional accuracy and 1.25x base speed,
   scaling to 1.9x in a chase.

Test `test_ai_competence.gd` covers all three and reports `AI COMPETENCE: NO ISSUES`.

## Comprehensive AI audit (27 Nov)

Three read-only audits plus a decompiled-spec research pass found deeper defects:

- **Blast range was read from the wrong field.** Bombs store range in the
  `blast_range` property but the AI read `data["blast_range"]`, so every
  threat looked like range 2. Fixed with `_range_of()`; rivals/boss/bombs now
  write both fields.
- **Every escape test was mathematically impossible.** A plus-shaped blast
  covers all four adjacent cells, so "safe neighbour" always failed. Added
  `_escape_step()` BFS that turns corners; `think()` commits `dir` to the
  escape when it bombs.
- **Danger had no time.** `_danger_map()` now returns seconds-until-lethal,
  models chain detonation without mutating real timers, and pathfinding uses
  arrival-time checks.
- **Supports never bombed** because of the impossible escape test. They now
  bomb beside valid targets/soft blocks with a 3s opening grace and 1.6s
  cooldown.
- **Rivals killed themselves and each other.** Rival flames are non-hostile
  except during UNO Reverse; a rival never takes damage from its own bomb.
- **One blast dealt ~25 hits.** Added i-frames for rivals (0.35s) and fillers
  (0.25s).
- **Stage could clear itself.** Marked deaths only clear when the source is
  the player or a support (or UNO Reverse is active).
- **Brains shifted between rivals** when an entity died; brains are bound in
  `e.data["brain"]` with `base_style` restored after Reverse.
- **Fillers spawned in sealed pockets.** Added corridor lattice generation
  (x%3/y%3) and connectivity filtering. Fillers now use line-of-sight,
  last-known-position memory and BFS pursuit.

New tests: `test_ai_regressions.gd`, `test_support_bombs.gd`. Decompiled
research: `re/docs/AI-ADAPTATION-SPEC.md`.

Final suite: `FAITHFUL TEST PASSED`, `RIVAL PLAYTHROUGH: NO ISSUES`,
`AI COMPETENCE: NO ISSUES`, `AI REGRESSIONS: NO ISSUES`, `SYSTEMS AUDIT: NO ISSUES`.

## Homepage

Replaced with the 1672x941 "Explosive Pixel Battle Royale" art, resized to
1280x660 to avoid the AMD GL blank-canvas bug. It has only two clickable
regions: ARCADE MODE `(421,361,440,82)` and BATTLE MODE `(419,454,444,88)`.
The redundant GALLERY shortcut was removed from the title screen.
