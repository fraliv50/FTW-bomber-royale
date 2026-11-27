class_name SpriteSheetLoader
extends RefCounted
## Loads named sprite regions from a manifest-driven sheet so art can be
## swapped without touching game logic. Uses the supplied sheet as a temporary
## placeholder only — do not ship third-party/derivative art in a release.

var sheet: Texture2D
var regions: Dictionary = {}
var _failed: Array[String] = []


func _init(manifest_path: String = "res://assets/manifest.json") -> void:
	var f := FileAccess.open(manifest_path, FileAccess.READ)
	if f == null:
		push_warning("SpriteSheetLoader: no manifest at " + manifest_path)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SpriteSheetLoader: invalid manifest JSON")
		return
	var data: Dictionary = parsed
	if data.has("sheet"):
		sheet = load(data["sheet"]) as Texture2D
	var regs: Variant = data.get("regions", {})
	if typeof(regs) == TYPE_DICTIONARY:
		for key in regs.keys():
			var r: Dictionary = regs[key]
			regions[key] = {
				"x": int(r.get("x", 0)),
				"y": int(r.get("y", 0)),
				"w": int(r.get("w", 16)),
				"h": int(r.get("h", 16)),
			}


func has_region(name: String) -> bool:
	return regions.has(name) and sheet != null


func texture(name: String) -> AtlasTexture:
	if not has_region(name):
		if not _failed.has(name):
			_failed.append(name)
		return null
	var r: Dictionary = regions[name]
	var t := AtlasTexture.new()
	t.atlas = sheet
	t.region = Rect2(r["x"], r["y"], r["w"], r["h"])
	return t


func draw_region(canvas: CanvasItem, name: String, center: Vector2, scale: float = 1.0) -> bool:
	var t := texture(name)
	if t == null:
		return false
	var s: Vector2 = t.region.size * scale
	canvas.draw_texture_rect(t, Rect2(center - s * 0.5, s), false)
	return true


func missing_regions() -> Array[String]:
	return _failed.duplicate()
