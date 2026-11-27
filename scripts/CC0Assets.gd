class_name CC0Assets
extends RefCounted
## Loads the CC0 public-domain asset packs (Bombman 2D Resources by Drummyfish,
## DENZI CC0). All are CC0 1.0 — free for commercial use, no attribution needed.

const DIR := "res://assets/cc0/"

var env: Array = []              # 7 themes: each {floor, wall, block}
var explosions: Array[Texture2D] = []
var items: Dictionary = {}
var gui: Dictionary = {}
var player_frames: Dictionary = {}
var denzi_monsters: Texture2D
var die_frames: Array[Texture2D] = []
var disease_frames: Array[Texture2D] = []


func _init() -> void:
	for i in range(1, 8):
		env.append({
			"floor": _tex("tile_env%d_floor.png" % i),
			"wall": _tex("tile_env%d_wall.png" % i),
			"block": _tex("tile_env%d_block.png" % i),
		})
	for i in range(1, 11):
		var t := _tex("animation_explosion%d.png" % i)
		if t:
			explosions.append(t)
	var item_files := {
		"bomb": "item_bomb.png", "flame": "item_flame.png", "speedup": "item_speedup.png",
		"multibomb": "item_multibomb.png", "detonator": "item_detonator.png",
		"shoe": "item_shoe.png", "spring": "item_spring.png", "disease": "item_disease.png",
		"random": "item_random.png", "superflame": "item_superflame.png",
		"glove": "item_boxing_glove.png", "throw": "item_throwing_glove.png",
	}
	for k in item_files.keys():
		var t := _tex(item_files[k])
		if t:
			items[k] = t
	gui = {
		"menu": _tex("gui_menu_background.png"),
		"cursor": _tex("gui_cursor.png"),
		"board": _tex("gui_info_board.png"),
		"mapbg": _tex("other_map_background.png"),
		"shadow": _tex("other_shadow.png"),
	}
	for d in ["down", "up", "left", "right"]:
		player_frames[d] = [
			_tex("player_%s_walk1.png" % d),
			_tex("player_%s.png" % d),
			_tex("player_%s_walk3.png" % d),
		]
	for i in range(1, 8):
		var d := _tex("animation_die%d.png" % i)
		if d:
			die_frames.append(d)
	for i in range(1, 7):
		var d := _tex("animation_disease%d.png" % i)
		if d:
			disease_frames.append(d)
	denzi_monsters = _tex("denzi/32x32_ortho_monster_Denzi121202-1.png")
	print("CC0Assets: ", env.size(), " themes, ", explosions.size(), " blast frames, ", die_frames.size(), " death frames")


func _tex(name: String) -> Texture2D:
	var path := DIR + name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func theme(i: int) -> Dictionary:
	return env[i % env.size()]


func has_theme(i: int) -> bool:
	return not env.is_empty() and env[i % env.size()]["floor"] != null
