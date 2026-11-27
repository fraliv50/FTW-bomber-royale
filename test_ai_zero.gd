extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.battle_opponents = 3
	g.start_battle()
	var waiting := 0
	var stuck := 0
	var total := 0
	for i in range(2000):
		g.lives = 9999
		g.invincible = 1.0e9
		for e in g.entities:
			if e.kind == "player": e.data["invincible"] = 1.0e9
		g._process(0.08)
		if g.screen != "playing": break
		for brain in g.ai_brains:
			total += 1
			if brain.dir == Vector2i.ZERO:
				if brain.think_timer > 0.0: waiting += 1
				else: stuck += 1
	print("AI: total=%d waiting=%d (%.1f%%) stuck=%d (%.1f%%)" % [
		total, waiting, 100.0 * float(waiting) / float(total),
		stuck, 100.0 * float(stuck) / float(total)])
	quit(0)
