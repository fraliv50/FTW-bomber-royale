# Integrating the optional systems into `Main.gd`

These scripts are **standalone and inert** until you wire them up. Nothing in
`Main.gd`, `Entity.gd`, `project.godot`, or any existing file was changed.
All five scripts live in `res://scripts/optional/` and are registered as global
classes by Godot (no `preload()` needed, though you may use one if you prefer).

All logic is original and uses only the documented *mechanics* (mount abilities,
boss phases, battle-mode diseases, local multiplayer structure). There are no
external assets and no copied art, audio, names, or code.

---

## 1. `MountSystem.gd`

`class_name MountSystem extends RefCounted`
Mounts: `GREEN_DASH`, `YELLOW_KICK_BLOCK`, `PURPLE_JUMP`, `BLUE_KICK_BOMB`,
`PINK_DANCE` (see `MountSystem.Type`). Pure logic: it edits the attached
`Entity` and emits intent dictionaries; it never draws.

### Wire-up

1. Add a member: `var mount_system := MountSystem.new()`.
2. When a mount power-up is picked up in `apply_powerup()` (or from a new
   `Entity` kind), call:
   ```gdscript
   mount_system.attach(player, MountSystem.Type.GREEN_DASH)  # lifetime 0 = permanent
   ```
3. At the end of `update_player()` (after normal movement is decided), feed it
   the same input the player used:
   ```gdscript
   mount_system.update(delta, {
       "dir": move_vec,
       "action": want_mount_action,      # your own secondary-button flag
       "grid": grid,                     # Main.gd's 2D grid
       "entities": entities,             # for bomb detection
       "soft_value": SOFT,
   })
   ```
   In `_input()`, set `want_mount_action = true` on a key such as `KEY_SHIFT`,
   and clear it in `_process()` the same way `want_bomb` is cleared.
4. Apply the published intents:
   ```gdscript
   for act in mount_system.consume_actions():
       match act["type"]:
           "dash":
               # Direction is act["dir"]; speed was already boosted in-place.
               pass
           "kick_block":
               var f: Vector2i = act["to"] - act["from"]
               var frm: Vector2i = act["from"]
               if is_walkable(act["to"].x, act["to"].y):
                   grid[frm.y][frm.x] = EMPTY
                   grid[act["to"].y][act["to"].x] = SOFT
           "jump":
               # act["over"] is the cell skipped; ignore bombs during the hop.
               player.gx = act["to"].x
               player.gy = act["to"].y
               player.px = float(player.gx)
               player.py = float(player.gy)
           "kick_bomb":
               var b: Entity = act["bomb"]
               var d: Vector2i = act["dir"]
               b.data["kick_dir"] = d
               b.data["kick_left"] = act["duration"]
           "dance_charm":
               for e in entities:
                   if e.kind == "enemy" and e.alive and e.cell().distance_to(act["center"]) <= act["radius"]:
                       e.data["charmed"] = act["duration"]
   ```
   For a kicked bomb, add a small branch at the top of the `"bomb"` case in
   `update_entities()` that slides `b.gx/b.gy` one cell every
   `1.0 / b.speed` seconds while `b.data["kick_left"] > 0` (stop at a wall).
5. On player death or level rebuild, call `mount_system.detach()`.
6. Optional: use `mount_system.modifiers()` to honour `ignore_bombs` in
   `can_enter()` while jumping, and `charm_remaining` in `update_enemy()` to
   make charmed enemies wander randomly instead of chasing.

---

## 2. `BossSystem.gd`

`class_name BossSystem extends RefCounted`
A 3-phase state machine: `intro -> idle -> telegraph -> attack -> vulnerable`.
Phases 1-3 use faster timings, longer patterns and shorter vulnerability
windows. Attacks are laser volleys, flame breath and bomb throws. Damage only
lands while `is_vulnerable()` is true.

### Wire-up

1. Add `var boss := BossSystem.new()` and a `var boss_entity: Entity`.
2. Spawn it like any other entity (e.g. in `build_level()` on higher levels):
   ```gdscript
   boss_entity = Entity.new("boss", 7, 5)
   entities.append(boss_entity)
   boss.start(1)
   ```
3. In `update_entities()`, add a `"boss"` case that calls `boss.update(delta)`
   and reacts to events:
   ```gdscript
   for ev in boss.consume_events():
       match ev["type"]:
           "telegraph", "attack":
               show_message("BOSS: " + ev["name"], 1.0)
           "shot":
               if ev["attack"] == BossSystem.Attack.LASER_VOLLEY:
                   spawn_laser_row()          # your own `_draw`-friendly Entity kind
               else:
                   spawn_bomb_throw()         # create a normal "bomb" Entity
           "vulnerable":
               show_message("VULNERABLE!", 1.0)
           "phase_change":
               show_message("PHASE %d" % ev["phase"], 1.6)
           "defeated":
               boss_entity.alive = false
               score += 5000
   ```
4. In `detonate()` -> `affect_cell()`, when a blast hits `boss_entity`:
   ```gdscript
   if e == boss_entity:
       if boss.damage(1):
           show_message("HIT!", 0.5)
       else:
           show_message("BLOCKED", 0.5)
   ```
   `damage()` returns `false` outside a vulnerability window and emits a
   `"blocked"` event, so this is safe to call unconditionally.
5. Draw it in `_draw()` with a new `"boss"` match branch; use
   `boss.hp_ratio()` for a health bar and `boss.is_vulnerable()` for a glow.

---

## 3. `DiseaseSystem.gd`

`class_name DiseaseSystem extends RefCounted`
Battle-mode status effects: `SLOW`, `SUPER_SPEED`, `REVERSED_CONTROLS`,
`NO_BOMB`, `UNSTABLE_BOMBS`, `MINIMUM_FIRE`, `PREMATURE_FUSE`, `DELAYED_FUSE`,
`PERPETUAL_MOTION`, `LOCATION_SWAP`. Timed; re-applying refreshes to the
longest remaining duration. Exposes both getters and signals.

### Wire-up

1. Add `var disease := DiseaseSystem.new()`.
2. Apply from a hazard/pickup: `disease.apply(DiseaseSystem.Effect.SLOW, 5.0)`.
   Connect `disease.effect_applied` / `disease.effect_expired` to
   `show_message()` for player feedback, if desired.
3. Call `disease.update(delta)` once per frame in `_process()` (before
   `update_player()`).
4. Modify `update_player()`:
   ```gdscript
   var v: Vector2i = move_vec
   if disease.controls_reversed():
       v = -v
   if v == Vector2i.ZERO and disease.perpetual_motion():
       v = player.dir                     # keeps gliding in the last direction
   player.speed = move_speed * disease.speed_multiplier()
   if disease.can_place_bombs() and want_bomb:
       ...                               # existing bomb-placement code
   ```
5. When creating a bomb:
   ```gdscript
   b.timer = 2.0 * disease.roll_bomb_fuse_multiplier()
   var override: int = disease.blast_range_override()
   b.blast_range = override if override > 0 else blast_range
   ```
6. Handle swaps:
   ```gdscript
   if disease.consume_location_swap():
       # swap gx/gy (and px/py) of two living players or player<->nearest enemy
   ```
   The system also emits a `"location_swap"` event into `consume_events()`.

---

## 4. `LocalMultiplayer.gd`

`class_name LocalMultiplayer extends RefCounted`
Up to 4 slots. P1 = WASD+SPACE (the existing controls), P2 = arrows+ENTER,
P3 = T/F/G/H+Y, P4 = I/J/K/L+U. Connected joypads can be assigned per slot.
Tracks kills, deaths, bombs, score, lives; detects the last survivor.

### Wire-up

1. Add `var net := LocalMultiplayer.new()`.
2. In `build_level()`, create one `Entity` per player and register:
   ```gdscript
   var p1 := Entity.new("player", 1, 1)
   entities.append(p1)
   net.add_player(p1)                       # P1 keyboard
   net.add_player(p2)                       # P2 keyboard
   net.auto_poll = true                     # read Input inside update()
   net.assign_gamepads()                    # optional: auto-attach gamepads
   net.match_over.connect(func(w): show_message("P%d WINS!" % (w + 1), 9999.0))
   ```
3. Replace the single `player` / `move_vec` / `want_bomb` flow with a loop:
   ```gdscript
   net.update(delta)
   for i in range(net.player_count()):
       var inp: Dictionary = net.get_input(i)
       var e: Entity = net.get_entity(i)
       var dir: Vector2i = inp["dir"]
       var bomb: bool = net.consume_bomb(i)
       # run the existing update_player() logic against (e, dir, bomb)
   ```
   If you keep the current single-player path, inject input manually with
   `net.set_input(slot, dir, bomb)` from `_input()` instead of setting
   `auto_poll`.
4. On a player being hit with 0 lives: `net.mark_dead(slot); e.alive = false`.
   `update()` also notices `e.alive == false` automatically.
5. `net.get_winner()` returns the last surviving slot index, or `-1` for a
   draw / no match yet. `net.is_match_over()` tells you whether it is final.
6. In `_draw()`, use `net.get_entity(i)` and the per-slot `color` (accessible
   via `net.slots[i]["color"]`) to draw distinct player markers, and show each
   slot's `net.get_stats(i)` in the HUD.

---

## 5. `AudioStub.gd`

`class_name AudioStub extends Node`
Procedural audio with `AudioStreamGenerator` — no external files. `beep()` for
tones, `explosion()` for noise bursts, plus named shortcuts via `play_sfx()`.

### Wire-up

1. In `_ready()`:
   ```gdscript
   var audio := AudioStub.new()
   add_child(audio)
   ```
   (Or add an `AudioStub` node in the editor.) It creates its own
   `AudioStreamPlayer` child and starts playback lazily and safely.
2. Trigger sounds where you already have events:
   ```gdscript
   audio.play_sfx("place")       # in update_player() when a bomb is placed
   audio.play_sfx("blast")       # in detonate()
   audio.play_sfx("powerup")     # in apply_powerup()
   audio.play_sfx("hurt")        # when the player is hit
   audio.beep(880.0, 0.15)       # custom tone
   ```
3. Optional: `audio.set_enabled(false)` to mute, `audio.stop_all()` to cut
   voices, and tweak the `@export` `mix_rate`, `buffer_length`, `master_gain`
   in the inspector. Nothing is loaded from disk.

---

## Verification performed

- `Godot_v4.7.2 ... --headless --path game --editor --quit`
  -> all five global classes registered, no parse errors.
- `Godot_v4.7.2 ... --headless --path game --script <runtime selftest>`
  -> mount actions + speed restore, boss vulnerability/phase transition,
  disease expiry, multiplayer last-survivor, audio playback all passed.
- `Godot_v4.7.2 ... --headless --path game --quit-after 60`
  -> existing game still runs cleanly.

The temporary self-test script was removed; only the five systems and this
note remain in `game/scripts/optional/`.
