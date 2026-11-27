# Faithful Fork — Exhaustive Bug Audit

**Scope (read-only):** `scripts/FaithfulMain.gd` (all 870 lines), `scripts/FaithfulData.gd`,
every copied script in `scripts/` (`Entity.gd`, `PowerUpSystem.gd`, `AnimPlayer.gd`,
`CC0Assets.gd`, `Renderer.gd`, `GameArt.gd`, `SpriteSheetLoader.gd`, `Main.gd`),
all `scripts/optional/*.gd` (`MountSystem`, `DiseaseSystem`, `BossSystem`,
`LocalMultiplayer`, `AudioStub`), `Faithful.tscn`, `project.godot`, `test_faithful.gd`
and the sibling tests/docs. **No source files were modified.**

**Verification:** `test_faithful.gd` passes under Godot 4.7.2 headless, but it *masks* the
most important failures (see §4). Additional throwaway probe scripts (kept outside the
project, in the approved temp dir) confirmed: crystal pickup rebuilds the same
section; boss entity HP stays 8 while `BossSystem.hp` is 11; battle restart leaves
`net` slots pointing at entities that are no longer in `entities`; mount dash speed
28.98 → 12.6 on the next frame; disease events accumulate (6 after ~5 s); Egg power-up
does nothing. A 1-object ObjectDB leak warning is printed at exit.

**Severity key:** **P0** = game-breaking / feature completely dead / mode unusable.
**P1** = major gameplay or cross-mode corruption. **P2** = visible/logic bug with a
workaround. **P3** = polish / robustness / dead code.

---

## 0. Executive answer to the two user reports

1. **"Still quite a lot of glitches remain."** Confirmed — at least 34 concrete defects,
   8 of them P0. The single biggest structural cause is that the arcade state machine
   cannot advance: breaking the crystal rebuilds the *same* section, and boss spawning
   is gated on the wrong index, so `advance_stage()` is never called in normal play.
   On top of that, state is shared globally between modes, so switching modes carries
   diseases, power-ups, lives and stale multiplayer slots across.

2. **"In arcade mode it still looks like battle mode."** Confirmed and explained in
   detail in §2. Both modes render the same 16×13 grid with the same tile art, the same
   hero renderer and the *identical* HUD string (only the area-name token changes).
   Because progression is broken, arcade never reaches the WIDE/TALL maps declared in
   `FaithfulData`, never reaches an area boss, and never shows a stage/objective HUD.
   Battle's only real visual distinction is four coloured heroes; its 10 "arena mods"
   are data-only and never implemented.

---

## 1. Logic bugs by severity

### P0 — blockers

**F1 (P0). Crystal clear does not advance the stage — arcade is a 16×13 treadmill.**
`FaithfulMain.gd:815-817`: collecting the fragment does `level += 1` and
`pending_rebuild = true`. `_process()` at `:311-314` consumes that flag by calling
**`build_section()`** with unchanged `area_index / stage_index / section_index`.
`advance_stage()` (`:691`) is never called from this path. Result: the same
`FaithfulData.section_size(0,0,0) == SMALL (16×13)` map is replayed forever; the
crystal respawns and can be farmed for +500 score and +1 level indefinitely.
`level` is never read by `build_section()` (enemy count uses `stage_index + area_index`
at `:231`), so even the difficulty does not change.
*Fix:* on fragment pickup call `advance_stage()` (or set a `pending_stage_advance`
flag handled in `_process`); keep `pending_rebuild` only for genuine "retry this
section" cases. Increment/decrement `level` from the real stage counter.

**F2 (P0). Boss gating uses the wrong count — bosses are unreachable naturally.**
`FaithfulMain.gd:249`: `if section_index == FaithfulData.stage_count(area_index) - 1`.
`FaithfulData.stage_count()` (`:86-87`) returns the number of **stages** in an area
(always 3), not the number of **sections** in the current stage (2–3). A stage-0
section-0 map therefore never spawns a boss. `advance_stage()` repeats the same
confusion at `:692-694` (`count = stage_count(area_index)` instead of
`area(area_index)["sections"][stage_index].size()`). `test_faithful.gd:22` forces
`section_index = 2`, which is why the test passes while real play cannot reach a boss.
*Fix:* add `FaithfulData.section_count(area_index, stage_index)` returning
`area(area_index)["sections"][stage_index].size()` — the number of sections in the
current stage — and use it in both places. `section_size()` already modulo-wraps this
value correctly at `FaithfulData.gd:92`.

**F3 (P0). Final boss / victory flow is an infinite loop.**
`FaithfulMain.gd:699-707`: after area 4, `area_index` becomes 5. The guard
`area_index < FaithfulData.AREAS.size()` fails, so it spawns `bagura` *on the current
map* without entering a dedicated arena. On bagura's defeat, `advance_stage()` runs
again: `section_index` increments, `count = stage_count(5)` resolves via
`area(5 % 5) == area(0)` (`FaithfulData.gd:83-84`) to 3, so it calls
`build_section()` with `area(5)` — i.e. area 1 again — and the final boss is
abandoned. `area_index` keeps growing; every later wrap re-spawns bagura.
`screen = "victory"` at `:707` is effectively unreachable. Also `lives += 1` at
`:701` is skipped for the last cleared area.
*Fix:* introduce explicit `screen == "final_boss"` state with a dedicated arena and
`boss_system.start(3)`; on its `defeated` event set `screen = "victory"`, update
`high_score`, and stop all further `advance_stage()` processing.

**F4 (P0). Battle restart desynchronises `net` slots from the visible entities.**
`build_battle():269` calls `net.reset()` but never clears `slots`. On a second battle,
the four `net.add_player()` calls at `:288-294` hit the `slots.size() >= MAX_PLAYERS`
guard in `LocalMultiplayer.gd:41-42` and return `-1`, so no slot is added. The four
*new* player entities are appended to `entities` and drawn, but `net.slots[0..3]`
still reference the *old* entities. `_process():338-339` then feeds input to invisible
ghosts; the visible heroes never move. Probe: `slot0 == entities[0]` is `true` on the
first battle and `false` on the second. `assign_gamepads()` (`:70`) is likewise only
called once, before any slots exist, so pads are never attached.
*Fix:* in `build_battle()` do `net.slots.clear()` (or add a `LocalMultiplayer.clear()`
method / create a fresh instance) before `add_player()`; call `net.assign_gamepads()`
after adding; reset `_winner/_match_over` there too.

**F5 (P0). Global invincibility never decays; respawn immunity is lost.**
`invincible` is declared at `:36`, zeroed at `:191`, set at `:835`, read at `:578`
and `:771` — but **never decremented anywhere** (contrast `Main.gd:425`:
`invincible = maxf(0.0, invincible - delta)`). A Vest pickup therefore grants
permanent global immunity until the next `build_section()`. Conversely, ordinary
damage sets only `e.data["invincible"] = 1.5` on the *old* player at `:774` and then
immediately calls `build_section()` at `:791`, which creates a brand-new player with
no i-frames, so the player can be hit again at spawn.
*Fix:* decrement `invincible` in `_process()` next to `enemy_freeze` (`:319`); after
`build_section()` in `hurt_player()`, set both `invincible` and the new
`player.data["invincible"]` to the 1.5 s grace period.

**F6 (P0). Mount speed effects are overwritten every frame; dash action is dropped.**
`update_player():437` unconditionally assigns
`e.speed = move_speed * disease.speed_multiplier() * speed_bonus`, then `:439-442`
calls `mount_system.update()`, which adds `_speed_applied` (attach, `MountSystem.gd:101-104`)
and `_dash_bonus` (ability, `:191-193`) to `e.speed`. The next frame overwrites them
*before* `step_move()`, so Green Dash passive speed and the dash burst never affect
movement. Probe: 8.05 → 28.98 after dash → 12.6 next frame (base 7 × leaked disease 1.8).
Worse, `detach()` (`MountSystem.gd:110-119`) subtracts bonuses that are no longer in
`speed`, corrupting the speed value. `apply_mount_actions():849-867` has no `"dash"`
branch at all, so the published dash action is discarded.
*Fix:* do not mutate `e.speed` inside `MountSystem`; treat its `modifiers()` as a
multiplier applied in `update_player()` (`e.speed = move_speed * disease… * speed_bonus
* mount_multiplier`) and remove the in-place add/subtract from `attach/ability/detach`.
At minimum, add a `"dash"` case and re-apply the bonus after the line-437 assignment.

**F7 (P0). Mode switching leaks state in both directions.**
`start_arcade():166-170` resets only `area/stage/section`, `lives`, `score`, `level`.
`start_battle():173-176` resets only `score`. Neither clears `disease._timers`,
`powerups.active`, `max_bombs`, `blast_range`, `move_speed`, `invincible`,
`enemy_freeze`, `coin_timer`, `crystal_broken`, `boss_entity`, `boss_system` state or
`net` slots. Additionally `KEY_M` mid-game (`:156-160`) flips `mode` and jumps menus
without any cleanup. Probe: after a battle with SUPER_SPEED, the next arcade player's
speed is 12.6 instead of 7.0, and reversed controls apply because
`read_held_direction():355` reads the still-active global disease.
*Fix:* add a single `reset_session(mode)` called by both `start_*` and by the `M`
handler; reset every field listed above, call `disease.clear()`, `powerups.active.clear()`,
`mount_system.detach()`, `boss_system` reset, `audio.stop_all()`, `net.slots.clear()`.

**F8 (P0). Mobile/touch cannot navigate any menu.**
`setup_touch_controls():82-94` creates only D-pad + BOMB + ACT, and `_process():305-307`
discards `want_bomb` on every non-playing screen. All menu transitions are keyboard-only
(`_input():121-163`). On a touch device the player can never leave the title screen.
The six buttons are also fixed at y=544–636, overlapping the HUD drawn at y=538/562/584
for every 16×13 map (`:572-582`), and are drawn on top of the game board for TALL maps.
*Fix:* add touch "START / ARCADE / BATTLE / CONFIRM / BACK / RESTART" buttons wired to
the same functions used by `_input`, show/hide the touch layer per screen, and position
buttons relative to the viewport/HUD (or move the HUD into a top bar).

### P1 — major

**F9 (P1). Boss HP bar never moves.**
`spawn_boss():259-263` writes `hp/max_hp` into `boss_entity.data` and then calls
`boss_system.start(1)`, which overwrites HP with `PHASE_HP[1] == 12`
(`BossSystem.gd:61-64`). `affect_cell():749-751` damages only `boss_system`, never
the entity data. `boss_hp_ratio():597-600` reads the stale entity data, so the bar is
always full until the boss dies. Probe: entity 8 / system 11 after a valid hit.
Also every boss starts in phase 1 with 12 HP regardless of `FaithfulData.BOSSES`
(`:73-78`, HP 8/10/12/12/14/18 and `phases` 2 or 3).
*Fix:* draw with `boss_system.hp_ratio()` (`Main.gd:985` does this correctly); if the
entity data must stay in sync, write `boss_entity.data["hp"] = boss_system.hp` after
each `damage()`. Initialise the system with the area's HP/phases (extend `BossSystem.start`
to accept them) instead of ignoring the data table.

**F10 (P1). Boss attacks are decorative; flame breath emits no shots.**
`spawn_fair_boss_attack():667-688` creates `"blast"` entities tagged
`data["hostile"] = true` for laser/flame, but `check_enemy_contact():643` only considers
`enemy` and `boss`, and `affect_cell():736-765` never looks at `hostile` blasts. Nothing
calls `hurt_player()` for them — the prototype does exactly that at `Main.gd:419-424`.
Additionally `BossSystem._tick_attack():220-235` emits `"shot"` only for
`LASER_VOLLEY`/`BOMB_THROWS`, so `FLAME_BREATH` (attack 2) produces no event and thus
no flames at all. Beam cells also ignore walls/soft blocks (`:675-684`).
*Fix:* add the hostile-blast overlap check to `_process()`; make `_tick_attack()` emit
one `"shot"` for flame attacks too (or have FaithfulMain spawn the flame column on the
`"attack"` event); clip beams against `grid`.

**F11 (P1). Half the disease system is inert, and reversed controls never reach battle.**
`DiseaseSystem.blast_range_override()` (`DiseaseSystem.gd:131-132`) and
`consume_location_swap()`/`:179-182` are never called by FaithfulMain (grep confirms).
`MINIMUM_FIRE` and `LOCATION_SWAP` therefore do nothing; swap events accumulate
unbounded (probe: 6 events after ~5 s) because `consume_events()` is also unused.
`build_battle():297-298` applies the random disease globally, but battle movement uses
`net.get_input(i)["dir"]` at `:338-339`, which never passes through
`read_held_direction():355` (the only place `controls_reversed()` is read). The one
mode that applies diseases cannot exhibit reversed controls. `Main.gd:527-528` applies
the reversal inside `update_player()`.
*Fix:* apply `disease.controls_reversed()` to each battle `inp["dir"]`; apply
`blast_range_override()` when creating bombs at `:457`; handle one
`consume_location_swap()` per frame by swapping two living players (cancel in-flight
moves as `Main.gd:409-418` does); display `disease.active_effects()` in the HUD.

**F12 (P1). Power-up effects are missing, permanent, or global when they should be local.**
- `apply_power_result():837-838` sets `kick`, `remote`, `line_bomb` on the entity, but
  no code reads those keys — KICK, DETONATOR and TRIBOMB are dead pickups.
- `BRICK`/`BOMB_WALK` expire in `PowerUpSystem` after 15 s (`PowerUpSystem.gd:70-75`),
  yet `can_enter():384,388` reads permanent `e.data["pass_soft"]/["pass_bomb"]`. HUD
  stops showing "Brick/BombWalk" while the ability persists (contradicts `README.md:19`).
- `EGG` (type 13, `PowerUpSystem.gd:79-80`) returns `{"mount": true}`, which
  `apply_power_result()` ignores; picking it up only grants +100 score (probe confirmed).
  `spawn_powerup():845` can generate it because it uses all 14 names.
- `ONEUP` at `:836` adds to the global `lives` even in battle, regardless of which
  player collected it.
- `SKATE/SANDAL` add only `+0.15` speed via `speed_bonus` (`:832`) while `VEST` sets
  a global timer that never decays (F5); effects are inconsistent.
*Fix:* implement kick (bomb placement direction), remote (manual detonation key),
line-bomb (place up to range bombs in a row); gate pass-through on
`powerups.is_active(Type.BRICK/BOMB_WALK)`; remove EGG from the random power-up pool
or attach a mount; store lives per player slot in battle; unify speed handling.

**F13 (P1). Battle HUD/scoring is arcade HUD with a different label.**
`draw_gameplay():573` prints global `LIVES/BOMBS/FIRE/SCORE/BEST` even in battle;
`start_battle()` does not reset those globals (F7). `net.record_kill()`,
`net.add_score()`, `net.get_stats()` are never called, so kills/deaths/score are never
tracked; `status_data["wins"]` is display-only (`:61,513`). `high_score` is saved only
in arcade game-over (`:789`), never on victory or battle. `disease.active_effects()`
is not displayed at all (`:576-580`), so the random battle disease is invisible.
*Fix:* draw one panel per `net` slot with its colour, alive state, kills and score;
update `high_score` on every run end; add disease names to the effects line.

**F14 (P1). Battle renderer theme/arena modifiers are not applied.**
`build_section():193` calls `renderer.setup_cc0(cc0, area theme)`; `build_battle():267-299`
never does, so battle inherits whatever theme arcade last used — a direct cause of
"arcade looks like battle" in reverse. `FaithfulData.BATTLE_STAGES` declares 10 mods
(`trapdoor`, `conveyor`, `arrow`, `noblocks`, `maxfire`, `maze`, …) but `build_battle()`
uses identical generation for every stage (`:273-286`) except the size.
*Fix:* call `renderer.setup_cc0(cc0, 5 + (stage % 2))` (themes 5/6 are loaded and
unused) and implement each mod in grid generation and `_process`.

**F15 (P1). WIDE/TALL maps do not fit the viewport.**
`project.godot:7-8` sets a 1280×660 viewport, `CELL = 40` (`FaithfulMain.gd:5`).
WIDE = 32×13 → 1280×520 (fits exactly); TALL = 16×26 → **640×1040**, taller than the
screen, so the lower half and the HUD at `board_h + 18 = 1058` are off-screen with no
camera. These maps are declared in `FaithfulData.gd:7-9` but, because of F1/F2, are
never reached in real play; `test_faithful.gd:17-20` merely prints their sizes.
*Fix:* add a `Camera2D` that centres on the player and clamps to board bounds, or
scale `CELL` down for TALL maps; always reserve a fixed on-screen HUD band.

**F16 (P1). Enemy archetypes are only partially implemented.**
`FaithfulData.gd:64,67,68` declare `phase` (ghost/submarine/fish) and `:69` `turret`
(fire_turret). `update_enemy():606` returns immediately for `"turret"` — it never
moves *and never fires*. `"phase"` enemies are treated as ordinary walkers (no
pass-through, no submerged immunity). `charmed` enemies stop moving (`:606`) but still
damage the player, because `check_enemy_contact():643-649` ignores `charmed` — the
Pink Dancer mount can make enemies *safer to stand next to* but they still hurt.
*Fix:* implement turret shooting on a timer; let `ai == "phase"` set
`data["pass_soft"]` and a periodic invulnerability flag; skip contact damage when
`e.data["charmed"] > 0`.

**F17 (P1). `R` in battle builds an arcade map with stale multiplayer entities.**
`_input():155` calls `restart_section()` unconditionally; `:179-181` calls
`build_section()`, which creates a crystal/egg/enemies and clears `entities` but does
not touch `net.slots`. The visible arcade-style player is not the one receiving battle
input. Combined with F4 this makes battle restarts unusable.
*Fix:* branch on `mode` in the `KEY_R` handler: `build_battle()` for battle,
`build_section()` for arcade; clear/reset `net` in both.

### P2 — moderate

**F18 (P2). Hard-coded "3 stages" and decorative `level`.**
`advance_stage():697` uses `if stage_index < 3` instead of area data; `level` is
incremented at `:816` but never used to scale difficulty (`:231` uses
`stage_index + area_index`). *Fix:* use `FaithfulData.area(i)["sections"].size()` and
derive enemy count/HP from `level`.

**F19 (P2). Boss beams spawn inside walls and soft blocks.**
`spawn_fair_boss_attack():675-684` iterates raw rows/columns, ignoring `grid`. Blasts
can appear inside SOFT/SOLID cells, giving false hits or invisible attacks. *Fix:* skip
non-`EMPTY` cells and use the telegraphed gap as a genuine safe lane.

**F20 (P2). Kicked bombs can overlap.**
`update_entities():468-474` slides a bomb into a cell only if `is_walkable()`;
it does not check `entity_at("bomb", …)` (contrast `Main.gd:689`). Two bombs can stack
and chain-react oddly. *Fix:* add the bomb-occupancy check.

**F21 (P2). Mount jump teleport is unsafe.**
`apply_mount_actions():856-860` teleports `player.gx/gy` without clearing
`state`/`data["target"]`/`move_t` and without checking for a bomb/enemy at the
destination; if the player is mid-move, `step_move()` later snaps them back to the stale
target. `Main.gd:581-590` validates and resets state. *Fix:* copy that validation and
set `player.state = "idle"; player.data["target"] = null` before teleporting; also
clear `on_bomb`.

**F22 (P2). Egg is drawn as a bomb.**
`draw_gameplay():565` calls `renderer.draw_powerup(self, center, 13, t)`; in
`Renderer.gd:282-284` type 13 maps to key `"bomb"`. *Fix:* add an `"egg"` key/texture
to the renderer's table and use it.

**F23 (P2). Created-but-unused presentation systems.**
`AnimPlayer` instances are built at `:71-76`, updated at `:326`, and their
`current_tile()` is never read anywhere in FaithfulMain (the prototype uses it at
`Main.gd:953`). `cc0.player_frames`, `cc0.die_frames`, `cc0.disease_frames` and
`cc0.denzi_monsters` are loaded but never drawn. `GameArt` and `SpriteSheetLoader`
are never instantiated. *Fix:* either wire them into the renderer or drop them to
avoid needless load/CPU cost.

**F24 (P2). Menu inconsistencies.**
`:508` advertises "ESCAPE - back" on the mode screen, but `_input():129-134` handles
only SPACE/ENTER/B — ESC does nothing. The arena screen (`:510-514`) shows
Stages/Players/Wins but offers no keys to change them; `status_data` is never mutated.
Menu rects use `board_w = cols * CELL` (`:499-513`), i.e. only 640 px of the 1280 px
viewport on a fresh game. *Fix:* handle ESC, add left/right selection keys that mutate
`status_data`, centre the menus in the viewport.

**F25 (P2). Dead tile constants.**
`BOMB_CELL` (`:10`) is never used; `CRYSTAL_CELL` (`:11`) is only checked in
`can_enter():385` but is never written into `grid` (the crystal is an entity at
`:219-221`). *Fix:* remove them or actually reserve the crystal cell in `grid`.

**F26 (P2). `pending_rebuild` swallows input.**
`:311-314` returns before the `want_bomb`/`want_mount_action` reset at `:344`; a bomb
press on the frame the fragment is collected is silently dropped (and the flag stays
set into the rebuilt section). *Fix:* clear input flags before the early return or
process the rebuild at the end of the frame.

**F27 (P2). `player` global is meaningless in battle.**
`:295` sets `player = entities[0]`, but `:341` only uses it in arcade; `:616,669,682`
use it as "the" target/beam anchor in shared code. Boss logic, if ever combined with
battle, would always favour player 1. *Fix:* pass the target entity explicitly.

**F28 (P2). Exit leak.**
Both the provided test and probes print `WARNING: 1 ObjectDB instance was leaked at exit`.
Likely the `AudioStreamGeneratorPlayback`/`AudioStreamPlayer` created in
`AudioStub.ensure_ready()` or a RefCounted cycle through `entity.data["mount_system"]`.
*Fix:* add `_exit_tree()` cleanup in `AudioStub` and ensure `mount_system.detach()`
breaks the `data["mount_system"]` back-reference on scene teardown.

### P3 — minor / robustness

- **F29.** `show_message("OUCH!")` at `:791` overwrites the area/stage banner and any
  objective feedback; use a separate HUD ticker.
- **F30.** `particles` radius uses `life / 0.5` (`:542`) although life spawns in
  0.2–0.5 (`spawn_particles():794-798`), so most particles are drawn tiny; use the
  original lifetime in the record.
- **F31.** `read_held_direction()` is computed every frame even in battle (`:334`),
  where it is unused; minor waste and a source of the F7 confusion.
- **F32.** `_input()` does not filter `event.echo`; held SPACE/SHIFT re-latches the
  flags every OS repeat. Cooldowns mask it, but explicit `if event.echo: return` is cleaner.
- **F33.** `FaithfulData.DISEASES` (`:81`) duplicates `DiseaseSystem.Effect` names and
  is unused; `BATTLE_STAGES` `mod` strings are unused (F14).
- **F34.** `start_battle()` sets `cols = 16; rows = 13` at `:268` then immediately
  overwrites them at `:271-272` — harmless dead assignment.

---

## 2. Why ARCADE looks like BATTLE (and how to make them distinct)

### 2.1 Side-by-side comparison

| Aspect | Arcade (`build_section`, `:185-251`) | Battle (`build_battle`, `:267-299`) |
|---|---|---|
| Entry | `start_arcade():166-170` resets area/stage/section, lives, score, level | `start_battle():173-176` resets **only score** |
| Map size | `FaithfulData.section_size(area,stage,section)`; first playable section is always **SMALL 16×13** (F1/F2 prevent ever reaching WIDE/TALL) | `BATTLE_STAGES[stage].size`; 8/10 stages are **SMALL 16×13** |
| Grid generation | Border + even/even pillars + 60 % soft blocks, 3×3 safe corner | Border + pillars + 55 % soft blocks, 4 corner starts |
| Theme | `renderer.setup_cc0(cc0, area.theme)` at `:193` | **never called** — inherits arcade theme (F14) |
| Entities | 1 player, crystal, egg, `4+stage+area` enemies, boss only on unreachable section | 4 players, random disease; no crystal/egg/enemies |
| Enemy/boss flow | boss unreachable in normal play (F2); final boss unreachable (F3) | none |
| Input | `read_held_direction()` + SHIFT mount (`:334,341`) | `net` polling; mount input hard-coded `false` at `:339` |
| HUD | `draw_gameplay():573-582` — identical string; only token `area_name` vs `"BATTLE"` at `:575` | identical |
| Objective display | none (no "break crystal", no area/hazard, no stage/section) | none (no per-player score, lives, wins) |
| Menus | mode select, `AREA n - STAGE n` message for 1.6 s | arena setup shows static Stage/Players/Wins |
| Health/victory | lives, high score only on game-over | last survivor → `gameover` message, no score persistence |

The dominant cause is F1+F2: every real arcade session is locked to area 1 / stage 1 /
section 1, a 16×13 grid with the same border/pillar/soft-block layout as "Standard"
battle. The area banner disappears after 1.6 s (`:251`), and after that the screen is
visually just a 16×13 Bomberman board with one hero instead of four. The crystal and
egg are small (one cell each) and are easily hidden among soft blocks; enemies are
drawn with only three variants (`draw_gameplay():557`), so they read as "more players"
rather than a distinct roster.

### 2.2 Concrete changes to make arcade unmistakably arcade

1. **Make progression work first (F1–F3).** Fragment → `advance_stage()`; boss gate on
   `section_count(area, stage)`; dedicated final-boss arena and `victory` state. Until
   this is fixed, no cosmetic change can help because WIDE/TALL maps and area bosses
   are unreachable.
2. **Start big and vary sizes.** Either change `AREAS[0]["sections"][0][0]` to `WIDE`
   or make `build_section()` select the largest section at `stage == 0`; guarantee
   every area shows at least one 32×13 and one 16×26 map. Add a camera/scaled `CELL`
   for TALL (F15) so "big map" is visible rather than clipped.
3. **Area-themed presentation.** `renderer.setup_cc0()` must also be called for battle
   (F14), and battle should use a separate, reserved theme (5 or 6) plus
   `cc0.gui["mapbg"]` as the backdrop. Tint the arena border with `area.hazard`
   (`vines/lava/water/dark/ice`) and draw a hazard indicator.
4. **Rewrite the HUD into two distinct layouts** (`draw_gameplay():572-582`):
   - Arcade top bar: `AREA 1 — JAMMIN' JUNGLE | STAGE 1-2/3 | OBJECTIVE: BREAK THE
     CRYSTAL → COLLECT FRAGMENT`, live boss phase + health bar using
     `boss_system.hp_ratio()`, lives/score/best, area-coloured accents.
   - Battle top bar: `BATTLE — <stage name> | <mod description>` plus four compact
     player cards showing slot colour, alive/dead, lives, kills, score and active
     disease icons; show the round/wins counter from a real `status_data` update.
5. **Arcade-specific enemy/boss flow.** Honour every `ENEMY_TYPES` archetype (F16),
   scale roster with `level`, spawn the area boss on the true final section, and drive
   `boss_system` with the per-area HP/phases/attacks from `BOSSES` (F9). Implement the
   three attacks with real, telegraphed, damage-dealing patterns (F10).
6. **Keep battle-only elements out of arcade.** The only leaks today are the global
   disease and `net` slots surviving a mode switch (F7) and `R` in battle building an
   arcade map (F17). A full `reset_session()` on every mode transition eliminates both.
   Conversely, do not apply arcade-only systems (mounts, crystal, boss) while
   `mode == "battle"` — guard their spawn and update paths explicitly.
7. **Visual variety within the shared renderer.** Map `e.data["type"]` to distinct
   body shapes/tints instead of `variant % 3` (`:557`); give each boss a per-area
   silhouette/colour instead of the single purple rectangle (`Renderer.gd:318-335`);
   draw the hazard overlay only in arcade.

---

## 3. Integration audit of the copied systems

| System | Created? | Actually working from `FaithfulMain`? | Findings / fixes |
|---|---|---|---|
| **MountSystem** | `:69`, detach `:186` | **Partially — core effect broken** | Speed addends overwritten each frame (F6); `"dash"` intent ignored (`:849-867`); jump teleport unsafe (F21); charm doesn't stop contact damage (F16); mount input forced `false` in battle (`:339`). `consume_actions()` works; `attach/detach/ability` work in isolation. |
| **DiseaseSystem** | `:68`, update `:318` | **Partially — 2 of 10 effects dead** | Slow/fast/reverse/no-bomb/fuse/perpetual are read globally; `blast_range_override()` and `consume_location_swap()` never called (F11); events accumulate; diseases leak between modes (F7); never cleared; applied to all battle players at once (`:297-298`); not displayed in HUD. |
| **BossSystem** | `:69`, start `:264`, update `:654` | **Partially — state machine runs, integration wrong** | HP source split (F9); area specs ignored; only phase 1; flame shots never emitted (F10); hostile entities don't damage (F10); `defeated` triggers broken `advance_stage()` (F3). `consume_events()` and phase/vulnerability logic itself are correct. |
| **LocalMultiplayer** | `:70` | **First battle only** | `add_player()` cap + no slot clearing breaks restarts (F4); gamepads assigned before slots exist (`:70`); per-player stats/kills never recorded (F13); reversal disease never applied to slot input (F11); stale slots survive mode switch (F7). `reset()`, `get_input()`, `consume_bomb()`, `mark_dead()`, last-survivor logic work. |
| **PowerUpSystem** | `:68`, update `:317`, apply `:806` | **Mixed** | `update()` correctly uses a `keys()` snapshot (no mutation crash); 14 types apply; but 3 effects have no consumer, Brick/BombWalk never expire on the entity, EGG no-op, 1UP global, Vest timer decays nowhere (F12). `active` is used only for HUD text. |
| **Renderer** | `:67`, `setup_cc0` `:193`, tick `:316` | **Works** | Draw functions are valid; CC0 textures are used for tiles/explosions/items/menu. Missing: battle theme setup (F14), egg icon (F22), per-area boss/hazard art (§2.2), `mapbg` unused. |
| **CC0Assets** | `:49,67` | **Works (partially consumed)** | Loads 7 themes / 10 explosions / items / GUI successfully (runtime log). `player_frames`, `die_frames`, `disease_frames`, `denzi_monsters` never drawn (F23). 7 themes available but only 0–4 used. |
| **AudioStub** | `:47,66` | **Works** | `play_sfx()` used at `:459,727,775,808,814`. `ensure_ready()` is safe and idempotent. Possible teardown leak (F28); no music/ambience and no `set_enabled(false)` mute UI. |
| **AnimPlayer** | `:55-57,71-76`, tick `:326` | **Created but unused** | Frames set (`w0..w3,b0..b3,s0..s1`) but `current_tile()`/`is_animating()` never read in the faithful fork (F23). |
| **GameArt / SpriteSheetLoader** | — | **Never instantiated** | Both copied scripts are dead code in this fork; `assets/manifest.json` is absent, so `SpriteSheetLoader` would only warn if used (F23). |
| **FaithfulData** | static calls throughout | **Mostly works** | `area()`, `stage_count()`, `section_size()` correct individually; `stage_count()` is misused as a section count (F2); `DISEASES` unused; BATTLE_STAGES `mod` unused; BOSSES HP/phases ignored. |

Array-mutation audit: `PowerUpSystem.update():33-36`, `DiseaseSystem.update():65-74`,
`FaithfulMain._process():331`, `update_entities():463,488`, `affect_cell():737`,
`check_pickup():803` and `check_enemy_contact():642-646` all iterate snapshots or
collect-then-erase, so there is **no** live array mutation crash. The only array-level
lifecycle bug is the `net.slots` staleness (F4). `mount_system.consume_actions()`
(`:297-300` in MountSystem) and `boss_system.consume_events()` correctly drain queues.

---

## 4. What `test_faithful.gd` does NOT cover

The existing test (37 lines) checks exactly five things: initial `screen`, `start_arcade()`
entering `playing`, first map ≥ 16×13, boss presence **after forcibly setting
`section_index = 2`**, and contact damage. It never calls `_process()` in a gameplay
loop, never leaves the first section, and never starts a battle. It therefore passes
while F1–F7 are live. It also leaves `stage_index/section_index` mutated at line 22
before the final contact test, without restoring them.

Missing test cases (each should assert observable state, not just "no crash"):

1. **Progression / F1–F3:** destroy crystal → pickup fragment → assert `advance_stage()`
   ran (`section/stage/area` changed); iterate all 5 areas × 3 stages × their real
   section counts and assert `build_section()` produces the declared size and spawns a
   boss only on the true final section; assert bagura spawns once and `victory` is
   reachable; assert `high_score` updates on victory.
2. **Map visibility / F15:** for every `WIDE`/`TALL` section, assert board bounds and
   HUD position fit the 1280×660 viewport (or that the camera clamps correctly).
3. **Battle lifecycle / F4, F17:** start → hurt players → winner; start battle twice and
   assert `net.player_count() == 4`, `net.get_entity(i) == entities[i]`, pads assigned;
   press `R` in battle and assert the arena (not an arcade section) is rebuilt.
4. **Mode isolation / F7:** apply a disease + collect a bomb/fire power-up in battle,
   switch to arcade, assert `disease.active_effects().is_empty()`, `max_bombs == 1`,
   `blast_range == 2`, `lives == 3`, and player speed == `move_speed`.
5. **Boss / F9, F10:** assert `boss_hp_ratio()` decreases after a valid hit during
   vulnerability; assert blocked hits do nothing; force each of the three attack
   events and assert a hostile entity exists **and that the player loses a life when
   overlapping it**; assert all three phases and `defeated` fire.
6. **Diseases / F11:** one test per `DiseaseSystem.Effect`; specifically `MINIMUM_FIRE`
   must clamp bomb range to 1, `LOCATION_SWAP` must swap two players exactly once per
   event and leave `_events` empty, reversed controls must affect battle `net` input.
7. **Mounts / F6, F21:** for all five types, attach → ability → assert the *movement
   distance* changes (not just `speed`), assert `detach()` restores the exact base
   speed, assert jump clears `state`/`target` and refuses occupied cells.
8. **Power-ups / F12:** all 14 types; assert Brick/BombWalk expire, KICK/REMOTE/
   TRIBOMB have observable behaviour, EGG mounts or is removed from the pool, ONEUP is
   per-player in battle, Vest invincibility decays every frame.
9. **Combat/cleanup:** chain reactions, entity removal after `update_entities()`,
   kicked-bomb collision, player i-frames after respawn, enemy contact while charmed,
   `phase`/`turret` behaviours.
10. **Menus/touch / F8, F24:** simulate touch/UI events through every screen
    (title → mode → arena → playing → paused → gameover → victory); assert ESC works on
    the mode screen; assert touch buttons are hidden outside gameplay and don't overlap
    the HUD; assert `KEY_M` performs a clean full reset.
11. **HUD / F13, F14:** assert arcade HUD contains area/stage/objective, battle HUD
    contains per-player info, and `renderer.theme_index` differs between modes.
12. **Regression guards:** assert `test_faithful.gd` never mutates controller state
    it doesn't restore; run with `--headless --quit-after N` and assert no ObjectDB
    leak warning (F28).

Sibling tests (`test_smoke.gd`, `test_movement.gd`, `test_render.gd`, `test_speed.gd`,
`test_sprites.gd`) all instantiate `Main.tscn`, i.e. the **old prototype**, not
`Faithful.tscn`. Their passes say nothing about this fork. `test_render.gd` even
asserts sprite-sheet regions from a manifest that `game_faithful/assets/` does not
contain, so it likely fails or is stale.

---

## 5. Recommended fix order

1. **F1–F3** progression and boss/final-boss gating (unblocks all arcade content).
2. **F7, F4, F17** full session reset and multiplayer slot lifecycle (stops cross-mode
   corruption and broken battle restarts).
3. **F5, F6** invincibility timers and mount speed model (core survivability/abilities).
4. **F9, F10, F11** boss HP/attacks and disease integration (make systems observably work).
5. **F12, F13, F14** power-ups, per-player HUD/scoring, battle theme/mods (fixes the
   "looks like battle" symptom together with §2.2).
6. **F8, F15** touch menu navigation and camera for TALL maps (makes the game usable on
   mobile and on declared big maps).
7. **F16–F28** remaining AI, collision, draw, menu and cleanup issues.
8. **Add the §4 tests**, especially the progression and mode-isolation tests, so these
   regressions cannot silently return.
