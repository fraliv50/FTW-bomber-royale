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
	# Stationary player so we can watch rivals.
	g.move_vec = Vector2i.ZERO
	var prev: Dictionary = {}
	for e in g.entities:
		if e.kind == "rival": prev[e] = Vector2i(e.gx, e.gy)
	var teleports := 0
	for frame in range(300):
		g.lives = 9999
		g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		g._process(0.0166)
		for e in g.entities:
			if not e.alive or e.kind != "rival": continue
			var p: Vector2i = prev.get(e, Vector2i(e.gx, e.gy))
			var dist: int = absi(e.gx - p.x) + absi(e.gy - p.y)
			if dist > 2:
				teleports += 1
				if teleports <= 20:
					print("TELEPORT frame=%d rival=%s %s -> %s state=%s target=%s on_bomb=%s" % [
						frame, str(e.data.get("character","")), str(p), str(Vector2i(e.gx,e.gy)),
						e.state, str(e.data.get("target")), str(e.data.get("on_bomb") != null)])
			prev[e] = Vector2i(e.gx, e.gy)
	print("TOTAL TELEPORTS (>2 cells/frame): %d over 300 frames" % teleports)
	quit(0)
