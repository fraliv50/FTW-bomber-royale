class_name GeminiArt
extends RefCounted
## Loads the AI-generated 4x4 directional character sheets (48px frames).
## Verified source rows for the Gemini sheets:
##   row 0 = front (down), row 1 = RIGHT-facing, row 2 = LEFT-facing, row 3 = back (up)
## No mirroring is needed - we select the correct source row directly.

const FRAME := 48
var sheets: Dictionary = {}
var _cache: Dictionary = {}
var _images: Dictionary = {}


func _init() -> void:
	var folders := ["res://assets/generated/", "res://assets/generated/directional/", "res://assets/generated/roster/"]
	for folder in folders:
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		for file in dir.get_files():
			if not file.ends_with(".png"):
				continue
			var name: String = file.trim_suffix(".png")
			var path: String = folder + file
			var t := load(path) as Texture2D
			if t != null and t.get_width() == 192 and t.get_height() == 192:
				sheets[name] = t
				_images[name] = t.get_image()
	print("GeminiArt: loaded ", sheets.size(), " hero sheets")


func src_row(dir: Vector2i) -> int:
	if dir.y < 0: return 3       # up / back
	if dir.x > 0: return 1       # facing RIGHT (verified)
	if dir.x < 0: return 2       # facing LEFT (verified)
	return 0                     # down / front


func hero_frame(name: String, dir: Vector2i, index: int) -> Texture2D:
	if not _images.has(name):
		return null
	var r: int = src_row(dir)
	var key := "%s_%d_%d" % [name, r, index % 4]
	if _cache.has(key):
		return _cache[key]
	var img: Image = _images[name]
	var cell := img.get_region(Rect2i(float(index % 4) * FRAME, float(r * FRAME), FRAME, FRAME))
	var tex := ImageTexture.create_from_image(cell)
	_cache[key] = tex
	return tex


func frame(name: String, dir: Vector2i, index: int) -> Texture2D:
	return hero_frame(name, dir, index)
