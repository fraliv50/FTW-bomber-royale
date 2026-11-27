extends SceneTree

## Full god-mode playthrough harness. Drives the real game controller through
## every arcade section, bosses and final boss, then a full timed battle match.
## Logs anomalies instead of asserting away problems.

const GOD_INVINCIBLE := 1.0e9
const MAX_FRAMES := 20000

var anomalies: Array[String] = []
var section_log: Array[String] = []
var boss_kills := 0
var boss_was_defeated := false
var frames := 0

func _init() -> void:
	call_deferred("_run")

func god(g: Node2D) -> void:
	g.lives = 9999
	g.invincible = GOD_INVINCIBLE
	for e in g.entities:
		if e.alive and e.kind == "player":
			e.data["invincible"] = GOD_INVINCIBLE
	if g.stage_time < 60.0:
		g.stage_time = 300.0
	# Deliberately do NOT refill battle round_time — the match must be able to
	# time out and resolve on its own.

func kill_boss(g: Node2D) -> void:
	var bs = g.boss_system
	if not bs.is_defeated():
		boss_was_defeated = false   # a fresh boss has started
	var guard := 0
	while not bs.is_defeated() and guard < 12:
		guard += 1
		if not bs.is_vulnerable():
			bs._enter_vulnerable()
		bs.damage(9999)
	if bs.is_defeated():
		if not boss_was_defeated:
			boss_kills += 1
		boss_was_defeated = true
	else:
		boss_was_defeated = false
		anomalies.append("BOSS would not die after 12 forced hits")

func note_level(g: Node2D) -> void:
	var solids := 0
	var softs := 0
	for row in g.grid:
		for c in row:
			if c == 1: solids += 1
			elif c == 2: softs += 1
	var open_spawn := true
	for y in range(1, 6):
		for x in range(1, 6):
			if g.grid[y][x] != 0: open_spawn = false
	if not open_spawn:
		anomalies.append("spawn zone blocked at area %d stage %d sec %d" % [g.area_index, g.stage_index, g.section_index])
	if g.entities.size() > 900:
		anomalies.append("entity explosion: %d at area %d stage %d" % [g.entities.size(), g.area_index, g.stage_index])
	if g.cam_top_left.x < 0 or g.cam_top_left.y < 0 or g.cam_top_left.x > g.world_w or g.cam_top_left.y > g.world_h:
		anomalies.append("camera outside world: %s" % str(g.cam_top_left))
	section_log.append("A%d-S%d-C%d %dx%d solids=%d soft=%d ents=%d" % [
		g.area_index + 1, g.stage_index + 1, g.section_index + 1,
		g.cols, g.rows, solids, softs, g.entities.size()])

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.start_arcade()
	var last_section := -1
	var last_area := -1
	var last_stage := -1

	while frames < MAX_FRAMES and g.screen != "victory":
		frames += 1
		god(g)

		# Exercise real systems occasionally, not just stage skipping.
		if frames % 37 == 0 and g.screen == "playing":
			g.want_bomb = true
		if frames % 11 == 0:
			g.move_vec = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][frames / 11 % 4]

		if g.screen == "final_boss":
			if g.boss_system.is_active() and not g.boss_system.is_defeated():
				kill_boss(g)
			g._process(0.016)
			continue

		# Log each new section once.
		var sid: int = g.area_index * 10000 + g.stage_index * 100 + g.section_index
		if sid != last_section:
			last_section = sid
			note_level(g)
			last_area = g.area_index
			last_stage = g.stage_index

		# Boss sections must actually be beaten before advancing.
		if g.boss_system.is_active() and not g.boss_system.is_defeated():
			kill_boss(g)
			g._process(0.016)   # update_boss consumes the defeat event
			continue

		# Advance the section (fragment pickup simulation).
		g.pending_advance = true
		g._process(0.016)

	if g.screen != "victory":
		anomalies.append("did NOT reach victory; screen=%s frames=%d" % [g.screen, frames])

	print("PLAYTHROUGH: frames=%d sections=%d bosses=%d final=%s" % [
		frames, section_log.size(), boss_kills, g.screen])
	print("AREAS: reached area %d stage %d" % [last_area + 1, last_stage + 1])
	for s in section_log:
		print("  ", s)

	# ---- Full battle match with 3 CPU opponents --------------------------
	g.to_main_menu()
	g.battle_opponents = 3
	g.start_battle()
	var battle_frames := 0
	var max_battle := 4000
	var ai_zero := 0
	while battle_frames < max_battle and g.screen != "gameover":
		battle_frames += 1
		god(g)
		g._process(0.08)
		for brain in g.ai_brains:
			if brain.dir == Vector2i.ZERO:
				ai_zero += 1
		if g.entities.size() > 900:
			anomalies.append("battle entity explosion: %d" % g.entities.size())
			break
	print("BATTLE: frames=%d screen=%s players=%d ai_zero_samples=%d" % [
		battle_frames, g.screen, g.net.player_count(), ai_zero])
	if g.screen != "gameover":
		anomalies.append("battle never resolved")

	if anomalies.is_empty():
		print("PLAYTHROUGH: NO ANOMALIES")
	else:
		print("ANOMALIES (%d):" % anomalies.size())
		for a in anomalies:
			print("  ! ", a)
	quit(0)
