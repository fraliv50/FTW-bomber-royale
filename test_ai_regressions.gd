extends SceneTree

var issues: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.start_arcade()
	g.stage_index = 3
	g.build_section()

	var rival: Entity = null
	for e in g.entities:
		if e.kind == "rival": rival = e; break
	assert(rival != null)
	var cfg: Dictionary = FaithfulData.arcade_stage(3)
	if int(rival.data.get("blast_range", -1)) != int(cfg["rival_range"]):
		issues.append("rival data blast_range not wired")

	# Bomb range comes from the actor, not the player's global range.
	g.update_player(rival, 0.016, Vector2i.ZERO, true, false)
	var rb: Entity = null
	for e in g.entities:
		if e.kind == "bomb" and e.data.get("owner") == rival: rb = e; break
	if rb == null or int(rb.blast_range) != int(cfg["rival_range"]) or int(rb.data.get("blast_range", -1)) != rb.blast_range:
		issues.append("rival bomb range not wired")

	# One hit per blast, not one per frame.
	g.damage_rival(rival, 1, g.player)
	var hp1: int = int(rival.data.get("hp", 1))
	g.damage_rival(rival, 1, g.player)
	if int(rival.data.get("hp", 1)) != hp1:
		issues.append("rival takes repeated damage from one blast")
	rival.data["invincible"] = 0.0
	g.damage_rival(rival, 1, g.player)
	if int(rival.data.get("hp", 1)) != hp1 - 1:
		issues.append("i-frames block legitimate later hits")

	# Rival-inflicted death must not clear the stage.
	var target: Entity = g.marked
	if target != null:
		target.data["hp"] = 1
		target.data["invincible"] = 0.0
		g.damage_rival(target, 1, rival)
		if g.stage_cleared or g.screen == "recruit":
			issues.append("rival infighting cleared the stage")
		target.alive = true
		target.data["hp"] = 1
		target.data["invincible"] = 0.0
		g.damage_rival(target, 1, g.player)
		if not g.stage_cleared:
			issues.append("player kill did not clear the stage")

	# Brain stays bound to its entity after another rival dies.
	g.start_arcade(); g.stage_index = 3; g.build_section()
	var brains_before: Array = []
	var entities_before: Array = []
	for e in g.entities:
		if e.kind == "rival":
			entities_before.append(e)
			brains_before.append(e.data.get("brain"))
	var victim: Entity = entities_before[0]
	victim.alive = false
	g.update_entities(0.016)
	for i in range(1, entities_before.size()):
		if entities_before[i].data.get("brain") != brains_before[i]:
			issues.append("brain binding shifted after rival death")
			break

	if issues.is_empty(): print("AI REGRESSIONS: NO ISSUES")
	else:
		print("AI REGRESSIONS ISSUES:")
		for s in issues: print("  ! ", s)
	quit(0)
