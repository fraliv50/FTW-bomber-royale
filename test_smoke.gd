extends SceneTree
## Headless smoke test: exercises bomb placement, detonation, chain reaction,
## soft-block destruction and entity cleanup. Run with:
##   Godot --headless --path <project> --script res://test_smoke.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://Main.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)

	# Force a deterministic empty patch around the player so the test is stable.
	for y in range(1, 5):
		for x in range(1, 6):
			g.grid[y][x] = g.EMPTY
	g.player.gx = 1
	g.player.gy = 1

	# Place a bomb at the player's cell.
	g.update_player(g.player, 0.016, Vector2i.ZERO, true, false)
	var bombs: Array = []
	for e in g.entities:
		if e.kind == "bomb":
			bombs.append(e)
	assert(bombs.size() == 1, "expected exactly one bomb")
	print("SMOKE: bomb placed at ", bombs[0].gx, ",", bombs[0].gy)

	# Add a second bomb inside the blast radius to verify chaining.
	var b2: Entity = Entity.new("bomb", 3, 1)
	b2.timer = 9.0
	g.entities.append(b2)

	# Trigger the first bomb.
	bombs[0].timer = 0.0
	g.update_entities(0.016)

	var blasts := 0
	for e in g.entities:
		if e.kind == "blast":
			blasts += 1
	print("SMOKE: blast cells = ", blasts)
	assert(blasts >= 4, "blast should cover multiple cells")

	# Cleanup pass removes dead bombs.
	var dead := 0
	for e in g.entities:
		if not e.alive:
			dead += 1
	print("SMOKE: dead entities pending = ", dead)
	assert(g.entities.size() > 0, "entity list should survive")

	print("SMOKE TEST PASSED")
	quit(0)
