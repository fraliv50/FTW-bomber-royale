extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var loader := SpriteSheetLoader.new()
	assert(loader.sheet != null, "sheet did not load")
	print("SPRITES: loaded ", loader.regions.size(), " regions")
	for k in ["bomb_0", "powerup_fire", "tile_brick"]:
		var t := loader.texture(k)
		assert(t != null, "missing region: " + k)
		print("  ", k, " -> ", t.region)
	print("SPRITE TEST PASSED")
	quit(0)
