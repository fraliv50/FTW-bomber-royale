# Fresh read-only bug review — `game_faithful`

Scope: `scripts/FaithfulMain.gd`, `scripts/FaithfulData.gd`, `scripts/GeminiArt.gd`,
`scripts/Renderer.gd`, `scripts/CC0Assets.gd`, `scripts/PowerUpSystem.gd`,
all `scripts/optional/*.gd`, and `Faithful.tscn` (which loads only `FaithfulMain.gd`).

No source files were modified. Nothing was downloaded. All line numbers below refer
to the files as read during this review.

---

## 0. Verdict on the two reported fixes

### 0.1 "No left view" — VERIFIED FIXED (for the `Faithful.tscn` path)

`GeminiArt.gd`:

- `row()` (lines 24–28) maps Up→3, Right→2, Left→1, Down→0.
- `hero_frame()` (lines 50–62) routes all vertical/idle directions straight to
  the sheet's own rows (Down = row 0, Up = row 3).
- Both horizontal directions are routed to `frame()` (lines 31–47).
  `frame()` **hardcodes `src_row = 2`** (line 40) and sets `flip = dir.x > 0`
  (line 34). Therefore:
  - Left (`dir.x < 0`) → sheet row 2, unmirrored.
  - Right (`dir.x > 0`) → sheet row 2, mirrored.
  These are genuine mirror images of a side profile, so all four directions are
  visually distinct (Down row 0, Up row 3, Left row 2, Right row 2+flip).
- `Renderer.draw_hero()` (lines 123–130) only ever calls `hero_frame()`, never
  `frame()` directly, so the hardcoded source row cannot be reached with a
  vertical direction. No wrong-frame mapping through that route.
- No texture leak: `_cache` (line 9) is bounded to ≤ 2 sheets × (4 up/down +
  4 left + 4 right) = 24 cached textures per `GeminiArt` instance, and only one
  instance is created (`FaithfulMain.gd:71`). `get_region()` returns a fresh
  `Image`, so `cell.flip_x()` (line 44) does not mutate the cached source image
  in `_images` (line 10). Repeated frames cannot progressively corrupt the art.
- Sheet selection (`Renderer.gd:125`, `hero_human` if `color.b > 0.8` else
  `hero_knight`) is valid for the palette used (`FaithfulMain.gd:721–727`,
  `LocalMultiplayer.gd:25–30`).

**Residual caveat (not a regression of this fix):** see P2-14 — in battle the
texture is drawn without player-colour modulation, so P1/P4 (human) look
identical and P2/P3 (knight) look identical.

**Latent fragility:** `frame()` hardcoding row 2 is only safe because nobody
outside `hero_frame()` calls it. If it is ever called with a vertical `dir`, it
would silently return a mirrored side view instead of front/back. Consider
deriving `src_row` from `row(dir)` and only special-casing the duplicated side
row.

### 0.2 "Able to cross blocks after a while" — VERIFIED FIXED (for the `Faithful.tscn` path)

- `FaithfulMain.gd:521–524` recomputes `pass_soft` / `pass_bomb` every frame from
  `pass_soft_timer` / `pass_bomb_timer` and clamps both timers to zero.
- `FaithfulMain.gd:1010–1011` (the **only** writer of those timers) sets them to
  `15.0` when a `BRICK` / `BOMB_WALK` power-up is collected.
- `can_enter()` (lines 470–476) reads only `e.data["pass_soft"]` /
  `e.data["pass_bomb"]`, so the expiry propagates immediately to collision.
- `PowerUpSystem.gd:70–75` still emits boolean `pass_soft`/`pass_bomb` in its
  result dictionary and keeps its own 15 s `active` entries, but
  `apply_power_result()` deliberately translates them into the timed fields.
  `PowerUpSystem.is_active()` is never consulted by `FaithfulMain`, so the
  redundant bookkeeping is harmless.

**No remaining permanent path in the Faithful path.** A full grep confirms the
only assignments to `pass_soft`/`pass_bomb` in `FaithfulMain.gd` are lines 471,
475, 523, 524, 649, 1010 and 1011. The old permanent implementation still exists
in `scripts/Main.gd:672–675`, but `Faithful.tscn` loads `FaithfulMain.gd` only, so
it is unreachable from this scene.

**Minor edge cases of the fix (not blockers):**
1. Pickup happens inside `step_move()`/`check_pickup()` *after* lines 521–524
   have already run for that frame, so the flag becomes effective one frame
   later (~16 ms).
2. If the timer expires while the player is standing *on* a `SOFT` cell they
   entered while it was passable, `grid[y][x]` is still `SOFT`. They can walk
   out (collision only tests the destination cell), but they are briefly
   embedded in a block. Optional fix: on expiry, eject the player to the nearest
   `EMPTY` neighbour.
3. Re-collecting the power-up refreshes to a full 15 s (reasonable).

---

## 1. P0 — Critical / game-breaking

### P0-1. Final boss: player cannot be hurt at all
`FaithfulMain.gd:936–937` — `hurt_player()` begins with
`if screen != "playing": return`. The final boss runs with
`screen == "final_boss"` (line 846), so every damage source (contact at 781–783,
thrown-bomb blast via `affect_cell()` at 932–933) is ignored. There is no death,
no game-over and no tension in the final fight.

**Fix:** accept both states:
```gdscript
if screen != "playing" and screen != "final_boss": return
```
and make the death branch (lines 954–962) work for `final_boss` too (it already
sets `screen = "gameover"`).

### P0-2. Final boss is interrupted by the arcade stage timer and rebuilt as a normal section
`FaithfulMain.gd:394–402`: the timer branch is gated on `mode == "arcade"`, and
`mode` is never changed when entering the final boss (line 846). Consequently
`stage_time` keeps ticking during `final_boss`; at zero it calls
`build_section()` (line 402) with `area_index = AREAS.size()-1`, rebuilding an
ordinary 16×13/32×13 section *while `screen` remains `"final_boss"`*.

Effects: the boss disappears, `boss_entity` still points at a dead entity,
`hurt_player()` still refuses to run, `_input()` uses the `final_boss` branch
(no R/M restart), and the player must grind through ordinary sections again to
reach the final boss. This is a genuine soft-lock/dead-end state.

**Fix:** gate the timer on the screen as well:
```gdscript
if mode == "arcade" and screen == "playing":
    stage_time -= delta
    ...
```
and set a dedicated mode/screen combination for the final boss (or set
`mode = "final_boss"` and branch accordingly).

### P0-3. Boss "hostile" blasts and flames never damage anyone
`FaithfulMain.gd:804–825` creates `"blast"` entities with
`data["hostile"] = true` for laser volleys and flame breath. `update_entities()`
(lines 571–573) only decrements `timer` and kills the blast; `check_enemy_contact()`
(lines 775–783) only examines `"enemy"` and `"boss"`. Nowhere in
`FaithfulMain.gd` is `"hostile"` read (grep confirms only lines 815 and 821
write it). Therefore laser rows and flame columns are purely cosmetic — the
boss is trivially unfair in the player's favour.

`BossSystem` also never emits a `"shot"` event for `FLAME_BREATH` (it sets
`_total_shots = 0` at `BossSystem.gd:205–207`), and `"attack"` events are only
turned into a message at `FaithfulMain.gd:790–791`. So the flame case at
`spawn_fair_boss_attack()` lines 816–821 is dead code as well.

**Fix:** mirror the working implementation in `scripts/Main.gd:419–424`:
```gdscript
for e in entities:
    if e.alive and e.kind == "blast" and e.data.get("hostile", false):
        for pe in entities:
            if pe.alive and pe.kind == "player" and pe.gx == e.gx and pe.gy == e.gy:
                hurt_player(pe)
                break
```
(Use `px/py` proximity as in `check_enemy_contact()` if mid-cell hits should
count.) For flame breath, either emit one `"shot"` event in `BossSystem._begin_attack()`
or add an explicit `FLAME_BREATH` case in `update_boss()` that calls
`spawn_fair_boss_attack(BossSystem.Attack.FLAME_BREATH)`.

### P0-4. Boss HP bar is permanently 100 % and boss stats are ignored
- `spawn_boss()` (`FaithfulMain.gd:320–330`) writes
  `boss_entity.data["hp"]`/`["max_hp"]` from `FaithfulData.BOSSES`, but nothing
  ever decrements them (grep of `data["hp"]` shows only enemy-at line 902 and
  splitter-at line 908).
- Actual damage goes to `boss_system.damage(1)` at line 911, which decrements
  `BossSystem.hp` (`BossSystem.gd:115`).
- `boss_hp_ratio()` (lines 730–733) and the two HUD draws (lines 664, 694) read
  the stale entity fields. The "BOSS xx%" readout never changes before the boss
  vanishes.

Also, `FaithfulData.BOSSES` defines per-boss `hp` (8/10/12/12/14/18) and
`phases` (2/3/2/3/3/3), but `boss_system.start(1)` (line 330) always starts
phase 1 and uses a fixed 12+18+26 = **56 hits** to defeat (BossSystem
`PHASE_HP` line 27). Every boss is identical and much longer than its data says.

**Fix:** use `boss_system.hp_ratio()` for the bar (as `Main.gd:985` does), or
sync `boss_entity.data["hp"] = boss_system.hp` and
`["max_hp"] = boss_system.max_hp` after each `damage()`. Pass the spec's phases
into `start()` and scale/initialise the phase table from the spec HP so the six
bosses differ.

### P0-5. Bosses can be skipped entirely; boss defeat can corrupt the freshly rebuilt level
Two independent completion paths call `advance_stage()`:
- Crystal fragment pickup → `pending_advance = true` (`FaithfulMain.gd:988`),
  consumed at lines 380–383.
- Boss `"defeated"` event → `advance_stage()` **immediately**
  (`FaithfulMain.gd:794–801`).

Because boss sections also contain a crystal/fragment (`build_section()` lines
283–287 and 314–316), a player can ignore the boss, break the crystal, grab the
fragment and advance — no boss fight required. Conversely, defeating the boss
skips the crystal/coin rush.

Worse, the immediate call happens *inside* `update_entities()`'s
`for e in entities.duplicate()` loop (line 557). `advance_stage()` →
`build_section()` (lines 832/836/841) replaces `entities` and `grid`, but the
loop keeps iterating the **old snapshot** until line 584. A stale bomb in that
snapshot can `detonate()` (lines 569–570) against the **new** grid and append
blasts to the **new** entity list, instantly damaging the freshly spawned player.

**Fix:** replace line 801 with `pending_advance = true` so the rebuild happens
safely at the top of the next frame, and decide explicitly whether bosses are
mandatory (e.g. do not spawn a crystal in the final section of a stage, or
require `boss_system.is_defeated()` before the fragment can trigger advancement).

---

## 2. P1 — High impact during a 10-minute session

### P1-1. Bomb input is discarded while moving
`FaithfulMain.gd:537–553`: the bomb-placement block is nested under
`if e.state == "idle":`. While a direction is held, `step_move()` immediately
re-enters `"moving"` at lines 507–508, so the state is almost never idle and
pressing BOMB does nothing. `want_bomb` is then cleared unconditionally at line
431. In Bomberman, placing a bomb while walking is essential.

**Fix:** latch the request until it can be serviced:
```gdscript
if bomb_input:
    want_bomb = true                      # do not clear until placed
...
if want_bomb and disease.can_place_bombs():
    ... place at e.gx, e.gy ...
    want_bomb = false
```
(or simply move the placement block out of the `idle` guard and allow placement
mid-cell at `e.gx/e.gy`). Apply the same latching to `LocalMultiplayer` input —
`LocalMultiplayer.gd:83` already OR-latches `bomb`, which is the correct model.

### P1-2. Explosions only hurt at the instant of detonation
`detonate()` calls `affect_cell()` once per cell at creation time
(`FaithfulMain.gd:889–894`). Blast entities then live 0.42 s (line 891) but
`update_entities()` lines 571–573 only expire them. Walking into a still-burning
flame — or an enemy walking into it — is completely safe. This makes bombing
feel broken because the visual persists after the hitbox is gone.

**Fix:** perform the damage test every frame for active blasts (same helper as
P0-3), with per-entity invincibility in `hurt_player()` preventing repeat hits.

### P1-3. All mount speed effects are cancelled; dash can create negative speed
`FaithfulMain.gd:533–535`:
```gdscript
mount_mult = float(mount_system.modifiers().get("speed", 1.0))
e.speed = move_speed * disease.speed_multiplier() * ... * mount_mult
```
`MountSystem.modifiers()` (`MountSystem.gd:281–294`) has **no `"speed"` key** —
it exposes `"speed_multiplier"`. So `mount_mult` is always `1.0`, and line 535
overwrites the in-place bonuses that `MountSystem.attach()` (lines 100–104)
and `ability()` (lines 191–193) added to `e.speed`.

Consequences:
- Green Dash passive (+15 %) never applies.
- Dash ability shows "DASH!" (`FaithfulMain.gd:1026`) but does not speed the
  player up; the `dash_speed` field set there is never read.
- When `_end_dash()` runs (`MountSystem.gd:316–320`) it subtracts `_dash_bonus`
  from the already-overwritten base speed, momentarily making `e.speed`
  negative (line 535 repairs it next frame, so no visible backwards motion, but
  the bookkeeping is wrong).

**Fix:** either let `MountSystem` own speed entirely (stop assigning `e.speed`
when mounted and instead recompute only the disease/power-up base while
preserving the mount's delta), or change `MountSystem` to publish explicit
multipliers and apply them without mutating `e.speed`. Minimum change: track the
base speed last written and preserve the delta:
```gdscript
var base := move_speed * disease.speed_multiplier() * float(e.data.get("speed_bonus", 1.0))
if e == player and mount_system.is_mounted():
    var prev := float(e.data.get("_prev_base", base))
    e.speed += base - prev
    e.data["_prev_base"] = base
else:
    e.speed = base
```

### P1-4. Purple Jump teleport does not cancel the in-flight move → snap-back
`FaithfulMain.gd:1032–1036` sets `player.gx/gy/px/py` directly but leaves
`player.state == "moving"` and `data["target"]`/`data["from"]`/`move_t` intact.
The next `step_move()` (lines 486–514) resumes interpolating toward the old
target and can overwrite the teleported position, snapping the player back or
into a wall. `INTEGRATION.md:409–413` explicitly warns about this for location
swaps.

**Fix:** in the `"jump"` case, set `state = "idle"`, `data["target"] = null`,
`data["move_t"] = 0.0` before/after assigning the new cell.

### P1-5. Battle round timer expires with no effect
`FaithfulMain.gd:403–406`:
```gdscript
round_time -= delta
if round_time <= 0.0 and net.is_match_over():
    screen = "gameover"
```
`is_match_over()` can only become true when someone dies, and that path already
sets `screen = "gameover"` at line 951. If time runs out while two or more
players are alive, nothing happens: `round_time` goes permanently negative, the
HUD shows `TIME 000` forever, and the match never ends.

**Fix:** on timeout, resolve a winner by alive count (or force a draw if tied),
then set `screen = "gameover"` and show the result.

### P1-6. Touch controls are inert in battle mode
`setup_touch_controls()` (`FaithfulMain.gd:86–102`) writes `touch_move`,
`want_bomb`, `want_mount_action`. In `_process()` lines 421–431 the battle branch
feeds each net player from `net.get_input(i)` / `net.consume_bomb(i)` and ignores
those globals entirely. So on a phone/tablet, battle mode is unplayable without
external keyboards/gamepads. Also, `mount_input` is hard-coded `false` at line
426, so ACT never works in battle even with a keyboard.

**Fix:** inject the touch state into slot 0 before the loop:
```gdscript
net.set_input(0, touch_move, touch_move != Vector2i.ZERO and want_bomb)
```
and pass `want_mount_action` for slot 0. (Keep `read_held_direction()` out of
the battle path; `LocalMultiplayer.poll_inputs()` already reads P1's keyboard.)

### P1-7. Mounts are broken for battle players other than P1
`FaithfulMain.gd:528–531` calls `mount_system.update()` only when
`e == player`, and `player` is always `entities[0]` (line 364). But
`check_pickup()` at lines 981–985 attaches an egg to *whichever* player
collected it. Since `MountSystem.attach()` calls `detach()` first
(`MountSystem.gd:86`), P2/P3/P4 picking up an egg silently removes P1's mount,
and their own mount never ticks or fires. `apply_mount_actions()`
(`FaithfulMain.gd:1022–1043`) also always mutates global `player`.

**Fix:** give each player entity its own `MountSystem` instance (store it in
`e.data["mount_system"]`, which `attach()` already does at line 107), update it
per entity, and apply actions to the owning entity instead of global `player`.

### P1-8. Five power-ups are dead or wrong
- `FaithfulMain.gd:1008–1009` sets `kick`, `remote`, `line_bomb` flags, but
  nothing reads them (grep confirms). KICK, DETONATOR and TRIBOMB are duds.
- `PowerUpSystem.gd:79–80` returns only `{"mount": true}` for `EGG`, and
  `apply_power_result()` has no `"mount"` handling. Meanwhile
  `spawn_powerup()` (`FaithfulMain.gd:1016–1019`) picks a random variant from
  **all 14**, so a soft block can yield an "Egg" power-up that does nothing
  but add 100 score. Real mounts come from the separate `"egg"` entity
  (lines 289–293, 981–985).
- `FaithfulMain.gd:1003` makes SKATE/SANDAL's `speed_bonus` **permanent**, even
  though `PowerUpSystem.gd:53–55` defines them as 15 s effects and its `active`
  entry expires. No code removes `speed_bonus`.
- `DiseaseSystem.blast_range_override()` (`DiseaseSystem.gd:131–132`) is never
  used; bomb range is set at `FaithfulMain.gd:551` directly from
  `e.data["blast_range"]`, so MINIMUM_FIRE has no effect.
- `DiseaseSystem.consume_location_swap()` (`DiseaseSystem.gd:171–176`) is never
  called, so LOCATION_SWAP has no effect. `Main.gd:402–418` contains a working
  implementation that can be ported (remember to cancel in-flight moves).

**Fix:** implement the missing effects, exclude `Type.EGG` from
`spawn_powerup()`'s random range, and decrement/expire `speed_bonus` when
`powerups.active[SKATE/SANDAL]` lapses.

---

## 3. P2 — Medium / noticeable bugs

### P2-1. Battle stage modifiers are unimplemented and stage/player count cannot be changed
`build_battle()` (`FaithfulMain.gd:333–368`) reads only `st["size"]` from
`FaithfulData.BATTLE_STAGES`; `mod` (`trapdoor`, `conveyor`, `arrow`, `noblocks`,
`maxfire`, `maze`) is ignored, so 9 of 10 stages play identically. `status_data`
(line 64) is a fixed literal `{wins:1, stage:0, players:4}` and no input path
(line 151–199, 86–102) ever changes it; the arena screen (lines 604–608) only
displays it. Add up/down keys or touch buttons to edit stage/players/wins in
`"arena"` and branch `build_battle()` on `st["mod"]`.

### P2-2. Enemy AI archetypes are largely unimplemented (`update_enemy()`, lines 737–770)
- `ai == "phase"` (ghost/submarine/fish in `FaithfulData.gd:64,67,68`) is never
  tested. Those enemies use normal `can_enter()` blocking and do not fly or
  phase. Their documented brief invulnerability/submerged safety is absent, so
  they die like any other enemy.
- `ai == "turret"` causes an unconditional early return at line 739, so
  `fire_turret` never moves, never shoots and never even ticks its timer — a
  free target.
- `armored` works (hp 2), `hop_robot` hop only checks the landing cell, not the
  intervening cell (acceptable) and can land on the crystal cell.
- `red_imp`'s documented "lured by bombs" behaviour is not implemented; it is
  just a chaser with a 0.6 probability.

**Fix:** add explicit `"phase"`/`"turret"` branches; give turrets a firing timer
that spawns a hostile projectile; make phase enemies use a variant of
`can_enter()` that ignores `SOFT`/`SOLID` while phased.

### P2-3. Kicked bombs move one cell per frame
`FaithfulMain.gd:562–568`: each time `kick_left > 0`, the bomb's `gx/gy` advances
immediately. At 60 fps a 3-cell kick (line 1039) completes in ~50 ms — it
teleports instead of sliding. `is_walkable()` only checks the grid, so the bomb
can also slide through players/enemies/other bombs.

**Fix:** add a per-bomb cooldown (e.g. `data["kick_cd"]`), decrement it by
`delta`, and move one cell only when it reaches zero (≈0.08–0.12 s per cell).
Use `can_enter()` rather than `is_walkable()` so occupied cells stop the kick.

### P2-4. Splitter children spawn without bounds/grid validation
`FaithfulMain.gd:905–909`: four children are appended at `c + d` with no check
for `SOLID`, out-of-range coordinates, or occupancy. They can spawn inside
pillars or on top of the player/bombs.

**Fix:** only append when `is_walkable()` (and `entity_at_any()` is null).

### P2-5. Screen shake leaves the whole node offset forever on menu screens
`FaithfulMain.gd:409` sets `position` every frame while playing, but the
early-return at lines 373–376 skips that line for `paused`/`gameover`/`victory`.
The node therefore keeps the last random ±5 px offset for the rest of the menu
state (including the "GAME OVER"/"VICTORY" text).

**Fix:** reset `position = Vector2.ZERO` when entering a non-playing screen, or
apply shake to a dedicated child/board transform rather than the root node.

### P2-6. Battle players are visually indistinguishable
`Renderer.draw_hero()` lines 124–130 returns immediately after drawing the
Gemini texture, so the `color` argument (slot colour) is never applied. With the
two available sheets and `color.b > 0.8` selection, P1 and P4 render as the same
`hero_human`, P2 and P3 as the same `hero_knight`.

**Fix:** draw the texture with `draw_texture_rect(tx, rect, false, color)` (or
overlay a coloured outline/badge) so the HUD card colour matches the avatar.

### P2-7. Power-up icons do not match their effects
`Renderer.gd:293–295` maps variants to `["bomb","flame","superflame","speedup",
"shoe","detonator","multibomb","random","disease","spring","glove","throw",
"bomb","flame"]`, while `PowerUpSystem.gd:7–27` defines
BOMB,FLAME,VEST,SKATE,KICK,DETONATOR,TRIBOMB,ONEUP,HEART,BRICK,BOMB_WALK,CLOCK,
SANDAL,EGG. From VEST (2) onward almost every icon is semantically wrong
(e.g. HEART shows a disease icon, CLOCK shows a throwing glove, EGG shows a
flame). `cc0.items` (`CC0Assets.gd:29–39`) has no vest/1up/heart/brick keys, so
add suitable CC0 textures or draw distinct procedural badges per `Type`.

### P2-8. Dead state / unfinished wiring
- `pending_rebuild` (`FaithfulMain.gd:24, 222, 384–387`) is **never set to true**;
  the deferred-rebuild path is unreachable, while `hurt_player()` line 959 and
  the timeout at line 402 rebuild directly (see P0-5 for the consequences).
- `crystal_broken` (lines 39, 213, 256, 921) is written but never read.
- `high_score` (lines 20, 797, 957) is updated but never displayed.
- `anim_player`, `anim_blast`, `anim_bomb` (lines 75–80, 413) are created and
  ticked but never drawn.
- `MountSystem.modifiers()["ignore_bombs"]` / movement-during-jump
  (`MountSystem.gd:290`) is not consulted in `can_enter()`.
- `FaithfulData.DISEASES` (line 81) is unused; `BOSSES[*].attacks/phases/hp`
  are stored on the boss entity but unused (see P0-4).
- `BossSystem` has no `stop()/reset()`; `reset_session()` (lines 201–226) does
  not clear boss state. Mostly harmless because `start()` resets on the next
  boss, but stale `"shot"` events could be consumed by a later boss.

### P2-9. `apply_power_result()` side effects leak across modes
`FaithfulMain.gd:993–1013` unconditionally does `score += 100` (line 1013),
`lives += ...` (line 1007) and `enemy_freeze = ...` (line 1012) even when the
collector `e` is a battle player. In battle there are no lives/enemies, so a
ONEUP gives an invisible global score/life change and CLOCK writes an unused
global. Gate these on `mode == "arcade"` and on collecting entity ownership.

---

## 4. P3 — Minor / polish

- **P3-1.** Touch D-pad buttons overwrite each other (`FaithfulMain.gd:93–100,
  127–129`): pressing RIGHT then UP while RIGHT is still held and releasing UP
  clears movement even though RIGHT remains down. Track a pressed-button set and
  derive the dominant direction.
- **P3-2.** All nine touch buttons are created unconditionally and never hidden
  (`setup_touch_controls()`, lines 86–102). On desktop they sit at 55 % alpha
  over menus/gameplay and intercept clicks. Hide the menu buttons outside menu
  screens and the D-pad/bomb/act outside `playing`/`final_boss`.
- **P3-3.** `_input()` (`FaithfulMain.gd:151–199`) only accepts `InputEventKey`
  with `pressed == true`. Gamepad buttons work only through
  `LocalMultiplayer.poll_inputs()` in battle; arcade has no gamepad support.
- **P3-4.** `check_enemy_contact()` (lines 781–783) compares grid cells **or**
  pixel proximity (`< 0.6`). With a shield (HEART power-up), `hurt_player()`
  lines 940–941 consume the shield and return without invincibility, letting the
  player remain overlapped with an enemy for an extra frame.
- **P3-5.** `can_enter()` (lines 467–477) never checks other players or enemies,
  so battle players freely overlap each other and (when invincible) enemies.
  If Bomberman-style body blocking is desired, add checks for other living
  `"player"` entities.
- **P3-6.** `restart_section()` (lines 243–245) rebuilds the section without
  resetting score, lives, `pending_advance` or `message_timer`; pressing R right
  after taking the fragment can produce a confusing stage advance next frame.
- **P3-7.** `spawn_boss()` lines 322–323 force `grid[by][bx] = EMPTY` on an
  even/even pillar cell; this can alter the corridor topology of the arena in a
  way not accounted for by soft-block placement.
- **P3-8.** `check_pickup()`'s `"coin"` (lines 989–990) has no `break`, so if
  multiple coins share a cell (they should not, but splitter/enemy cleanup can
  create overlaps) they are all collected in one frame. Harmless.
- **P3-9.** `AudioStub._process()` (`AudioStub.gd:24–46`) allocates a new
  `PackedVector2Array` every frame and pushes a full buffer even with zero
  voices. Minor GC churn over a 10-minute session; skip the loop when
  `_voices.is_empty()`.

---

## 5. Direct answers to the specific questions

| Question | Answer |
|---|---|
| Can soft blocks still become passable permanently? | **No** in the Faithful path — only the timed 15 s timers exist (lines 521–524, 1010–1011). The legacy `Main.gd:672–675` is unreachable from `Faithful.tscn`. |
| Can the player pass through enemies/bombs incorrectly? | Bombs: correctly blocked except the bomb they are standing on (lines 474–476). Enemies: no collision test, so contact is handled by `check_enemy_contact()`; while invincible/shielded the player passes through (expected-ish). Other players overlap freely in battle. Live explosions do **not** block or damage after the detonation frame (P1-2). |
| Does the boss remain fair? | **No — the reverse.** Hostile blasts/flames deal no damage (P0-3), the final boss cannot damage the player at all (P0-1), flame breath never fires, the HP bar is frozen (P0-4), and bosses can be skipped (P0-5). The final boss is also interrupted by the stage timer (P0-2). |
| Does arcade progression work end-to-end? | Structurally yes (area→stage→section→final boss, lines 828–847), but with P0-2, P0-4 and P0-5 it is broken in practice: bosses are optional, the final boss is interrupted, and six distinct bosses are actually one 56-HP boss. |
| Infinite loops / unreachable states? | No infinite loops (`step_move` has `guard < 8`, line 492). Unreachable states/effects: `pending_rebuild` (P2-8), flame breath, `phase`/`turret` AI, 9/10 battle modifiers, KICK/DETONATOR/TRIBOMB/MINIMUM_FIRE/LOCATION_SWAP/EGG-via-soft-block, mount speed, battle timeout end. |
| Four directions visually distinct? | **Yes** with the current GeminiArt (Down row 0, Up row 3, Left row 2, Right row 2 mirrored). No texture leak; bounded cache; no wrong frame mapping through `hero_frame()`. Battle colour distinction is still missing (P2-6). |

---

## 6. Recommended fix order

1. P0-1 + P0-2 (final boss state/damage) — smallest edits, biggest correctness win.
2. P0-3 + P0-4 (boss attacks actually hurt; HP bar/stat wiring).
3. P0-5 (defer boss advance; make bosses mandatory).
4. P1-1 + P1-2 (bomb input latch, persistent blast hitboxes) — biggest "feel" improvement.
5. P1-3..P1-8 (mount speed, jump cancellation, battle timeout/touch/mounts, power-ups).
6. P2-1..P2-9, then P3 polish.
