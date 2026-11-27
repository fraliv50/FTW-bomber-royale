extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Main.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.game_state = "playing"
	g.build_level()
	# Open a straight corridor so nothing blocks movement.
	for x in range(1, 13):
		g.grid[1][x] = g.EMPTY
	g.player.gx = 1; g.player.gy = 1
	g.player.px = 1.0; g.player.py = 1.0
	g.player.state = "idle"
	g.touch_move = Vector2i(1, 0)
	var start_x: int = g.player.gx
	for i in range(60):
		g._process(1.0 / 60.0)
	var travelled: int = g.player.gx - start_x
	print("SPEED: travelled ", travelled, " cells in 1s (target ~7)")
	assert(travelled >= 6, "movement too slow: " + str(travelled))
	print("SPEED TEST PASSED")
	quit(0)
