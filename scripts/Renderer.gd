class_name Renderer
extends RefCounted
## Hand-designed 16-bit style renderer. Everything is drawn with primitive
## shapes, so it is original, consistent, and fully animated. No external art.

const FRAME_SIZE := 48.0
const FRAME_HALF := 24.0

const C_BG := Color(0.06, 0.08, 0.14)
const C_BG2 := Color(0.09, 0.12, 0.20)
const C_WALL_TOP := Color(0.42, 0.48, 0.60)
const C_WALL_FRONT := Color(0.28, 0.33, 0.45)
const C_WALL_SIDE := Color(0.18, 0.22, 0.32)
const C_WALL_EDGE := Color(0.62, 0.70, 0.82)
const C_CRATE_TOP := Color(0.72, 0.50, 0.26)
const C_CRATE_FRONT := Color(0.52, 0.33, 0.15)
const C_CRATE_SIDE := Color(0.36, 0.22, 0.10)
const C_CRATE_LINE := Color(0.30, 0.18, 0.08)
const C_FLOOR := Color(0.13, 0.22, 0.18)
const C_FLOOR2 := Color(0.15, 0.25, 0.20)
const C_FLOOR_LINE := Color(0.10, 0.17, 0.14)
const C_SHADOW := Color(0, 0, 0, 0.28)

var time: float = 0.0
var cc0: CC0Assets
var gemini: GeminiArt
var theme_index: int = 0


func tick(delta: float) -> void:
	time += delta


func setup_cc0(assets: CC0Assets, index: int) -> void:
	cc0 = assets
	theme_index = index


func _tile_tex(kind: String) -> Texture2D:
	if cc0 == null or not cc0.has_theme(theme_index):
		return null
	return cc0.theme(theme_index)[kind]


# ---------------------------------------------------------------- backdrop --
func draw_backdrop(c: CanvasItem, rect: Rect2) -> void:
	# Use the CC0 map background if available, otherwise a dark gradient.
	# Cover-fit preserves the texture's aspect ratio: it fills the whole window
	# and crops the overflow instead of squashing the picture.
	if cc0 != null and cc0.gui.has("mapbg") and cc0.gui["mapbg"] != null:
		var t: Texture2D = cc0.gui["mapbg"]
		var ts := Vector2(float(t.get_width()), float(t.get_height()))
		if ts.x > 0.0 and ts.y > 0.0:
			var sc: float = maxf(rect.size.x / ts.x, rect.size.y / ts.y)
			var sz: Vector2 = ts * sc
			var o: Vector2 = rect.position + (rect.size - sz) * 0.5
			c.draw_texture_rect(t, Rect2(o, sz), false)
		else:
			c.draw_rect(rect, C_BG, true)
	else:
		c.draw_rect(rect, C_BG, true)
	# Vignette bands.
	var bands := 8
	for i in range(bands):
		var a: float = 0.08 * float(i) / float(bands)
		var y: float = rect.position.y + rect.size.y * float(i) / float(bands)
		c.draw_rect(Rect2(rect.position.x, y, rect.size.x, rect.size.y / bands), Color(0, 0, 0, a), true)


func draw_floor(c: CanvasItem, r: Rect2, gx: int, gy: int) -> void:
	var t := _tile_tex("floor")
	if t != null:
		c.draw_texture_rect(t, r, false)
		return
	c.draw_rect(r, C_FLOOR if (gx + gy) % 2 == 0 else C_FLOOR2, true)
	c.draw_rect(r, C_FLOOR_LINE, false, 1.0)
	# Deterministic speckles give the floor texture without looking like noise.
	var h: int = (gx * 73856093) ^ (gy * 19349663)
	var n: int = absi(h) % 4
	for i in range(n):
		var px: float = r.position.x + 6.0 + float((absi(h + i * 17) % 34))
		var py: float = r.position.y + 6.0 + float((absi(h + i * 31) % 34))
		c.draw_rect(Rect2(px, py, 2, 2), Color(0.25, 0.42, 0.30, 0.55), true)


func draw_solid(c: CanvasItem, r: Rect2, gy: int = -1) -> void:
	var wt := _tile_tex("wall")
	if wt != null:
		c.draw_texture_rect(wt, r, false)
		return
	var d: float = 5.0
	var top := Rect2(r.position.x, r.position.y, r.size.x, r.size.y - d)
	var front := Rect2(r.position.x, r.position.y + r.size.y - d, r.size.x, d)
	var side := Rect2(r.position.x + r.size.x - d, r.position.y + d, d, r.size.y - d)
	c.draw_rect(r, Color(0, 0, 0, 0.35), true)
	c.draw_rect(top, C_WALL_FRONT, true)
	c.draw_rect(front, C_WALL_SIDE, true)
	c.draw_rect(side, C_WALL_SIDE, true)
	# Bevel
	c.draw_rect(Rect2(top.position, Vector2(top.size.x, 3)), C_WALL_TOP, true)
	c.draw_rect(Rect2(top.position, Vector2(3, top.size.y)), C_WALL_TOP, true)
	c.draw_line(top.position + Vector2(3, 3), top.position + Vector2(top.size.x - 3, 3), C_WALL_EDGE, 1.0)
	# Brick courses
	for yy in range(1, 3):
		var y: float = top.position.y + top.size.y * yy / 3.0
		c.draw_line(Vector2(top.position.x + 2, y), Vector2(top.position.x + top.size.x - 2, y), C_WALL_SIDE, 1.0)
	# Use the WORLD grid row for brick parity: r.position.y is fractional while
	# scrolling, so deriving it from screen position makes the pattern pop.
	var row: int = gy if gy >= 0 else int(r.position.y / r.size.y)
	var off: float = 10.0 if row % 2 == 0 else 24.0
	c.draw_line(Vector2(top.position.x + off, top.position.y + 3), Vector2(top.position.x + off, top.position.y + top.size.y - 2), C_WALL_SIDE, 1.0)
	c.draw_line(Vector2(top.position.x + off * 2, top.position.y + 3), Vector2(top.position.x + off * 2, top.position.y + top.size.y - 2), C_WALL_SIDE, 1.0)


func draw_soft(c: CanvasItem, r: Rect2) -> void:
	var bt := _tile_tex("block")
	if bt != null:
		c.draw_texture_rect(bt, r, false)
		return
	var d: float = 5.0
	var top := Rect2(r.position.x, r.position.y, r.size.x - d, r.size.y - d)
	c.draw_rect(r, Color(0, 0, 0, 0.35), true)
	c.draw_rect(Rect2(r.position.x + d, r.position.y + d, r.size.x - d, r.size.y - d), C_CRATE_SIDE, true)
	c.draw_rect(top, C_CRATE_FRONT, true)
	c.draw_rect(Rect2(top.position, Vector2(top.size.x, 4)), C_CRATE_TOP, true)
	# Frame + cross planks
	c.draw_rect(top, C_CRATE_LINE, false, 2.0)
	c.draw_line(top.position + Vector2(3, 3), top.position + top.size - Vector2(3, 3), C_CRATE_LINE, 3.0)
	c.draw_line(top.position + Vector2(top.size.x - 3, 3), top.position + Vector2(3, top.size.y - 3), C_CRATE_LINE, 3.0)
	# Metal corners
	for p in [top.position, top.position + Vector2(top.size.x - 6, 0), top.position + Vector2(0, top.size.y - 6), top.position + top.size - Vector2(6, 6)]:
		c.draw_rect(Rect2(p, Vector2(6, 6)), Color(0.75, 0.78, 0.82), true)


# --------------------------------------------------------------- characters --
func draw_shadow(c: CanvasItem, center: Vector2, width: float) -> void:
	c.draw_circle(Vector2(center.x, center.y + 17), width * 0.35, C_SHADOW)


func draw_hero(c: CanvasItem, center: Vector2, dir: Vector2i, moving: bool, color: Color, t: float, char_name: String = "") -> void:
	if gemini != null and not gemini.sheets.is_empty():
		var sheet: String = char_name if char_name != "" and gemini.sheets.has(char_name) else ("hero_human" if color.b > 0.8 else "hero_knight")
		var idx: int = (int(t * 9.0) % 4) if moving else 0
		var tx: Texture2D = gemini.hero_frame(sheet, dir, idx)
		if tx != null:
			c.draw_texture_rect(tx, Rect2(center.x - FRAME_HALF, center.y - FRAME_HALF, FRAME_SIZE, FRAME_SIZE), false)
			return
	draw_shadow(c, center, 30)
	var bob: float = sin(t * 10.0) * 2.0 if moving else sin(t * 2.5) * 0.8
	var step: float = sin(t * 14.0) * (4.0 if moving else 0.0)
	var face := "front"
	if dir.y < 0:
		face = "back"
	elif dir.x != 0:
		face = "side"
	var fx: float = float(dir.x) if face == "side" else 0.0
	var cx: float = center.x + fx * (1.5 if moving else 0.0)
	var cy: float = center.y + bob

	# Legs
	c.draw_rect(Rect2(cx - 9, cy + 8 + maxf(0.0, step), 7, 9), Color(0.20, 0.24, 0.36), true)
	c.draw_rect(Rect2(cx + 2, cy + 8 + maxf(0.0, -step), 7, 9), Color(0.20, 0.24, 0.36), true)
	c.draw_rect(Rect2(cx - 10, cy + 15 + maxf(0.0, step), 9, 3), Color(0.10, 0.12, 0.18), true)
	c.draw_rect(Rect2(cx + 1, cy + 15 + maxf(0.0, -step), 9, 3), Color(0.10, 0.12, 0.18), true)

	# Body
	var bw: float = 24.0 if face != "side" else 20.0
	c.draw_rect(Rect2(cx - bw * 0.5, cy - 4, bw, 16), color, true)
	c.draw_rect(Rect2(cx - bw * 0.5, cy - 4, bw, 16), Color(0, 0, 0, 0.45), false, 1.5)
	c.draw_rect(Rect2(cx - bw * 0.5, cy + 8, bw, 4), color.darkened(0.35), true)

	if face == "back":
		# Backpack with a little bomb
		c.draw_rect(Rect2(cx - 8, cy - 2, 16, 13), Color(0.30, 0.34, 0.45), true)
		c.draw_rect(Rect2(cx - 8, cy - 2, 16, 13), Color(0.12, 0.14, 0.20), false, 1.0)
		c.draw_circle(Vector2(cx, cy + 4), 4.0, Color(0.08, 0.09, 0.12), true)
		c.draw_line(Vector2(cx, cy - 2), Vector2(cx + 3, cy - 6), Color(0.65, 0.50, 0.25), 1.5)
	else:
		c.draw_rect(Rect2(cx - 4, cy + 5, 8, 6), Color(0.90, 0.78, 0.20), true)
		c.draw_rect(Rect2(cx - 2, cy + 6, 4, 3), Color(0.40, 0.30, 0.05), true)

	# Arms
	var arm: float = sin(t * 14.0) * (3.0 if moving else 0.6)
	if face == "side":
		c.draw_rect(Rect2(cx + fx * 8 - 4, cy - 1 - arm, 6, 11), color.lightened(0.1), true)
		c.draw_circle(Vector2(cx + fx * 9, cy + 10 - arm), 3.2, Color(0.95, 0.82, 0.68))
	else:
		c.draw_rect(Rect2(cx - 16, cy - 1 + arm, 5, 11), color.lightened(0.1), true)
		c.draw_rect(Rect2(cx + 11, cy - 1 - arm, 5, 11), color.lightened(0.1), true)
		c.draw_circle(Vector2(cx - 13.5, cy + 10 + arm), 3.2, Color(0.95, 0.82, 0.68))
		c.draw_circle(Vector2(cx + 13.5, cy + 10 - arm), 3.2, Color(0.95, 0.82, 0.68))

	# Helmet
	c.draw_circle(Vector2(cx, cy - 8), 13.0, Color(0.93, 0.94, 0.98))
	c.draw_arc(Vector2(cx, cy - 8), 13.0, PI, TAU, 16, color, 5.0)
	c.draw_rect(Rect2(cx - 13, cy - 9, 26, 3), color.darkened(0.2), true)

	if face == "front":
		c.draw_rect(Rect2(cx - 9, cy - 11, 18, 9), Color(0.12, 0.16, 0.28), true)
		var ex: float = fx * 1.8
		var ey: float = float(dir.y) * 1.2
		c.draw_rect(Rect2(cx - 6 + ex, cy - 10 + ey, 4, 5), Color.WHITE, true)
		c.draw_rect(Rect2(cx + 2 + ex, cy - 10 + ey, 4, 5), Color.WHITE, true)
		c.draw_rect(Rect2(cx - 5 + ex, cy - 9 + ey, 2, 3), Color(0.10, 0.12, 0.20), true)
		c.draw_rect(Rect2(cx + 3 + ex, cy - 9 + ey, 2, 3), Color(0.10, 0.12, 0.20), true)
		if int(t * 2.0) % 5 == 0 and fmod(t, 1.0) < 0.12:
			c.draw_rect(Rect2(cx - 7, cy - 8, 14, 2), Color(0.12, 0.16, 0.28), true)
	elif face == "side":
		# One visible eye near the front edge + a small nose guard
		var ex: float = fx * 5.0
		c.draw_rect(Rect2(cx + ex - 4, cy - 10, 8, 8), Color(0.12, 0.16, 0.28), true)
		c.draw_rect(Rect2(cx + ex - 2, cy - 9, 4, 5), Color.WHITE, true)
		c.draw_rect(Rect2(cx + ex - 1, cy - 8, 2, 3), Color(0.10, 0.12, 0.20), true)
		c.draw_rect(Rect2(cx + fx * 11 - 2, cy - 6, 4, 3), Color(0.75, 0.78, 0.85), true)
	else:
		# Rear of helmet: solid band + seam, no face
		c.draw_arc(Vector2(cx, cy - 8), 10.0, PI * 0.15, PI * 0.85, 12, color.darkened(0.25), 2.0)
		c.draw_line(Vector2(cx, cy - 20), Vector2(cx, cy - 3), Color(0.75, 0.78, 0.85), 1.0)

	# Antenna
	var ant: float = sin(t * 6.0) * 2.0
	c.draw_line(Vector2(cx, cy - 20), Vector2(cx + ant, cy - 27), Color(0.80, 0.82, 0.88), 2.0)
	c.draw_circle(Vector2(cx + ant, cy - 29), 3.2, Color(1.0, 0.85, 0.15))
	c.draw_circle(Vector2(cx + ant - 1, cy - 30), 1.0, Color.WHITE)


func draw_enemy(c: CanvasItem, center: Vector2, variant: int, moving: bool, t: float) -> void:
	var bob: float = sin(t * 8.0 + variant) * (2.5 if moving else 1.2)
	var cy: float = center.y + bob
	draw_shadow(c, center, 26)
	match variant:
		0:
			# Green hopping slime
			var sq: float = 1.0 + sin(t * 8.0) * 0.12
			var w: float = 26.0 * sq
			var h: float = 20.0 / sq
			c.draw_circle(Vector2(center.x, cy), w * 0.45, Color(0.35, 0.75, 0.30))
			c.draw_arc(Vector2(center.x, cy), w * 0.4, 0, PI, 12, Color(0.18, 0.50, 0.16), 2.0)
			c.draw_circle(Vector2(center.x - 5, cy - 2), 3.5, Color.WHITE)
			c.draw_circle(Vector2(center.x + 5, cy - 2), 3.5, Color.WHITE)
			c.draw_circle(Vector2(center.x - 4, cy - 1), 1.8, Color.BLACK)
			c.draw_circle(Vector2(center.x + 6, cy - 1), 1.8, Color.BLACK)
			c.draw_arc(Vector2(center.x, cy + 4), 4.0, 0, PI, 8, Color(0.10, 0.35, 0.10), 2.0)
		1:
			# Red imp
			c.draw_circle(Vector2(center.x, cy), 13.0, Color(0.85, 0.22, 0.22), true)
			c.draw_colored_polygon(PackedVector2Array([
				Vector2(center.x - 10, cy - 8), Vector2(center.x - 6, cy - 18), Vector2(center.x - 2, cy - 10)]), Color(0.70, 0.15, 0.15))
			c.draw_colored_polygon(PackedVector2Array([
				Vector2(center.x + 10, cy - 8), Vector2(center.x + 6, cy - 18), Vector2(center.x + 2, cy - 10)]), Color(0.70, 0.15, 0.15))
			c.draw_circle(Vector2(center.x - 5, cy - 2), 4.0, Color.WHITE)
			c.draw_circle(Vector2(center.x + 5, cy - 2), 4.0, Color.WHITE)
			c.draw_circle(Vector2(center.x - 4, cy - 1), 2.0, Color(0.10, 0.05, 0.05))
			c.draw_circle(Vector2(center.x + 6, cy - 1), 2.0, Color(0.10, 0.05, 0.05))
			c.draw_line(Vector2(center.x - 4, cy + 6), Vector2(center.x + 4, cy + 6), Color(0.40, 0.05, 0.05), 2.0)
		2:
			# Purple spring robot
			var spring: float = sin(t * 10.0) * 2.0 if moving else 0.0
			c.draw_rect(Rect2(center.x - 11, cy - 8 + spring, 22, 18), Color(0.50, 0.30, 0.70), true)
			c.draw_rect(Rect2(center.x - 11, cy - 8 + spring, 22, 18), Color(0.20, 0.10, 0.30), false, 1.5)
			for i in range(3):
				c.draw_line(Vector2(center.x - 6, cy + 10 + spring + i * 2), Vector2(center.x + 6, cy + 11 + spring + i * 2), Color(0.70, 0.72, 0.78), 1.0)
			c.draw_circle(Vector2(center.x, cy - 1 + spring), 6.0, Color(0.10, 0.05, 0.18))
			c.draw_circle(Vector2(center.x, cy - 1 + spring), 2.5, Color(1.0, 0.30, 0.30) if moving else Color(0.60, 0.80, 1.0))


# ------------------------------------------------------------------ objects --
func draw_bomb(c: CanvasItem, center: Vector2, t: float, danger: float) -> void:
	var pulse: float = 1.0 + sin(t * (8.0 + danger * 20.0)) * (0.05 + danger * 0.06)
	var r: float = 13.0 * pulse
	draw_shadow(c, center, 24)
	c.draw_circle(Vector2(center.x, center.y + 2), r, Color(0.06, 0.07, 0.10), true)
	c.draw_arc(Vector2(center.x, center.y + 2), r, PI * 1.1, PI * 1.9, 10, Color(0.45, 0.50, 0.60), 2.5)
	c.draw_circle(Vector2(center.x - 4, center.y - 2), 3.0, Color(0.35, 0.40, 0.50))
	c.draw_line(Vector2(center.x + 2, center.y - r + 2), Vector2(center.x + 7, center.y - r - 6), Color(0.65, 0.50, 0.25), 2.0)
	var spark: float = 2.0 + sin(t * 22.0) * 1.2
	c.draw_circle(Vector2(center.x + 8, center.y - r - 7), spark, Color(1.0, 0.75, 0.15), true)
	c.draw_circle(Vector2(center.x + 8, center.y - r - 7), spark * 0.5, Color.WHITE, true)


func draw_explosion(c: CanvasItem, center: Vector2, phase: float) -> void:
	if cc0 != null and not cc0.explosions.is_empty():
		var idx: int = clampi(int(phase * float(cc0.explosions.size())), 0, cc0.explosions.size() - 1)
		var t: Texture2D = cc0.explosions[idx]
		var sz := 58.0
		c.draw_texture_rect(t, Rect2(center.x - sz * 0.5, center.y - sz * 0.5, sz, sz), false)
		return
	# Procedural fallback
	var grow: float = clampf(phase * 3.0, 0.0, 1.0)
	var fade: float = clampf(1.0 - phase, 0.0, 1.0)
	var r: float = 8.0 + 20.0 * grow
	var layers := [
		{"r": r, "c": Color(1.0, 0.25, 0.05, fade * 0.85)},
		{"r": r * 0.75, "c": Color(1.0, 0.62, 0.10, fade)},
		{"r": r * 0.45, "c": Color(1.0, 0.92, 0.45, fade)},
	]
	for l in layers:
		c.draw_circle(center, float(l["r"]), l["c"], true)
	for i in range(8):
		var a: float = TAU * i / 8.0 + phase * 3.0
		var d: float = r * 0.8
		c.draw_circle(center + Vector2(cos(a), sin(a)) * d, 4.0 * fade, Color(1.0, 0.55, 0.10, fade * 0.7), true)


func draw_powerup(c: CanvasItem, center: Vector2, type: int, t: float) -> void:
	var bob: float = sin(t * 4.0 + type) * 2.0
	var p: Vector2 = center + Vector2(0, bob)
	draw_shadow(c, center, 20)
	if cc0 != null:
		var keys := ["bomb", "flame", "superflame", "speedup", "shoe", "detonator",
			"multibomb", "random", "disease", "spring", "glove", "throw", "bomb", "flame"]
		var key: String = keys[type % keys.size()]
		if cc0.items.has(key):
			var it: Texture2D = cc0.items[key]
			var sz := 34.0
			c.draw_texture_rect(it, Rect2(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz), false)
			return
	var cols := [Color(1.0, 0.55, 0.10), Color(0.30, 0.75, 1.0), Color(0.95, 0.30, 0.35), Color(0.40, 0.85, 0.45), Color(1.0, 0.75, 0.20)]
	var col: Color = cols[type % 5]
	c.draw_rect(Rect2(p.x - 11, p.y - 11, 22, 22), Color(0.10, 0.12, 0.18), true)
	c.draw_rect(Rect2(p.x - 9, p.y - 9, 18, 18), col, true)
	c.draw_rect(Rect2(p.x - 9, p.y - 9, 18, 4), col.lightened(0.3), true)
	var letters := ["B", "F", "V", "S", "K", "D", "T", "1", "H", "B", "W", "C", "S", "E"]
	c.draw_string(ThemeDB.fallback_font, p + Vector2(-5, 6), letters[type % letters.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.10, 0.10, 0.15))


func draw_crystal(c: CanvasItem, center: Vector2, t: float) -> void:
	var f: float = sin(t * 3.0) * 3.0
	var p: Vector2 = center + Vector2(0, f)
	draw_shadow(c, center, 26)
	c.draw_colored_polygon(PackedVector2Array([
		p + Vector2(0, -16), p + Vector2(12, -3), p + Vector2(0, 16), p + Vector2(-12, -3)]), Color(0.30, 0.85, 0.95))
	c.draw_colored_polygon(PackedVector2Array([
		p + Vector2(0, -16), p + Vector2(12, -3), p + Vector2(0, -3)]), Color(0.60, 0.98, 1.0))
	c.draw_colored_polygon(PackedVector2Array([
		p + Vector2(0, 16), p + Vector2(-12, -3), p + Vector2(0, -3)]), Color(0.15, 0.60, 0.75))


func draw_coin(c: CanvasItem, center: Vector2, t: float, phase: float = 0.0) -> void:
	# Phase comes from world position (e.px), not screen x, so wobble does not
	# animate as the camera scrolls.
	var wob: float = sin(t * 5.0 + phase) * 0.3
	draw_shadow(c, center, 16)
	c.draw_circle(center, 9.0 * (1.0 - absf(wob)), Color(1.0, 0.80, 0.15))
	c.draw_circle(center, 5.0 * (1.0 - absf(wob)), Color(1.0, 0.95, 0.55))


func draw_boss(c: CanvasItem, center: Vector2, vulnerable: bool, t: float) -> void:
	var pulse: float = sin(t * 3.0) * 2.0
	draw_shadow(c, center, 54)
	var body: Color = Color(0.35, 0.12, 0.42) if not vulnerable else Color(0.70, 0.20, 0.55)
	c.draw_rect(Rect2(center.x - 24, center.y - 18 + pulse, 48, 40), body, true)
	c.draw_rect(Rect2(center.x - 24, center.y - 18 + pulse, 48, 40), Color(0.10, 0.03, 0.15), false, 2.0)
	# Horns
	c.draw_colored_polygon(PackedVector2Array([
		center + Vector2(-20, -16), center + Vector2(-28, -34), center + Vector2(-8, -18)]), Color(0.55, 0.20, 0.60))
	c.draw_colored_polygon(PackedVector2Array([
		center + Vector2(20, -16), center + Vector2(28, -34), center + Vector2(8, -18)]), Color(0.55, 0.20, 0.60))
	# Eye
	var eye: Color = Color(1.0, 0.20, 0.20) if not vulnerable else Color(1.0, 0.90, 0.30)
	c.draw_circle(center + Vector2(0, -2 + pulse), 9.0, Color(0.08, 0.02, 0.10), true)
	c.draw_circle(center + Vector2(0, -2 + pulse), 5.0, eye, true)
	# Arms
	c.draw_rect(Rect2(center.x - 34, center.y - 6 + pulse, 10, 22), Color(0.45, 0.18, 0.52), true)
	c.draw_rect(Rect2(center.x + 24, center.y - 6 + pulse, 10, 22), Color(0.45, 0.18, 0.52), true)
