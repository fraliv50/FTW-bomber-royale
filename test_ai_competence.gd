extends SceneTree

var issues: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.start_arcade()
	g.stage_index = 3   # 7 rivals, 2 tough, 6 fillers
	g.build_section()
	# Give the player three supports of each useful role.
	for i in range(3):
		var s := Entity.new("support", 2 + i, 2)
		s.data["character"] = "hero_human"
		s.data["role"] = i % 4
		s.data["max_bombs"] = 1
		s.data["blast_range"] = 2
		g.supports.append(s)
		g.support_roles.append(s.data["role"])
		g.support_respawn.append({"entity": s, "timer": 0.0})
	g.build_section()

	var start_pos: Array[Vector2i] = []
	for s in g.supports: start_pos.append(Vector2i(s.gx, s.gy))
	var initial_rivals := 0
	for e in g.entities: if e.kind == "rival": initial_rivals += 1
	var self_kills := 0
	var early_bombs := 0
	var early_seen: Dictionary = {}
	var player_pos := Vector2i(g.player.gx, g.player.gy)
	var initial_filler: int = 9999
	for e in g.entities:
		if e.alive and e.kind == "enemy":
			initial_filler = mini(initial_filler, absi(e.gx - player_pos.x) + absi(e.gy - player_pos.y))

	for frame in range(600):   # 10 seconds at 0.0166
		g.lives = 9999
		g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		g._process(0.0166)
		if frame < 120:   # first 2 seconds
			for e in g.entities:
				if e.alive and e.kind == "bomb" and not early_seen.has(e):
					var o: Entity = e.data.get("owner")
					if o != null and o.kind == "support":
						early_seen[e] = true
						early_bombs += 1
		for e in g.entities:
			if not e.alive and e.kind == "rival":
				# Count rivals that died without a support/player nearby as self-kills.
				var near_support := false
				for s in g.supports:
					if s.alive and absi(s.gx - e.gx) + absi(s.gy - e.gy) <= 4: near_support = true
				if not near_support: self_kills += 1

	var moved := 0
	for i in range(g.supports.size()):
		if Vector2i(g.supports[i].gx, g.supports[i].gy) != start_pos[i]: moved += 1
	var rival_alive := 0
	for e in g.entities: if e.alive and e.kind == "rival": rival_alive += 1

	# Fillers should have closed distance to the player.
	var filler_dist := 9999
	for e in g.entities:
		if e.alive and e.kind == "enemy":
			var d: int = absi(e.gx - player_pos.x) + absi(e.gy - player_pos.y)
			filler_dist = mini(filler_dist, d)

	var fstates: Array[String] = []
	for e in g.entities:
		if e.alive and e.kind == "enemy":
			fstates.append("%s/%s/%.1f" % [e.state, str(e.data.get("fov_state", "?")), e.speed])
	print("FILLERS: ", fstates.slice(0, 6))
	print("AI: supports_moved=%d/%d early_support_bombs=%d self_kills=%d rivals=%d/%d nearest_filler=%d (from %d)" % [
		moved, g.supports.size(), early_bombs, self_kills, rival_alive, initial_rivals, filler_dist, initial_filler])
	if moved < g.supports.size() / 2: issues.append("supports barely move")
	if early_bombs > 0: issues.append("support bombs spawn instantly at stage start")
	if self_kills > 3: issues.append("rivals kill themselves too often")
	if rival_alive < initial_rivals - 2: issues.append("rivals wiped out without player action")
	if filler_dist > initial_filler - 8: issues.append("fillers do not close distance")

	# Isolate rivals with no supports at all: any deaths are self-inflicted.
	g.supports.clear(); g.support_roles.clear(); g.support_respawn.clear()
	g.build_section()
	var rivals0 := 0
	for e in g.entities: if e.kind == "rival": rivals0 += 1
	for frame in range(600):
		g.lives = 9999; g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		g._process(0.0166)
	var rivals1 := 0
	for e in g.entities: if e.alive and e.kind == "rival": rivals1 += 1
	print("AI SOLO: rivals %d -> %d in 10s" % [rivals0, rivals1])
	if rivals1 < rivals0 - 1: issues.append("rivals still self-destruct without supports")

	if issues.is_empty(): print("AI COMPETENCE: NO ISSUES")
	else:
		print("AI COMPETENCE ISSUES:")
		for s in issues: print("  ! ", s)
	quit(0)
