# AI audit — comprehensive pass (27 Nov 2026)

Three independent audits (BattleAI brain, support AI, rival/filler AI) plus a
decompiled-game research pass. All findings below are fixed and covered by new
regression tests.

## Root causes found

1. **Wrong range source.** Bombs were created with `b.blast_range` set from the
   actor, but `BattleAI._danger_map()` read `e.data.get("blast_range", 2)`.
   Since spawned bombs never stored that key, every bomb looked like range 2 to
   the AI even when the real blast was 3–15. Rivals also had `rival_range` in
   `blast_range` only, so their configured range was ignored.
2. **No fuse awareness.** Danger was a boolean set; a bomb with 0.02s left
   looked identical to one with 2s left, and chain reactions were invisible.
3. **Impossible escape test.** Both `_should_bomb()` and the support/rival
   escape helpers looked for a "safe adjacent cell". A plus-shaped blast covers
   all four adjacent cells of its origin, so the predicate was false
   unconditionally — supports never bombed at all, and rivals that did bomb
   had no valid flight plan.
4. **`dir` decoupled from bomb.** `think()` chose a travel direction toward the
   goal, then independently decided to bomb. The AI walked down its own blast
   line after placing the bomb.
5. **Brain binding by array index.** `rival_brains[i]` was matched against the
   i-th rival in a compacting entity array. After any rival died, survivors
   inherited the wrong brain permanently.
6. **Style not restored after UNO Reverse.** Reverse forced AGGRESSIVE forever.
7. **Per-frame multi-hit.** Blasts applied damage every frame for 0.42s, so
   hp 3 rivals and hp 15 final bosses died almost instantly.
8. **Stage auto-cleared.** Any marked death — self-kill, rival infighting or a
   chain reaction — called `complete_stage()` and granted a free life.
9. **Fillers had no real perception.** FOV was Manhattan distance only; no
   line-of-sight, no memory, no pathfinding, and the tuned accuracy was
   overwritten by a second constant. Soft-block pockets could seal spawns.
10. **Support spawn bombing.** No grace period; a support next to a block could
    bomb on the first frame.

## Fixes applied

- `_range_of(e)` uses the entity property with `data` as override. Rivals, the
  final boss and all bombs now store `data["blast_range"]` too.
- `_danger_map()` returns `{cell: seconds_until_lethal}`, keeps `has()` working
  for older callers, and propagates chain-detonation times **without mutating
  real bomb timers** (that mutation briefly caused premature detonations).
- `_escape_step()` performs a real BFS around the plus-shaped blast of a new
  bomb, returns the first safe step, and respects bomb arrival time.
- `think()` is now atomic: when it bombs, `dir` is the verified escape step.
  Callers also cancel any in-flight move before fleeing.
- `update_rivals()` binds brains through `e.data["brain"]`, restores
  `base_style` after UNO Reverse, prioritises the player over distant recruits,
  and refuses to place a bomb when no escape exists.
- `damage_rival()` takes a damage source, applies 0.35s i-frames, and only
  clears the stage for player/support kills (or during UNO Reverse).
- Fillers use Bresenham line-of-sight, last-known-position memory (3s),
  time-aware BFS pursuit toward the current target, and danger-aware movement.
- World generation keeps an `x%3 / y%3` corridor lattice and spawns only from
  cells connected to the player, eliminating sealed pockets.
- Supports have a 3s stage grace period, 1.2s bomb cooldown, role-based targets
  within 2 cells, and always steer along their verified escape route.

## Teleport glitch (fixed)

Rivals were jumping across the board because `_step_toward()` returned the
target-minus-start vector instead of the first step whenever the path was
shorter than expected. The path-reconstruction loop stopped too early. Fixed
so it always returns a unit vector, and no teleport remains (0/300 frames).

## Decompiled-game references

`re/docs/AI-ADAPTATION-SPEC.md` documents the original anchor-based replanning
(`FUN_000087F6`), 4-neighbour scored sort (`FUN_0000890C`), the deterministic
bomb rule (`fire_range >= distance && bombs_out < budget`), virtual input bytes
`$A932/$A933`, and the 9 CPU handlers at `0x22B4`. The ranked adaptation table
there was used for the fuse-aware threat map, committed escape and anchor-like
goal caching.

## Tests

```
test_faithful.gd       FAITHFUL TEST PASSED
test_rival_playthrough RIVAL RUN: stages=5 supports=4 final=victory
test_roster.gd         ROSTER: 153 sheets
test_systems_audit     SYSTEMS AUDIT: NO ISSUES
test_ai_competence     AI COMPETENCE: NO ISSUES
                       supports_moved=3/3 early_support_bombs=0
                       self_kills=0 rivals=7/7
test_support_bombs     SUPPORT BOMBS: total=8 by_role=[2,3,0,3]
test_ai_regressions    AI REGRESSIONS: NO ISSUES
```

`SCAVENGER` supports intentionally never bomb; they gather resources.
