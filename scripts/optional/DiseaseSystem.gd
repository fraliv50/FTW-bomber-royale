class_name DiseaseSystem
extends RefCounted

## Optional battle-mode disease / status-effect manager.
##
## Effects are timed and stack by taking the longest remaining duration.
## This class is pure logic: it exposes getters for movement/fuse/fire
## modifiers and an event stream for one-shot effects such as location swap.

signal effect_applied(effect: int, duration: float)
signal effect_expired(effect: int)

enum Effect {
	SLOW,
	SUPER_SPEED,
	REVERSED_CONTROLS,
	NO_BOMB,
	UNSTABLE_BOMBS,
	MINIMUM_FIRE,
	PREMATURE_FUSE,
	DELAYED_FUSE,
	PERPETUAL_MOTION,
	LOCATION_SWAP,
}

const EFFECT_NAMES := [
	"Slow",
	"Super Speed",
	"Reversed Controls",
	"No Bomb",
	"Unstable Bombs",
	"Minimum Fire",
	"Premature Fuse",
	"Delayed Fuse",
	"Perpetual Motion",
	"Location Swap",
]

const DEFAULT_DURATION := [8.0, 8.0, 6.0, 6.0, 10.0, 8.0, 8.0, 8.0, 7.0, 1.0]
const SWAP_INTERVAL := 3.5

var _timers: Dictionary = {}       # Effect(int) -> remaining seconds
var _events: Array[Dictionary] = []
var _swap_timer: float = 0.0


# ---------------------------------------------------------------- lifecycle --
func apply(type: int, duration: float = 0.0) -> void:
	if type < 0 or type >= EFFECT_NAMES.size():
		return
	if duration <= 0.0:
		duration = DEFAULT_DURATION[type]
	var was_active: bool = _timers.has(type)
	_timers[type] = maxf(float(_timers.get(type, 0.0)), duration)
	if type == Effect.LOCATION_SWAP and not was_active:
		_swap_timer = SWAP_INTERVAL
		_events.append({"type": "location_swap"})
	_emit({"type": "applied", "effect": type, "name": EFFECT_NAMES[type], "duration": duration})
	effect_applied.emit(type, duration)


func update(delta: float) -> void:
	delta = maxf(0.0, delta)
	var expired: Array[int] = []
	for key in _timers.keys():
		var effect_id := int(key)
		var left: float = float(_timers[key]) - delta
		_timers[key] = left
		if left <= 0.0:
			expired.append(effect_id)
	for effect_id in expired:
		_timers.erase(effect_id)
		_emit({"type": "expired", "effect": effect_id, "name": EFFECT_NAMES[effect_id]})
		effect_expired.emit(effect_id)

	if has(Effect.LOCATION_SWAP):
		_swap_timer -= delta
		if _swap_timer <= 0.0:
			_swap_timer = SWAP_INTERVAL
			_events.append({"type": "location_swap"})


func clear() -> void:
	for key in _timers.keys():
		effect_expired.emit(int(key))
	_timers.clear()
	_events.clear()
	_swap_timer = 0.0


# -------------------------------------------------------------- simple has --
func has(effect: int) -> bool:
	return _timers.has(effect) and float(_timers[effect]) > 0.0


func remaining(effect: int) -> float:
	if not _timers.has(effect):
		return 0.0
	return maxf(0.0, float(_timers[effect]))


func active_effects() -> Array[int]:
	var out: Array[int] = []
	for key in _timers.keys():
		if float(_timers[key]) > 0.0:
			out.append(int(key))
	return out


# ----------------------------------------------------------------- getters --
func speed_multiplier() -> float:
	var slow: bool = has(Effect.SLOW)
	var fast: bool = has(Effect.SUPER_SPEED)
	if slow and fast:
		return 1.0
	if slow:
		return 0.5
	if fast:
		return 1.8
	return 1.0


func controls_reversed() -> bool:
	return has(Effect.REVERSED_CONTROLS)


func can_place_bombs() -> bool:
	return not has(Effect.NO_BOMB)


func blast_range_override() -> int:
	return 1 if has(Effect.MINIMUM_FIRE) else -1


func bomb_fuse_multiplier() -> float:
	var early: bool = has(Effect.PREMATURE_FUSE)
	var late: bool = has(Effect.DELAYED_FUSE)
	if early and late:
		return 1.0
	if early:
		return 0.45
	if late:
		return 1.9
	return 1.0


## Call this when a bomb is created. Unstable bombs get a random fuse each time.
func roll_bomb_fuse_multiplier() -> float:
	if has(Effect.UNSTABLE_BOMBS):
		return randf_range(0.35, 1.9)
	return bomb_fuse_multiplier()


func perpetual_motion() -> bool:
	return has(Effect.PERPETUAL_MOTION)


## Convenience bundle for callers that want every modifier at once.
func modifiers() -> Dictionary:
	return {
		"speed_multiplier": speed_multiplier(),
		"controls_reversed": controls_reversed(),
		"can_place_bombs": can_place_bombs(),
		"blast_range_override": blast_range_override(),
		"bomb_fuse_multiplier": bomb_fuse_multiplier(),
		"perpetual_motion": perpetual_motion(),
	}


## Returns true once per location-swap event and removes it from the queue.
func consume_location_swap() -> bool:
	for i in range(_events.size() - 1, -1, -1):
		if _events[i].get("type", "") == "location_swap":
			_events.remove_at(i)
			return true
	return false


func consume_events() -> Array[Dictionary]:
	var out := _events.duplicate()
	_events.clear()
	return out


static func effect_name(effect: int) -> String:
	if effect < 0 or effect >= EFFECT_NAMES.size():
		return "Unknown"
	return EFFECT_NAMES[effect]


# ----------------------------------------------------------------- helpers --
func _emit(event: Dictionary) -> void:
	_events.append(event)
