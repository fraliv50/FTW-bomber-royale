extends SceneTree

const NEW_FIGHTERS := ["einstein", "marie_curie", "bruce_lee",
	"serena_williams", "mozart", "cleopatra",
	"netrunner", "royale_soldier", "space_marine", "survivor",
	"elon_musk", "taylor_swift", "dwayne_johnson", "cristiano_ronaldo", "billie_eilish",
	"keanu_reeves", "lionel_messi", "lebron_james", "rihanna", "zendaya",
	"strawberry", "banana", "orange_fruit", "apple",
	"blonde_warrior", "dark_hero", "headset_hero", "red_jersey_hero",
	"retro_sunglasses", "retro_wizard", "retro_hoodie", "retro_superhero"]

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://Faithful.tscn") as PackedScene
	var g: Node2D = packed.instantiate() as Node2D
	root.add_child(g)
	for name in NEW_FIGHTERS:
		assert(g.roster_names.has(name), "missing roster entry: " + name)
		for dir in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			for index in range(4):
				var tex: Texture2D = g.renderer.gemini.hero_frame(name, dir, index)
				assert(tex != null and tex.get_width() == 48 and tex.get_height() == 48,
					"bad frame: %s %s %d" % [name, str(dir), index])
	print("ROSTER: ", g.roster_names.size(), " sheets, new fighters OK")
	quit(0)
