extends SceneTree

var issues: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.start_arcade()
	assert(g.show_minimap, "minimap on by default")

	var guards := 0
	while g.screen != "victory" and guards < 40:
		guards += 1
		g.lives = 9999
		g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		if g.screen == "recruit":
			g.confirm_recruit()
			continue
		if g.screen == "final_boss":
			assert(g.marked != null, "final boss must be marked")
			for i in range(20):
				g.marked.data["invincible"] = 0.0
				g.damage_rival(g.marked, 1, g.player)
			g._process(0.016)
			continue
		if g.screen != "playing": break
		assert(g.marked != null, "stage %d has a marked target" % (g.stage_index + 1))
		# Death test after first recruit: supports must persist.
		if g.stage_index == 2 and g.supports.size() == 2:
			var before: int = int(g.supports.size())
			var snap: int = int(g.life_snapshot)
			g.player.data["invincible"] = 0.0
			g.hurt_player(g.player)
			assert(g.supports.size() == before, "recruits survive a stage reset")
			assert(g.lives == snap, "lives restored to snapshot")
		var target: Entity = g.marked
		var hp: int = int(target.data.get("hp", 1))
		for i in range(hp + 2):
			target.data["invincible"] = 0.0
			g.damage_rival(target, 1, g.player)
		g._process(0.016)

	if g.screen != "victory":
		issues.append("did not reach victory: %s after %d steps" % [g.screen, guards])
	print("RIVAL RUN: stages=5 supports=%d lives=%d final=%s" % [
		g.supports.size(), g.lives, g.screen])

	# Block respawn must not trap actors.
	g.start_arcade()
	for i in range(400):
		g._process(0.1)
	var overlap := 0
	for pb in g.pending_blocks:
		if g.entity_at_any(int(pb["x"]), int(pb["y"])) != null: overlap += 1
	if overlap > 0: issues.append("respawn block would overlap an actor")
	print("BLOCK RESPAWN: %d pending, %d overlaps" % [g.pending_blocks.size(), overlap])

	# Resource pool.
	if PowerUpSystem.NAMES.size() != 10:
		issues.append("resource pool size")
	if not PowerUpSystem.NAMES.has("Reverse"):
		issues.append("uno reverse missing")

	if issues.is_empty():
		print("RIVAL PLAYTHROUGH: NO ISSUES")
	else:
		print("RIVAL PLAYTHROUGH ISSUES:")
		for s in issues: print("  ! ", s)
	quit(0)
