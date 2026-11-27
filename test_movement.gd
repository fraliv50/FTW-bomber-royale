extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Main.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.game_state = "playing"
	g.build_level()
	# Simulate holding a direction via the touch channel.
	g.touch_move = Vector2i(1, 0)
	for i in range(3):
		g._process(0.016)
	assert(g.move_vec == Vector2i(1, 0), "held direction not polled")
	print("MOVEMENT: held dir = ", g.move_vec)
	# Verify player actually advances over multiple frames without new key events.
	var start_x: int = g.player.gx
	for i in range(40):
		g._process(0.016)
	print("MOVEMENT: player x ", start_x, " -> ", g.player.gx)
	assert(g.player.gx > start_x, "player did not move continuously")
	# Facing should follow held direction.
	assert(g.player.dir == Vector2i(1, 0), "facing not updated")
	print("MOVEMENT TEST PASSED")
	quit(0)
