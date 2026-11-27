extends Node2D
## Faithful full-game controller: exact Mega Bomberman mechanics/progression
## with our own original art and a modernised presentation.

const CELL := 40

# --- Local-view camera / culling tuning -----------------------------------
const VIEW_MARGIN := 1              # tiles of culling overscan on each side
const CULL_MARGIN := CELL * 1.5     # px overscan for 48px sprites / boss bar
const CAMERA_SMOOTH := 10.0         # exponential follow rate, 1/second
const SAFE_CLEAR_W := 7             # generous spawn bubble: room to react
const SAFE_CLEAR_H := 7
const BLOCK_RESPAWN_INTERVAL := 10.0
const BLOCK_RESPAWN_WARNING := 1.0
const SUPPORT_RESPAWN := 8.0
const PLAYER_AUTO_FUSE := 3.5       # innate manual trigger safety fuse
const STAGE_LIVES_BONUS := 1

enum SupportRole { HUNTER, BREAKER, SCAVENGER, GUARD }
const SUPPORT_ROLE_NAMES := ["HUNTER", "BREAKER", "SCAVENGER", "GUARD"]
const MINIMAP_MAX_W := 320.0
const MINIMAP_MAX_H := 220.0
const MINIMAP_PAD := 8.0
const MINIMAP_TOP := 38.0           # below the 30px HUD bar
const BOSS_ATTACK_SPAN := 11        # max blast cells per boss volley
const MAX_COIN_BURST := 40          # cap the crystal -> coin conversion

# Gallery grid. 10 columns x 8 rows = 80 slots, so the whole roster (75+
# sheets) is visible at once with no hidden rows and no scrolling.
const GALLERY_COLS := 10
const GALLERY_BOX_W := 96.0
const GALLERY_BOX_H := 68.0
const GALLERY_START_X := 20.0
const GALLERY_START_Y := 78.0
const GALLERY_VISIBLE_ROWS := 8

const EMPTY := 0
const SOLID := 1
const SOFT := 2
const BOMB_CELL := 3
const CRYSTAL_CELL := 4

var dying := false
var death_timer := 0.0
var screen := "title"       # title / mode / arena / playing / paused / gameover / victory
var mode := "arcade"        # arcade / battle
var area_index := 0
var stage_index := 0
var section_index := 0
var lives := 3
var score := 0
var high_score := 0
var level := 1
var message := ""
var message_timer := 0.0
var pending_rebuild := false
var pending_advance := false

var grid: Array = []
var cols: int = 16
var rows: int = 13
var entities: Array[Entity] = []
var player: Entity
var boss_entity: Entity

var max_bombs := 1
var blast_range := 2
var move_speed := 7.0
var invincible := 0.0
var enemy_freeze := 0.0
var crystal_broken := false
var coin_timer := 0.0
var stage_time := 300.0
var round_time := 180.0

var move_vec := Vector2i.ZERO
var touch_move := Vector2i.ZERO
var want_bomb := false
var want_mount_action := false
var touch_mount_consumed := false
var touch_bomb_consumed := false

var touch_layer: CanvasLayer
var audio: Node
var renderer: Renderer
var cc0: CC0Assets
var powerups: PowerUpSystem
var disease: DiseaseSystem
var boss_system: BossSystem
var mount_system: MountSystem
var net: LocalMultiplayer
var anim_player: AnimPlayer
var anim_blast: AnimPlayer
var anim_bomb: AnimPlayer

var shake := 0.0
var particles: Array = []
var status_data := {"wins": 1, "stage": 0, "players": 1}
var roster_names: Array[String] = ["hero_human", "hero_knight"]
var battle_character: int = 0
var battle_opponents: int = 0
var ai_timers: Array[float] = []
var ai_brains: Array[BattleAI] = []
var gallery_index: int = 0
var gallery_return: String = "title"
var gallery_for_arcade: bool = false   # gallery acts as arcade character select
var gallery_scroll: int = 0            # first visible gallery row
var menu_hover: int = -1   # -1/0/1 for the two landing-page buttons
var landing_texture: Texture2D

# Virtual camera (draw-path only; simulation stays in world coordinates).
var cam_center: Vector2 = Vector2.ZERO     # clamped, UNSHAKEN, world pixels
var cam_top_left: Vector2 = Vector2.ZERO   # cam_center + shake - view_size/2
var shake_offset: Vector2 = Vector2.ZERO
var view_size: Vector2 = Vector2(1280, 660)
var world_w: float = 0.0                   # cols * CELL
var world_h: float = 0.0                   # rows * CELL
var show_minimap: bool = false             # TAB toggle
var minimap_texture: Texture2D             # baked static walls/blocks
var active_theme: Dictionary = {}          # unused by the redesign; kept for battle
var stage_cfg: Dictionary = {}
var marked: Entity                         # kill to clear the stage
var defeated_rivals: Array[String] = []
var supports: Array[Entity] = []            # persistent recruits
var support_roles: Array[int] = []
var support_respawn: Array = []             # [{entity,timer}]
var rival_brains: Array = []                # BattleAI per rival
var support_brain: BattleAI                 # shared pathfinder for recruits
var life_snapshot: int = 3
var pending_blocks: Array = []              # [{x,y,timer}]
var reverse_timer: float = 0.0
var recruit_candidates: Array[String] = []
var recruit_index: int = 0
var recruit_role: int = 0
var stage_cleared: bool = false
var stage_elapsed: float = 0.0
# Button regions in viewport coords (1280x660), measured from the 1672x941
# "Explosive Pixel Battle Royale" homepage. Only Arcade and Battle exist;
# character selection happens after either choice.
var menu_button_rects: Array[Rect2] = [
	Rect2(421, 361, 440, 82),   # ARCADE MODE
	Rect2(419, 454, 444, 88),   # BATTLE MODE
]


func _init() -> void:
	# Systems are created here so the game works even before _ready runs.
	renderer = Renderer.new(); cc0 = CC0Assets.new()
	renderer.gemini = GeminiArt.new()
	landing_texture = load("res://assets/landing_menu_1280.png") as Texture2D
	if landing_texture == null:
		push_warning("landing_menu.png failed to load")
	roster_names.clear()
	var preferred := ["robot_hero", "space_pirate", "frog_knight", "hero_human", "hero_knight"]
	for n in preferred:
		if renderer.gemini.sheets.has(n):
			roster_names.append(n)
	var others: Array[String] = []
	for k in renderer.gemini.sheets.keys():
		var s: String = str(k)
		if not preferred.has(s):
			others.append(s)
	others.sort()
	for n in others:
		roster_names.append(n)
	powerups = PowerUpSystem.new(); disease = DiseaseSystem.new()
	boss_system = BossSystem.new(); mount_system = MountSystem.new()
	support_brain = BattleAI.new(BattleAI.Style.BALANCED)
	net = LocalMultiplayer.new(); net.auto_poll = true; net.assign_gamepads()
	anim_player = AnimPlayer.new(); anim_blast = AnimPlayer.new(); anim_bomb = AnimPlayer.new()
	anim_player.set_frames([{"duration": 8.0, "tile": "w0"}, {"duration": 8.0, "tile": "w1"},
		{"duration": 8.0, "tile": "w2"}, {"duration": 8.0, "tile": "w3"}])
	anim_blast.set_frames([{"duration": 3.0, "tile": "b0"}, {"duration": 3.0, "tile": "b1"},
		{"duration": 3.0, "tile": "b2"}, {"duration": 3.0, "tile": "b3"}])
	anim_bomb.set_frames([{"duration": 14.0, "tile": "s0"}, {"duration": 14.0, "tile": "s1"}])
	screen = "title"


func _ready() -> void:
	randomize()
	audio = AudioStub.new(); add_child(audio)
	setup_touch_controls()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


# ---------------------------------------------------------------- menus ----
func setup_touch_controls() -> void:
	# PC build: no on-screen touch buttons (they clutter the demo).
	# Keyboard-only navigation. Touch can be re-enabled by restoring the
	# button block below.
	pass


func touch_confirm() -> void:
	match screen:
		"title": open_arcade_character_select()
		"character": start_arcade()
		"arena": start_battle()
		"gallery": confirm_gallery()
		"gameover":
			if mode == "arcade": open_arcade_character_select()
			else: screen = "arena"
		"victory": screen = "title"
		"paused": screen = "playing"


func touch_battle() -> void:
	if screen == "title":
		reset_session("battle"); screen = "arena"


func touch_gallery() -> void:
	if screen == "title":
		gallery_for_arcade = false
		gallery_return = "title"
		gallery_index = battle_character
		focus_gallery_selection()
		screen = "gallery"


func touch_back() -> void:
	if screen == "arena" or screen == "character" or screen == "gallery": screen = "title"
	elif screen == "paused": screen = "playing"


func open_arcade_character_select() -> void:
	## Title -> character gallery -> game. No intermediate mode screen.
	reset_session("arcade")
	gallery_for_arcade = true
	gallery_return = "title"
	gallery_index = battle_character
	focus_gallery_selection()
	screen = "gallery"


func confirm_gallery() -> void:
	battle_character = gallery_index
	if gallery_for_arcade:
		gallery_for_arcade = false
		start_arcade()
	else:
		screen = gallery_return


func gallery_max_scroll() -> int:
	var total_rows: int = ceili(float(roster_names.size()) / float(GALLERY_COLS))
	return maxi(0, total_rows - GALLERY_VISIBLE_ROWS)


func ensure_gallery_visible() -> void:
	gallery_scroll = clampi(gallery_scroll, 0, gallery_max_scroll())
	var row: int = gallery_index / maxi(1, GALLERY_COLS)
	if row < gallery_scroll:
		gallery_scroll = row
	elif row >= gallery_scroll + GALLERY_VISIBLE_ROWS:
		gallery_scroll = row - GALLERY_VISIBLE_ROWS + 1
	gallery_scroll = clampi(gallery_scroll, 0, gallery_max_scroll())


func focus_gallery_selection() -> void:
	gallery_scroll = clampi(gallery_index / maxi(1, GALLERY_COLS) - GALLERY_VISIBLE_ROWS / 2,
		0, gallery_max_scroll())


func _release(d: Vector2i) -> void:
	if touch_move == d:
		touch_move = Vector2i.ZERO


func make_button(text: String, pos: Vector2, sz: Vector2, down: Callable, up: Callable) -> void:
	var b := Button.new()
	b.text = text; b.position = pos; b.custom_minimum_size = sz; b.size = sz
	b.modulate = Color(1, 1, 1, 0.85 if OS.has_feature("mobile") else 0.55)
	touch_layer.add_child(b)
	b.button_down.connect(down); b.button_up.connect(up)


func show_message(text: String, duration: float = 1.2) -> void:
	message = text; message_timer = duration


func menu_text(title: String, lines: Array[String], y: float, size: int) -> void:
	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(170, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1.0, 0.85, 0.2))
	for i in range(lines.size()):
		draw_string(f, Vector2(190, y + 46 + i * 34), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


# ------------------------------------------------------- camera / culling ---
## Entity gx/gy and px/py stay in grid/tile units (WORLD space). Only the draw
## path multiplies by CELL and subtracts cam_top_left. Simulation, collision
## and BattleAI never see screen coordinates.
func draw_menu_backdrop(c: CanvasItem, view: Vector2) -> void:
	## Cover-fit the landing artwork to the WHOLE window (no distortion, no
	## empty bands), then darken it heavily so menus read as one environment
	## instead of a small panel floating on a flat colour.
	if landing_texture == null:
		c.draw_rect(Rect2(Vector2.ZERO, view), Color(0.04, 0.06, 0.11), true)
		return
	var ts := Vector2(float(landing_texture.get_width()), float(landing_texture.get_height()))
	if ts.x <= 0.0 or ts.y <= 0.0:
		c.draw_rect(Rect2(Vector2.ZERO, view), Color(0.04, 0.06, 0.11), true)
		return
	var sc: float = maxf(view.x / ts.x, view.y / ts.y)
	var sz: Vector2 = ts * sc
	var o: Vector2 = (view - sz) * 0.5
	c.draw_texture_rect(landing_texture, Rect2(o, sz), false)
	c.draw_rect(Rect2(Vector2.ZERO, view), Color(0.02, 0.03, 0.07, 0.80), true)


func draw_clean_menu_background(c: CanvasItem, view: Vector2, heading: String) -> void:
	## Dedicated, clean design for selection screens — deliberately NOT the
	## homepage artwork, so these screens read as their own windows.
	c.draw_rect(Rect2(Vector2.ZERO, view), Color(0.05, 0.07, 0.12), true)
	# Faint technical grid.
	var step := 40.0
	var x: float = 0.0
	while x <= view.x:
		c.draw_line(Vector2(x, 0), Vector2(x, view.y), Color(0.12, 0.17, 0.26, 0.30), 1.0)
		x += step
	var y: float = 0.0
	while y <= view.y:
		c.draw_line(Vector2(0, y), Vector2(view.x, y), Color(0.12, 0.17, 0.26, 0.30), 1.0)
		y += step
	# Accent rails.
	c.draw_rect(Rect2(0, 0, view.x, 5), Color(1.0, 0.78, 0.20), true)
	c.draw_rect(Rect2(0, view.y - 4, view.x, 4), Color(1.0, 0.78, 0.20, 0.55), true)
	c.draw_string(ThemeDB.fallback_font, Vector2(24, 40), heading,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1.0, 0.85, 0.2))


func menu_origin() -> Vector2:
	# Menus are authored in a fixed 1280x660 design space. Centre that space in
	# the (possibly expanded) window; mouse hit tests subtract the same offset.
	return (view_size - Vector2(1280, 660)) * 0.5


func world_to_screen(p: Vector2) -> Vector2:
	return p - cam_top_left


func screen_to_world(p: Vector2) -> Vector2:
	return p + cam_top_left


func cell_to_screen(gx: int, gy: int) -> Rect2:
	return Rect2(world_to_screen(Vector2(float(gx) * CELL, float(gy) * CELL)),
		Vector2(CELL, CELL))


func entity_screen_center(e: Entity) -> Vector2:
	return world_to_screen(Vector2(e.px * CELL + CELL * 0.5, e.py * CELL + CELL * 0.5))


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
		var target := Vector2(player.px * CELL + CELL * 0.5, player.py * CELL + CELL * 0.5)
		# Frame-rate independent exponential smoothing.
		cam_center = cam_center.lerp(target, 1.0 - exp(-CAMERA_SMOOTH * delta))
	cam_center = clamp_camera(cam_center)
	shake_offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake * 5.0
	cam_top_left = cam_center + shake_offset - view_size * 0.5
	# Final clamp INCLUDING shake so no black strip can appear at world edges.
	cam_top_left.x = clampf(cam_top_left.x, 0.0, maxf(0.0, world_w - view_size.x))
	cam_top_left.y = clampf(cam_top_left.y, 0.0, maxf(0.0, world_h - view_size.y))
	# Quantise the final draw offset so CC0 tiles do not shimmer while scrolling.
	cam_top_left = cam_top_left.snapped(Vector2.ONE)


func rebuild_minimap_texture() -> void:
	## Bake the static wall/block grid once per level. Drawing 3072 individual
	## rects every frame while the map is open would be wasteful; one textured
	## rect plus dynamic entity dots is much cheaper.
	var img := Image.create(cols, rows, false, Image.FORMAT_RGBA8)
	for y in range(rows):
		for x in range(cols):
			var c: int = grid[y][x]
			var col := Color(0, 0, 0, 0)
			if c == SOLID:
				col = Color(0.45, 0.50, 0.60, 0.85)
			elif c == SOFT:
				col = Color(0.60, 0.42, 0.20, 0.85)
			img.set_pixel(x, y, col)
	minimap_texture = ImageTexture.create_from_image(img)


func snap_camera_to(target: Entity) -> void:
	world_w = float(cols) * CELL
	world_h = float(rows) * CELL
	rebuild_minimap_texture()
	var p: Vector2 = Vector2(target.px * CELL + CELL * 0.5, target.py * CELL + CELL * 0.5)
	cam_center = clamp_camera(p)
	shake_offset = Vector2.ZERO
	cam_top_left = cam_center - view_size * 0.5
	cam_top_left.x = clampf(cam_top_left.x, 0.0, maxf(0.0, world_w - view_size.x))
	cam_top_left.y = clampf(cam_top_left.y, 0.0, maxf(0.0, world_h - view_size.y))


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


func visible_tile_rect() -> Rect2i:
	var tl: Vector2 = cam_top_left / CELL
	var br: Vector2 = (cam_top_left + view_size) / CELL
	var x0: int = clampi(floori(tl.x) - VIEW_MARGIN, 0, cols - 1)
	var y0: int = clampi(floori(tl.y) - VIEW_MARGIN, 0, rows - 1)
	var x1: int = clampi(ceili(br.x) + VIEW_MARGIN, 0, cols - 1)
	var y1: int = clampi(ceili(br.y) + VIEW_MARGIN, 0, rows - 1)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


func is_offscreen(center: Vector2) -> bool:
	return (center.x < -CULL_MARGIN or center.y < -CULL_MARGIN
		or center.x > view_size.x + CULL_MARGIN
		or center.y > view_size.y + CULL_MARGIN)


func clear_safe_zone(rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			if y > 0 and y < rows - 1 and x > 0 and x < cols - 1:
				grid[y][x] = EMPTY


func _input(event: InputEvent) -> void:
	if screen == "title":
		if event is InputEventMouseMotion:
			var mp: Vector2 = (event as InputEventMouseMotion).position - menu_origin()
			menu_hover = -1
			for i in range(menu_button_rects.size()):
				if menu_button_rects[i].has_point(mp):
					menu_hover = i
					break
			queue_redraw()
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var mp: Vector2 = mb.position - menu_origin()
				for i in range(menu_button_rects.size()):
					if menu_button_rects[i].has_point(mp):
						if i == 0: open_arcade_character_select()
						elif i == 1: reset_session("battle"); screen = "arena"
						return
			return
	if screen == "gallery" and event is InputEventMouseButton:
		var mbg := event as InputEventMouseButton
		if mbg.pressed and mbg.button_index == MOUSE_BUTTON_WHEEL_UP:
			gallery_scroll = maxi(0, gallery_scroll - 1)
			queue_redraw(); return
		if mbg.pressed and mbg.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			gallery_scroll = mini(gallery_max_scroll(), gallery_scroll + 1)
			queue_redraw(); return
		if mbg.pressed and mbg.button_index == MOUSE_BUTTON_LEFT:
			var gp: Vector2 = mbg.position
			var ix: int = int(floor((gp.x - GALLERY_START_X) / GALLERY_BOX_W))
			var iy: int = int(floor((gp.y - GALLERY_START_Y) / GALLERY_BOX_H))
			if ix >= 0 and ix < GALLERY_COLS and iy >= 0 and iy < GALLERY_VISIBLE_ROWS:
				var idx: int = (gallery_scroll + iy) * GALLERY_COLS + ix
				if idx < roster_names.size():
					gallery_index = idx
					if mbg.double_click:
						confirm_gallery()
					queue_redraw()
			return
	if not (event is InputEventKey) or not event.pressed:
		return
	var k := (event as InputEventKey).keycode
	# BACKSPACE is the primary "back to menu" key; F1 is reserved by Windows
	# shortcuts on many laptops, so it is kept only as a harmless alternate.
	if k == KEY_BACKSPACE or k == KEY_F1:
		to_main_menu()
		return
	if k == KEY_F9:
		get_viewport().get_texture().get_image().save_png("D:/bomberman clone/godot_view.png")
		return
	if k == KEY_TAB:
		# Menus keep the key for focus traversal; gameplay/minimap screens toggle.
		if screen in ["playing", "final_boss", "paused", "gameover", "victory"]:
			show_minimap = not show_minimap
			queue_redraw()
			get_viewport().set_input_as_handled()
		return
	if screen == "gallery":
		match k:
			KEY_LEFT: gallery_index = (gallery_index + roster_names.size() - 1) % maxi(1, roster_names.size())
			KEY_RIGHT: gallery_index = (gallery_index + 1) % maxi(1, roster_names.size())
			KEY_UP: gallery_index = (gallery_index + roster_names.size() - GALLERY_COLS) % maxi(1, roster_names.size())
			KEY_DOWN: gallery_index = (gallery_index + GALLERY_COLS) % maxi(1, roster_names.size())
			KEY_PAGEUP: gallery_scroll = maxi(0, gallery_scroll - GALLERY_VISIBLE_ROWS)
			KEY_PAGEDOWN: gallery_scroll = mini(gallery_max_scroll(), gallery_scroll + GALLERY_VISIBLE_ROWS)
			KEY_HOME:
				gallery_index = 0; gallery_scroll = 0
			KEY_END:
				gallery_index = maxi(0, roster_names.size() - 1)
				gallery_scroll = gallery_max_scroll()
			KEY_SPACE, KEY_ENTER: confirm_gallery()
			KEY_ESCAPE:
				gallery_for_arcade = false
				screen = gallery_return
		ensure_gallery_visible()
		return
	if screen == "title":
		if k == KEY_SPACE or k == KEY_ENTER:
			open_arcade_character_select()
		elif k == KEY_B:
			reset_session("battle"); screen = "arena"
		return
	if screen == "recruit":
		match k:
			KEY_LEFT: recruit_index = (recruit_index + maxi(1, recruit_candidates.size()) - 1) % maxi(1, recruit_candidates.size())
			KEY_RIGHT: recruit_index = (recruit_index + 1) % maxi(1, recruit_candidates.size())
			KEY_UP: recruit_role = (recruit_role + 3) % 4
			KEY_DOWN: recruit_role = (recruit_role + 1) % 4
			KEY_SPACE, KEY_ENTER: confirm_recruit()
			KEY_ESCAPE: confirm_recruit()
		return
	if screen == "character":
		match k:
			KEY_LEFT, KEY_C: battle_character = (battle_character + roster_names.size() - 1) % maxi(1, roster_names.size())
			KEY_RIGHT: battle_character = (battle_character + 1) % maxi(1, roster_names.size())
			KEY_SPACE, KEY_ENTER:
				start_arcade()
			KEY_ESCAPE: screen = "title"
		return
	if screen == "arena":
		match k:
			KEY_SPACE, KEY_ENTER: start_battle()
			KEY_LEFT: status_data["stage"] = (int(status_data["stage"]) + FaithfulData.BATTLE_STAGES.size() - 1) % FaithfulData.BATTLE_STAGES.size()
			KEY_RIGHT: status_data["stage"] = (int(status_data["stage"]) + 1) % FaithfulData.BATTLE_STAGES.size()
			KEY_UP: battle_opponents = (battle_opponents + 3) % 4
			KEY_DOWN: battle_opponents = (battle_opponents + 1) % 4
			KEY_C: battle_character = (battle_character + 1) % maxi(1, roster_names.size())
			KEY_ESCAPE: screen = "title"
		return
	if screen == "final_boss":
		match k:
			KEY_SPACE, KEY_ENTER: want_bomb = true
			KEY_ESCAPE: screen = "paused"
		return
	if screen == "gameover":
		if k == KEY_R or k == KEY_SPACE:
			if mode == "arcade": start_arcade()
			else: screen = "arena"
		return
	if screen == "victory":
		if k == KEY_SPACE or k == KEY_ENTER:
			screen = "title"
		return
	if screen == "playing":
		match k:
			KEY_SPACE, KEY_ENTER: want_bomb = true
			KEY_SHIFT: want_mount_action = true
			KEY_E:
				# Innate bomb trigger: detonate every bomb the player owns.
				for rb in entities:
					if rb.alive and rb.kind == "bomb" and rb.data.get("owner") == player:
						rb.timer = 0.02
				show_message("TRIGGER!", 0.4)
			KEY_ESCAPE: screen = "paused"
			KEY_R: restart_section()
			KEY_M:
				if mode == "arcade":
					reset_session("battle"); screen = "arena"
				else:
					start_arcade()
	elif screen == "paused":
		if k == KEY_ESCAPE or k == KEY_SPACE:
			screen = "playing"


func reset_session(new_mode: String) -> void:
	## Single cleanup path for every mode transition (F7).
	mode = new_mode
	disease.clear()
	powerups.active.clear()
	powerups.update(0.0)
	mount_system.detach()
	net.slots.clear()
	net.reset()
	invincible = 0.0
	enemy_freeze = 0.0
	coin_timer = 0.0
	crystal_broken = false
	max_bombs = 1
	blast_range = 2
	move_speed = 7.0
	score = 0
	level = 1
	shake = 0.0
	shake_offset = Vector2.ZERO
	cam_center = Vector2.ZERO
	cam_top_left = Vector2.ZERO
	world_w = float(cols) * CELL
	world_h = float(rows) * CELL
	particles.clear()
	# show_minimap is a user preference: deliberately NOT reset here.
	boss_entity = null
	pending_rebuild = false
	pending_advance = false
	# Full reset: recruits and accumulated lives are gone only here.
	stage_index = 0
	section_index = 0
	lives = 3
	life_snapshot = 3
	marked = null
	defeated_rivals.clear()
	supports.clear()
	support_roles.clear()
	support_respawn.clear()
	rival_brains.clear()
	pending_blocks.clear()
	reverse_timer = 0.0
	stage_cleared = false
	recruit_candidates.clear()
	for e in entities:
		e.alive = false
	entities.clear()


func to_main_menu() -> void:
	## BACKSPACE / MENU button: leave any screen and return to the title.
	reset_session("arcade")
	gallery_for_arcade = false
	screen = "title"
	queue_redraw()


func start_arcade() -> void:
	reset_session("arcade")
	area_index = 0; stage_index = 0; section_index = 0
	lives = 3
	show_minimap = true   # new large stages are unusable without it
	screen = "playing"
	build_section()


func start_battle() -> void:
	reset_session("battle")
	screen = "playing"
	build_battle()


func restart_section() -> void:
	screen = "playing"
	build_section()


# ------------------------------------------------------------ level build --
func build_section() -> void:
	mount_system.detach()
	stage_cfg = FaithfulData.arcade_stage(stage_index)
	stage_elapsed = 0.0
	var sz: Vector2i = stage_cfg["size"]
	cols = sz.x; rows = sz.y
	world_w = float(cols) * CELL; world_h = float(rows) * CELL
	grid = []; entities.clear()
	shake = 0.0; particles.clear(); invincible = 0.0; enemy_freeze = 0.0
	stage_time = 300.0; active_theme = {}
	renderer.setup_cc0(cc0, stage_index % 7)

	# Brick stage: border, even/even hard pillars, then sparser soft blocks.
	for y in range(rows):
		var row := []
		for x in range(cols):
			if x == 0 or y == 0 or x == cols - 1 or y == rows - 1:
				row.append(SOLID)
			elif x % 2 == 0 and y % 2 == 0:
				row.append(SOLID)
			else:
				row.append(EMPTY)
		grid.append(row)
	clear_safe_zone(Rect2i(1, 1, SAFE_CLEAR_W, SAFE_CLEAR_H))
	for y in range(1, rows - 1):
		for x in range(1, cols - 1):
			if (x <= SAFE_CLEAR_W and y <= SAFE_CLEAR_H) or grid[y][x] != EMPTY:
				continue
			# Leave an x%3/y%3 corridor lattice open so the board is always
			# connected; without this, random blocks can seal whole regions.
			if x % 3 == 0 or y % 3 == 0:
				continue
			if randf() < 0.65:
				grid[y][x] = SOFT

	player = Entity.new("player", 1, 1)
	player.data["character"] = roster_names[battle_character] if not roster_names.is_empty() else "hero_human"
	player.data["max_bombs"] = 1
	player.data["blast_range"] = 2
	player.data["hp"] = 1
	player.speed = move_speed
	entities.append(player)
	life_snapshot = lives

	# Recruits persist through stage rebuilds and deaths.
	marked = null
	defeated_rivals.clear()
	rival_brains.clear()
	pending_blocks.clear()
	reverse_timer = 0.0
	stage_cleared = false
	support_respawn.clear()
	for i in range(supports.size()):
		var s: Entity = supports[i]
		var sx: int = 1 + (i % 2) * 2
		var sy: int = 1 + (i / 2) * 2
		s.gx = sx; s.gy = sy; s.px = float(sx); s.py = float(sy)
		s.alive = true; s.state = "idle"
		s.data["invincible"] = 1.5
		grid[sy][sx] = EMPTY
		entities.append(s)
		support_respawn.append({"entity": s, "timer": 0.0})

	# Free cells for rivals and fillers.
	var spawn_cells: Array[Vector2i] = []
	for y in range(2, rows - 2):
		for x in range(2, cols - 2):
			if x <= SAFE_CLEAR_W and y <= SAFE_CLEAR_H: continue
			if grid[y][x] != EMPTY or entity_at_any(x, y) != null: continue
			spawn_cells.append(Vector2i(x, y))
	# Never spawn anyone in a sealed pocket — they would just wander forever.
	var reachable: Dictionary = _reachable_cells(Vector2i(1, 1))
	spawn_cells = spawn_cells.filter(func(c): return reachable.has(c))
	spawn_cells.shuffle()

	var rival_count: int = int(stage_cfg["rivals"])
	var tough_count: int = int(stage_cfg["tough"])
	var pool: Array[String] = roster_names.duplicate()
	pool.erase(str(player.data.get("character", "")))
	for s in supports: pool.erase(str(s.data.get("character", "")))
	pool.shuffle()
	var tough_rivals: Array[Entity] = []
	var rival_count_actual: int = 0
	for i in range(mini(rival_count, spawn_cells.size())):
		var cell: Vector2i = spawn_cells[i]
		var char_name: String = pool[i % maxi(1, pool.size())] if not pool.is_empty() else "hero_human"
		var tough: bool = (i < tough_count)
		var r := Entity.new("rival", cell.x, cell.y)
		r.data["character"] = char_name
		r.data["hp"] = 3 if tough else 1
		r.data["tough"] = tough
		r.data["max_bombs"] = 1
		r.blast_range = int(stage_cfg["rival_range"])
		r.data["blast_range"] = r.blast_range
		r.speed = move_speed * (1.5 if tough else 1.0)
		r.timer = randf() * 0.6 + 0.3
		entities.append(r)
		var brain := BattleAI.new((stage_index + i) % 9)
		brain.reset()
		# Bind the brain to the entity: positional indexing breaks when a
		# rival dies and entities[] is compacted.
		r.data["brain"] = brain
		r.data["base_style"] = brain.style
		rival_brains.append(brain)
		rival_count_actual += 1
		if tough: tough_rivals.append(r)
	if tough_rivals.size() > 0:
		marked = tough_rivals[0]
	elif rival_count_actual > 0:
		for e in entities:
			if e.kind == "rival":
				marked = e; break
	if marked != null:
		marked.data["marked"] = true

	# Contact-only fillers with FOV pursuit.
	var filler_count: int = int(stage_cfg["fillers"])
	var filler_roster: Array = FaithfulData.area(mini(stage_index, 4))["enemies"]
	for i in range(mini(filler_count, maxi(0, spawn_cells.size() - rival_count_actual))):
		var cell: Vector2i = spawn_cells[rival_count_actual + i]
		var key: String = filler_roster[i % filler_roster.size()]
		var spec: Dictionary = FaithfulData.ENEMY_TYPES[key]
		var e := Entity.new("enemy", cell.x, cell.y)
		e.variant = int(spec["variant"])
		e.speed = float(spec["speed"])
		e.data["hp"] = int(spec["hp"])
		e.data["ai"] = spec["ai"]
		e.data["type"] = key
		e.data["fov_state"] = "idle"
		e.data["fov_dir"] = Vector2i.RIGHT
		e.timer = randf() * 1.2 + 0.4
		entities.append(e)

	show_message("STAGE %d - %s" % [stage_index + 1, str(stage_cfg["name"])], 1.8)
	snap_camera_to(player)


func spawn_boss(key: String) -> void:
	var spec: Dictionary = FaithfulData.BOSSES[key]
	var bx: int = cols / 2; var by: int = rows / 2
	grid[by][bx] = EMPTY
	boss_entity = Entity.new("boss", bx, by)
	boss_entity.data["hp"] = int(spec["hp"])
	boss_entity.data["max_hp"] = int(spec["hp"])
	boss_entity.data["attacks"] = spec["attacks"]
	boss_entity.data["phases"] = int(spec["phases"])
	entities.append(boss_entity)
	var base_hp: int = int(FaithfulData.BOSSES["apes"]["hp"])
	boss_system.hp_scale = float(int(spec["hp"])) / float(base_hp)
	boss_system.start(1)


func build_battle() -> void:
	renderer.setup_cc0(cc0, 6)   # dedicated battle theme, never the arcade area theme
	active_theme = FaithfulData.map_theme(6)
	round_time = 180.0
	grid = []; entities.clear(); net.reset(); net.slots.clear()
	var st: Dictionary = FaithfulData.BATTLE_STAGES[status_data["stage"] % FaithfulData.BATTLE_STAGES.size()]
	var sz: Vector2i = FaithfulData.battle_world_size(int(status_data["stage"]))
	cols = sz.x; rows = sz.y
	world_w = float(cols) * CELL; world_h = float(rows) * CELL
	for y in range(rows):
		var row := []
		for x in range(cols):
			if x == 0 or y == 0 or x == cols - 1 or y == rows - 1:
				row.append(SOLID)
			elif x % 2 == 0 and y % 2 == 0:
				row.append(SOLID)
			else:
				row.append(EMPTY)
		grid.append(row)
	for y in range(1, rows - 1):
		for x in range(1, cols - 1):
			if grid[y][x] == EMPTY and randf() < float(active_theme.get("density", 0.55)):
				grid[y][x] = SOFT
	status_data["players"] = 1 + battle_opponents
	var starts := [Vector2i(1, 1), Vector2i(cols - 2, 1), Vector2i(1, rows - 2), Vector2i(cols - 2, rows - 2)]
	ai_timers.clear()
	ai_brains.clear()
	for i in range(status_data["players"]):
		var s: Vector2i = starts[i]
		# Each corner gets a 5x5 cleared bubble: enough room to bomb and flee,
		# and enough scope for the COM styles to actually path and dodge.
		var sx: int = 1 if i % 2 == 0 else cols - 1 - SAFE_CLEAR_W
		var sy: int = 1 if i < 2 else rows - 1 - SAFE_CLEAR_H
		clear_safe_zone(Rect2i(sx, sy, SAFE_CLEAR_W, SAFE_CLEAR_H))
		grid[s.y][s.x] = EMPTY
		var pe := Entity.new("player", s.x, s.y)
		pe.speed = move_speed
		pe.data["max_bombs"] = 1; pe.data["blast_range"] = 2
		if i == 0:
			pe.data["character"] = roster_names[battle_character]
		else:
			# Random character AND matching original COM personality.
			var pick: int = randi() % maxi(1, roster_names.size())
			pe.data["character"] = roster_names[pick]
			var brain := BattleAI.new((i - 1 + randi() % 9) % 9)
			ai_brains.append(brain)
			pe.data["ai_style"] = brain.style
			pe.data["ai_name"] = BattleAI.STYLE_NAMES[brain.style]
		entities.append(pe); net.add_player(pe)
		ai_timers.append(0.0)
	net.assign_gamepads()
	player = entities[0]
	# Random starting disease.
	var dis: int = randi() % 10
	disease.apply(dis, 12.0)
	show_message("BATTLE: " + str(st["name"]), 1.5)
	snap_camera_to(player)


# ------------------------------------------------------------------ loop ---
func _process(delta: float) -> void:
	match screen:
		"title", "character", "gallery", "arena", "recruit", "paused", "gameover", "victory":
			want_bomb = false; want_mount_action = false
			queue_redraw(); return
		"playing", "final_boss":
			pass

	if pending_advance:
		pending_advance = false
		advance_stage()
		queue_redraw(); return
	if pending_rebuild:
		pending_rebuild = false
		build_section()
		queue_redraw(); return

	if renderer == null or powerups == null or disease == null:
		return
	renderer.tick(delta)
	powerups.update(delta)
	disease.update(delta)
	if disease.consume_location_swap():
		var swappers: Array[Entity] = []
		for pe in entities:
			if pe.alive and pe.kind == "player":
				swappers.append(pe)
		if swappers.size() >= 2:
			var a: Entity = swappers[0]
			var b: Entity = swappers[1]
			for se in [a, b]:
				se.state = "idle"; se.data["target"] = null; se.data["move_t"] = 0.0
			var ag: Vector2i = Vector2i(a.gx, a.gy)
			a.gx = b.gx; a.gy = b.gy; b.gx = ag.x; b.gy = ag.y
			a.px = float(a.gx); a.py = float(a.gy)
			b.px = float(b.gx); b.py = float(b.gy)
			show_message("LOCATION SWAP!", 1.0)
	enemy_freeze = maxf(0.0, enemy_freeze - delta)
	invincible = maxf(0.0, invincible - delta)
	if mode == "arcade" and (screen == "playing" or screen == "final_boss"):
		stage_time -= delta
		stage_elapsed += delta
		reverse_timer = maxf(0.0, reverse_timer - delta)
		if stage_time <= 0.0:
			stage_time = 300.0
			lives = life_snapshot
			if screen == "final_boss": build_final_boss()
			else: build_section()
			show_message("TIME - STAGE RESET", 1.2)
	else:
		round_time -= delta
		if round_time <= 0.0:
			var alive_count := 0
			var winner_slot := -1
			for i in range(net.player_count()):
				var s: Dictionary = net.slots[i]
				if bool(s.get("alive", true)):
					alive_count += 1
					winner_slot = i
			if alive_count == 1:
				show_message("PLAYER %d WINS!" % (winner_slot + 1), 9999.0)
			else:
				show_message("DRAW!", 9999.0)
			screen = "gameover"
	message_timer = maxf(0.0, message_timer - delta)
	shake = maxf(0.0, shake - delta * 2.5)
	# Shake now lives in cam_top_left (see _update_camera); root position must
	# stay Vector2.ZERO so the menu mouse rects remain correct.
	for p in particles:
		p["x"] += p["vx"] * delta; p["y"] += p["vy"] * delta; p["life"] -= delta
	particles = particles.filter(func(p): return p["life"] > 0.0)
	anim_player.update(delta); anim_blast.update(delta); anim_bomb.update(delta)

	move_vec = read_held_direction()
	if mode == "battle":
		net.update(delta)
		if touch_move != Vector2i.ZERO or want_bomb or want_mount_action:
			net.set_input(0, touch_move, want_bomb)
			touch_bomb_consumed = want_bomb
			touch_mount_consumed = want_mount_action
		for i in range(net.player_count()):
			var pe: Entity = net.get_entity(i)
			var inp: Dictionary = net.get_input(i)
			var bomb_i: bool = net.consume_bomb(i)
			var mount_i: bool = (touch_mount_consumed if i == 0 else false)
			var d: Vector2i = inp["dir"]
			if i > 0:
				var brain: BattleAI = ai_brains[i - 1] if i - 1 < ai_brains.size() else null
				if brain != null:
					var ctx := {"grid": grid, "entities": entities, "cols": cols, "rows": rows}
					var decision: Dictionary = brain.think(pe, ctx, delta)
					d = decision["dir"]
					bomb_i = decision["bomb"] or bomb_i
				else:
					d = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP][randi() % 4]
			update_player(pe, delta, d, bomb_i, mount_i)
		touch_mount_consumed = false
	else:
		update_player(player, delta, move_vec, want_bomb, want_mount_action)
		if mode == "arcade":
			update_rivals(delta)
			update_supports(delta)
			tick_block_respawn(delta)
	update_entities(delta)
	check_enemy_contact()
	want_bomb = false; want_mount_action = false
	if player != null and player.alive:
		_update_camera(delta)
	else:
		_update_camera(0.0)   # recompute top-left after a resize while frozen
	queue_redraw()


func update_rivals(delta: float) -> void:
	## Rivals use the documented COM personalities. UNO Reverse makes them
	## hunt the marked target instead of the player and supports.
	for e in entities.duplicate():
		if not e.alive or e.kind != "rival": continue
		var brain: BattleAI = e.data.get("brain") as BattleAI
		if brain == null: continue
		var targets: Array = []
		if reverse_timer > 0.0:
			brain.style = BattleAI.Style.AGGRESSIVE
			if marked != null and marked != e and marked.alive:
				targets.append(marked)
			elif player != null and player.alive:
				targets.append(player)
		else:
			brain.style = int(e.data.get("base_style", brain.style))
			if e.data.get("final", false): brain.style = BattleAI.Style.AGGRESSIVE
			# Player is priority one; only nearby recruits distract them.
			if player != null and player.alive: targets.append(player)
			for s in supports:
				if s.alive and absi(s.gx - e.gx) + absi(s.gy - e.gy) <= 12:
					targets.append(s)
		brain.preferred_targets = targets
		var ctx := {"grid": grid, "entities": entities, "cols": cols, "rows": rows}
		var decision: Dictionary = brain.think(e, ctx, delta)
		var d: Vector2i = decision["dir"]
		var bomb: bool = bool(decision["bomb"])
		if bomb:
			# Place the bomb at the current cell BEFORE moving, so the escape
			# direction chosen above is not invalidated by step_move().
			var limit: int = int(e.data.get("max_bombs", 1))
			var active: int = 0
			for o in entities:
				if o.alive and o.kind == "bomb" and o.data.get("owner") == e: active += 1
			if active < limit and entity_at("bomb", e.gx, e.gy) == null:
				var b := Entity.new("bomb", e.gx, e.gy)
				b.timer = 2.0 * disease.roll_bomb_fuse_multiplier()
				b.data["initial_fuse"] = b.timer
				b.data["owner"] = e
				b.data["manual"] = false
				b.data["bomb_fuse"] = b.timer
				var r: int = clampi(int(e.data.get("blast_range", e.blast_range)), 2, int(stage_cfg.get("range_cap", PowerUpSystem.MAX_RANGE)))
				b.blast_range = r
				b.data["blast_range"] = r
				entities.append(b)
				e.data["on_bomb"] = b
				audio.play_sfx("place")
				var danger: Dictionary = brain._danger_map(entities, grid, cols, rows, Vector2i(e.gx, e.gy))
				var esc: Vector2i = _escape_dir(e, danger)
				if esc == Vector2i.ZERO:
					b.alive = false   # cancel the bomb we just placed
					bomb = false
				else:
					d = esc
					e.state = "idle"; e.data["target"] = null; e.data["move_t"] = 0.0
					e.px = float(e.gx); e.py = float(e.gy)
			else:
				bomb = false
		update_player(e, delta, d, false, false)


func update_supports(delta: float) -> void:
	## Recruits follow role-based goals, think on a timer (not every frame),
	## and only bomb when adjacent to a valid target WITH a guaranteed escape.
	for i in range(supports.size()):
		var s: Entity = supports[i]
		if not s.alive:
			var found := false
			for sr in support_respawn:
				if sr["entity"] == s:
					sr["timer"] -= delta
					if sr["timer"] <= 0.0:
						var spot := _free_cell_near(player)
						s.gx = spot.x; s.gy = spot.y
						s.px = float(s.gx); s.py = float(s.gy)
						s.alive = true; s.state = "idle"
						s.data["invincible"] = 1.5
						s.data["ai_timer"] = 0.0
						s.data["bomb_cooldown"] = 1.5
						grid[s.gy][s.gx] = EMPTY
						entities.append(s)
						found = true
					break
			if not found: continue
		if not entities.has(s): entities.append(s)

		s.data["bomb_cooldown"] = maxf(0.0, float(s.data.get("bomb_cooldown", 0.0)) - delta)
		s.data["ai_timer"] = float(s.data.get("ai_timer", 0.0)) - delta
		var d: Vector2i = s.data.get("ai_dir", Vector2i.ZERO)
		if s.data["ai_timer"] > 0.0:
			update_player(s, delta, d, false, false)
			continue
		s.data["ai_timer"] = randf() * 0.16 + 0.12

		var here := Vector2i(s.gx, s.gy)
		var target_cell := Vector2i(-1, -1)
		var role: int = int(s.data.get("role", 0))
		match role:
			SupportRole.HUNTER:
				if marked != null and marked.alive: target_cell = Vector2i(marked.gx, marked.gy)
			SupportRole.BREAKER:
				target_cell = _nearest_soft_cell(here)
			SupportRole.SCAVENGER:
				for p in entities:
					if p.alive and p.kind == "powerup":
						target_cell = Vector2i(p.gx, p.gy); break
			SupportRole.GUARD:
				var near := _nearest_filler(here)
				if near != null: target_cell = Vector2i(near.gx, near.gy)
		var danger: Dictionary = support_brain._danger_map(entities, grid, cols, rows, here)
		if target_cell != Vector2i(-1, -1):
			d = support_brain._step_toward(here, target_cell, s, grid, danger, cols, rows)
		if d == Vector2i.ZERO:
			d = support_brain._random_dir(s, grid, danger, cols, rows)
		s.data["ai_dir"] = d

		var bomb := false
		if float(s.data["bomb_cooldown"]) <= 0.0 and _support_bomb_worthwhile(s, role, danger):
			bomb = true
			s.data["bomb_cooldown"] = 1.2
			var esc: Vector2i = _escape_dir(s, danger)
			if esc != Vector2i.ZERO: d = esc
		update_player(s, delta, d, bomb, false)


func _support_bomb_worthwhile(s: Entity, role: int, danger: Dictionary) -> bool:
	if stage_elapsed < 3.0: return false   # no instant bombs on spawn
	var here := Vector2i(s.gx, s.gy)
	var target_adjacent := false
	var soft_adjacent := false
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = here + d
		if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows: continue
		if grid[c.y][c.x] == SOFT: soft_adjacent = true
		for e in entities:
			if not e.alive: continue
			if e.kind == "rival" or e.kind == "enemy":
				if absi(e.gx - here.x) + absi(e.gy - here.y) <= 2:
					target_adjacent = true
	var want: bool = (role == SupportRole.BREAKER and soft_adjacent) or (
		(role == SupportRole.HUNTER or role == SupportRole.GUARD) and target_adjacent)
	if not want: return false
	var r: int = clampi(int(s.data.get("blast_range", s.blast_range)), 2, 4)
	# A plus-shaped blast covers every neighbour, so search for a real route.
	return support_brain._escape_step(here, danger, r, grid, cols, rows, s.speed) != Vector2i.ZERO


func _escape_dir(e: Entity, danger: Dictionary) -> Vector2i:
	var here := Vector2i(e.gx, e.gy)
	var r: int = clampi(int(e.data.get("blast_range", e.blast_range)), 2, 4)
	return support_brain._escape_step(here, danger, r, grid, cols, rows, e.speed)


func _reachable_cells(start: Vector2i) -> Dictionary:
	## All EMPTY cells connected to `start` through EMPTY cells. Used so no
	## enemy/support can spawn in a sealed pocket it can never leave.
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var guard := 0
	var limit: int = mini(cols * rows, 4000)
	while not queue.is_empty() and guard < limit:
		guard += 1
		var cur: Vector2i = queue.pop_front()
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var c: Vector2i = cur + d
			if seen.has(c) or c.x < 1 or c.y < 1 or c.x >= cols - 1 or c.y >= rows - 1: continue
			if grid[c.y][c.x] != EMPTY: continue
			seen[c] = true
			queue.push_back(c)
	return seen


func _free_cell_near(e: Entity) -> Vector2i:
	if e == null: return Vector2i(1, 1)
	for d in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
			Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var x: int = e.gx + d.x; var y: int = e.gy + d.y
		if x <= 0 or y <= 0 or x >= cols - 1 or y >= rows - 1: continue
		if grid[y][x] == EMPTY and entity_at_any(x, y) == null: return Vector2i(x, y)
	return Vector2i(1, 1)


func _nearest_soft_cell(from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1); var bd: int = 9999
	for y in range(1, rows - 1):
		for x in range(1, cols - 1):
			if grid[y][x] != SOFT: continue
			var d: int = absi(x - from.x) + absi(y - from.y)
			if d < bd: bd = d; best = Vector2i(x, y)
	return best


func _nearest_filler(from: Vector2i) -> Entity:
	var best: Entity = null; var bd: int = 9999
	for e in entities:
		if not e.alive or e.kind != "enemy": continue
		var d: int = absi(e.gx - from.x) + absi(e.gy - from.y)
		if d < bd: bd = d; best = e
	return best


func tick_block_respawn(delta: float) -> void:
	for pb in pending_blocks.duplicate():
		pb["timer"] -= delta
		if pb["timer"] > 0.0: continue
		pending_blocks.erase(pb)
		var x: int = pb["x"]; var y: int = pb["y"]
		if grid[y][x] != EMPTY: continue
		if entity_at_any(x, y) != null: continue
		grid[y][x] = SOFT
		rebuild_minimap_texture()
	for i in range(6):
		if randf() > delta / BLOCK_RESPAWN_INTERVAL * 6.0: continue
		var x: int = 1 + randi() % maxi(1, cols - 2)
		var y: int = 1 + randi() % maxi(1, rows - 2)
		if grid[y][x] != EMPTY: continue
		if x <= SAFE_CLEAR_W and y <= SAFE_CLEAR_H: continue
		if entity_at_any(x, y) != null: continue
		var blocked := false
		for e in entities:
			if e.alive and absi(e.gx - x) <= 1 and absi(e.gy - y) <= 1: blocked = true
		if blocked: continue
		pending_blocks.append({"x": x, "y": y, "timer": BLOCK_RESPAWN_WARNING})


func read_held_direction() -> Vector2i:
	var d := Vector2i.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): d = Vector2i(-1, 0)
	elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): d = Vector2i(1, 0)
	elif Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W): d = Vector2i(0, -1)
	elif Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): d = Vector2i(0, 1)
	if touch_move != Vector2i.ZERO: d = touch_move
	if disease.controls_reversed(): d = -d
	return d


# ------------------------------------------------------------- entities ----
func entity_at_any(x: int, y: int) -> Entity:
	for e in entities:
		if e.alive and e.gx == x and e.gy == y:
			return e
	return null


func entity_at(kind: String, x: int, y: int) -> Entity:
	for e in entities:
		if e.alive and e.kind == kind and e.gx == x and e.gy == y:
			return e
	return null


func is_walkable(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= cols or y >= rows:
		return false
	return grid[y][x] == EMPTY


func can_enter(x: int, y: int, e: Entity) -> bool:
	if x < 0 or y < 0 or x >= cols or y >= rows:
		return false
	if grid[y][x] == SOFT:
		return e.data.get("pass_soft", false)
	if grid[y][x] == SOLID or grid[y][x] == CRYSTAL_CELL:
		return false
	var b := entity_at("bomb", x, y)
	if b != null and b != e.data.get("on_bomb") and not e.data.get("pass_bomb", false):
		return false
	return true


func start_move(e: Entity, d: Vector2i) -> void:
	e.state = "moving"; e.dir = d
	e.data["target"] = Vector2i(e.gx + d.x, e.gy + d.y)
	e.data["from"] = Vector2i(e.gx, e.gy); e.data["move_t"] = 0.0


func step_move(e: Entity, delta: float, next_dir: Vector2i) -> bool:
	if e.state != "moving":
		return false
	var advance: float = maxf(0.0, delta * e.speed)
	var crossed := false
	var guard := 0
	while advance > 0.0 and e.state == "moving" and guard < 8:
		guard += 1
		var t: Vector2i = e.data["target"]
		var from: Vector2i = e.data.get("from", Vector2i(e.gx, e.gy))
		var mt: float = float(e.data.get("move_t", 0.0))
		var step: float = minf(1.0 - mt, advance)
		mt += step; advance -= step
		e.px = lerpf(float(from.x), float(t.x), clampf(mt, 0.0, 1.0))
		e.py = lerpf(float(from.y), float(t.y), clampf(mt, 0.0, 1.0))
		if mt >= 1.0 - 0.0001:
			e.px = float(t.x); e.py = float(t.y)
			e.gx = t.x; e.gy = t.y
			e.state = "idle"; e.data["target"] = null; e.data["move_t"] = 0.0
			crossed = true
			if e.kind == "player": check_pickup(e)
			if next_dir != Vector2i.ZERO and can_enter(e.gx + next_dir.x, e.gy + next_dir.y, e):
				start_move(e, next_dir)
				e.data["on_bomb"] = null
			elif next_dir != Vector2i.ZERO:
				e.dir = next_dir
		else:
			e.data["move_t"] = mt
	return crossed


func update_player(e: Entity, delta: float, dir: Vector2i, bomb_input: bool, mount_input: bool) -> void:
	if not e.alive:
		return
	e.data["invincible"] = maxf(0.0, float(e.data.get("invincible", 0.0)) - delta)
	e.data["pass_soft_timer"] = maxf(0.0, float(e.data.get("pass_soft_timer", 0.0)) - delta)
	e.data["pass_bomb_timer"] = maxf(0.0, float(e.data.get("pass_bomb_timer", 0.0)) - delta)
	e.data["pass_soft"] = e.data["pass_soft_timer"] > 0.0
	e.data["pass_bomb"] = e.data["pass_bomb_timer"] > 0.0
	e.data["speed_bonus_timer"] = maxf(0.0, float(e.data.get("speed_bonus_timer", 0.0)) - delta)
	if e.data["speed_bonus_timer"] <= 0.0:
		e.data["speed_bonus"] = 1.0
	var v := dir
	if e == player and v == Vector2i.ZERO and disease.perpetual_motion(): v = e.dir
	if v != Vector2i.ZERO: e.dir = v
	if e == player:
		mount_system.update(delta, {"dir": v, "action": mount_input, "grid": grid,
			"entities": entities, "soft_value": SOFT})
		apply_mount_actions()
	var mount_mult: float = 1.0
	if e == player and mount_system.is_mounted():
		mount_mult = float(mount_system.modifiers().get("speed_multiplier", 1.0))
	var disease_mult: float = disease.speed_multiplier() if e == player else 1.0
	e.speed = move_speed * disease_mult * float(e.data.get("speed_bonus", 1.0)) * mount_mult
	step_move(e, delta, v)
	if e.state == "idle":
		check_pickup(e)
		if v != Vector2i.ZERO:
			if can_enter(e.gx + v.x, e.gy + v.y, e):
				start_move(e, v); e.data["on_bomb"] = null
			elif e.data.get("kick", false):
				var kb: Entity = entity_at("bomb", e.gx + v.x, e.gy + v.y)
				if kb != null:
					kb.data["kick_dir"] = v
					kb.data["kick_left"] = 4
					show_message("KICK!", 0.5)
	# Bomb placement works while moving too (essential for the original feel).
	var can_place: bool = disease.can_place_bombs() if e == player else true
	if bomb_input and can_place:
		var limit: int = int(e.data.get("max_bombs", max_bombs))
		var active := 0
		for other in entities:
			if other.alive and other.kind == "bomb" and other.data.get("owner") == e:
				active += 1
		if active < limit and entity_at("bomb", e.gx, e.gy) == null:
			var b := Entity.new("bomb", e.gx, e.gy)
			# Only the main player triggers bombs manually; everyone else is timed.
			b.data["manual"] = (e == player)
			b.timer = (PLAYER_AUTO_FUSE if e == player else 2.0) * disease.roll_bomb_fuse_multiplier()
			b.data["initial_fuse"] = b.timer; b.data["owner"] = e
			var range_override: int = disease.blast_range_override() if e == player else 0
			var r: int = range_override if range_override > 0 else int(e.data.get("blast_range", e.blast_range))
			var cap: int = int(stage_cfg.get("range_cap", PowerUpSystem.MAX_RANGE)) if mode == "arcade" else PowerUpSystem.MAX_RANGE
			b.blast_range = clampi(r, 2, cap)
			b.data["blast_range"] = b.blast_range
			b.data["bomb_fuse"] = b.timer
			entities.append(b); e.data["on_bomb"] = b
			audio.play_sfx("place")
			want_bomb = false


func update_entities(delta: float) -> void:
	for e in entities.duplicate():
		if not e.alive:
			continue
		match e.kind:
			"bomb":
				if float(e.data.get("kick_left", 0.0)) > 0.0:
					var d: Vector2i = e.data.get("kick_dir", Vector2i.ZERO)
					if is_walkable(e.gx + d.x, e.gy + d.y):
						e.gx += d.x; e.gy += d.y; e.px = float(e.gx); e.py = float(e.gy)
						e.data["kick_left"] = int(e.data["kick_left"]) - 1
					else:
						e.data["kick_left"] = 0
				e.timer -= delta
				if e.timer <= 0.0: detonate(e)
			"blast":
				e.timer -= delta
				if e.timer <= 0.0: e.alive = false
			"coin":
				e.timer -= delta
				if e.timer <= 0.0: e.alive = false
			"enemy":
				update_enemy(e, delta)
			"boss":
				update_boss(e, delta)
	var kept: Array[Entity] = []
	for e in entities:
		if e.alive: kept.append(e)
	entities = kept


# ------------------------------------------------------------------ draw ---
func _draw() -> void:
	var f := ThemeDB.fallback_font
	var view: Vector2 = view_size
	var origin: Vector2 = menu_origin()
	match screen:
		"title":
			# Fill the whole window; centre the fixed-size artwork so the mouse
			# rects (which share this origin) remain exact at any window size.
			draw_menu_backdrop(self, view)
			if landing_texture != null:
				draw_texture_rect(landing_texture, Rect2(origin, Vector2(1280, 660)), false)
			if menu_hover >= 0 and menu_hover < menu_button_rects.size():
				var r: Rect2 = menu_button_rects[menu_hover]
				r.position += origin
				draw_rect(r, Color(1.0, 1.0, 1.0, 0.18), true)
				draw_rect(r, Color(1.0, 1.0, 1.0, 0.9), false, 3.0)
			draw_string(f, origin + Vector2(430, 625), "CLICK A BUTTON  -  SPACE / B   |   BACKSPACE - MENU",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 1.0, 1.0, 0.85))
			return
		"gallery":
			draw_clean_menu_background(self, view, "CHARACTER SELECT")
			# Scrollable grid: 10 columns x GALLERY_VISIBLE_ROWS rows on screen.
			gallery_scroll = clampi(gallery_scroll, 0, gallery_max_scroll())
			for vr in range(GALLERY_VISIBLE_ROWS):
				var row_base: int = (gallery_scroll + vr) * GALLERY_COLS
				for ci in range(GALLERY_COLS):
					var i: int = row_base + ci
					if i >= roster_names.size():
						break
					var bx: float = GALLERY_START_X + float(ci) * GALLERY_BOX_W
					var by: float = GALLERY_START_Y + float(vr) * GALLERY_BOX_H
					var selected: bool = (i == gallery_index)
					var border: Color = Color(1.0, 0.85, 0.2) if selected else Color(0.30, 0.38, 0.50)
					draw_rect(Rect2(bx, by, GALLERY_BOX_W - 6, GALLERY_BOX_H - 6),
						Color(0.10, 0.13, 0.20, 0.95), true)
					draw_rect(Rect2(bx, by, GALLERY_BOX_W - 6, GALLERY_BOX_H - 6), border,
						false, 3.0 if selected else 1.0)
					var nm: String = roster_names[i]
					if renderer.gemini != null:
						var tx: Texture2D = renderer.gemini.hero_frame(nm, Vector2i.DOWN, 0)
						if tx != null:
							draw_texture_rect(tx, Rect2(Vector2(bx + 24, by + 1), Vector2(44, 44)), false)
					draw_string(f, Vector2(bx + 3, by + 49), nm.substr(0, 12),
						HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE if selected else Color(0.7, 0.75, 0.85))

			# Scrollbar beside the grid (only when there is more than one page).
			var track_x: float = GALLERY_START_X + float(GALLERY_COLS) * GALLERY_BOX_W + 4.0
			var track_h: float = float(GALLERY_VISIBLE_ROWS) * GALLERY_BOX_H
			draw_rect(Rect2(track_x, GALLERY_START_Y, 6.0, track_h), Color(0.10, 0.14, 0.22), true)
			var total_rows: int = ceili(float(roster_names.size()) / float(GALLERY_COLS))
			if total_rows > GALLERY_VISIBLE_ROWS:
				var thumb_h: float = maxf(20.0, track_h * float(GALLERY_VISIBLE_ROWS) / float(total_rows))
				var thumb_y: float = GALLERY_START_Y + float(gallery_scroll) / float(total_rows - GALLERY_VISIBLE_ROWS) * (track_h - thumb_h)
				draw_rect(Rect2(track_x, thumb_y, 6.0, thumb_h), Color(1.0, 0.78, 0.2), true)

			# Selected-character panel: large preview + all four walk frames.
			var panel_x: float = GALLERY_START_X + float(GALLERY_COLS) * GALLERY_BOX_W + 18.0
			var panel_w: float = maxf(220.0, view.x - panel_x - 20.0)
			var panel_h: float = view.y - GALLERY_START_Y - 24.0
			draw_rect(Rect2(Vector2(panel_x, GALLERY_START_Y), Vector2(panel_w, panel_h)),
				Color(0.07, 0.10, 0.17, 0.95), true)
			draw_rect(Rect2(Vector2(panel_x, GALLERY_START_Y), Vector2(panel_w, panel_h)),
				Color(0.30, 0.38, 0.50), false, 1.5)
			var sel_name: String = roster_names[clampi(gallery_index, 0, maxi(0, roster_names.size() - 1))]
			draw_string(f, Vector2(panel_x + 14, GALLERY_START_Y + 24), sel_name.to_upper(),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.85, 0.2))
			draw_string(f, Vector2(panel_x + 14, GALLERY_START_Y + 46),
				"SELECTED %d / %d" % [gallery_index + 1, roster_names.size()],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 0.9, 1.0))
			if renderer.gemini != null:
				var big: Texture2D = renderer.gemini.hero_frame(sel_name, Vector2i.DOWN, 0)
				if big != null:
					draw_texture_rect(big, Rect2(Vector2(panel_x + 14, GALLERY_START_Y + 62), Vector2(144, 144)), false)
				for ci in range(4):
					var step_tex: Texture2D = renderer.gemini.hero_frame(sel_name, Vector2i.DOWN, ci)
					if step_tex != null:
						draw_texture_rect(step_tex, Rect2(Vector2(panel_x + 14 + float(ci) * 48,
							GALLERY_START_Y + 216), Vector2(48, 48)), false)
			draw_string(f, Vector2(panel_x + 14, GALLERY_START_Y + 288), "SPACE / double-click - select",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
			draw_string(f, Vector2(panel_x + 14, GALLERY_START_Y + 310), "ESC - back   BACKSPACE - menu",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.8, 0.85, 0.9))
			draw_string(f, Vector2(panel_x + 14, GALLERY_START_Y + 332), "WHEEL / PAGE UP-DOWN - scroll",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.8, 0.85, 0.9))
			return
		"recruit":
			draw_clean_menu_background(self, view, "STAGE CLEAR - RECRUIT A RIVAL")
			draw_string(f, Vector2(40, 90), "Choose a defeated rival to join you. LEFT/RIGHT: character  UP/DOWN: role  SPACE: confirm",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.9, 1.0))
			for i in range(recruit_candidates.size()):
				var cx: float = 40.0 + float(i) * 200.0
				var cy: float = 130.0
				var sel: bool = (i == recruit_index)
				draw_rect(Rect2(cx, cy, 180.0, 200.0), Color(0.08, 0.12, 0.20, 0.95), true)
				draw_rect(Rect2(cx, cy, 180.0, 200.0), Color(1.0, 0.78, 0.2) if sel else Color(0.3, 0.38, 0.5), false, 3.0 if sel else 1.0)
				var nm: String = recruit_candidates[i]
				if renderer.gemini != null:
					var tex: Texture2D = renderer.gemini.hero_frame(nm, Vector2i.DOWN, 0)
					if tex != null: draw_texture_rect(tex, Rect2(Vector2(cx + 66, cy + 18), Vector2(48, 48)), false)
				draw_string(f, Vector2(cx + 8, cy + 90), nm.substr(0, 18),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE if sel else Color(0.7, 0.75, 0.85))
			for r in range(4):
				var rx: float = 40.0 + float(r) * 180.0
				var ry: float = 370.0
				var rsel: bool = (r == recruit_role)
				draw_rect(Rect2(rx, ry, 170.0, 40.0), Color(0.10, 0.20, 0.28, 0.95), true)
				draw_rect(Rect2(rx, ry, 170.0, 40.0), Color(0.3, 0.85, 1.0) if rsel else Color(0.3, 0.38, 0.5), false, 2.0 if rsel else 1.0)
				draw_string(f, Vector2(rx + 8, ry + 25), SUPPORT_ROLE_NAMES[r],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE if rsel else Color(0.7, 0.75, 0.85))
			draw_string(f, Vector2(40, 450), "LIVES %d  -  SUPPORTS %d/4" % [lives, supports.size()],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.85, 0.4))
			return
		"character":
			draw_clean_menu_background(self, view, "CHARACTER SELECT")
			var cname: String = roster_names[battle_character] if not roster_names.is_empty() else "none"
			menu_text("SELECT YOUR CHARACTER", ["LEFT/RIGHT - choose", "SPACE - start ARCADE", "ESCAPE - back",
				"Character: %s  (%d/%d)" % [cname, battle_character + 1, roster_names.size()]], 50, 30)
			if not roster_names.is_empty() and renderer.gemini != null:
				var cp: Texture2D = renderer.gemini.hero_frame(roster_names[battle_character], Vector2i.DOWN, 0)
				if cp != null:
					draw_texture_rect(cp, Rect2(origin + Vector2(520, 190), Vector2(96, 96)), false)
			return
		"arena":
			draw_clean_menu_background(self, view, "MAP SELECT - BATTLE")
			var stg: Dictionary = FaithfulData.BATTLE_STAGES[int(status_data["stage"])]
			var char_name: String = roster_names[battle_character] if not roster_names.is_empty() else "none"
			menu_text("CHOOSE YOUR ARENA", [
				"LEFT/RIGHT - map: %s" % stg["name"],
				"UP/DOWN - opponents: %d" % battle_opponents,
				"C - character: %s" % char_name,
				"SPACE - start    ESC - back    BACKSPACE - menu",
			], 70, 30)
			# Character preview.
			if not roster_names.is_empty() and renderer.gemini != null:
				var prev: Texture2D = renderer.gemini.hero_frame(roster_names[battle_character], Vector2i.DOWN, 0)
				if prev != null:
					draw_texture_rect(prev, Rect2(origin + Vector2(520, 190), Vector2(96, 96)), false)
			return
		"gameover", "victory":
			draw_gameplay(f)
			var t: String = "VICTORY!" if screen == "victory" else "GAME OVER"
			draw_string(f, Vector2(160, view.y * 0.45), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(1.0, 0.85, 0.2))
			draw_string(f, Vector2(150, view.y * 0.45 + 40), "SPACE - continue", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
			return
		"paused":
			draw_gameplay(f)
			draw_string(f, Vector2(170, view.y * 0.45), "PAUSED", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.YELLOW)
			return

	draw_gameplay(f)


func draw_gameplay(f: Font) -> void:
	var view: Vector2 = view_size
	# The backdrop is stretched to the VIEW, not to the multi-thousand-pixel
	# world (which would waste fill rate and look stretched).
	renderer.draw_backdrop(self, Rect2(Vector2.ZERO, view))

	# Draw only the visible tiles (+ one tile of overscan). Simulation, AI and
	# collisions still operate on the entire world grid.
	var vr: Rect2i = visible_tile_rect()
	for y in range(vr.position.y, vr.position.y + vr.size.y):
		for x in range(vr.position.x, vr.position.x + vr.size.x):
			var r: Rect2 = cell_to_screen(x, y)
			var c: int = grid[y][x]
			if c == SOLID: renderer.draw_solid(self, r, y)
			elif c == SOFT: renderer.draw_soft(self, r)
			else: renderer.draw_floor(self, r, x, y)

	# Respawning blocks telegraph for one second before becoming solid.
	for pb in pending_blocks:
		var pr: Rect2 = cell_to_screen(int(pb["x"]), int(pb["y"]))
		draw_rect(pr, Color(0.9, 0.9, 0.7, 0.20 * clampf(pb["timer"] / BLOCK_RESPAWN_WARNING, 0.0, 1.0)), true)
		draw_rect(pr, Color(1.0, 1.0, 0.8, 0.45), false, 2.0)

	# FOV cones: idle = blue, investigating = yellow, relentless = red.
	if mode == "arcade":
		for e in entities:
			if not e.alive or e.kind != "enemy": continue
			var ec: Vector2 = entity_screen_center(e)
			if is_offscreen(ec): continue
			var st: String = str(e.data.get("fov_state", "idle"))
			var reach: float = 3.0 if st == "chase" else (8.0 if st == "investigate" else 4.0)
			var col: Color = Color(1.0, 0.25, 0.25, 0.16) if st == "chase" else (
				Color(1.0, 0.85, 0.2, 0.12) if st == "investigate" else Color(0.3, 0.6, 1.0, 0.08))
			var dirv: Vector2i = e.data.get("fov_dir", Vector2i.RIGHT)
			var dirf: Vector2 = Vector2(float(dirv.x), float(dirv.y))
			if dirf == Vector2.ZERO: dirf = Vector2.RIGHT
			var side: Vector2 = Vector2(-dirf.y, dirf.x)
			var tip: Vector2 = ec + dirf.normalized() * reach * CELL
			draw_colored_polygon(PackedVector2Array([ec, tip + side * reach * CELL * 0.45,
				tip - side * reach * CELL * 0.45]), col)

	for pt in particles:
		var pp: Vector2 = world_to_screen(Vector2(pt["x"], pt["y"]))
		if is_offscreen(pp): continue
		draw_circle(pp, 3.5 * (pt["life"] / 0.5), pt["color"])

	for e in entities:
		if not e.alive: continue
		var center: Vector2 = entity_screen_center(e)
		if is_offscreen(center): continue
		var t: float = renderer.time
		match e.kind:
			"player":
				renderer.draw_hero(self, center, e.dir, e.state == "moving", player_color(e), t,
				str(e.data.get("character", "")))
				if float(e.data.get("invincible", 0.0)) > 0.0:
					draw_arc(center, CELL * 0.5, 0, TAU, 18, Color.WHITE, 2.0)
				if e.data.get("pass_soft", false):
					draw_arc(center, CELL * 0.58, 0, TAU, 18, Color(0.6, 1.0, 0.6), 2.0)
			"enemy": renderer.draw_enemy(self, center, e.variant % 3, e.state == "moving", t)
			"rival", "support":
				var col: Color = Color(0.35, 0.85, 1.0) if e.kind == "support" else Color(1.0, 0.45, 0.35)
				if e.data.get("final", false): col = Color(1.0, 0.15, 0.15)
				renderer.draw_hero(self, center, e.dir, e.state == "moving", col, t,
					str(e.data.get("character", "hero_human")))
				# Tough + marked indicators.
				if e.data.get("tough", false):
					draw_arc(center, CELL * 0.56, 0, TAU, 16, Color(1.0, 0.75, 0.2), 2.0)
				if e.data.get("marked", false) or e == marked:
					draw_arc(center, CELL * 0.64, 0, TAU, 16, Color(1.0, 0.15, 0.15), 3.0)
					draw_string(f, center + Vector2(-12, -34), "TARGET",
						HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.35, 0.35))
				if reverse_timer > 0.0 and e.kind == "rival":
					draw_arc(center, CELL * 0.72, 0, TAU, 16, Color(0.75, 0.3, 1.0), 2.0)
				var hp: int = int(e.data.get("hp", 1))
				if hp > 1:
					draw_rect(Rect2(center.x - 16, center.y - 32, 32, 4), Color.BLACK)
					draw_rect(Rect2(center.x - 16, center.y - 32, 32 * clampf(float(hp) / 15.0, 0.05, 1.0), 4),
						Color(1.0, 0.3, 0.3))
			"bomb":
				var init_f: float = float(e.data.get("initial_fuse", 2.0))
				renderer.draw_bomb(self, center, t, clampf(1.0 - e.timer / maxf(0.01, init_f), 0.0, 1.0))
			"blast":
				if bool(e.data.get("support_flame", false)):
					draw_circle(center, 16.0, Color(0.3, 0.85, 1.0, 0.65))
					draw_circle(center, 9.0, Color(0.8, 1.0, 1.0, 0.85))
				else:
					renderer.draw_explosion(self, center, clampf(1.0 - e.timer / 0.42, 0.0, 1.0))
			"powerup": renderer.draw_powerup(self, center, e.variant % PowerUpSystem.NAMES.size(), t)

	# Brick variations only: a faint stage-colour wash, no map themes.
	if mode == "arcade":
		var washes: Array[Color] = [Color(0.10, 0.35, 0.12, 0.05), Color(0.45, 0.25, 0.06, 0.05),
			Color(0.06, 0.30, 0.50, 0.05), Color(0.30, 0.10, 0.40, 0.06), Color(0.10, 0.35, 0.45, 0.05)]
		draw_rect(Rect2(0.0, 30.0, view.x, view.y - 30.0), washes[mini(stage_index, 4)], true)

	# --- HUD: SCREEN space, never offset by the camera -----------------------
	draw_rect(Rect2(0, 0, view.x, 30), Color(0.02, 0.03, 0.06, 0.88), true)
	if mode == "arcade":
		var cap: int = int(stage_cfg.get("range_cap", PowerUpSystem.MAX_RANGE))
		var active_bombs := 0
		for b in entities:
			if b.alive and b.kind == "bomb" and b.data.get("owner") == player: active_bombs += 1
		draw_string(f, Vector2(8, 21), "TIME %03d" % maxi(0, int(stage_time)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.9, 0.4))
		draw_string(f, Vector2(110, 21), "LIVES %d" % lives, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.6, 0.6))
		draw_string(f, Vector2(205, 21), "SCORE %06d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		var stats: String = "RNG %d/%d  BOMB %d/%d  HP %d" % [
			int(player.data.get("blast_range", 2)), cap, active_bombs,
			int(player.data.get("max_bombs", 1)), int(player.data.get("hp", 1))]
		draw_string(f, Vector2(view.x - 310.0, 21), stats, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.75, 0.9, 1.0))
		draw_string(f, Vector2(8, view.y - 6), "STAGE %d - %s" % [stage_index + 1, str(stage_cfg.get("name", ""))],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.9, 1.0))
		var timers: Array[String] = []
		if float(player.data.get("invincible", 0.0)) > 0.0: timers.append("INV %ds" % int(player.data["invincible"]))
		if float(player.data.get("pass_soft_timer", 0.0)) > 0.0: timers.append("BRICK %ds" % int(player.data["pass_soft_timer"]))
		if float(player.data.get("pass_bomb_timer", 0.0)) > 0.0: timers.append("BOMBWALK %ds" % int(player.data["pass_bomb_timer"]))
		if float(player.data.get("speed_bonus_timer", 0.0)) > 0.0: timers.append("SPEED %ds" % int(player.data["speed_bonus_timer"]))
		if reverse_timer > 0.0: timers.append("REVERSE %ds" % int(reverse_timer))
		if not timers.is_empty():
			draw_string(f, Vector2(view.x - 250.0, view.y - 6), "  ".join(timers),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.85, 0.4))
		# Support portraits + roles, bottom-left above the status line.
		for i in range(supports.size()):
			var sx: float = 10.0 + float(i) * 46.0
			draw_rect(Rect2(sx, view.y - 46.0, 40.0, 34.0), Color(0.10, 0.25, 0.35, 0.9), true)
			draw_string(f, Vector2(sx + 2, view.y - 24.0), SUPPORT_ROLE_NAMES[clampi(support_roles[i], 0, 3)].substr(0, 5),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.55, 0.9, 1.0))
	else:
		draw_string(f, Vector2(8, 21), "WINS %d" % status_data["wins"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.9, 0.4))
		draw_string(f, Vector2(120, 21), "TIME %03d" % maxi(0, int(round_time)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		var st: Dictionary = FaithfulData.BATTLE_STAGES[int(status_data["stage"]) % FaithfulData.BATTLE_STAGES.size()]
		draw_string(f, Vector2(view.x - 240.0, 21), str(st["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.7, 0.9, 1.0))
		var card_x := 8.0
		for i in range(net.player_count()):
			var s: Dictionary = net.slots[i]
			var col: Color = s.get("color", Color.WHITE)
			draw_rect(Rect2(card_x, view.y - 26.0, 20, 20), col)
			var alive: bool = bool(s.get("alive", true))
			draw_string(f, Vector2(card_x + 24, view.y - 10.0), "P%d %s" % [i + 1, "IN" if alive else "OUT"],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
			if i > 0:
				var pe: Entity = net.get_entity(i)
				var style_name: String = str(pe.data.get("ai_name", "CPU"))
				draw_string(f, Vector2(card_x + 24, view.y - 40.0), style_name.substr(0, 11),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.9, 0.9, 0.6))
			card_x += 92
	if invincible > 0.0:
		draw_string(f, Vector2(view.x - 160.0, view.y - 26.0), "INVINCIBLE %ds" % int(invincible),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	draw_string(f, Vector2(view.x - 62.0, view.y - 6.0), "TAB: MAP",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.80, 0.90, 0.8))
	if message_timer > 0.0:
		draw_string(f, Vector2(view.x * 0.18, view.y * 0.45), message,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.YELLOW)

	if show_minimap:
		draw_minimap(f)


func draw_minimap(f: Font) -> void:
	## Whole-world overview in the top-right, below the HUD bar. Static tiles
	## come from a baked ImageTexture; only entity dots and the view box are
	## redrawn each frame.
	var max_w: float = minf(MINIMAP_MAX_W, view_size.x * 0.30)
	var max_h: float = minf(MINIMAP_MAX_H, view_size.y * 0.42)
	var s: float = minf(max_w / float(cols), max_h / float(rows))
	var mw: float = float(cols) * s
	var mh: float = float(rows) * s
	var o: Vector2 = Vector2(view_size.x - mw - MINIMAP_PAD, MINIMAP_TOP)

	draw_rect(Rect2(o, Vector2(mw, mh)), Color(0.02, 0.03, 0.06, 0.78), true)
	if minimap_texture != null:
		draw_texture_rect(minimap_texture, Rect2(o, Vector2(mw, mh)), false)
	draw_rect(Rect2(o, Vector2(mw, mh)), Color(0.75, 0.80, 0.90, 0.85), false, 1.0)

	# The current local-view rectangle, so the player can see the whole board
	# and which slice of it is on screen.
	var view_tl: Vector2 = Vector2(cam_top_left.x / CELL * s, cam_top_left.y / CELL * s)
	var view_sz: Vector2 = Vector2(view_size.x / CELL * s, view_size.y / CELL * s)
	view_tl.x = clampf(view_tl.x, 0.0, mw); view_tl.y = clampf(view_tl.y, 0.0, mh)
	view_sz.x = minf(view_sz.x, mw - view_tl.x); view_sz.y = minf(view_sz.y, mh - view_tl.y)
	draw_rect(Rect2(o + view_tl, view_sz), Color.WHITE, false, 1.5)

	# gx/gy are world grid coords — no world_to_screen() here.
	for e in entities:
		if not e.alive:
			continue
		var p: Vector2 = o + Vector2(float(e.gx) + 0.5, float(e.gy) + 0.5) * s
		var dot := 3.0
		var col := Color.WHITE
		match e.kind:
			"player":
				dot = 4.0
				col = player_color(e)
			"support": dot = 4.0; col = Color(0.30, 0.85, 1.0)
			"rival":
				dot = 5.0
				col = Color(1.0, 0.15, 0.15) if e.data.get("marked", false) else Color(0.9, 0.45, 0.35)
				if reverse_timer > 0.0: col = Color(0.75, 0.30, 1.0)
			"enemy":  col = Color(0.95, 0.25, 0.25)
			"bomb":   col = Color(1.0, 0.85, 0.20)
			"blast":  col = Color(1.0, 0.50, 0.10)
			"powerup": col = Color(0.40, 1.0, 0.60)
			_: continue
		draw_circle(p, dot, col, true)

	draw_string(f, o + Vector2(0.0, -4.0), "MAP - TAB",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.9, 0.6))


func net_slot_of(e: Entity) -> int:
	for i in range(net.player_count()):
		if net.get_entity(i) == e:
			return i
	return 0


func player_color(e: Entity) -> Color:
	if mode == "battle":
		for i in range(net.player_count()):
			if net.get_entity(i) == e:
				var s: Dictionary = net.slots[i]
				return s.get("color", Color(0.3, 0.75, 1.0))
	return Color(0.3, 0.75, 1.0)


func boss_hp_ratio() -> float:
	if boss_entity == null: return 0.0
	return boss_system.hp_ratio()


# ------------------------------------------------------------------ AI -----
func _has_line_of_sight(a: Vector2i, b: Vector2i) -> bool:
	## Bresenham line through the grid; solid/soft blocks break vision.
	var x: int = a.x; var y: int = a.y
	var dx: int = absi(b.x - a.x); var dy: int = absi(b.y - a.y)
	var sx: int = 1 if b.x > a.x else -1
	var sy: int = 1 if b.y > a.y else -1
	var err: int = dx - dy
	var guard := 0
	while (x != b.x or y != b.y) and guard < 128:
		guard += 1
		var e2: int = 2 * err
		if e2 > -dy: err -= dy; x += sx
		if e2 < dx: err += dx; y += sy
		if x == b.x and y == b.y: break
		if x < 0 or y < 0 or x >= cols or y >= rows: return false
		if grid[y][x] != EMPTY: return false
	return true


func update_enemy(e: Entity, delta: float) -> void:
	if not e.data.has("base_speed"): e.data["base_speed"] = e.speed
	e.data["invincible"] = maxf(0.0, float(e.data.get("invincible", 0.0)) - delta)
	e.data["charmed"] = maxf(0.0, float(e.data.get("charmed", 0.0)) - delta)
	if enemy_freeze > 0.0 or e.data["charmed"] > 0.0 or e.data.get("ai", "") == "turret":
		return
	step_move(e, delta, Vector2i.ZERO)
	if e.state != "idle":
		return
	e.timer -= delta
	if e.timer > 0.0:
		return

	# Fillers use line-of-sight, last-known-position memory and BFS pursuit.
	var target: Entity = player
	var fov: String = "track"
	var accuracy: float = 0.7
	var here := Vector2i(e.gx, e.gy)
	if mode == "battle":
		for pe in entities:
			if pe.alive and pe.kind == "player": target = pe; break
	else:
		var candidates: Array[Entity] = []
		if player != null and player.alive: candidates.append(player)
		for s in supports:
			if s.alive: candidates.append(s)
		var best: Entity = null
		var best_score: float = -9999.0
		for c in candidates:
			var visible: bool = _has_line_of_sight(here, Vector2i(c.gx, c.gy))
			var md: int = absi(c.gx - here.x) + absi(c.gy - here.y)
			var score: float = (100.0 if visible else 0.0) - float(md) + (25.0 if c == player else 0.0)
			if score > best_score: best_score = score; best = c
		target = best
		var seen_now: bool = (best != null and _has_line_of_sight(here, Vector2i(best.gx, best.gy)))
		if seen_now:
			e.data["last_seen"] = Vector2i(best.gx, best.gy)
			e.data["memory"] = 3.0
		elif float(e.data.get("memory", 0.0)) > 0.0:
			e.data["memory"] = float(e.data["memory"]) - 0.15
		else:
			e.data["last_seen"] = null
		fov = "chase" if seen_now else ("investigate" if float(e.data.get("memory", 0.0)) > 0.0 else "track")
		accuracy = 1.0 if fov == "chase" else (0.85 if fov == "investigate" else 0.7)
		e.data["fov_state"] = fov
		var base: float = float(e.data.get("base_speed", e.speed))
		e.speed = base * (1.9 if fov == "chase" else (1.5 if fov == "investigate" else 1.25))
		e.timer = randf() * 0.1 + 0.08 if fov == "chase" else (randf() * 0.25 + 0.16 if fov == "investigate" else randf() * 0.3 + 0.2)
		if target != null:
			e.data["fov_dir"] = Vector2i(signi(target.gx - e.gx), signi(target.gy - e.gy))
		# Path toward the target even without LOS: distant fillers should
		# still close in; FOV only changes how aggressively they move.
		var goal: Vector2i = Vector2i(-1, -1)
		if best != null:
			goal = Vector2i(best.gx, best.gy)
		elif e.data.get("last_seen") != null:
			goal = e.data["last_seen"]
		if goal.x >= 0:
			var danger: Dictionary = support_brain._danger_map(entities, grid, cols, rows, here)
			var step: Vector2i = support_brain._step_toward(here, goal, e, grid, danger, cols, rows)
			if step != Vector2i.ZERO and can_enter(here.x + step.x, here.y + step.y, e):
				start_move(e, step); return

	var ai: String = e.data.get("ai", "wander")
	var choices := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	var chase: bool = (ai == "chase" or e.data.get("type") == "red_imp" or fov != "track")
	if chase and target != null and randf() < accuracy:
		var dx := signi(target.gx - e.gx); var dy := signi(target.gy - e.gy)
		if dx != 0 and dy != 0:
			choices = [Vector2i(dx, 0), Vector2i(0, dy)] if randf() < 0.5 else [Vector2i(0, dy), Vector2i(dx, 0)]
		elif dx != 0: choices = [Vector2i(dx, 0)]
		elif dy != 0: choices = [Vector2i(0, dy)]
	elif ai == "jump" and randf() < 0.3:
		var d: Vector2i = choices[randi() % choices.size()]
		if is_walkable(e.gx + d.x * 2, e.gy + d.y * 2):
			e.gx += d.x * 2; e.gy += d.y * 2
			e.px = float(e.gx); e.py = float(e.gy); return
	choices.shuffle()
	for d in choices:
		if can_enter(e.gx + d.x, e.gy + d.y, e):
			start_move(e, d); return


func check_enemy_contact() -> void:
	## Blasts and touch. Support flames are harmless to the main player but
	## damage rivals/fillers; the player's own bombs CAN hurt him.
	if dying or (screen != "playing" and screen != "final_boss"):
		return
	for blast in entities.duplicate():
		if not blast.alive or blast.kind != "blast": continue
		var support_flame: bool = bool(blast.data.get("support_flame", false))
		var owner: Entity = blast.data.get("owner")
		var rival_flame: bool = (owner != null and owner.kind == "rival" and not support_flame)
		for victim in entities.duplicate():
			if not victim.alive: continue
			if victim.gx != blast.gx or victim.gy != blast.gy: continue
			match victim.kind:
				"player":
					if not support_flame: hurt_player(victim)
				"support":
					if not support_flame: hurt_support(victim)
				"rival":
					# Rivals do not damage each other (or clear the stage by
					# infighting) unless UNO Reverse turns them on the target.
					# Rival bombs are hostile only during UNO Reverse, and even
					# then a rival must never be killed by its own blast.
					if rival_flame and (reverse_timer <= 0.0 or owner == victim): continue
					damage_rival(victim, 1, owner)
				"enemy":
					if float(victim.data.get("invincible", 0.0)) > 0.0: continue
					victim.data["hp"] = int(victim.data.get("hp", 1)) - 1
					victim.data["invincible"] = 0.25
					if int(victim.data["hp"]) <= 0:
						victim.alive = false; score += 100
						if victim.data.get("type") == "splitter":
							for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
								var sp := Entity.new("enemy", victim.gx + d.x, victim.gy + d.y)
								sp.variant = 1; sp.speed = 5.0
								sp.data["ai"] = "chase"; sp.data["hp"] = 1
								sp.data["fov_state"] = "chase"
								entities.append(sp)
	# Contact damage from fillers and rivals.
	for e in entities.duplicate():
		if not e.alive or (e.kind != "enemy" and e.kind != "rival"): continue
		for pe in entities.duplicate():
			if not pe.alive: continue
			if pe.kind != "player" and pe.kind != "support": continue
			if pe.gx == e.gx and pe.gy == e.gy or (absf(pe.px - e.px) < 0.6 and absf(pe.py - e.py) < 0.6):
				if pe.kind == "player": hurt_player(pe)
				else: hurt_support(pe)
				break


func update_boss(e: Entity, delta: float) -> void:
	boss_system.update(delta)
	for ev in boss_system.consume_events():
		match ev["type"]:
			"telegraph", "attack", "vulnerable", "phase_change":
				show_message(str(ev.get("name", ev["type"])).to_upper(), 0.8)
			"shot":
				spawn_fair_boss_attack(int(ev.get("attack", 1)))
			"defeated":
				e.alive = false; score += 5000
				if screen == "final_boss":
					if score > high_score: high_score = score
					screen = "victory"
				else:
					show_message("BOSS DEFEATED!", 2.0)
					pending_advance = true   # defer rebuild until next frame


func spawn_fair_boss_attack(attack: int) -> void:
	## Fair, telegraphed attacks always leave a safe lane.
	var row: int = clampi(player.gy, 1, rows - 2)
	var col: int = clampi(player.gx, 1, cols - 2)
	# On a 48-64 tile world a full-row volley would span the entire board.
	# Keep attacks local to the player, with a guaranteed safe gap inside it.
	var lo: int = maxi(1, player.gx - BOSS_ATTACK_SPAN / 2)
	var hi: int = mini(cols - 2, player.gx + BOSS_ATTACK_SPAN / 2)
	var lo_y: int = maxi(1, player.gy - BOSS_ATTACK_SPAN / 2)
	var hi_y: int = mini(rows - 2, player.gy + BOSS_ATTACK_SPAN / 2)
	var gap_col: int = clampi(1 + randi() % maxi(1, cols - 2), lo, hi)
	var gap_row: int = clampi(1 + randi() % maxi(1, rows - 2), lo_y, hi_y)
	match attack:
		1:  # laser volley with a safe gap
			for x in range(lo, hi + 1):
				if x == gap_col: continue
				var beam := Entity.new("blast", x, row)
				beam.timer = 0.55; beam.data["hostile"] = true; entities.append(beam)
		2:  # flame breath, short range, telegraphed by gap row
			for y in range(lo_y, hi_y + 1):
				if y == gap_row: continue
				if absi(y - player.gy) > 3: continue
				var flame := Entity.new("blast", col, y)
				flame.timer = 0.4; flame.data["hostile"] = true; entities.append(flame)
		3:  # a single bomb with a long fuse, dodgeable
			var b := Entity.new("bomb", col, row)
			b.timer = 1.4; b.blast_range = 2; b.data["initial_fuse"] = 1.4
			b.data["owner"] = boss_entity; entities.append(b)


func advance_stage() -> void:
	stage_index += 1
	if stage_index < FaithfulData.ARCADE_STAGES.size():
		build_section(); return
	screen = "final_boss"
	build_final_boss()


func confirm_recruit() -> void:
	## Recruit the chosen rival, then move to the next stage.
	if not recruit_candidates.is_empty() and supports.size() < 4:
		var name: String = recruit_candidates[clampi(recruit_index, 0, recruit_candidates.size() - 1)]
		var s := Entity.new("support", 1, 1)
		s.data["character"] = name
		s.data["role"] = clampi(recruit_role, 0, 3)
		s.data["max_bombs"] = 1
		s.data["blast_range"] = 2
		s.data["hp"] = 1
		s.speed = move_speed
		supports.append(s)
		support_roles.append(s.data["role"])
		support_respawn.append({"entity": s, "timer": 0.0})
	screen = "playing"
	advance_stage()


func complete_stage() -> void:
	## The marked rival fell: grant a life and open the recruit screen.
	if (screen != "playing" and screen != "final_boss") or stage_cleared:
		return
	stage_cleared = true
	if screen == "final_boss":
		screen = "victory"
		if score > high_score: high_score = score
		return
	lives += 1
	life_snapshot = lives
	recruit_candidates = defeated_rivals.duplicate()
	if recruit_candidates.is_empty() and marked != null:
		recruit_candidates.append(str(marked.data.get("character", "hero_human")))
	if recruit_candidates.size() > 4:
		recruit_candidates.resize(4)
	recruit_index = 0; recruit_role = 0
	screen = "recruit"
	show_message("STAGE CLEAR - RECRUIT A RIVAL", 2.0)


func build_final_boss() -> void:
	mount_system.detach()
	stage_cfg = FaithfulData.FINAL_STAGE
	stage_elapsed = 0.0
	var sz: Vector2i = stage_cfg["size"]
	cols = sz.x; rows = sz.y
	world_w = float(cols) * CELL; world_h = float(rows) * CELL
	grid = []; entities.clear()
	stage_time = 300.0; active_theme = {}
	renderer.setup_cc0(cc0, 4)
	for y in range(rows):
		var row := []
		for x in range(cols):
			if x == 0 or y == 0 or x == cols - 1 or y == rows - 1:
				row.append(SOLID)
			elif x % 2 == 0 and y % 2 == 0:
				row.append(SOLID)
			else:
				row.append(EMPTY)
		grid.append(row)
	clear_safe_zone(Rect2i(1, 1, SAFE_CLEAR_W, SAFE_CLEAR_H))
	for y in range(1, rows - 1):
		for x in range(1, cols - 1):
			if (x <= SAFE_CLEAR_W and y <= SAFE_CLEAR_H) or grid[y][x] != EMPTY: continue
			if x % 3 == 0 or y % 3 == 0: continue
			if randf() < 0.65: grid[y][x] = SOFT

	player = Entity.new("player", 1, 1); player.speed = move_speed
	player.data["character"] = roster_names[battle_character] if not roster_names.is_empty() else "hero_human"
	player.data["max_bombs"] = 1; player.data["blast_range"] = 2; player.data["hp"] = 1
	entities.append(player)
	life_snapshot = lives
	marked = null; defeated_rivals.clear(); rival_brains.clear()
	pending_blocks.clear(); reverse_timer = 0.0; stage_cleared = false; support_respawn.clear()
	for i in range(supports.size()):
		var s: Entity = supports[i]
		s.gx = 1 + (i % 2) * 2; s.gy = 1 + (i / 2) * 2
		s.px = float(s.gx); s.py = float(s.gy); s.alive = true
		s.data["invincible"] = 1.5
		grid[s.gy][s.gx] = EMPTY
		entities.append(s)
		support_respawn.append({"entity": s, "timer": 0.0})

	var bx: int = cols / 2; var by: int = rows / 2
	grid[by][bx] = EMPTY
	var boss := Entity.new("rival", bx, by)
	boss.data["character"] = "hero_knight"
	boss.data["final"] = true
	boss.data["marked"] = true
	boss.data["hp"] = 15
	boss.data["max_bombs"] = 3
	boss.data["tough"] = true
	boss.blast_range = 15
	boss.data["blast_range"] = 15
	boss.speed = move_speed * 1.8
	boss.timer = 1.0
	entities.append(boss)
	marked = boss
	var brain := BattleAI.new(BattleAI.Style.AGGRESSIVE)
	brain.reset()
	boss.data["brain"] = brain
	boss.data["base_style"] = brain.style
	brain.reset(); rival_brains.append(brain)

	var filler_roster: Array = FaithfulData.area(4)["enemies"]
	var cells: Array[Vector2i] = []
	for y in range(2, rows - 2):
		for x in range(2, cols - 2):
			if x <= SAFE_CLEAR_W and y <= SAFE_CLEAR_H: continue
			if grid[y][x] != EMPTY or entity_at_any(x, y) != null: continue
			cells.append(Vector2i(x, y))
	var reachable: Dictionary = _reachable_cells(Vector2i(1, 1))
	cells = cells.filter(func(c): return reachable.has(c))
	cells.shuffle()
	for i in range(mini(int(stage_cfg["fillers"]), cells.size())):
		var key: String = filler_roster[i % filler_roster.size()]
		var spec: Dictionary = FaithfulData.ENEMY_TYPES[key]
		var e := Entity.new("enemy", cells[i].x, cells[i].y)
		e.variant = int(spec["variant"]); e.speed = float(spec["speed"])
		e.data["hp"] = int(spec["hp"]); e.data["ai"] = spec["ai"]
		e.data["type"] = key; e.data["fov_state"] = "idle"; e.data["fov_dir"] = Vector2i.RIGHT
		e.timer = randf() * 1.2 + 0.4
		entities.append(e)

	show_message("FINAL - THE RED RIVAL", 2.5)
	snap_camera_to(player)


# -------------------------------------------------------------- combat -----
func detonate(bomb: Entity) -> void:
	bomb.alive = false
	var cells: Array[Vector2i] = [Vector2i(bomb.gx, bomb.gy)]
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		for i in range(1, bomb.blast_range + 1):
			var c := Vector2i(bomb.gx + d.x * i, bomb.gy + d.y * i)
			if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows: break
			if grid[c.y][c.x] == SOLID: break
			cells.append(c)
			if grid[c.y][c.x] == SOFT:
				grid[c.y][c.x] = EMPTY
				if randf() < 0.4: spawn_powerup(c)
				break
			var other := entity_at("bomb", c.x, c.y)
			if other != null and other != bomb:
				other.timer = minf(other.timer, 0.02)
	shake = maxf(shake, 0.9); audio.play_sfx("blast")
	for c in cells:
		var ex := Entity.new("blast", c.x, c.y)
		ex.timer = 0.42; ex.data["initial_fuse"] = 0.42
		ex.data["owner"] = bomb.data.get("owner")
		ex.data["support_flame"] = (bomb.data.get("owner") != null and (bomb.data.get("owner") as Entity).kind == "support")
		entities.append(ex)
		spawn_particles(c.x, c.y, Color(1, 0.6, 0.1), 5)
		affect_cell(c)


func affect_cell(_c: Vector2i) -> void:
	# Damage is resolved in check_enemy_contact so living inside a blast for
	# several frames does not multiply hits. Kept as a hook for future effects.
	pass


func damage_rival(e: Entity, amount: int, source: Entity = null) -> void:
	if not e.alive or float(e.data.get("invincible", 0.0)) > 0.0: return
	var hp: int = int(e.data.get("hp", 1)) - amount
	if hp > 0:
		e.data["hp"] = hp
		e.data["invincible"] = 0.35   # one hit per blast, not one per frame
		if e.data.get("marked", false): show_message("TARGET %d HP LEFT" % hp, 0.6)
		return
	e.alive = false
	defeated_rivals.append(str(e.data.get("character", "hero_human")))
	score += 250
	if e.data.get("marked", false) or e == marked:
		var by_player: bool = (source == player or (source != null and source.kind == "support"))
		if by_player or reverse_timer > 0.0:
			complete_stage()
		else:
			show_message("TARGET ELIMINATED BY A RIVAL - NO CREDIT", 1.2)


func hurt_support(e: Entity) -> void:
	if not e.alive or float(e.data.get("invincible", 0.0)) > 0.0: return
	if e.data.get("shield", false):
		e.data["shield"] = false; return
	e.alive = false
	for sr in support_respawn:
		if sr["entity"] == e: sr["timer"] = SUPPORT_RESPAWN
	show_message("SUPPORT DOWN - REDEPLOYING", 0.9)


func hurt_player(e: Entity) -> void:
	if screen != "playing" and screen != "final_boss": return
	if float(e.data.get("invincible", 0.0)) > 0.0: return
	if e == player and invincible > 0.0: return
	if e.data.get("shield", false):
		e.data["shield"] = false; show_message("SHIELD BLOCK!", 0.8); return
	e.data["invincible"] = 1.5
	audio.play_sfx("hurt")
	if mode == "battle":
		var slot := -1
		for i in range(net.player_count()):
			if net.get_entity(i) == e: slot = i; break
		if slot >= 0: net.mark_dead(slot)
		e.alive = false
		if net.is_match_over():
			screen = "gameover"
			show_message("PLAYER %d WINS!" % (net.get_winner() + 1), 9999.0)
		return
	# Arcade death restores the stage-entry life snapshot and resets the stage.
	# Recruits survive; the accumulated lives are not lost.
	lives = life_snapshot
	if screen == "final_boss":
		build_final_boss()
	else:
		build_section()
	invincible = 1.5
	if player != null: player.data["invincible"] = 1.5
	show_message("STAGE RESET - LIVES RESTORED", 1.4)


func spawn_particles(gx: int, gy: int, col: Color, count: int) -> void:
	for i in range(count):
		particles.append({"x": float(gx) * CELL + CELL * 0.5, "y": float(gy) * CELL + CELL * 0.5,
			"vx": randf_range(-80, 80), "vy": randf_range(-80, 80),
			"life": randf_range(0.2, 0.5), "color": col})


# -------------------------------------------------------------- pickups ----
func check_pickup(e: Entity) -> void:
	for p in entities.duplicate():
		if not p.alive or p.gx != e.gx or p.gy != e.gy: continue
		if p.kind != "powerup": continue
		var res: Dictionary = powerups.apply(p.variant)
		p.alive = false
		# Rivals and fillers may only take common resources, keeping them for
		# the stage. This is a denial mechanic, not a full power-up for them.
		if e.kind == "rival" or e.kind == "enemy":
			if PowerUpSystem.COMMON.has(p.variant):
				var cap: int = int(stage_cfg.get("range_cap", PowerUpSystem.MAX_RANGE)) if mode == "arcade" else PowerUpSystem.MAX_RANGE
				if res.has("max_bombs"):
					e.data["max_bombs"] = mini(PowerUpSystem.MAX_BOMBS, int(e.data.get("max_bombs", 1)) + 1)
				if res.has("blast_range"):
					e.data["blast_range"] = mini(cap, int(e.data.get("blast_range", 2)) + 1)
				if res.has("speed"):
					e.data["speed_bonus"] = float(res["speed"])
					e.data["speed_bonus_timer"] = 15.0
				show_message("RESOURCE STOLEN!", 0.6)
			continue
		apply_power_result(e, res)
		audio.play_sfx("powerup")
		show_message(str(res.get("name", "Power-up")), 0.8)


func apply_power_result(e: Entity, res: Dictionary) -> void:
	var cap: int = int(stage_cfg.get("range_cap", PowerUpSystem.MAX_RANGE)) if mode == "arcade" else PowerUpSystem.MAX_RANGE
	if res.has("max_bombs"):
		var n: int = int(res["max_bombs"])
		e.data["max_bombs"] = mini(PowerUpSystem.MAX_BOMBS, int(e.data.get("max_bombs", max_bombs)) + n)
		if e == player: max_bombs = int(e.data["max_bombs"])
	if res.has("blast_range"):
		var n: int = int(res["blast_range"])
		e.data["blast_range"] = mini(cap, int(e.data.get("blast_range", blast_range)) + n)
		if e == player: blast_range = int(e.data["blast_range"])
	if res.has("speed"):
		e.data["speed_bonus"] = float(res["speed"])
		e.data["speed_bonus_timer"] = float(res.get("speed_duration", 15.0))
	if res.has("invincible"):
		var iv: float = float(res["invincible"]); e.data["invincible"] = iv
		if e == player: invincible = iv
	if res.has("lives"): lives += int(res["lives"])
	if res.has("shield"): e.data["shield"] = true
	if res.has("pass_soft"): e.data["pass_soft_timer"] = float(res.get("pass_soft_duration", 15.0))
	if res.has("pass_bomb"): e.data["pass_bomb_timer"] = float(res.get("pass_bomb_duration", 15.0))
	if res.has("reverse"):
		reverse_timer = float(res["reverse"])
		show_message("UNO REVERSE - RIVALS TURN ON THE TARGET!", 1.6)
	score += 100


func spawn_powerup(c: Vector2i) -> void:
	var p := Entity.new("powerup", c.x, c.y)
	var pool: Array[int] = PowerUpSystem.drop_pool(stage_index)
	p.variant = pool[randi() % pool.size()]
	entities.append(p)


func apply_mount_actions() -> void:
	for act in mount_system.consume_actions():
		match act["type"]:
			"dash":
				player.data["dash_speed"] = 2.0
				show_message("DASH!", 0.6)
			"kick_block":
				var frm: Vector2i = act["from"]; var to: Vector2i = act["to"]
				if is_walkable(to.x, to.y):
					grid[frm.y][frm.x] = EMPTY; grid[to.y][to.x] = SOFT
			"jump":
				var dest: Vector2i = act["to"]
				if is_walkable(dest.x, dest.y):
					player.state = "idle"
					player.data["target"] = null
					player.data["move_t"] = 0.0
					player.gx = dest.x; player.gy = dest.y
					player.px = float(dest.x); player.py = float(dest.y)
			"kick_bomb":
				var b: Entity = act["bomb"]
				b.data["kick_dir"] = act["dir"]; b.data["kick_left"] = 3
			"dance_charm":
				for en in entities:
					if en.kind == "enemy" and en.alive:
						en.data["charmed"] = act["duration"]


# ------------------------------------------------------------------ draw ---
