class_name AnimPlayer
extends RefCounted
## Original implementation of the animation technique used by Mega Bomberman:
## frame data is a list of records with per-frame durations, a global frame
## counter drives advancement, and a bounded sprite payload is produced each
## frame for the renderer. No original code or data is used.

const FLAG_ANIMATING: int = 0x10
const FLAG_FRAME_CHANGED: int = 0x08

var frames: Array[Dictionary] = []   # [{"duration": float, "tile": String}, ...]
var index: int = 0
var elapsed: float = 0.0
var flags: int = 0
var global_counter: int = 0          # equivalent of the original's 0xFF8A61
var playing: bool = true


func set_frames(list: Array[Dictionary]) -> void:
	frames = list
	index = 0
	elapsed = 0.0
	flags = FLAG_ANIMATING
	global_counter = 0


func set_single(tile: String, duration: float = 12.0) -> void:
	set_frames([{"duration": duration, "tile": tile}])


func update(delta: float) -> bool:
	## Returns true when the frame changed (mirrors the original's flag 0x08).
	global_counter += 1
	if not playing or frames.is_empty():
		return false
	var rec: Dictionary = frames[index]
	var dur: float = float(rec.get("duration", 12.0))
	elapsed += delta * 60.0
	if elapsed >= dur:
		elapsed -= dur
		index = (index + 1) % frames.size()
		flags = flags | FLAG_FRAME_CHANGED | FLAG_ANIMATING
		return true
	return false


func current_tile() -> String:
	if frames.is_empty():
		return ""
	return str(frames[index].get("tile", ""))


func is_animating() -> bool:
	return (flags & FLAG_ANIMATING) != 0
