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
	var bad := 0
	for frame in range(120):
		g.lives = 9999
		g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		for i in range(g.entities.size()):
			var e: Entity = g.entities[i]
			if not e.alive or e.kind != "rival": continue
			var brain: BattleAI = e.data.get("brain")
			if brain == null: continue
			var ctx := {"grid": g.grid, "entities": g.entities, "cols": g.cols, "rows": g.rows}
			var decision: Dictionary = brain.think(e, ctx, 0.0166)
			var d: Vector2i = decision["dir"]
			if absi(d.x) > 1 or absi(d.y) > 1 or (d.x != 0 and d.y != 0):
				bad += 1
				if bad <= 10:
					print("BAD DIR frame=%d rival=%s dir=%s bomb=%s goal? state=%s" % [frame, str(e.data.get("character")), str(d), str(decision["bomb"]), e.state])
		g._process(0.0166)
	print("BAD DIR count (non-unit or diagonal):", bad)
	quit(0)
