# LARGE-WORLD + LOCAL-VIEW REFACTOR PLAN (`game_faithful`)

Scope: **plan only**. No source files are to be modified by this document. Target: Godot 4.7, GDScript, 2D Bomberman-style game in `game_faithful/`.

---

## 0. Executive summary / core invariant

Today the game is a single-screen board:

* `FaithfulMain.gd:5` `const CELL := 40`
* `FaithfulMain.gd:29-31` `grid`, `cols = 16`, `rows = 13`
* `_draw()` (`FaithfulMain.gd:780-873`) draws directly in world coordinates; `draw_gameplay()` (`875-976`) multiplies tile coords by `CELL` and draws every tile of every row/col (`:879-885`) and every entity (`:890-917`).
* There is **no Camera2D** anywhere (`Faithful.tscn:1-6` is a bare `Node2D` with `FaithfulMain.gd`).
* Screen shake is applied by moving the root node: `FaithfulMain.gd:562` `position = Vector2(...)*shake*5.0`. That shifts the HUD and breaks viewport-based mouse hit-testing.

**Chosen architecture: a "virtual camera" implemented in the draw path, not a `Camera2D` node.**

Reason: all drawing happens in one CanvasItem (`_draw()` on the root). A `Camera2D` would transform *everything*, including the HUD, forcing a second `CanvasLayer` node + a second script. A virtual camera keeps one `_draw()` with an explicit coordinate conversion, makes culling trivial, and keeps the root `position` at `Vector2.ZERO` so the hardcoded menu-button rects (`FaithfulMain.gd:79-83`) keep working.

The one invariant to preserve everywhere:

```
Entity.gx / Entity.gy      = integer grid cell (world space)      -- unchanged
Entity.px / Entity.py      = interpolated TILE units (world space) -- unchanged
world pixel                = Vector2(e.px, e.py) * CELL
screen pixel               = world pixel - cam_top_left
HUD / minimap / menus      = screen (viewport) pixels directly
BattleAI                   = gx/gy grid coords only              -- unchanged (verified)
```

Do **not** cull simulation, AI, collision, or blast propagation — cull **drawing only**.

---

## 1. World size data (`FaithfulData.gd`)

### 1.1 Add constants and helpers

Add near `FaithfulData.gd:7-9` (keep `SMALL/WIDE/TALL` as legacy layout identities; do not delete them):

```gdscript
const WORLD_LARGE := Vector2i(48, 32)
const WORLD_HUGE  := Vector2i(64, 48)
```

Add static methods next to `area()/stage_count()/section_count()/section_size()` (`FaithfulData.gd:83-98`):

```gdscript
static func world_size(area_index: int, stage_index: int, section_index: int) -> Vector2i:
    # Deterministic, one size per arcade section (no mid-stage resize surprises).
    return WORLD_LARGE


static func battle_world_size(stage_index: int) -> Vector2i:
    # Keep the original WIDE / TALL / Final stages visually distinct.
    var i: int = stage_index % BATTLE_STAGES.size()
    return WORLD_HUGE if (i == 6 or i == 7 or i == 9) else WORLD_LARGE
```

`section_size()` at `FaithfulData.gd:94-98` stays intact for compatibility; only `FaithfulMain.build_section()` switches to `world_size()`. `BATTLE_STAGES[*].size` (`FaithfulData.gd:45-56`) stays as the stage's identity (used in the arena menu text at `FaithfulMain.gd:847-850`); the actual board size comes from `battle_world_size()`.

### 1.2 Call sites to change

| Current line | Current code | Replace with |
|---|---|---|
| `FaithfulMain.gd:356` | `var sz: Vector2i = FaithfulData.section_size(area_index, stage_index, section_index)` | `var sz: Vector2i = FaithfulData.world_size(area_index, stage_index, section_index)` |
| `FaithfulMain.gd:447` | `cols = 16; rows = 13` | delete (dead — overwritten at `:451`) |
| `FaithfulMain.gd:449-451` | `var st: Dictionary = FaithfulData.BATTLE_STAGES[...]` + `var sz: Vector2i = st["size"]` + `cols = sz.x; rows = sz.y` | keep `st` for the name; `var sz: Vector2i = FaithfulData.battle_world_size(status_data["stage"])`; `cols = sz.x; rows = sz.y` |
| `FaithfulMain.gd:1146` | `cols = 32; rows = 13` | `var sz: Vector2i = FaithfulData.WORLD_HUGE` (or `WORLD_LARGE`); `cols = sz.x; rows = sz.y` |

After every assignment to `cols/rows` recompute `world_w/world_h` and snap the camera (see §3.4).

---

## 2. New state variables (`FaithfulMain.gd`)

Add after the existing constants at `FaithfulMain.gd:5-11`:

```gdscript
const VIEW_MARGIN := 1              # tiles of culling overscan on each side
const CULL_MARGIN := CELL * 1.5     # px overscan for 48px sprites / boss HP bar
const CAMERA_SMOOTH := 10.0         # exponential follow rate, 1/second
const SAFE_CLEAR_W := 5             # guaranteed-open spawn zone width  (tiles)
const SAFE_CLEAR_H := 5             # guaranteed-open spawn zone height (tiles)
const MINIMAP_MAX_W := 320.0
const MINIMAP_MAX_H := 220.0
const MINIMAP_PAD := 8.0
const MINIMAP_TOP := 38.0           # below the 30px HUD bar (FaithfulMain.gd:933)
const BOSS_ATTACK_SPAN := 11        # max blast cells per boss volley (fixes :1106-1115)
const MAX_COIN_BURST := 40          # cap the crystal->coin conversion at :1210-1215
```

Add after `var shake ...` / `var particles ...` (`FaithfulMain.gd:66-68`):

```gdscript
var cam_center: Vector2 = Vector2.ZERO     # clamped, UNSHAKEN, world pixels
var cam_top_left: Vector2 = Vector2.ZERO   # cam_center + shake - view_size/2
var shake_offset: Vector2 = Vector2.ZERO
var view_size: Vector2 = Vector2(1280, 660) # get_viewport_rect().size
var world_w: float = 0.0                   # cols * CELL
var world_h: float = 0.0                   # rows * CELL
var show_minimap: bool = false             # TAB toggle (§7)
```

`show_minimap` is a user preference: **do not** reset it in `reset_session()` (`:299-325`). Reset the camera fields there (at `:317-318`) so a mode switch cannot leave a stale offset.

---

## 3. Camera implementation (new/changed functions in `FaithfulMain.gd`)

### 3.1 World → screen conversion (exact signatures)

```gdscript
func world_to_screen(p: Vector2) -> Vector2:
    # p is in WORLD PIXELS (already multiplied by CELL).
    return p - cam_top_left


func screen_to_world(p: Vector2) -> Vector2:
    # Handy for future mouse-in-world features; not used by current input.
    return p + cam_top_left


func cell_to_screen(gx: int, gy: int) -> Rect2:
    # Tile rectangle in SCREEN pixels.
    return Rect2(world_to_screen(Vector2(float(gx) * CELL, float(gy) * CELL)),
                 Vector2(CELL, CELL))


func entity_screen_center(e: Entity) -> Vector2:
    # e.px / e.py are interpolated TILE units (Entity.gd:10-11, FaithfulMain.gd:670-671).
    return world_to_screen(Vector2(e.px * CELL + CELL * 0.5,
                                   e.py * CELL + CELL * 0.5))
```

Update `cam_top_left` **every frame before `_draw()`** in `_update_camera()`. No other code may compute screen coords ad hoc; replace the inline math at `FaithfulMain.gd:892-894` and `:1251-1252` with these helpers.

Optional pixel snapping: round `cam_top_left` to whole canvas pixels (`cam_top_left = cam_top_left.snapped(Vector2.ONE)`) after clamping to stop CC0 tile textures shimmering during smooth scroll. Smoothing itself stays sub-pixel; only the final draw offset is quantized.

### 3.2 Camera follow + edge clamping

```gdscript
func clamp_camera(p: Vector2) -> Vector2:
    var half: Vector2 = view_size * 0.5
    var x: float = clampf(p.x, half.x, maxf(half.x, world_w - half.x))
    var y: float = clampf(p.y, half.y, maxf(half.y, world_h - half.y))
    if world_w <= view_size.x:
        x = world_w * 0.5
    if world_h <= view_size.y:
        y = world_h * 0.5
    return Vector2(x, y)


func _update_camera(delta: float) -> void:
    if player != null and player.alive:
        var target := Vector2(player.px * CELL + CELL * 0.5,
                              player.py * CELL + CELL * 0.5)
        # Frame-rate independent exponential smoothing.
        cam_center = cam_center.lerp(target, 1.0 - expf(-CAMERA_SMOOTH * delta))
    cam_center = clamp_camera(cam_center)
    shake_offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake * 5.0
    cam_top_left = cam_center + shake_offset - view_size * 0.5
    # Final clamp INCLUDING shake so no black strip can appear at world edges.
    cam_top_left.x = clampf(cam_top_left.x, 0.0, maxf(0.0, world_w - view_size.x))
    cam_top_left.y = clampf(cam_top_left.y, 0.0, maxf(0.0, world_h - view_size.y))
```

Clamping rules, stated explicitly:

* **World wider/taller than view:** camera center is limited to `[view/2, world - view/2]`; the local view never leaves the board.
* **World smaller than view (e.g. debug override, tiny window):** camera centers the world; final `cam_top_left` clamp to `[0, world - view]` yields `0`, so the board is pinned top-left and the remaining area shows the screen-space backdrop. This is deliberate and safe.
* **Shake** is added after clamping the logical center, then the *resulting top-left* is clamped again. This is why `position` shake at `FaithfulMain.gd:562` must be removed.

### 3.3 Snap camera on level build

```gdscript
func snap_camera_to(target: Entity) -> void:
    world_w = float(cols) * CELL
    world_h = float(rows) * CELL
    cam_center = clamp_camera(Vector2(target.px * CELL + CELL * 0.5,
                                      target.py * CELL + CELL * 0.5))
    shake_offset = Vector2.ZERO
    cam_top_left = cam_center - view_size * 0.5
    cam_top_left.x = clampf(cam_top_left.x, 0.0, maxf(0.0, world_w - view_size.x))
    cam_top_left.y = clampf(cam_top_left.y, 0.0, maxf(0.0, world_h - view_size.y))
```

Call once at the **end** of each builder: `build_section()` after `show_message()` at `FaithfulMain.gd:426`; `build_battle()` after `:493`; `build_final_boss()` after `:1163`. This covers rebuilds from death (`hurt_player()` at `:1243`), stage advance (`:1122-1141`), and time-out rebuild (`:544`). Without it, a new level would pan in from the previous level's coordinates.

### 3.4 Hooks in `_process()` (FaithfulMain.gd:497-603)

* Replace `FaithfulMain.gd:562` entirely:
  ```gdscript
  # REMOVE: position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 5.0
  # Shake is now applied to cam_top_left inside _update_camera().
  ```
  Keep root `position == Vector2.ZERO` forever. This is required for the mouse rect tests at `:189-207` to stay correct.
* Insert just before `queue_redraw()` at `:603`:
  ```gdscript
  if player != null and player.alive:
      _update_camera(delta)
  else:
      _update_camera(0.0)   # recompute top-left after a resize even when frozen
  ```
* The early-return screens (`screen in ["title","mode","character","gallery","arena","paused","gameover","victory"]`, `:499-501`) keep their current behavior — the view freezes on the last gameplay camera, which is correct for pause/game-over overlays.

### 3.5 Resize / fill whole window

`project.godot:7-10` already sets `1280x660`, `stretch/mode="canvas_items"`, `stretch/aspect="expand"`. **Keep these settings.** They already fill the window; the bug is that `_draw()` hardcodes `1280x660` (`:785`, `:788`, `:811`) and `board_h` (`:807`, `:836`, `:846`, `:944-951`, `:961-969`, `:972-975`). Replace those literals with `view_size` (§6).

Add to `_ready()` (`FaithfulMain.gd:118-122`):

```gdscript
    get_viewport().size_changed.connect(_on_viewport_resized)
    _on_viewport_resized()
```

```gdscript
func _on_viewport_resized() -> void:
    var s: Vector2 = get_viewport_rect().size
    if s.x <= 0.0 or s.y <= 0.0:
        s = Vector2(1280, 660)   # headless-test fallback
    view_size = s
    cam_center = clamp_camera(cam_center)
    cam_top_left = cam_center - view_size * 0.5
    cam_top_left.x = clampf(cam_top_left.x, 0.0, maxf(0.0, world_w - view_size.x))
    cam_top_left.y = clampf(cam_top_left.y, 0.0, maxf(0.0, world_h - view_size.y))
    queue_redraw()
```

`get_viewport_rect().size` under `canvas_items + expand` returns the expanded canvas size, so every HUD anchor and the minimap stay glued to the visible window without letterboxing gaps.

---

## 4. Culling (`FaithfulMain.gd`, draw path only)

```gdscript
func visible_tile_rect() -> Rect2i:
    var tl := cam_top_left / CELL
    var br := (cam_top_left + view_size) / CELL
    var x0: int = clampi(floori(tl.x) - VIEW_MARGIN, 0, cols - 1)
    var y0: int = clampi(floori(tl.y) - VIEW_MARGIN, 0, rows - 1)
    var x1: int = clampi(ceili(br.x) + VIEW_MARGIN, 0, cols - 1)
    var y1: int = clampi(ceili(br.y) + VIEW_MARGIN, 0, rows - 1)
    return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


func is_offscreen(center: Vector2) -> bool:
    return (center.x < -CULL_MARGIN or center.y < -CULL_MARGIN
            or center.x > view_size.x + CULL_MARGIN
            or center.y > view_size.y + CULL_MARGIN)
```

Usage:

* Tiles: replace `for y in range(rows): for x in range(cols):` at `FaithfulMain.gd:879-880` with loops over `visible_tile_rect()` (`position.x .. position.x + size.x`, etc.). With a 48x32 world and a 1280x660 view, that is about `33x18 ≈ 594` tiles instead of 1536; with 64x48, still ~600 instead of 3072.
* Entities: in the loop at `:890`, compute `var center := entity_screen_center(e)` and `if is_offscreen(center): continue` **before** the `match e.kind` dispatch at `:896`. `CULL_MARGIN = 60` safely covers the 48px hero frame (`Renderer.gd:6,133`), the 58px explosion (`Renderer.gd:272-273`), and the boss HP bar drawn at `cy - CELL` (`FaithfulMain.gd:915-917`).
* Particles: `:887-889` — convert `Vector2(pt["x"], pt["y"])` with `world_to_screen()` and apply `is_offscreen()`. Particle coordinates are absolute world pixels from `spawn_particles()` (`:1249-1253`) — **do not change that function**; only its draw site changes.
* **Never** put `is_offscreen()` in `update_entities()` (`:748-776`), `update_player()` (`:688-746`), `detonate()` (`:1167-1189`), `check_enemy_contact()` (`:1037-1077`), or `BattleAI.think()` (`:45-93`). Bombs/blasts/enemies off-camera must keep simulating.

---

## 5. `_draw()` rewrite map (`FaithfulMain.gd:780-976`)

### 5.1 `_draw()` top-level (`:780-873`)

* `:782` `var board_w := cols * CELL; var board_h := rows * CELL` → replace with `var view: Vector2 = view_size` (or just use the member). Board dimensions are now *world* dimensions and must not be used for screen layout.
* `title` (`:784-805`): replace `1280, 660` at `:785` and `:788` and `:811` with `view.x, view.y`. Keep `menu_button_rects` (`:79-83`) and the landing artwork in the original 1280x660 design coordinate system — with `canvas_items + expand` those coordinates already map to the window. Do **not** move the artwork origin, or the mouse hit tests at `:189-207` must be transformed too. Note this file contains duplicated hover/hint draw code at `:789-796` and `:798-804`; harmless, leave as-is (or de-dupe in the same edit, no behavior change).
* `mode` (`:806-809`), `character` (`:835-844`), `arena` (`:845-860`): `Rect2(0, 0, board_w, board_h + 120)` → `Rect2(Vector2.ZERO, view_size)`. Preview art at `(520, 190)` (`:843`, `:859`) can stay anchored to the 1280x660 design grid, or be re-centered with `Vector2((view.x-1280)*0.5 + 520, (view.y-660)*0.5 + 190)`; if re-centered, apply the same offset to mouse coords (these screens are keyboard-only, so this is safe).
* `gameover/victory` (`:861-866`) and `paused` (`:867-870`): `board_h * 0.45` → `view_size.y * 0.45`; keep calling `draw_gameplay(f)` (`:862`, `:868`) so the world stays visible behind the overlay.
* `:872` `draw_gameplay(f)` unchanged.

### 5.2 `draw_gameplay(f: Font)` (`:875-976`) — section-by-section

| Lines | What changes |
|---|---|
| `:876-877` | Delete `board_h`/`board` locals; use `view_size` and member `world_w/world_h`. |
| `:878` | `renderer.draw_backdrop(self, board)` → `renderer.draw_backdrop(self, Rect2(Vector2.ZERO, view_size))`. The CC0 `mapbg` (`Renderer.gd:46-57`) is stretched to the **viewport**, not to a 48x32 board (stretching it to 1920x1536 px would look terrible and waste fill rate). Vignette bands then correctly sweep the screen. Optional polish: add `Renderer.draw_backdrop_scrolled(c, rect, cam_top_left)` that tiles `mapbg` with `fmod(cam_top_left, texture_size)` offset; keep the simple screen rect for the first pass. |
| `:879-885` | Tile loop → culled loop from §4. `var r := cell_to_screen(x, y)`; dispatch unchanged: `SOLID`/`SOFT`/`draw_floor(self, r, x, y)`. **Fix a subtle camera bug in `Renderer.draw_solid`:** `Renderer.gd:97` computes brick parity from `int(r.position.y / r.size.y)`; with a moving camera `r.position.y` is fractional and the brick pattern pops. Change signature to `func draw_solid(c: CanvasItem, r: Rect2, gy: int = -1) -> void`, use `var parity: int = gy if gy >= 0 else int(r.position.y / r.size.y)`, and call `renderer.draw_solid(self, r, y)` from the culled loop. `draw_floor` already takes `gx, gy` (`Renderer.gd:60,68-73`), so its speckles are deterministic under scroll. |
| `:887-889` | Particles: `draw_circle(world_to_screen(Vector2(pt["x"], pt["y"])), ...)` with `is_offscreen()` check. |
| `:890-917` | Entities: `var center := entity_screen_center(e)`, cull, then **keep the whole `match e.kind` block and all `Renderer` calls unchanged** — they all take an already-screen-space `center`. Boss HP bar (`:915-917`) uses `cx/cy` derived from that center, so it moves with the boss. **Fix `Renderer.draw_coin`:** `Renderer.gd:327` uses `sin(t * 5.0 + center.x)` for wobble; with a moving camera the coin wobble would animate with scrolling. Change to `func draw_coin(c: CanvasItem, center: Vector2, t: float, phase: float = 0.0)` and `var wob := sin(t * 5.0 + phase) * 0.3`; call with `phase = e.px` from `FaithfulMain.gd:911-912`. |
| `:919-930` | Hazard tint: `Rect2(0, 30, cols*CELL, board_h-30)` → `Rect2(0.0, 30.0, view_size.x, view_size.y - 30.0)`. It becomes a screen-space atmospheric overlay (correct — hazards are per area, not per tile). |
| `:932-933` | Top bar: `Rect2(0, 0, cols*CELL, 30)` → `Rect2(0, 0, view_size.x, 30)`. |
| `:934-951` | Arcade HUD: `bx: int = cols*CELL - 250` → `float(view_size.x) - 250.0` (`:942`); bottom labels at `board_h - 6` → `view_size.y - 6` (`:944`, `:947`, `:950`); `cols*CELL*0.35` → `view_size.x * 0.35` (`:950`). Text x/y for TIME/KEYS/SCORE (`:939-941`) are left-anchored and unchanged. |
| `:952-970` | Battle HUD: stage name x `cols*CELL - 240` → `view_size.x - 240` (`:956`); player cards y `board_h - 26`, `board_h - 10`, `board_h + 4` → `view_size.y - 26`, `view_size.y - 10`, `view_size.y + 4` (`:961`, `:963`, `:968`). Note `:968` currently draws *below* the board bottom (`board_h + 4`), invisible; with `view_size.y + 4` it stays just off-screen. Move it to `view_size.y - 38` if the AI style name should be visible. |
| `:971-973` | Invincible label: x `cols*CELL - 160` → `view_size.x - 160`, y `board_h - 26` → `view_size.y - 26`. |
| `:974-976` | Center message: x/y `cols*CELL*0.18`, `rows*CELL*0.45` → `view_size.x * 0.18`, `view_size.y * 0.45`. |
| **append** | `if show_minimap: draw_minimap(f)` (after the HUD, so it overlays). |

Nothing in `Renderer.gd` other than `draw_solid` parity and `draw_coin` phase needs changing: every other `draw_*` method receives a `center: Vector2` and is agnostic to world vs screen.

---

## 6. Minimap (toggle + draw)

### 6.1 Toggle key

`_input()` at `FaithfulMain.gd:186-296` uses `KEY_F1` (`:211-213`), `KEY_F9` (`:214-216`), `KEY_M` for mode switch (`:289-293`), `KEY_R` restart (`:288`), `SHIFT` mount (`:281`), `E` remote (`:282-286`), `SPACE/ENTER` bomb (`:280`), `ESCAPE` pause (`:287`). `KEY_TAB` is free. Insert immediately after the F9 block (`FaithfulMain.gd:216`), i.e. after the `if not (event is InputEventKey) or not event.pressed: return` gate at `:208-209`:

```gdscript
    if k == KEY_TAB:
        if screen in ["playing", "final_boss", "paused", "gameover", "victory"]:
            show_minimap = not show_minimap
            queue_redraw()
            get_viewport().set_input_as_handled()   # avoid focus traversal
        return
```

`k` is already declared at `FaithfulMain.gd:210`. Do not use `KEY_M` (occupied at `:289`) or `KEY_C` (character/gallery selector at `:248`, `:261`). Optional: add a one-line hint to the HUD, e.g. `draw_string(f, Vector2(view_size.x - 60, view_size.y - 6), "TAB: MAP", ...)`.

### 6.2 `draw_minimap(f: Font) -> void`

Placement: top-right, below the 30px HUD bar. Geometry:

```gdscript
func draw_minimap(f: Font) -> void:
    var max_w: float = minf(MINIMAP_MAX_W, view_size.x * 0.30)
    var max_h: float = minf(MINIMAP_MAX_H, view_size.y * 0.42)
    var s: float = minf(max_w / float(cols), max_h / float(rows))
    var mw: float = float(cols) * s
    var mh: float = float(rows) * s
    var o: Vector2 = Vector2(view_size.x - mw - MINIMAP_PAD, MINIMAP_TOP)

    draw_rect(Rect2(o, Vector2(mw, mh)), Color(0.02, 0.03, 0.06, 0.78), true)
    draw_rect(Rect2(o, Vector2(mw, mh)), Color(0.75, 0.80, 0.90, 0.85), false, 1.0)

    # Tiles — iterate the WHOLE grid; this is the point of the minimap.
    for y in range(rows):
        for x in range(cols):
            var c: int = grid[y][x]
            if c == EMPTY:
                continue
            var col: Color = Color(0.45, 0.50, 0.60, 0.85) if c == SOLID else Color(0.60, 0.42, 0.20, 0.85)
            draw_rect(Rect2(o + Vector2(float(x), float(y)) * s, Vector2(s, s)), col, true)

    # Current local view rectangle (world pixels -> minimap pixels).
    var view_tl: Vector2 = Vector2(cam_top_left.x / CELL * s, cam_top_left.y / CELL * s)
    var view_sz: Vector2 = Vector2(view_size.x / CELL * s, view_size.y / CELL * s)
    view_tl.x = clampf(view_tl.x, 0.0, mw); view_tl.y = clampf(view_tl.y, 0.0, mh)
    view_sz.x = minf(view_sz.x, mw - view_tl.x); view_sz.y = minf(view_sz.y, mh - view_tl.y)
    draw_rect(Rect2(o + view_tl, view_sz), Color.WHITE, false, 1.5)

    # Dots. gx/gy are world grid coords — no world_to_screen() here.
    for e in entities:
        if not e.alive:
            continue
        var p: Vector2 = o + Vector2(float(e.gx) + 0.5, float(e.gy) + 0.5) * s
        var dot := 3.0
        var col := Color.WHITE
        match e.kind:
            "player":
                dot = 4.0
                col = player_color(e)          # FaithfulMain.gd:986-992
            "enemy":  col = Color(0.95, 0.25, 0.25)
            "bomb":   col = Color(1.0, 0.85, 0.20)
            "blast":  col = Color(1.0, 0.50, 0.10)
            "boss":   dot = 6.0; col = Color(0.75, 0.30, 0.90)
            "crystal": dot = 5.0; col = Color(0.30, 0.95, 1.0)
            "powerup", "egg": col = Color(0.40, 1.0, 0.60)
            _: continue
        draw_circle(p, dot, col, true)

    draw_string(f, o + Vector2(0.0, -4.0), "MAP - TAB",
        HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.9, 0.6))
```

Notes:

* Up to `64*48 = 3072` small `draw_rect` calls only while toggled on — acceptable, but if profiling flags it, bake the static grid into an `ImageTexture` on rebuild (`Image.create(cols, rows, false, Image.FORMAT_RGBA8)` + `ImageTexture.create_from_image`, cached in a `var minimap_texture`) and draw it with one `draw_texture_rect`. Keep dots dynamic.
* Draw order: world → HUD → minimap. The view rectangle makes the "local view inside the large world" legible.
* `player_color(e)` at `:986-992` works in arcade too (returns default blue); it only iterates `net.slots` in battle.

---

## 7. Bigger safe spawn zones

### 7.1 Arcade (`build_section()`, `FaithfulMain.gd:354-426`)

Current safe corner: `:378` `if (x <= 2 and y <= 2) or grid[y][x] != EMPTY: continue`. But the base grid at `:369-370` makes every even/even cell `SOLID`, so `(2,2)` is a pillar — the "safe zone" is only 3 open cells. Fix by **explicitly clearing a rectangle before soft-block placement**:

* After the base grid loop (`:364-373`) and before the soft-block loop (`:376-381`), insert:
  ```gdscript
  clear_safe_zone(Rect2i(1, 1, SAFE_CLEAR_W, SAFE_CLEAR_H))
  ```
  ```gdscript
  func clear_safe_zone(rect: Rect2i) -> void:
      for y in range(rect.position.y, rect.position.y + rect.size.y):
          for x in range(rect.position.x, rect.position.x + rect.size.x):
              if y > 0 and y < rows - 1 and x > 0 and x < cols - 1:
                  grid[y][x] = EMPTY
  ```
* Change the soft-block skip at `:378` from `(x <= 2 and y <= 2)` to `(x <= SAFE_CLEAR_W and y <= SAFE_CLEAR_H)` (defensive even though the cells are now `EMPTY`).
* Change the enemy-spawn exclusion at `:412` from `(px <= 2 and py <= 2)` to `(px <= SAFE_CLEAR_W and py <= SAFE_CLEAR_H)` so no enemy spawns in the bubble.
* Result: a 5x5 open corner (cells 1..5 in both axes) with outer walls at row/col 0. A blast of `blast_range = 2` from `(1,1)` covers `(1,2),(1,3),(2,1),(3,1)`; `(3,3)`/`(4,4)` are safe → the player can place a bomb and retreat. If more room is wanted, `SAFE_CLEAR_W/H = 6` works with the same code.
* Enemy count at `:406` (`count = 4 + stage_index + area_index`, max ~10) is too sparse on a 48x32/64x48 board. Scale it:
  ```gdscript
  var count: int = 8 + 2 * stage_index + 2 * area_index + int(cols * rows / 512)
  ```
  (adds ~3–6 enemies; keeps the roster cycling at `:408`).

### 7.2 Battle (`build_battle()`, `FaithfulMain.gd:444-493`)

Current corners (`:467-472`) clear a **single cell** each. Replace with mirrored safe rectangles:

```gdscript
var starts := [Vector2i(1, 1), Vector2i(cols - 2, 1),
               Vector2i(1, rows - 2), Vector2i(cols - 2, rows - 2)]
for i in range(status_data["players"]):
    var s: Vector2i = starts[i]
    var sx: int = 1 if i % 2 == 0 else cols - 1 - SAFE_CLEAR_W
    var sy: int = 1 if i < 2 else rows - 1 - SAFE_CLEAR_H
    clear_safe_zone(Rect2i(sx, sy, SAFE_CLEAR_W, SAFE_CLEAR_H))
    ...  # existing Entity creation at :473-486 unchanged
```

Place this **after** the soft-block loop (`:462-465`) so soft blocks cannot re-fill the corners, and keep `grid[s.y][s.x] = EMPTY` (`:472`) if desired (redundant but harmless). AI opponents created at `:482-485` now start with an escape lane, which directly addresses the "cramped for good AI" complaint.

### 7.3 Final boss (`build_final_boss()`, `FaithfulMain.gd:1144-1163`)

After the base grid loop (`:1149-1158`) and before `player = Entity.new(...)` (`:1159`), call `clear_safe_zone(Rect2i(1, 1, SAFE_CLEAR_W, SAFE_CLEAR_H))`. The boss at `(cols/2, rows/2)` (`:431`) is now far away; that is fine for a large world, and the minimap shows where it is.

---

## 8. Battle AI verification (no coordinate refactor needed — with two scaling fixes)

**Verified:** `BattleAI.gd` operates exclusively in grid coordinates:

* `think()` reads `me.gx/me.gy` (`:57`), ctx `grid/entities/cols/rows` (`:52-55`).
* `_danger_map()` expands bombs in integer cells with `cols/rows` bounds (`:97-119`).
* `_passable()` (`:122-126`), BFS `_step_toward()` (`:129-164`), `_nearest_safe()` (`:167-185`), `_random_dir()` (`:188-195`) are all grid-only.
* Goal helpers (`:199-274`) use Manhattan distance on `gx/gy` and grid indices.
* `_should_bomb()` (`:277-320`) uses `here` and grid cells.

The ctx built at `FaithfulMain.gd:590` — `{"grid": grid, "entities": entities, "cols": cols, "rows": rows}` — is unchanged, so larger `cols/rows` values flow through automatically. **Do not convert AI to pixel coordinates.**

Two things **do** break at large scale:

1. **BFS guards are too small.** `_step_toward()` uses `guard < 600` (`BattleAI.gd:140`) and `_nearest_safe()` `guard < 400` (`:174`). On a 48x32 grid the BFS frontier can exceed those before reaching a goal, producing `Vector2.ZERO` (AI freezes). Change both to `min(cols * rows, 3000)` (computed from the ctx values, not hardcoded). Also cap the search radius around `me` if profiling shows cost: add a check `if absi(nxt.x - from.x) + absi(nxt.y - from.y) > 24: continue` inside the neighbor loop at `:147-154`.
2. **Danger map over the whole world.** With more bombs, `_danger_map()` (`:97-119`) grows. Add an optional locality filter:
   ```gdscript
   func _danger_map(entities: Array, grid: Array, cols: int, rows: int,
           origin: Vector2i = Vector2i(-1, -1), radius: int = 16) -> Dictionary:
   ```
   and at the top of the bomb loop skip if `origin != Vector2i(-1,-1)` and Manhattan distance from `origin` to `e.gx/e.gy > radius`. Update the call at `BattleAI.gd:56` to `_danger_map(entities, grid, cols, rows, here)` — but move `var here := Vector2i(me.gx, me.gy)` (current `:57`) **above** that call. Distant bombs cannot threaten the AI immediately; chain reactions are handled by the timer-based logic in `FaithfulMain.gd:1180-1182`.

`FaithfulMain.update_enemy()` (`:1001-1034`) also uses grid coords (`target.gx - e.gx` at `:1020`); it needs no coordinate change. With a larger world its chase may take longer to reach the player — acceptable, and the minimap keeps the player visible.

---

## 9. Other large-world breakages to fix in the same pass

| Risk | Location | Fix |
|---|---|---|
| Boss volley spans the **entire** world | `FaithfulMain.gd:1106-1115`: attack 1 loops `for x in range(1, cols-1)` (62 blast entities at 64 wide); attack 2 loops all `y` | Loop only a window around the player: `var lo := maxi(1, player.gx - BOSS_ATTACK_SPAN/2)`, `var hi := mini(cols-2, player.gx + BOSS_ATTACK_SPAN/2)` (and analogous `lo_y/hi_y` for attack 2), clamp `gap_col/gap_row` (`:1102-1103`) into `[lo,hi]`. Keep the safe gap. Attack 3 (`:1116-1119`) unchanged. |
| Crystal → coin explosion floods the entity list | `FaithfulMain.gd:1210-1215` converts every `SOFT` cell; on 48x32 that's ~600 coins; `check_pickup()` (`:1257-1281`) iterates `entities.duplicate()` per player step | Add `var made := 0` and `if made >= MAX_COIN_BURST: break` after appending, or convert only the nearest 40 soft cells to the crystal. `coin_timer` at `:1216` unchanged. |
| Root `position` shake broke mouse input and HUD | `FaithfulMain.gd:562` | Removed; shake goes through `shake_offset` in `_update_camera()` (§3.2). |
| Brick pattern pops while scrolling | `Renderer.gd:97` | Pass `gy` into `draw_solid()` (§5.2). |
| Coin wobble tied to screen x | `Renderer.gd:327` | Pass `phase = e.px` into `draw_coin()` (§5.2). |
| Tile/floor speckles | `Renderer.gd:60-73` | Already uses `gx/gy` — no change. |
| `entity_at*` linear scans | `FaithfulMain.gd:618-648`, called from `can_enter()` `:645`, `update_player()` `:717/:729/:741`, `detonate()` `:1180` | With a few hundred entities this is still fine. If profiling complains, add `var entity_cells: Dictionary` keyed by `Vector2i(e.gx,e.gy)`, rebuilt at the end of `update_entities()` (`:773-776`); keep the current API. Do **not** make it camera-dependent. |
| `check_enemy_contact()` O(n²) with `duplicate()` | `FaithfulMain.gd:1041-1077` | Add a cheap `absi(victim.gx - blast.gx) > 1 or absi(victim.gy - blast.gy) > 1: continue` guard before pixel checks; same for enemy-vs-player at `:1072-1077`. |
| Camera follows a dead player | `FaithfulMain.gd:599` / player replacement on rebuild | `_update_camera()` checks `player != null and player.alive`; builders call `snap_camera_to(player)` (§3.3). |
| Headless tests with zero-size viewport | `_on_viewport_resized()` | Falls back to `Vector2(1280,660)` (§3.5). |

---

## 10. Tests and other callers — what to update (no source edits in this task)

Existing tests that will be affected:

* **`test_faithful.gd:13`** — `assert(g.cols == 32 and g.rows == 13, "arcade starts WIDE")` will fail after §1. Update to
  `assert(g.cols == FaithfulData.WORLD_LARGE.x and g.rows == FaithfulData.WORLD_LARGE.y, "arcade starts large world")`.
* **`test_faithful.gd:91`** — `var ctx := {"grid": g.grid, "entities": g.entities, "cols": g.cols, "rows": g.rows}` remains valid; the AI consumes the new `cols/rows` automatically. `:94` `brain.think(enemy, ctx, 0.5)` should now return a decision even at large sizes because of §8 guard fixes; add an assertion that `decision["dir"]` is one of the four cardinal vectors if desired.
* **`test_faithful.gd:17-21`** — progression loop uses `pending_advance`; camera snapping in builders does not change it. `boss_entity.data["hp"]=0` / `screen="victory"` (`:24-25`) still work.
* **`test_faithful.gd:28-35`** — battle restart uses `net.player_count()`; unchanged (starts are still the four corners, just with cleared rectangles).
* **`test_faithful.gd:44-48, 54-59`** — contact tests place entities at `g.player.gx/gy`; unchanged (grid coords).
* **`test_faithful.gd:63-75`** — bomb-while-moving; unchanged.
* **`test_smoke.gd:16-18`** — clears `grid[y][x]` for `y in 1..4, x in 1..5`; valid on any larger grid. `:19-20` sets player to `(1,1)` — now inside the safe zone, more stable than before.
* **`test_min.gd:13`** — prints `g.cols x g.rows`; no assertion, still passes.
* **`test_render.gd`** — renders frames headlessly; `_draw()` now reads `view_size` (fallback 1280x660) and `cam_top_left` (zero before first `_process`), so it still executes. Add a check that no `Renderer` call receives a `null` texture (unchanged behavior).
* **`test_sprites.gd`, `test_speed.gd`, `test_movement.gd`, `test_min2.gd`** — grep showed no `cols/rows/CELL/_draw` usage; no changes expected.
* `Faithful.tscn` — no change (still a bare Node2D; no Camera2D node is added).
* `project.godot:7-16` — no change; keep `canvas_items`/`expand` and `gl_compatibility`. HUD "fill whole window" is achieved via `get_viewport_rect().size`, not by changing stretch mode (changing to `viewport` would alter mouse-coordinate semantics for the menu rects at `FaithfulMain.gd:79-83`).

Manual QA checklist after implementation:

1. Start arcade: camera begins clamped at the top-left safe corner with the whole 5x5 bubble visible; player can place a bomb and run to `(4,4)`.
2. Walk to the far corner: view scrolls smoothly, stops exactly at the world edge (no black border even while shaking).
3. Toggle TAB: minimap shows walls, enemy/bomb dots, view rectangle, and updates as the camera moves; TAB does nothing on menus.
4. Resize the window: HUD, backdrop, and minimap re-anchor to the new viewport; menu buttons still respond to the mouse.
5. Battle with 3 AI: opponents path across the large arena without freezing; bombs detonate and AI dodges; `test_faithful.gd` AI decision assertion passes.
6. Boss fight: volleys cover ~11 cells, not the whole world; crystal break spawns at most `MAX_COIN_BURST` coins.

---

## 11. Suggested edit order (dependency-safe)

1. `FaithfulData.gd`: add `WORLD_LARGE/WORLD_HUGE`, `world_size()`, `battle_world_size()` (§1).
2. `FaithfulMain.gd`: add constants/state (§2) and camera/culling helpers (§3-§4).
3. `FaithfulMain.gd`: add `_on_viewport_resized()` hook in `_ready()` (§3.5); remove `position = ...` shake at `:562`; add `_update_camera()` call at `:603`.
4. Builders: switch sizes (§1.2), add `clear_safe_zone()` calls (§7), `snap_camera_to(player)` at builder ends (§3.3).
5. `Renderer.gd`: `draw_solid(..., gy)` parity fix and `draw_coin(..., phase)` fix (§5.2).
6. Rewrite `_draw()`/`draw_gameplay()` (§5) — the biggest edit; do it last among draw changes so all helpers exist.
7. Add `_input()` TAB toggle and `draw_minimap()` (§6).
8. `BattleAI.gd`: guards + optional local danger map (§8).
9. `FaithfulMain.gd`: boss volley cap and coin burst cap (§9).
10. Update `test_faithful.gd:13` expectation (§10) and run all `test_*.gd` headless, plus `F9` visual screenshots at two window sizes.
