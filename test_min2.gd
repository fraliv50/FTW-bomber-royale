extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	print("A: start_arcade")
	g.start_arcade()
	var guards := 0
	while g.screen == "playing" and guards < 80:
		guards += 1
		g.pending_advance = true
		g._process(0.016)
		if guards % 10 == 0:
			print("  clear ", guards, " area=", g.area_index, " stage=", g.stage_index, " section=", g.section_index, " screen=", g.screen)
	print("B: after loop guards=", guards, " screen=", g.screen)
	print("C: start_battle")
	g.start_battle()
	print("D: battle players=", g.net.player_count())
	print("E: start_battle again")
	g.start_battle()
	print("F: battle players=", g.net.player_count())
	quit(0)
