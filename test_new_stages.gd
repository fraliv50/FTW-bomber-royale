extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.start_arcade()
	for s in range(FaithfulData.ARCADE_STAGES.size()):
		g.stage_index = s
		g.build_section()
		var rivals := 0; var tough := 0; var fillers := 0; var marked := 0
		for e in g.entities:
			if e.kind == "rival":
				rivals += 1
				if e.data.get("tough", false): tough += 1
				if e.data.get("marked", false): marked += 1
			elif e.kind == "enemy": fillers += 1
		var cfg: Dictionary = FaithfulData.arcade_stage(s)
		assert(g.cols == cfg["size"].x and g.rows == cfg["size"].y)
		assert(rivals == int(cfg["rivals"]), "rival count stage %d: %d != %d" % [s+1, rivals, cfg["rivals"]])
		assert(tough == int(cfg["tough"]))
		assert(fillers == int(cfg["fillers"]))
		assert(marked == 1, "exactly one marked rival stage %d" % (s+1))
		print("STAGE %d: %dx%d rivals=%d tough=%d fillers=%d marked=%d" % [
			s+1, g.cols, g.rows, rivals, tough, fillers, marked])
	quit(0)
