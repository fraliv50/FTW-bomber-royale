extends Node2D
## Grid Blast — original prototype inspired by documented Bomberman mechanics.
## Architecture mirrors the reverse-engineered *ideas* (entity list + state
## handlers + bounded sprite pass). All code and shapes here are original.

const CELL := 48
const COLS := 15
const ROWS := 13

const EMPTY := 0
const SOLID := 1
const SOFT := 2

const COL_FLOOR_A := Color(0.09, 0.16, 0.13)
const COL_FLOOR_B := Color(0.10, 0.18, 0.14)
const COL_SOLID := Color(0.30, 0.34, 0.40)
const COL_SOFT := Color(0.48, 0.32, 0.20)
const COL_PLAYER := Color(0.30, 0.75, 1.00)
const COL_BOMB := Color(0.10, 0.10, 0.12)
const COL_BLAST := Color(1.00, 0.62, 0.12)
const COL_ENEMY := [Color(0.90, 0.30, 0.35), Color(0.65, 0.35, 0.90), Color(0.35, 0.80, 0.45)]
const COL_CRYSTAL := Color(0.45, 0.95, 0.95)

var grid: Array = []
var entities: Array[Entity] = []
var player: Entity

var lives := 3
var score := 0
var max_bombs := 1
var blast_range := 2
var move_speed := 7.0
var invincible := 0.0
var level := 1
var game_state := "title"    # title / playing / gameover
var dying := false
var death_timer := 0.0
var message := ""
var message_timer := 0.0
var particles: Array = []
var shake := 0.0
var high_score := 0

# Optional systems (original implementations, see scripts/optional/)
var audio: Node
var mount_system: MountSystem
var disease: DiseaseSystem
var boss_system: BossSystem
var boss_entity: Entity
var powerups: PowerUpSystem
var enemy_freeze := 0.0
var pending_rebuild := false
var net: LocalMultiplayer
var mode := "solo"          # solo / battle
var want_mount_action := false
var sprites: SpriteSheetLoader
var art: GameArt
var renderer: Renderer
var cc0: CC0Assets
var use_sheet_art := false  # generated per-asset art is the default now

# Animation system (original implementation of the reverse-engineered
# technique: frame records with durations driven by a global frame counter).
var anim_player: AnimPlayer
var anim_blast: AnimPlayer
var anim_bomb: AnimPlayer

var move_vec := Vector2i.ZERO
var touch_move := Vector2i.ZERO
var want_bomb := false
var touch_layer: CanvasLayer


func _ready() -> void:
	randomize()
	load_save()
	audio = AudioStub.new()
	add_child(audio)
	mount_system = MountSystem.new()
	disease = DiseaseSystem.new()
	boss_system = BossSystem.new()
	powerups = PowerUpSystem.new()
	net = LocalMultiplayer.new()
	net.auto_poll = true
	net.assign_gamepads()
	sprites = SpriteSheetLoader.new()
	art = GameArt.new()
	renderer = Renderer.new()
	cc0 = CC0Assets.new()
	setup_animations()
	setup_touch_controls()   # P0 fix: was unreachable inside anim_scale()
	build_level()
	game_state = "title"   # title screen shown until SPACE / tap


func setup_animations() -> void:
	anim_player = AnimPlayer.new()
	anim_player.set_frames([
		{"duration": 8.0, "tile": "walk_0"},
		{"duration": 8.0, "tile": "walk_1"},
		{"duration": 8.0, "tile": "walk_2"},
		{"duration": 8.0, "tile": "walk_3"},
	])
	anim_blast = AnimPlayer.new()
	anim_blast.set_frames([
		{"duration": 3.0, "tile": "blast_0"},
		{"duration": 3.0, "tile": "blast_1"},
		{"duration": 3.0, "tile": "blast_2"},
		{"duration": 3.0, "tile": "blast_3"},
	])
	anim_bomb = AnimPlayer.new()
	anim_bomb.set_frames([
		{"duration": 14.0, "tile": "bomb_0"},
		{"duration": 14.0, "tile": "bomb_1"},
	])


func anim_offset(kind: String, frame: String) -> Vector2:
	match kind:
		"player":
			match frame:
				"walk_0": return Vector2(0, 0)
				"walk_1": return Vector2(0, -3)
				"walk_2": return Vector2(0, 0)
				"walk_3": return Vector2(0, 3)
		"blast":
			match frame:
				"blast_0": return Vector2(0, 0)
				"blast_1": return Vector2(0, -2)
				"blast_2": return Vector2(0, 2)
				"blast_3": return Vector2(0, 0)
	return Vector2.ZERO


func anim_scale(kind: String, frame: String) -> float:
	match kind:
		"blast":
			match frame:
				"blast_0": return 0.75
				"blast_1": return 1.05
				"blast_2": return 1.15
				"blast_3": return 0.85
		"bomb":
			match frame:
				"bomb_0": return 1.0
				"bomb_1": return 1.07
	return 1.0


func load_save() -> void:
	if FileAccess.file_exists("user://gridblast.save"):
		var f := FileAccess.open("user://gridblast.save", FileAccess.READ)
		if f:
			high_score = f.get_var()
			f.close()


func save_game() -> void:
	if score > high_score:
		high_score = score
	var f := FileAccess.open("user://gridblast.save", FileAccess.WRITE)
	if f:
		f.store_var(high_score)
		f.close()


func spawn_particles(gx: int, gy: int, col: Color, count: int = 8) -> void:
	for i in range(count):
		var p := {
			"x": float(gx) * CELL + CELL * 0.5,
			"y": float(gy) * CELL + CELL * 0.5,
			"vx": randf_range(-90.0, 90.0),
			"vy": randf_range(-90.0, 90.0),
			"life": randf_range(0.25, 0.55),
			"color": col,
		}
		particles.append(p)


# ---------------------------------------------------------------- level ----
func build_level() -> void:
	if mount_system != null:
		mount_system.detach()
	grid = []
	entities.clear()
	game_state = "playing"
	move_vec = Vector2i.ZERO
	touch_move = Vector2i.ZERO
	want_bomb = false
	renderer.setup_cc0(cc0, (level - 1) % 7)

	for y in range(ROWS):
		var row := []
		for x in range(COLS):
			if x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1:
				row.append(SOLID)
			elif x % 2 == 0 and y % 2 == 0:
				row.append(SOLID)
			else:
				row.append(EMPTY)
		grid.append(row)

	# Soft blocks, keeping a safe spawn corner.
	for y in range(1, ROWS - 1):
		for x in range(1, COLS - 1):
			if (x <= 2 and y <= 2) or grid[y][x] != EMPTY:
				continue
			if randf() < 0.62:
				grid[y][x] = SOFT

	player = Entity.new("player", 1, 1)
	player.speed = move_speed
	entities.append(player)

	if mode == "battle":
		net.reset()
		net.add_player(player)
		var starts := [Vector2i(COLS - 2, 1), Vector2i(1, ROWS - 2), Vector2i(COLS - 2, ROWS - 2)]
		for i in range(3):
			var s: Vector2i = starts[i]
			grid[s.y][s.x] = EMPTY
			var pe := Entity.new("player", s.x, s.y)
			pe.speed = move_speed
			pe.data["max_bombs"] = 1
			pe.data["blast_range"] = 2
			entities.append(pe)
			net.add_player(pe)

	# Objective: a crystal that must be blasted, then its fragment collected.
	var cx := 11
	var cy := 9
	grid[cy][cx] = EMPTY
	entities.append(Entity.new("crystal", cx, cy))

	# Enemies with the three documented AI archetypes.
	for i in range(4 + level):
		var ex := 2 + randi() % (COLS - 4)
		var ey := 2 + randi() % (ROWS - 4)
		if grid[ey][ex] != EMPTY or (ex <= 2 and ey <= 2):
			continue
		var e := Entity.new("enemy", ex, ey)
		e.variant = i % 3
		e.speed = [3.0, 4.5, 5.5][e.variant]
		e.timer = randf() * 1.5 + 0.5
		entities.append(e)

	# Egg -> mount, and a boss every third level.
	var egg := Entity.new("egg", COLS - 2, 2)
	grid[2][COLS - 2] = EMPTY
	egg.variant = randi() % 5
	entities.append(egg)

	if level >= 3:
		boss_entity = Entity.new("boss", 7, 5)
		grid[5][7] = EMPTY
		entities.append(boss_entity)
		boss_system.start(((level - 3) % 3) + 1)
		show_message("BOSS BATTLE", 2.0)

	if mode == "battle":
		disease.apply(DiseaseSystem.Effect.SLOW, 6.0)
		show_message("BATTLE MODE", 2.0)


func restart() -> void:
	build_level()


func show_message(text: String, duration: float = 1.6) -> void:
	message = text
	message_timer = duration


# ----------------------------------------------------------------- input ---
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := (event as InputEventKey).keycode
	if not event.pressed:
		return
	match k:
		KEY_SPACE: want_bomb = true
		KEY_SHIFT: want_mount_action = true
		KEY_ENTER: want_bomb = true
		KEY_M:
			if game_state == "playing":
				mode = "battle" if mode == "solo" else "solo"
				show_message("MODE: " + mode.to_upper(), 1.2)
				restart()
		KEY_T:
			use_sheet_art = not use_sheet_art
			show_message("SHEET ART (DEV): " + str(use_sheet_art), 1.2)
		KEY_R:
			if game_state == "playing":
				restart()


func read_held_direction() -> Vector2i:
	## Polled every frame so holding a key produces continuous movement.
	var d := Vector2i.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		d = Vector2i(-1, 0)
	elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		d = Vector2i(1, 0)
	elif Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		d = Vector2i(0, -1)
	elif Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		d = Vector2i(0, 1)
	if touch_move != Vector2i.ZERO:
		d = touch_move
	return d


func setup_touch_controls() -> void:
	touch_layer = CanvasLayer.new()
	touch_layer.layer = 10
	add_child(touch_layer)
	var y := 632.0
	make_touch_button("LEFT", Vector2(30, y + 42), Vector2(62, 58),
		func(): touch_move = Vector2i(-1, 0),
		func(): if touch_move == Vector2i(-1, 0): touch_move = Vector2i.ZERO)
	make_touch_button("RIGHT", Vector2(154, y + 42), Vector2(62, 58),
		func(): touch_move = Vector2i(1, 0),
		func(): if touch_move == Vector2i(1, 0): touch_move = Vector2i.ZERO)
	make_touch_button("UP", Vector2(92, y), Vector2(62, 58),
		func(): touch_move = Vector2i(0, -1),
		func(): if touch_move == Vector2i(0, -1): touch_move = Vector2i.ZERO)
	make_touch_button("DOWN", Vector2(92, y + 84), Vector2(62, 58),
		func(): touch_move = Vector2i(0, 1),
		func(): if touch_move == Vector2i(0, 1): touch_move = Vector2i.ZERO)
	make_touch_button("BOMB", Vector2(470, y + 34), Vector2(100, 74),
		func(): want_bomb = true, func(): pass)
	make_touch_button("MOUNT", Vector2(578, y + 34), Vector2(76, 74),
		func(): want_mount_action = true, func(): pass)


func make_touch_button(text: String, pos: Vector2, sz: Vector2, down: Callable, up: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.custom_minimum_size = sz
	b.size = sz
	b.modulate = Color(1, 1, 1, 0.82)
	if not OS.has_feature("mobile"):
		b.modulate.a = 0.55
	touch_layer.add_child(b)
	b.button_down.connect(down)
	b.button_up.connect(up)


# ------------------------------------------------------------------ logic --
func _process(delta: float) -> void:
	if game_state == "title":
		if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ENTER) or want_bomb:
			game_state = "playing"
			build_level()
		want_bomb = false
		queue_redraw()
		return
	if game_state == "gameover":
		if Input.is_key_pressed(KEY_R) or want_bomb:
			game_state = "playing"
			restart()
		want_bomb = false
		queue_redraw()
		return

	if pending_rebuild:
		pending_rebuild = false
		build_level()
		queue_redraw()
		return
	renderer.tick(delta)
	powerups.update(delta)
	enemy_freeze = maxf(0.0, enemy_freeze - delta)
	move_vec = read_held_direction()
	if dying:
		death_timer -= delta
		if death_timer <= 0.0:
			dying = false
			if lives <= 0:
				game_state = "gameover"
				show_message("GAME OVER - press R", 9999.0)
				save_game()
			else:
				build_level()
				show_message("OUCH!")
			queue_redraw()
			return
	message_timer = maxf(0.0, message_timer - delta)
	shake = maxf(0.0, shake - delta * 2.5)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 6.0
	for p in particles:
		p["x"] += p["vx"] * delta
		p["y"] += p["vy"] * delta
		p["life"] -= delta
	particles = particles.filter(func(p): return p["life"] > 0.0)
	anim_player.update(delta)
	anim_blast.update(delta)
	anim_bomb.update(delta)
	disease.update(delta)
	if disease.consume_location_swap():
		var target: Entity = null
		for e in entities:
			if e.alive and e.kind == "enemy":
				target = e
				break
		if target != null:
			# Cancel in-flight moves so stale from/target do not slide entities back.
			for sw in [player, target]:
				sw.state = "idle"
				sw.data["target"] = null
				sw.data["move_t"] = 0.0
			var pg := Vector2i(player.gx, player.gy)
			player.gx = target.gx; player.gy = target.gy
			target.gx = pg.x; target.gy = pg.y
			player.px = float(player.gx); player.py = float(player.gy)
			target.px = float(target.gx); target.py = float(target.gy)
	for e in entities:
		if e.alive and e.kind == "blast" and e.data.get("hostile", false):
			for pe in entities:
				if pe.alive and pe.kind == "player" and pe.gx == e.gx and pe.gy == e.gy:
					hurt_player(pe)
					break
	invincible = maxf(0.0, invincible - delta)
	if mode == "battle":
		net.update(delta)
		for i in range(net.player_count()):
			var inp: Dictionary = net.get_input(i)
			update_player(net.get_entity(i), delta, inp["dir"], net.consume_bomb(i), false)
	else:
		update_player(player, delta, move_vec, want_bomb, want_mount_action)
	update_entities(delta)
	want_bomb = false
	want_mount_action = false
	queue_redraw()


func is_walkable(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= COLS or y >= ROWS:
		return false
	return grid[y][x] == EMPTY


func entity_at(kind: String, x: int, y: int) -> Entity:
	for e in entities:
		if e.alive and e.kind == kind and e.gx == x and e.gy == y:
			return e
	return null


func can_enter(x: int, y: int, e: Entity) -> bool:
	if not is_walkable(x, y):
		if e.data.get("pass_soft", false) and grid[y][x] == SOFT:
			return true
		return false
	var b := entity_at("bomb", x, y)
	if b != null and b != e.data.get("on_bomb") and not e.data.get("pass_bomb", false):
		return false
	return true


func start_move(e: Entity, d: Vector2i) -> void:
	e.state = "moving"
	e.dir = d
	e.data["target"] = Vector2i(e.gx + d.x, e.gy + d.y)
	e.data["from"] = Vector2i(e.gx, e.gy)
	e.data["move_t"] = 0.0


func step_move(e: Entity, delta: float, next_dir: Vector2i) -> bool:
	## Constant-speed, time-based movement with carry-over across cells.
	## Returns true if at least one cell boundary was crossed this frame.
	if e.state != "moving":
		return false
	var advance: float = maxf(0.0, delta * e.speed)
	var crossed := false
	var guard := 0
	while advance > 0.0 and e.state == "moving" and guard < 6:
		guard += 1
		var t: Vector2i = e.data["target"]
		var from: Vector2i = e.data.get("from", Vector2i(e.gx, e.gy))
		var mt: float = float(e.data.get("move_t", 0.0))
		var step: float = minf(1.0 - mt, advance)
		mt += step
		advance -= step
		e.px = lerpf(float(from.x), float(t.x), clampf(mt, 0.0, 1.0))
		e.py = lerpf(float(from.y), float(t.y), clampf(mt, 0.0, 1.0))
		if mt >= 1.0 - 0.0001:
			e.px = float(t.x)
			e.py = float(t.y)
			e.gx = t.x
			e.gy = t.y
			e.state = "idle"
			e.data["target"] = null
			e.data["move_t"] = 0.0
			crossed = true
			if e.kind == "player":
				check_pickup(e)
			# Chain immediately into the next cell using this frame's input.
			if next_dir != Vector2i.ZERO and can_enter(e.gx + next_dir.x, e.gy + next_dir.y, e):
				start_move(e, next_dir)
				e.data["on_bomb"] = null
			elif next_dir != Vector2i.ZERO:
				e.dir = next_dir   # face into the wall
		else:
			e.data["move_t"] = mt
	return crossed


func on_cell_reached(_e: Entity) -> void:
	pass


func mount_speed_multiplier() -> float:
	if not mount_system.is_mounted():
		return 1.0
	var m: Dictionary = mount_system.modifiers()
	return float(m.get("speed", 1.0))


func update_player(e: Entity, delta: float, dir: Vector2i, bomb_input: bool, mount_input: bool) -> void:
	if not e.alive:
		return
	e.data["invincible"] = maxf(0.0, float(e.data.get("invincible", 0.0)) - delta)
	var v: Vector2i = dir
	if disease.controls_reversed():
		v = -v
	if v == Vector2i.ZERO and disease.perpetual_motion():
		v = e.dir
	if v != Vector2i.ZERO:
		e.dir = v
	e.speed = move_speed * disease.speed_multiplier() * mount_speed_multiplier()

	step_move(e, delta, v)

	# Mount logic ticks every frame so cooldowns and abilities work while running.
	if e == player:
		mount_system.update(delta, {
			"dir": v, "action": mount_input, "grid": grid,
			"entities": entities, "soft_value": SOFT,
		})
		apply_mount_actions()

	if e.state == "idle":
		check_pickup(e)   # fallback for stationary pickups
		if v != Vector2i.ZERO and can_enter(e.gx + v.x, e.gy + v.y, e):
			start_move(e, v)
			e.data["on_bomb"] = null
		if bomb_input and disease.can_place_bombs():
			var limit: int = int(e.data.get("max_bombs", max_bombs))
			var owner := e
			var active_bombs := 0
			for other in entities:
				if other.alive and other.kind == "bomb" and other.data.get("owner") == owner:
					active_bombs += 1
			if active_bombs < limit and entity_at("bomb", e.gx, e.gy) == null:
				var b := Entity.new("bomb", e.gx, e.gy)
				b.timer = 2.0 * disease.roll_bomb_fuse_multiplier()
				b.data["initial_fuse"] = b.timer
				b.data["owner"] = owner
				b.blast_range = int(e.data.get("blast_range", blast_range))
				entities.append(b)
				e.data["on_bomb"] = b
				audio.play_sfx("place")


func apply_mount_actions() -> void:
	for act in mount_system.consume_actions():
		match act["type"]:
			"dash":
				# M8: re-apply the dash speed bonus from the mount system.
				var m: Dictionary = mount_system.modifiers()
				player.data["dash_speed"] = float(m.get("speed", 1.0))
			"kick_block":
				var frm: Vector2i = act["from"]
				var to: Vector2i = act["to"]
				if is_walkable(to.x, to.y):
					grid[frm.y][frm.x] = EMPTY
					grid[to.y][to.x] = SOFT
			"jump":
				# M9: validate landing cell before teleporting.
				var dest: Vector2i = act["to"]
				if is_walkable(dest.x, dest.y) and entity_at("bomb", dest.x, dest.y) == null:
					player.state = "idle"
					player.data["target"] = null
					player.gx = dest.x
					player.gy = dest.y
					player.px = float(dest.x)
					player.py = float(dest.y)
			"kick_bomb":
				var b: Entity = act["bomb"]
				b.data["kick_dir"] = act["dir"]
				b.data["kick_left"] = 3   # M10: integer cell count, not seconds
			"dance_charm":
				for e in entities:
					if e.kind == "enemy" and e.alive and e.cell().distance_to(act["center"]) <= act["radius"]:
						e.data["charmed"] = act["duration"]


func check_pickup(e: Entity) -> void:
	for p in entities.duplicate():
		if not p.alive:
			continue
		if p.gx != e.gx or p.gy != e.gy:
			continue
		if p.kind == "powerup":
			var res: Dictionary = powerups.apply(p.variant)
			apply_power_result(e, res)
			p.alive = false
			audio.play_sfx("powerup")
			show_message(str(res.get("name", "Power-up!")), 0.9)
		elif p.kind == "egg":
			var types := [MountSystem.Type.GREEN_DASH, MountSystem.Type.YELLOW_KICK_BLOCK,
				MountSystem.Type.PURPLE_JUMP, MountSystem.Type.BLUE_KICK_BOMB,
				MountSystem.Type.PINK_DANCE]
			if e == player:
				mount_system.attach(e, types[p.variant % 5])
				show_message("MOUNT!", 1.2)
			else:
				e.data["max_bombs"] = int(e.data.get("max_bombs", max_bombs)) + 1
			audio.play_sfx("powerup")
			p.alive = false
		elif p.kind == "fragment":
			score += 500
			p.alive = false
			level += 1
			pending_rebuild = true
			show_message("LEVEL CLEAR!")
			break
		elif p.kind == "coin":
			score += 50
			p.alive = false


func apply_power_result(e: Entity, res: Dictionary) -> void:
	if res.has("max_bombs"):
		var n: int = int(res["max_bombs"])
		e.data["max_bombs"] = int(e.data.get("max_bombs", max_bombs)) + n
		if e == player:
			max_bombs += n
	if res.has("blast_range"):
		var n: int = int(res["blast_range"])
		e.data["blast_range"] = int(e.data.get("blast_range", blast_range)) + n
		if e == player:
			blast_range += n
	if res.has("speed"):
		var s: float = float(res["speed"])
		if e == player:
			move_speed = minf(move_speed + s * 0.4, 12.0)
		else:
			e.data["speed_bonus"] = float(e.data.get("speed_bonus", 0.0)) + s * 0.4
	if res.has("invincible"):
		var iv: float = float(res["invincible"])
		e.data["invincible"] = iv
		if e == player:
			invincible = iv
	if res.has("lives"):
		var lv: int = int(res["lives"])
		if e == player:
			lives += lv
		else:
			e.data["lives"] = int(e.data.get("lives", 1)) + lv
	if res.has("shield"):
		e.data["shield"] = true
	if res.has("kick"):
		e.data["kick"] = true
	if res.has("remote"):
		e.data["remote"] = true
	if res.has("line_bomb"):
		e.data["line_bomb"] = true
	if res.has("pass_soft"):
		e.data["pass_soft"] = true
	if res.has("pass_bomb"):
		e.data["pass_bomb"] = true
	if res.has("freeze_enemies"):
		enemy_freeze = float(res["freeze_enemies"])
	score += 100


func update_entities(delta: float) -> void:
	for e in entities.duplicate():
		if not e.alive:
			continue
		match e.kind:
			"bomb":
				if float(e.data.get("kick_left", 0.0)) > 0.0:
					var d: Vector2i = e.data.get("kick_dir", Vector2i.ZERO)
					if d != Vector2i.ZERO and is_walkable(e.gx + d.x, e.gy + d.y) and entity_at("bomb", e.gx + d.x, e.gy + d.y) == null:
						e.gx += d.x
						e.gy += d.y
						e.px = float(e.gx)
						e.py = float(e.gy)
						e.data["kick_left"] = float(e.data["kick_left"]) - 1.0
					else:
						e.data["kick_left"] = 0.0
				e.timer -= delta
				if e.timer <= 0.0:
					detonate(e)
			"blast":
				e.timer -= delta
				if e.timer <= 0.0:
					e.alive = false
			"coin":
				e.timer -= delta
				if e.timer <= 0.0:
					e.alive = false
			"enemy":
				update_enemy(e, delta)
			"boss":
				boss_system.update(delta)
				for ev in boss_system.consume_events():
					match ev["type"]:
						"telegraph", "attack":
							show_message("BOSS: " + str(ev.get("name", "!")), 0.9)
						"shot":
							var atk: int = int(ev.get("attack", BossSystem.Attack.LASER_VOLLEY))
							match atk:
								BossSystem.Attack.LASER_VOLLEY:
									# A row of hostile beams across the player's row.
									for bx in range(1, COLS - 1):
										var beam := Entity.new("blast", bx, clampi(player.gy, 1, ROWS - 2))
										beam.timer = 0.45
										beam.data["hostile"] = true
										entities.append(beam)
								BossSystem.Attack.FLAME_BREATH:
									for by in range(1, ROWS - 1):
										var flame := Entity.new("blast", clampi(player.gx, 1, COLS - 2), by)
										flame.timer = 0.35
										flame.data["hostile"] = true
										entities.append(flame)
								BossSystem.Attack.BOMB_THROWS:
									var tb := Entity.new("bomb", player.gx, player.gy)
									tb.timer = 1.2
									tb.blast_range = 2
									tb.data["initial_fuse"] = 1.2
									tb.data["owner"] = e
									entities.append(tb)
						"vulnerable":
							show_message("VULNERABLE!", 0.9)
						"phase_change":
							show_message("PHASE %d" % ev["phase"], 1.4)
						"defeated":
							e.alive = false
							score += 5000
							show_message("BOSS DEFEATED", 2.0)

	# Drop dead entities each frame (equivalent to unlinking list nodes).
	var kept: Array[Entity] = []
	for e in entities:
		if e.alive:
			kept.append(e)
	entities = kept


func update_enemy(e: Entity, delta: float) -> void:
	# M11: charmed enemies wander randomly; clock power-up freezes all enemies.
	e.data["charmed"] = maxf(0.0, float(e.data.get("charmed", 0.0)) - delta)
	if enemy_freeze > 0.0 or e.data["charmed"] > 0.0:
		if e.state == "moving":
			step_move(e, delta, Vector2i.ZERO)
		return
	step_move(e, delta, Vector2i.ZERO)
	if e.state != "idle":
		return
	e.timer -= delta
	if e.timer > 0.0:
		return
	e.timer = randf() * 0.8 + 0.25

	var choices := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	if e.variant == 1 and e.data["charmed"] <= 0.0 and randf() < 0.55:
		# Chaser archetype: prefer the axis that closes distance to the nearest player.
		var target: Entity = player
		var best := 999.0
		for pe in entities:
			if pe.alive and pe.kind == "player":
				var d := float(absf(pe.gx - e.gx) + absf(pe.gy - e.gy))
				if d < best:
					best = d
					target = pe
		var dx := signi(target.gx - e.gx)
		var dy := signi(target.gy - e.gy)
		if dx != 0 and dy != 0:
			choices = ([Vector2i(dx, 0), Vector2i(0, dy)] if randf() < 0.5
				else [Vector2i(0, dy), Vector2i(dx, 0)])
		elif dx != 0:
			choices = [Vector2i(dx, 0)]
		elif dy != 0:
			choices = [Vector2i(0, dy)]

	choices.shuffle()
	for d in choices:
		if is_walkable(e.gx + d.x, e.gy + d.y):
			start_move(e, d)
			return


func detonate(bomb: Entity) -> void:
	bomb.alive = false
	var cells: Array[Vector2i] = [Vector2i(bomb.gx, bomb.gy)]
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

	for d in dirs:
		for i in range(1, bomb.blast_range + 1):
			var c := Vector2i(bomb.gx + d.x * i, bomb.gy + d.y * i)
			if c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= ROWS:
				break
			if grid[c.y][c.x] == SOLID:
				break
			cells.append(c)
			if grid[c.y][c.x] == SOFT:
				grid[c.y][c.x] = EMPTY
				if randf() < 0.45:
					spawn_powerup(c)
				break
			var other := entity_at("bomb", c.x, c.y)
			if other != null and other != bomb:
				other.timer = 0.0   # chain reaction

	shake = maxf(shake, 1.0)
	audio.play_sfx("blast")
	for c in cells:
		var ex := Entity.new("blast", c.x, c.y)
		ex.timer = 0.42
		ex.data["initial_fuse"] = 0.42
		entities.append(ex)
		spawn_particles(c.x, c.y, COL_BLAST, 6)
		affect_cell(c)


func affect_cell(c: Vector2i) -> void:
	for e in entities.duplicate():
		if not e.alive or e.gx != c.x or e.gy != c.y:
			continue
		match e.kind:
			"enemy":
				e.alive = false
				score += 100
			"boss":
				if boss_system.damage(1):
					show_message("HIT!", 0.5)
					audio.play_sfx("powerup")
				else:
					show_message("BLOCKED", 0.5)
			"crystal":
				e.alive = false
				entities.append(Entity.new("fragment", c.x, c.y))
				# Soft blocks turn into coins after the crystal breaks.
				for y in range(1, ROWS - 1):
					for x in range(1, COLS - 1):
						if grid[y][x] == SOFT:
							grid[y][x] = EMPTY
							var coin := Entity.new("coin", x, y)
							coin.timer = 15.0
							entities.append(coin)
			"player":
				hurt_player(e)


func hurt_player(e: Entity = player) -> void:
	if game_state != "playing" or dying:
		return
	if e.data.get("invincible", 0.0) > 0.0 or (e == player and invincible > 0.0):
		return
	if e.data.get("shield", false):
		e.data["shield"] = false
		show_message("SHIELD BLOCK!", 0.8)
		return
	e.data["invincible"] = 1.2
	audio.play_sfx("hurt")
	if mode == "battle":
		var slot := -1
		for i in range(net.player_count()):
			if net.get_entity(i) == e:
				slot = i
				break
		if slot >= 0:
			net.mark_dead(slot)
		e.alive = false   # P0 fix: actually remove the player from play
		if net.is_match_over():
			game_state = "gameover"
			show_message("PLAYER %d WINS!" % (net.get_winner() + 1), 9999.0)
		return
	# Play the CC0 death animation briefly before respawning.
	dying = true
	death_timer = 1.1
	lives -= 1


func spawn_powerup(c: Vector2i) -> void:
	var p := Entity.new("powerup", c.x, c.y)
	p.variant = randi() % PowerUpSystem.NAMES.size()
	entities.append(p)


func player_color(e: Entity) -> Color:
	if mode == "battle":
		for i in range(net.player_count()):
			if net.get_entity(i) == e:
				return net.slots[i].get("color", COL_PLAYER)
	return COL_PLAYER


# ----------------------------------------------------------------- draw ----
func _draw() -> void:
	if game_state == "title":
		var bg: Texture2D = cc0.gui.get("menu", null)
		if bg != null:
			draw_texture_rect(bg, Rect2((COLS * CELL - 360) * 0.5, 30, 360, 380), false)
		else:
			draw_rect(Rect2(0, 0, COLS * CELL, ROWS * CELL), Color(0.05, 0.07, 0.12), true)
		var f := ThemeDB.fallback_font
		draw_string(f, Vector2(180, 470), "GRID BLAST", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1.0, 0.85, 0.2))
		draw_string(f, Vector2(210, 510), "PRESS SPACE OR TAP TO START", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		draw_string(f, Vector2(225, 536), "M for 4-player battle mode", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 0.8, 0.9))
		return
	var board := Rect2(0, 0, COLS * CELL, ROWS * CELL)
	renderer.draw_backdrop(self, board)

	for y in range(ROWS):
		for x in range(COLS):
			var r := Rect2(x * CELL, y * CELL, CELL, CELL)
			var c: int = grid[y][x]
			if c == SOLID:
				renderer.draw_solid(self, r)
			elif c == SOFT:
				renderer.draw_soft(self, r)
			else:
				renderer.draw_floor(self, r, x, y)

	for pt in particles:
		draw_circle(Vector2(pt["x"], pt["y"]), 4.0 * (pt["life"] / 0.55), pt["color"])

	for e in entities:
		if not e.alive:
			continue
		var cx: float = e.px * CELL + CELL * 0.5
		var cy: float = e.py * CELL + CELL * 0.5
		var center := Vector2(cx, cy)
		var t: float = renderer.time
		match e.kind:
			"player":
				if dying and e == player:
					var frames: Array = cc0.die_frames
					if not frames.is_empty():
						var idx: int = clampi(int((1.1 - death_timer) / 1.1 * float(frames.size())), 0, frames.size() - 1)
						var dt: Texture2D = frames[idx]
						draw_texture_rect(dt, Rect2(center.x - 26, center.y - 42, 52, 82), false)
					else:
						draw_circle(center, 16.0, Color.RED)
				else:
					var frame: String = anim_player.current_tile() if e.state == "moving" else "walk_0"
					var off: Vector2 = anim_offset("player", frame)
					renderer.draw_hero(self, center + off, e.dir, e.state == "moving", player_color(e), t)
					if invincible > 0.0:
						draw_arc(center, CELL * 0.5, 0, TAU, 20, Color.WHITE, 2.0)
				if not disease.active_effects().is_empty() and not cc0.disease_frames.is_empty():
					var df: Array = cc0.disease_frames
					var di: int = int(t * 10.0) % df.size()
					var dtx: Texture2D = df[di]
					draw_texture_rect(dtx, Rect2(center.x - 24, center.y - 24, 48, 48), false)
			"enemy":
				renderer.draw_enemy(self, center, e.variant % 3, e.state == "moving", t)
			"bomb":
				var init_fuse: float = float(e.data.get("initial_fuse", 2.0))
				var danger: float = clampf(1.0 - e.timer / maxf(0.01, init_fuse), 0.0, 1.0)
				renderer.draw_bomb(self, center, t, danger)
			"blast":
				renderer.draw_explosion(self, center, clampf(1.0 - e.timer / 0.42, 0.0, 1.0))
			"powerup":
				renderer.draw_powerup(self, center, e.variant % 5, t)
			"crystal":
				renderer.draw_crystal(self, center, t)
			"fragment":
				renderer.draw_coin(self, center, t)
			"coin":
				renderer.draw_coin(self, center, t)
			"egg":
				renderer.draw_powerup(self, center, 4, t)
			"boss":
				renderer.draw_boss(self, center, boss_system.is_vulnerable(), t)
				var w := 84.0
				draw_rect(Rect2(cx - w / 2, cy - 34, w, 6), Color.BLACK)
				draw_rect(Rect2(cx - w / 2, cy - 34, w * boss_system.hp_ratio(), 6), Color.RED)

	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(12, ROWS * CELL + 22),
		"LIVES %d   BOMBS %d   FIRE %d   SCORE %d   BEST %d   LV %d" % [lives, max_bombs, blast_range, score, high_score, level],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	draw_string(f, Vector2(12, ROWS * CELL + 46),
		"Arrows/WASD move  SPACE bomb  SHIFT mount  M mode  R restart",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.75, 0.8, 0.8))
	var effects: Array[String] = []
	if mount_system.is_mounted():
		effects.append(mount_system.current_name())
	if invincible > 0.0:
		effects.append("INVINCIBLE %ds" % int(invincible))
	for eff in disease.active_effects():
		effects.append(DiseaseSystem.Effect.keys()[eff])
	for pk in powerups.active.keys():
		effects.append(PowerUpSystem.NAMES[pk])
	draw_string(f, Vector2(390, ROWS * CELL + 46),
		"%s  %s" % [mode.to_upper(), ", ".join(effects)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.85, 0.4))

	if message_timer > 0.0:
		var size := 34 if message == "LEVEL CLEAR!" else 24
		draw_string(f, Vector2(150, 250), message, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.YELLOW)
