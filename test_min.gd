extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	print("STEP 1")
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	print("STEP 2 screen=", g.screen)
	g.start_arcade()
	print("STEP 3 screen=", g.screen, " size=", g.cols, "x", g.rows)
	g.pending_advance = true
	print("STEP 4")
	g._process(0.016)
	print("STEP 5 screen=", g.screen, " section=", g.section_index, " stage=", g.stage_index)
	quit(0)
