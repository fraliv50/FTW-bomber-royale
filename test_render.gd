extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Main.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	# render a few frames so the sprite loader and _draw run
	for i in range(3):
		g._process(0.016)
		g.queue_redraw()
		await process_frame
	# verify sprite regions are being used
	assert(g.sprites.has_region("player_idle"), "player_idle missing")
	assert(g.sprites.has_region("bomb_0"), "bomb_0 missing")
	print("RENDER TEST PASSED: art=", g.use_sheet_art, " regions=", g.sprites.regions.size())
	quit(0)
