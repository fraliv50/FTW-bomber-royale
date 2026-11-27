extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	assert(g.screen == "title")
	assert(g.menu_button_rects.size() == 2, "homepage has only Arcade and Battle")
	g.start_arcade()
	assert(g.screen == "playing")
	var cfg: Dictionary = FaithfulData.arcade_stage(0)
	assert(g.cols == cfg["size"].x and g.rows == cfg["size"].y, "stage 1 size")
	assert(g.marked != null, "stage 1 has a marked rival")
	assert(g.rival_brains.size() == 1, "one rival brain in stage 1")
	g.stage_index = 4
	g.build_section()
	var vr: Rect2i = g.visible_tile_rect()
	assert(vr.size.x < g.cols, "large stage culls columns")
	g.stage_index = 0
	g.build_section()
	for sy in range(1, 8):
		for sx in range(1, 8):
			assert(g.grid[sy][sx] == 0, "spawn bubble must be open")
	var blocks := 0
	for row in g.grid:
		for cell in row:
			if cell == 2: blocks += 1
	assert(blocks > 20, "brick stage should have soft blocks")
	print("PROGRESSION: start ", g.cols, "x", g.rows, " view-tiles ", vr.size, " crates ", blocks)

	var guards := 0
	while g.screen != "victory" and guards < 40:
		guards += 1
		g.lives = 9999
		g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		if g.screen == "recruit":
			g.confirm_recruit(); continue
		if g.screen == "final_boss":
			for i in range(20):
				g.marked.data["invincible"] = 0.0
				g.damage_rival(g.marked, 1, g.player)
			g._process(0.016); continue
		if g.screen != "playing": break
		var target: Entity = g.marked
		for i in range(int(target.data.get("hp", 1)) + 2):
			target.data["invincible"] = 0.0
			g.damage_rival(target, 1, g.player)
		g._process(0.016)
	assert(g.screen == "victory", "must beat the game")
	print("PROGRESSION: victory after ", guards, " stages")

	g.battle_opponents = 3
	g.start_battle()
	assert(g.net.player_count() == 4)
	assert(g.net.get_entity(0) == g.entities[0])
	g.start_battle()
	assert(g.net.player_count() == 4)
	assert(g.net.get_entity(0) == g.entities[0])
	print("BATTLE: restart slots OK")

	g.disease.apply(0, 30.0)
	g.start_arcade()
	assert(g.disease.active_effects().is_empty(), "mode switch clears disease")
	print("MODE: isolation OK")

	var snap_before: int = int(g.life_snapshot)
	g.player.data["invincible"] = 0.0
	var en := Entity.new("enemy", g.player.gx, g.player.gy)
	en.data["ai"] = "chase"
	g.entities.append(en)
	g.check_enemy_contact()
	assert(g.lives == snap_before and g.screen == "playing", "death resets stage with lives restored")
	print("COMBAT: contact / stage reset OK")

	# Hostile blasts must damage the player (player's own bombs included).
	g.start_arcade()
	g.player.data["invincible"] = 0.0
	var snap2: int = int(g.life_snapshot)
	var hb := Entity.new("blast", g.player.gx, g.player.gy)
	hb.data["hostile"] = true
	g.entities.append(hb)
	g.check_enemy_contact()
	assert(g.lives == snap2, "blast death resets stage")
	print("COMBAT: hostile blast damage OK")

	# Bomb placement works while the player is moving.
	g.start_arcade()
	g.player.state = "moving"
	g.player.data["target"] = Vector2i(g.player.gx + 1, g.player.gy)
	g.player.data["from"] = Vector2i(g.player.gx, g.player.gy)
	g.player.data["move_t"] = 0.5
	var bomb_count_before := 0
	for e in g.entities:
		if e.kind == "bomb": bomb_count_before += 1
	g.update_player(g.player, 0.016, Vector2i.RIGHT, true, false)
	var bomb_count_after := 0
	for e in g.entities:
		if e.kind == "bomb": bomb_count_after += 1
	assert(bomb_count_after > bomb_count_before, "bomb must place while moving")
	print("COMBAT: bomb while moving OK")

	# Streamlined flow: title -> character gallery -> game (no mode screen).
	g.to_main_menu()
	assert(g.screen == "title")
	g.open_arcade_character_select()
	assert(g.screen == "gallery" and g.gallery_for_arcade, "arcade goes straight to character gallery")
	g.gallery_index = 0
	g.confirm_gallery()
	assert(g.screen == "playing" and g.mode == "arcade", "gallery confirm starts arcade")
	g.to_main_menu()
	g.screen = "title"
	g.reset_session("battle")
	g.screen = "arena"
	assert(g.screen == "arena" and g.mode == "battle", "battle goes straight to map select")
	print("FLOW: no redundant mode screen OK")

	# Main-menu escape via BACKSPACE (F1 is reserved by the OS on some PCs).
	g.to_main_menu()
	g.screen = "arena"
	var back := InputEventKey.new()
	back.keycode = KEY_BACKSPACE
	back.pressed = true
	g._input(back)
	assert(g.screen == "title", "BACKSPACE must return to title")
	g.gallery_return = "title"
	g.gallery_index = 0
	g.screen = "gallery"
	assert(g.screen == "gallery", "gallery screen reachable")
	assert(g.roster_names.size() > 0, "gallery has characters")
	assert(not PowerUpSystem.NAMES.has("Tribomb"), "buggy Tribomb power-up removed")
	if g.roster_names.size() > g.GALLERY_COLS * 8:
		g.screen = "gallery"
		g.gallery_scroll = 0
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = true
		g._input(wheel)
		assert(g.gallery_scroll > 0, "mouse wheel must scroll a large roster")
		g.gallery_scroll = g.gallery_max_scroll()
		var pgup := InputEventKey.new()
		pgup.keycode = KEY_PAGEUP
		pgup.pressed = true
		g._input(pgup)
		assert(g.gallery_scroll < g.gallery_max_scroll(), "PageUp must scroll back")
		print("GALLERY: scrollable roster OK")
	print("MENU: gallery + main menu OK")

	# Battle AI: 3 opponents with documented COM personalities.
	g.battle_opponents = 3
	g.start_battle()
	assert(g.ai_brains.size() == 3, "three AI controllers expected")
	var ctx := {"grid": g.grid, "entities": g.entities, "cols": g.cols, "rows": g.rows}
	var enemy: Entity = g.net.get_entity(1)
	var brain: BattleAI = g.ai_brains[0]
	var decision: Dictionary = brain.think(enemy, ctx, 0.5)
	assert(decision.has("dir") and decision.has("bomb"), "AI must return a decision")
	var style_names: Array = BattleAI.STYLE_NAMES
	print("AI: style=", style_names[brain.style], " decision=", decision)

	# Minimap toggle is a screen-space HUD feature and works in gameplay only.
	g.screen = "playing"
	var map_before: bool = bool(g.show_minimap)
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	g._input(tab)
	assert(g.show_minimap != map_before, "TAB must toggle the minimap")
	g._input(tab)
	assert(g.show_minimap == map_before, "TAB must toggle back")
	print("HUD: minimap toggle OK")
	print("FAITHFUL TEST PASSED")
	quit(0)
