extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	for area in range(5):
		g.area_index = area
		g.stage_index = 0
		g.section_index = 0
		g.start_arcade()
		g.area_index = area
		g.build_section()
		var enemies := 0
		for e in g.entities:
			if e.kind == "enemy": enemies += 1
		var intended: int = 8 + 2 * g.stage_index + 2 * area + int(g.cols * g.rows / 512)
		print("AREA %d: intended enemies=%d actual=%d" % [area + 1, intended, enemies])
	quit(0)
