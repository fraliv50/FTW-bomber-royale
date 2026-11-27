class_name LocalMultiplayer
extends RefCounted

## Optional local multiplayer manager (up to 4 slots).
##
## Each slot owns an Entity reference, alive flag, input state and a small
## stats dictionary. Input can be injected with set_input() or polled straight
## from the Input singleton (keyboard per slot + gamepads when connected).
## Last-survivor logic emits match_over once only.

signal player_eliminated(slot: int)
signal match_over(winner: int)

const MAX_PLAYERS := 4
const DEADZONE := 0.5

# Distinct keyboard layouts. P1 matches the single-player prototype controls.
const KEY_MAPS := [
	{"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "bomb": KEY_SPACE},
	{"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "bomb": KEY_ENTER},
	{"up": KEY_T, "down": KEY_G, "left": KEY_F, "right": KEY_H, "bomb": KEY_Y},
	{"up": KEY_I, "down": KEY_K, "left": KEY_J, "right": KEY_L, "bomb": KEY_U},
]

const SLOT_COLORS := [
	Color(0.30, 0.75, 1.00),
	Color(1.00, 0.55, 0.35),
	Color(0.65, 0.95, 0.45),
	Color(0.85, 0.55, 0.95),
]

var auto_poll: bool = false     # set true to read Input inside update()
var slots: Array[Dictionary] = []

var _winner: int = -1
var _match_over: bool = false


# --------------------------------------------------------------- lifecycle --
func add_player(entity: Entity = null, device: int = -1, label: String = "") -> int:
	if slots.size() >= MAX_PLAYERS:
		return -1
	var index: int = slots.size()
	slots.append({
		"slot": index,
		"name": label if label != "" else "P%d" % (index + 1),
		"entity": entity,
		"alive": true,
		"color": SLOT_COLORS[index],
		"device": device,         # -1 = keyboard, >= 0 = joypad device id
		"input": {"dir": Vector2i.ZERO, "bomb": false},
		"stats": {"kills": 0, "deaths": 0, "bombs": 0, "score": 0, "lives": 3},
	})
	return index


func remove_player(slot: int) -> void:
	if not _valid(slot):
		return
	slots.remove_at(slot)
	for i in range(slots.size()):
		slots[i]["slot"] = i
	_winner = -1
	_match_over = false


func reset() -> void:
	for s in slots:
		s["alive"] = true
		s["input"] = {"dir": Vector2i.ZERO, "bomb": false}
		s["stats"] = {"kills": 0, "deaths": 0, "bombs": 0, "score": 0, "lives": 3}
	_winner = -1
	_match_over = false


# ------------------------------------------------------------------- input --
func set_input(slot: int, dir: Vector2i, bomb: bool) -> void:
	if not _valid(slot):
		return
	var slot_input: Dictionary = slots[slot]["input"]
	slot_input["dir"] = dir
	# Keep the bomb flag latched until consumed so a fast press is not lost.
	slot_input["bomb"] = bool(slot_input["bomb"]) or bomb


func get_input(slot: int) -> Dictionary:
	if not _valid(slot):
		return {"dir": Vector2i.ZERO, "bomb": false}
	return slots[slot]["input"]


func consume_bomb(slot: int) -> bool:
	if not _valid(slot):
		return false
	var slot_input: Dictionary = slots[slot]["input"]
	var pressed: bool = bool(slot_input["bomb"])
	slot_input["bomb"] = false
	return pressed


## Read keyboard mappings and connected gamepads into each slot's input.
func poll_inputs() -> void:
	var pads: Array = Input.get_connected_joypads()
	for s in slots:
		var index: int = int(s["slot"])
		var dir := Vector2i.ZERO
		var bomb := false
		var device: int = int(s["device"])

		if device >= 0 and pads.has(device):
			var axis_x: float = Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
			var axis_y: float = Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
			if absf(axis_x) > DEADZONE:
				dir.x = signi(int(axis_x * 10.0))
			elif Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT):
				dir.x = -1
			elif Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT):
				dir.x = 1
			if absf(axis_y) > DEADZONE:
				dir.y = signi(int(axis_y * 10.0))
			elif Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP):
				dir.y = -1
			elif Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
				dir.y = 1
			bomb = Input.is_joy_button_pressed(device, JOY_BUTTON_A)
		else:
			var keys: Dictionary = KEY_MAPS[index % KEY_MAPS.size()]
			if Input.is_key_pressed(keys["up"]):
				dir.y -= 1
			if Input.is_key_pressed(keys["down"]):
				dir.y += 1
			if Input.is_key_pressed(keys["left"]):
				dir.x -= 1
			if Input.is_key_pressed(keys["right"]):
				dir.x += 1
			bomb = Input.is_key_pressed(keys["bomb"])

		set_input(index, _cardinal(dir), bomb)


## Assign connected joypads in order to slots that do not have a device yet.
func assign_gamepads() -> int:
	var pads: Array = Input.get_connected_joypads()
	var next: int = 0
	for s in slots:
		if next >= pads.size():
			break
		if int(s["device"]) < 0:
			s["device"] = int(pads[next])
			next += 1
	return next


# ------------------------------------------------------------------ update --
func update(_delta: float) -> void:
	if auto_poll:
		poll_inputs()
	# Mirror entity deaths into the slot alive flag.
	for s in slots:
		var e: Entity = s["entity"]
		if e != null and is_instance_valid(e) and not e.alive and bool(s["alive"]):
			_eliminate(int(s["slot"]))
	_check_last_survivor()


# --------------------------------------------------------------- lifecycle2 --
func mark_dead(slot: int) -> void:
	_eliminate(slot)


func mark_alive(slot: int) -> void:
	if not _valid(slot):
		return
	slots[slot]["alive"] = true
	_winner = -1
	_match_over = false


func record_kill(slot: int) -> void:
	if not _valid(slot):
		return
	var stats: Dictionary = slots[slot]["stats"]
	stats["kills"] = int(stats["kills"]) + 1
	stats["score"] = int(stats["score"]) + 100


func record_bomb(slot: int) -> void:
	if not _valid(slot):
		return
	var stats: Dictionary = slots[slot]["stats"]
	stats["bombs"] = int(stats["bombs"]) + 1


func add_score(slot: int, amount: int) -> void:
	if not _valid(slot):
		return
	var stats: Dictionary = slots[slot]["stats"]
	stats["score"] = int(stats["score"]) + amount


func set_entity(slot: int, entity: Entity) -> void:
	if _valid(slot):
		slots[slot]["entity"] = entity


func get_entity(slot: int) -> Entity:
	if not _valid(slot):
		return null
	return slots[slot]["entity"]


func get_stats(slot: int) -> Dictionary:
	if not _valid(slot):
		return {}
	return slots[slot]["stats"]


func alive_slots() -> Array[int]:
	var out: Array[int] = []
	for s in slots:
		if bool(s["alive"]):
			out.append(int(s["slot"]))
	return out


func get_winner() -> int:
	return _winner


func is_match_over() -> bool:
	return _match_over


func player_count() -> int:
	return slots.size()


# ----------------------------------------------------------------- helpers --
func _valid(slot: int) -> bool:
	return slot >= 0 and slot < slots.size()


func _cardinal(v: Vector2i) -> Vector2i:
	if v.x == 0 or v.y == 0:
		return v
	return Vector2i(v.x, 0)


func _eliminate(slot: int) -> void:
	if not _valid(slot) or not bool(slots[slot]["alive"]):
		return
	slots[slot]["alive"] = false
	var stats: Dictionary = slots[slot]["stats"]
	stats["deaths"] = int(stats["deaths"]) + 1
	player_eliminated.emit(slot)
	_check_last_survivor()


func _check_last_survivor() -> void:
	if _match_over or slots.size() < 2:
		return
	var alive_list := alive_slots()
	if alive_list.size() > 1:
		return
	_winner = alive_list[0] if alive_list.size() == 1 else -1
	_match_over = true
	match_over.emit(_winner)
