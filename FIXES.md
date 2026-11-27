# Comprehensive audit — fixes applied

Full audit: `AUDIT.md`. All P0/P1 and most P2 issues fixed.

## Your two reported issues — root causes fixed

**Movement stutter:** `step_move()` used `lerp(px, target, delta * speed)`, an
exponential ease-out. At 60 fps the character covered only ~⅓ of the intended
speed and decelerated into every cell centre. Replaced with constant-speed,
time-based interpolation with **carry-over across cell boundaries** — leftover
`delta` after crossing one cell is spent on the next, so there is no pause.
Measured: ~6 cells/s (was ~2.3). Enemies use the same fix.

**Power-ups:** four causes fixed:
1. Icon/effect mapping was swapped (flame icon gave +bomb). Added a single
   `PowerUpSystem` with all 14 documented types, used by spawn/effect/render.
2. Battle players read per-entity stats while effects changed globals — effects
   now apply to the **collecting entity** via `apply_power_result()`.
3. No feedback — pickup SFX, floating name message, HUD shows active effects
   and invincibility timer.
4. Pickup logic relied on a fall-through after the state-machine early return —
   now runs explicitly on cell arrival plus an idle fallback.

## Other major fixes
- **Touch controls were dead code** (`setup_touch_controls()` sat after a
  `return` in `anim_scale()`). Now called from `_ready()`.
- **Battle mode had no input** (`auto_poll` never enabled) — enabled + gamepads.
- **Battle hits didn't kill** — entities now marked dead.
- **Bomb ownership** — per-player bomb counts, can walk back onto own bomb.
- **Mount system** — ticks every frame, dash/jump/kick/charm handled, validated
  jump landings, integer kick distance.
- **Array mutation** — iteration uses snapshots; level rebuild deferred.
- **Boss attacks** — laser row, flame column, real bomb throws (were identical
  harmless blasts).
- **Death/disease animations**, level-swap move cancellation, AnimPlayer flag,
  explosion SFX, fuse-based danger visual, title-screen key handling.

## Tests
- `test_smoke.gd` — bomb, 12 blast cells (chain works), cleanup: PASS
- `test_movement.gd` — held input polled and player advances: PASS
- `test_speed.gd` — ~6 cells/s constant speed: PASS
