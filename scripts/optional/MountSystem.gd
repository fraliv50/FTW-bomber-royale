class_name MountSystem
extends RefCounted

## Optional "mount / companion" system for Grid Blast.
##
## Five documented mount ideas, implemented independently:
##   GREEN_DASH        - short speed burst on demand
##   YELLOW_KICK_BLOCK - shove a destructible block into the next cell
##   PURPLE_JUMP       - hop over bombs / enemies (temporary pass-through)
##   BLUE_KICK_BOMB    - punt a bomb away down a corridor
##   PINK_DANCE        - charm nearby enemies for a few seconds
##
## PURE LOGIC: this class only mutates the Entity it is attached to and
## publishes intent dictionaries through consume_actions(). It never draws,
## adds nodes, or reads global state.
##
## Feed update() an input dictionary with optional keys:
##   "dir"       : Vector2i  - current movement intent
##   "action"    : bool      - secondary / ability button (edge-trigger it)
##   "grid"      : Array     - 2D grid (soft blocks use value 2)
##   "entities"  : Array     - live Entity records (for bomb detection)
##   "soft_value": int       - grid value treated as a soft block (default 2)

enum Type {
	NONE = -1,
	GREEN_DASH = 0,
	YELLOW_KICK_BLOCK = 1,
	PURPLE_JUMP = 2,
	BLUE_KICK_BOMB = 3,
	PINK_DANCE = 4,
}

const TYPE_NAMES := [
	"Green Dash",
	"Yellow Block Kicker",
	"Purple Jumper",
	"Blue Bomb Kicker",
	"Pink Dancer",
]

const TYPE_HINTS := [
	"Secondary button: burst forward at high speed.",
	"Secondary button facing a soft block: shove it one cell.",
	"Secondary button: hop two cells over bombs and enemies.",
	"Secondary button facing a bomb: kick it away.",
	"Secondary button: dance, charming nearby enemies.",
]

const DASH_DURATION := 0.42
const DASH_MULTIPLIER := 2.3
const DASH_COOLDOWN := 1.5
const DASH_PASSIVE_SPEED := 1.15

const JUMP_DISTANCE := 2
const JUMP_DURATION := 0.38
const JUMP_COOLDOWN := 1.1

const KICK_COOLDOWN := 0.30
const DANCE_COOLDOWN := 4.0
const DANCE_RADIUS := 2.6
const DANCE_CHARM_SECONDS := 3.0

var _host: Entity = null
var _type: int = Type.NONE

# Speed bookkeeping: we only ever add/subtract what this system added, so
# power-ups collected while mounted are never clobbered on detach.
var _speed_applied: float = 0.0
var _dash_bonus: float = 0.0
var _last_dir: Vector2i = Vector2i.ZERO

var _cooldown: float = 0.0
var _dash_left: float = 0.0
var _jump_left: float = 0.0
var _charm_left: float = 0.0
var _lifetime: float = 0.0       # 0.0 == until detach()

var _grid: Array = []
var _entities: Array = []
var _soft_value: int = 2
var _actions: Array[Dictionary] = []


# --------------------------------------------------------------- lifecycle --
func attach(entity: Entity, type: int = Type.GREEN_DASH, lifetime: float = 0.0) -> void:
	detach()
	if entity == null or type == Type.NONE:
		return
	_host = entity
	_type = clampi(type, 0, TYPE_NAMES.size() - 1)
	_lifetime = maxf(0.0, lifetime)
	_cooldown = 0.0
	_dash_left = 0.0
	_jump_left = 0.0
	_charm_left = 0.0
	_speed_applied = 0.0
	_dash_bonus = 0.0
	_last_dir = entity.dir

	# Green Dash is the only mount with a passive speed edge.
	if _type == Type.GREEN_DASH:
		var bonus: float = entity.speed * (DASH_PASSIVE_SPEED - 1.0)
		entity.speed += bonus
		_speed_applied += bonus

	entity.data["mount"] = _type
	entity.data["mount_system"] = self


func detach() -> void:
	if _host != null and is_instance_valid(_host):
		_host.speed -= _speed_applied + _dash_bonus
		if _host.data.get("mount_system") == self:
			_host.data.erase("mount_system")
		if _host.data.has("mount"):
			_host.data.erase("mount")
		_host.data.erase("jump_active")
		_host.data.erase("charm_active")
	_host = null
	_type = Type.NONE
	_speed_applied = 0.0
	_dash_bonus = 0.0
	_dash_left = 0.0
	_jump_left = 0.0
	_charm_left = 0.0
	_cooldown = 0.0
	_lifetime = 0.0
	_grid = []
	_entities = []
	_actions.clear()


# ------------------------------------------------------------------ update --
func update(delta: float, input: Dictionary = {}) -> void:
	if _type == Type.NONE or _host == null or not is_instance_valid(_host):
		return
	if not _host.alive:
		detach()
		return

	delta = maxf(0.0, delta)
	var wanted: Vector2i = input.get("dir", Vector2i.ZERO)
	_last_dir = wanted if wanted != Vector2i.ZERO else _host.dir

	# Cache the optional world view so ability() needs no arguments.
	_grid = _as_array(input.get("grid", null))
	_entities = _as_array(input.get("entities", null))
	_soft_value = int(input.get("soft_value", 2))

	_cooldown = maxf(0.0, _cooldown - delta)

	if _dash_left > 0.0:
		_dash_left -= delta
		if _dash_left <= 0.0:
			_end_dash()

	if _jump_left > 0.0:
		_jump_left -= delta
		if _jump_left <= 0.0:
			_host.data.erase("jump_active")

	if _charm_left > 0.0:
		_charm_left -= delta
		if _charm_left <= 0.0:
			_host.data.erase("charm_active")

	if _lifetime > 0.0:
		_lifetime -= delta
		if _lifetime <= 0.0:
			detach()
			return

	if bool(input.get("action", false)):
		ability()


## Try to fire the current mount's ability. Returns true when it fired.
func ability() -> bool:
	if _type == Type.NONE or _host == null or not is_instance_valid(_host):
		return false
	if _cooldown > 0.0:
		return false

	var here := Vector2i(_host.gx, _host.gy)
	var facing: Vector2i = _last_dir if _last_dir != Vector2i.ZERO else _host.dir

	match _type:
		Type.GREEN_DASH:
			if facing == Vector2i.ZERO:
				return false
			_dash_left = DASH_DURATION
			_dash_bonus = _host.speed * (DASH_MULTIPLIER - 1.0)
			_host.speed += _dash_bonus
			_actions.append({"type": "dash", "dir": facing, "duration": DASH_DURATION})
			_cooldown = DASH_COOLDOWN
			return true

		Type.YELLOW_KICK_BLOCK:
			if facing == Vector2i.ZERO:
				return false
			var block_cell := here + facing
			if _grid_value(block_cell.x, block_cell.y) != _soft_value:
				return false
			_actions.append({
				"type": "kick_block",
				"from": block_cell,
				"to": block_cell + facing,
			})
			_cooldown = KICK_COOLDOWN
			return true

		Type.PURPLE_JUMP:
			if facing == Vector2i.ZERO:
				return false
			var landing := here + facing * JUMP_DISTANCE
			_actions.append({
				"type": "jump",
				"from": here,
				"over": here + facing,
				"to": landing,
				"duration": JUMP_DURATION,
			})
			_host.data["jump_active"] = true
			_jump_left = JUMP_DURATION
			_cooldown = JUMP_COOLDOWN
			return true

		Type.BLUE_KICK_BOMB:
			if facing == Vector2i.ZERO:
				return false
			var bomb_cell := here + facing
			var bomb := _find_bomb(bomb_cell)
			if bomb == null:
				return false
			_actions.append({
				"type": "kick_bomb",
				"bomb": bomb,
				"from": Vector2i(bomb.gx, bomb.gy),
				"dir": facing,
				"duration": 0.5,
			})
			_cooldown = KICK_COOLDOWN
			return true

		Type.PINK_DANCE:
			_actions.append({
				"type": "dance_charm",
				"center": here,
				"radius": DANCE_RADIUS,
				"duration": DANCE_CHARM_SECONDS,
			})
			_host.data["charm_active"] = true
			_charm_left = DANCE_CHARM_SECONDS
			_cooldown = DANCE_COOLDOWN
			return true

	return false


# ----------------------------------------------------------------- getters --
func current_type() -> int:
	return _type


func is_mounted() -> bool:
	return _type != Type.NONE


func current_name() -> String:
	return type_name(_type)


func cooldown_left() -> float:
	return _cooldown


func is_ability_ready() -> bool:
	return _type != Type.NONE and _cooldown <= 0.0


func modifiers() -> Dictionary:
	var speed_mult := 1.0
	if _host != null and is_instance_valid(_host):
		speed_mult = _host.speed / maxf(1.0, _base_speed())
	return {
		"speed_multiplier": speed_mult,
		"can_kick_blocks": _type == Type.YELLOW_KICK_BLOCK,
		"can_kick_bombs": _type == Type.BLUE_KICK_BOMB,
		"can_jump": _type == Type.PURPLE_JUMP,
		"ignore_bombs": _jump_left > 0.0,
		"charm_remaining": _charm_left,
		"charm_radius": DANCE_RADIUS if _charm_left > 0.0 else 0.0,
	}


## Returns and clears all intent actions produced since the last call.
func consume_actions() -> Array[Dictionary]:
	var out := _actions.duplicate()
	_actions.clear()
	return out


static func type_name(t: int) -> String:
	if t < 0 or t >= TYPE_NAMES.size():
		return "None"
	return TYPE_NAMES[t]


static func type_hint(t: int) -> String:
	if t < 0 or t >= TYPE_HINTS.size():
		return ""
	return TYPE_HINTS[t]


# ----------------------------------------------------------------- helpers --
func _end_dash() -> void:
	if _dash_bonus != 0.0 and _host != null and is_instance_valid(_host):
		_host.speed -= _dash_bonus
	_dash_bonus = 0.0
	_dash_left = 0.0


func _base_speed() -> float:
	# Reconstruct the unmodified speed from what we currently added.
	if _host == null or not is_instance_valid(_host):
		return 1.0
	return maxf(1.0, _host.speed - _speed_applied - _dash_bonus)


static func _as_array(v: Variant) -> Array:
	return v if v is Array else []


func _grid_value(x: int, y: int) -> int:
	if _grid.size() <= y or y < 0:
		return -1
	var row: Variant = _grid[y]
	if not (row is Array) or (row as Array).size() <= x or x < 0:
		return -1
	return int(row[x])


func _find_bomb(cell: Vector2i) -> Entity:
	for e in _entities:
		if e is Entity and e.alive and e.kind == "bomb" and e.gx == cell.x and e.gy == cell.y:
			return e
	return null
