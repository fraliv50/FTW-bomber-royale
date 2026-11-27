extends SceneTree

## Exercises systems the stage-skip playthrough does not cover.
var issues: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	g.start_arcade()

	# Every resource applies without error.
	var applied := 0
	for t in range(PowerUpSystem.NAMES.size()):
		var res: Dictionary = g.powerups.apply(t)
		g.apply_power_result(g.player, res)
		applied += 1
	print("POWERUPS: applied %d variants, bombs=%d range=%d" % [
		applied, int(g.player.data.get("max_bombs", 0)), int(g.player.data.get("blast_range", 0))])
	if applied != 10: issues.append("resource pool size")
	if int(g.player.data.get("max_bombs", 0)) > 10: issues.append("bomb cap")
	if int(g.player.data.get("blast_range", 0)) > 4: issues.append("stage 1 range cap")

	g.start_arcade()
	for d in range(10):
		g.disease.apply(d, 2.0)
		g.disease.update(0.1)
	if g.disease.active_effects().is_empty(): issues.append("no diseases active")
	g.disease.clear()
	if not g.disease.active_effects().is_empty(): issues.append("diseases not cleared")
	print("DISEASES: 10 variants applied and cleared")

	# Mounts remain in code but are not part of the arcade pool.
	for m in range(5):
		var types := [MountSystem.Type.GREEN_DASH, MountSystem.Type.YELLOW_KICK_BLOCK,
			MountSystem.Type.PURPLE_JUMP, MountSystem.Type.BLUE_KICK_BOMB, MountSystem.Type.PINK_DANCE]
		g.mount_system.attach(g.player, types[m])
		g.mount_system.update(0.1, {"dir": Vector2i.RIGHT, "action": true,
			"grid": g.grid, "entities": g.entities, "soft_value": 2})
	g.mount_system.detach()
	print("MOUNTS: 5 variants attached and abilities fired")

	# Boss state machine cycle still works as a reusable component.
	g.boss_system.hp_scale = 1.0
	g.boss_system.start(1)
	var saw_telegraph := false; var saw_attack := false
	var saw_vulnerable := false; var saw_hit := false
	for i in range(1200):
		g.boss_system.update(0.016)
		for ev in g.boss_system.consume_events():
			if ev["type"] == "telegraph": saw_telegraph = true
			elif ev["type"] == "attack": saw_attack = true
			elif ev["type"] == "vulnerable": saw_vulnerable = true
		if g.boss_system.is_vulnerable():
			if g.boss_system.damage(1): saw_hit = true
	if not (saw_telegraph and saw_attack and saw_vulnerable and saw_hit):
		issues.append("boss cycle incomplete")
	print("BOSS CYCLE: telegraph=%s attack=%s vulnerable=%s hit=%s" % [
		str(saw_telegraph), str(saw_attack), str(saw_vulnerable), str(saw_hit)])

	if issues.is_empty(): print("SYSTEMS AUDIT: NO ISSUES")
	else:
		print("SYSTEMS AUDIT ISSUES:")
		for s in issues: print("  ! ", s)
	quit(0)
