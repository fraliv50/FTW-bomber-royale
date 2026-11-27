extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.start_arcade()
	g.stage_index = 3
	g.build_section()
	# Four supports, one of each role, placed beside soft blocks/rivals.
	for i in range(4):
		var s := Entity.new("support", 2 + i, 2)
		s.data["character"] = "hero_human"
		s.data["role"] = i
		s.data["max_bombs"] = 2
		s.data["blast_range"] = 2
		s.speed = g.move_speed
		g.supports.append(s)
		g.support_roles.append(i)
		g.support_respawn.append({"entity": s, "timer": 0.0})
	g.build_section()

	var bombs_placed := 0
	var bombs_by_role := [0, 0, 0, 0]
	var seen: Dictionary = {}
	var seen_early: Dictionary = {}
	for frame in range(900):
		g.lives = 9999
		g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		g._process(0.0166)
		for e in g.entities:
			if e.alive and e.kind == "bomb" and not seen.has(e):
				var o: Entity = e.data.get("owner")
				if o != null and o.kind == "support":
					seen[e] = true
					bombs_placed += 1
					bombs_by_role[int(o.data.get("role", 0))] += 1
	print("SUPPORT BOMBS: total=%d by_role=%s" % [bombs_placed, str(bombs_by_role)])
	var alive := 0
	for s in g.supports: if s.alive: alive += 1
	print("SUPPORT STATE: alive=%d/%d roles=%s" % [alive, g.supports.size(), str(g.support_roles)])
	quit(0)
