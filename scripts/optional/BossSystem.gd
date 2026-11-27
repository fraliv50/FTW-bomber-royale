class_name BossSystem
extends RefCounted

## Optional three-phase boss state machine.
##
## Cycle: intro -> idle -> telegraph -> attack -> vulnerable -> idle ...
## Each phase is faster and has a shorter vulnerability window. Attacks are
## laser volleys, flame breath and bomb throws; damage only lands during a
## vulnerability window. All output is published as events via
## consume_events() - this class is pure logic and draws nothing.

enum Attack {
	NONE = 0,
	LASER_VOLLEY = 1,
	FLAME_BREATH = 2,
	BOMB_THROWS = 3,
}

const STATE_IDLE := "idle"
const STATE_TELEGRAPH := "telegraph"
const STATE_ATTACKING := "attacking"
const STATE_VULNERABLE := "vulnerable"
const STATE_TRANSITION := "phase_transition"
const STATE_DEFEATED := "defeated"

# Index 0 is unused so phase numbers map directly to array slots.
const PHASE_HP := [0, 12, 18, 26]
const PHASE_VULN := [0.0, 3.4, 2.4, 1.7]
const PHASE_IDLE := [0.0, 0.9, 0.7, 0.5]
const PHASE_TELEGRAPH := [0.0, 0.7, 0.5, 0.35]
const PHASE_PATTERN := [
	[],
	[Attack.LASER_VOLLEY, Attack.BOMB_THROWS],
	[Attack.FLAME_BREATH, Attack.LASER_VOLLEY, Attack.BOMB_THROWS],
	[Attack.LASER_VOLLEY, Attack.FLAME_BREATH, Attack.BOMB_THROWS, Attack.LASER_VOLLEY],
]
const LASER_VOLLEYS := [0, 3, 4, 6]
const THROWN_BOMBS := [0, 2, 3, 4]
const FLAME_SECONDS := [0.0, 1.3, 1.7, 2.0]

var phase: int = 1
var hp: int = 0
var max_hp: int = 0
var state: String = ""
var state_timer: float = 0.0
var attack: int = Attack.NONE
var attack_name: String = ""
var vulnerability_left: float = 0.0

var _pattern_index: int = 0
var _shots_left: int = 0
var _total_shots: int = 0
var _shot_index: int = 0
var _shot_timer: float = 0.0
var _shot_interval: float = 0.0
var _events: Array[Dictionary] = []
var _active: bool = false


# --------------------------------------------------------------- lifecycle --
var hp_scale: float = 1.0   # per-boss HP multiplier from FaithfulData


func start(phase_number: int = 1) -> void:
	phase = clampi(phase_number, 1, 3)
	hp = maxi(1, int(float(PHASE_HP[phase]) * hp_scale))
	max_hp = hp
	attack = Attack.NONE
	attack_name = ""
	vulnerability_left = 0.0
	_pattern_index = 0
	_shots_left = 0
	_total_shots = 0
	_shot_index = 0
	_events.clear()
	_active = true
	_set_state("intro", 1.2)
	_emit({"type": "intro", "phase": phase})


# ------------------------------------------------------------------ update --
func update(delta: float) -> void:
	if not _active or state == "":
		return
	delta = maxf(0.0, delta)
	state_timer -= delta

	match state:
		"intro":
			if state_timer <= 0.0:
				_set_state(STATE_IDLE, PHASE_IDLE[phase])
		STATE_IDLE:
			if state_timer <= 0.0:
				_begin_telegraph()
		STATE_TELEGRAPH:
			if state_timer <= 0.0:
				_begin_attack()
		STATE_ATTACKING:
			_tick_attack(delta)
		STATE_VULNERABLE:
			vulnerability_left = maxf(0.0, vulnerability_left - delta)
			if state_timer <= 0.0 or vulnerability_left <= 0.0:
				vulnerability_left = 0.0
				_set_state(STATE_IDLE, PHASE_IDLE[phase])
		STATE_TRANSITION:
			if state_timer <= 0.0:
				_set_state(STATE_IDLE, PHASE_IDLE[phase])
		STATE_DEFEATED:
			pass


## Reduce HP. Returns true only when the hit actually landed.
func damage(amount: int) -> bool:
	if amount <= 0 or not is_vulnerable():
		_emit({"type": "blocked"})
		return false

	hp = maxi(0, hp - amount)
	_emit({"type": "hit", "amount": amount, "hp": hp})

	if hp <= 0:
		if phase < 3:
			_advance_phase()
		else:
			_active = false
			attack = Attack.NONE
			attack_name = ""
			vulnerability_left = 0.0
			_set_state(STATE_DEFEATED, 0.0)
			_emit({"type": "defeated"})
	return true


# ----------------------------------------------------------------- getters --
func is_vulnerable() -> bool:
	return _active and state == STATE_VULNERABLE and vulnerability_left > 0.0


func is_active() -> bool:
	return _active


func is_defeated() -> bool:
	return state == STATE_DEFEATED and not _active


func hp_ratio() -> float:
	if max_hp <= 0:
		return 0.0
	return float(hp) / float(max_hp)


func current_attack_name() -> String:
	return attack_name


## Returns and clears all events produced since the last call.
func consume_events() -> Array[Dictionary]:
	var out := _events.duplicate()
	_events.clear()
	return out


static func attack_label(a: int) -> String:
	match a:
		Attack.LASER_VOLLEY:
			return "Laser Volley"
		Attack.FLAME_BREATH:
			return "Flame Breath"
		Attack.BOMB_THROWS:
			return "Bomb Throws"
		_:
			return "None"


# ----------------------------------------------------------------- helpers --
func _set_state(next_state: String, seconds: float) -> void:
	state = next_state
	state_timer = maxf(0.0, seconds)


func _emit(event: Dictionary) -> void:
	_events.append(event)


func _begin_telegraph() -> void:
	var pattern: Array = PHASE_PATTERN[phase]
	if pattern.is_empty():
		return
	attack = int(pattern[_pattern_index % pattern.size()])
	_pattern_index += 1
	attack_name = attack_label(attack)
	_emit({"type": "telegraph", "attack": attack, "name": attack_name})
	_set_state(STATE_TELEGRAPH, PHASE_TELEGRAPH[phase])


func _begin_attack() -> void:
	var seconds: float = 0.0
	match attack:
		Attack.LASER_VOLLEY:
			_total_shots = LASER_VOLLEYS[phase]
			_shot_interval = maxf(0.18, 0.60 - 0.10 * float(phase))
			seconds = float(_total_shots) * _shot_interval + 0.25
		Attack.BOMB_THROWS:
			_total_shots = THROWN_BOMBS[phase]
			_shot_interval = maxf(0.28, 0.70 - 0.12 * float(phase))
			seconds = float(_total_shots) * _shot_interval + 0.25
		Attack.FLAME_BREATH:
			_total_shots = 0
			seconds = FLAME_SECONDS[phase]
		_:
			_total_shots = 0
			seconds = 0.5
	_shots_left = _total_shots
	_shot_index = 0
	_shot_timer = 0.05
	if attack == Attack.NONE:
		attack_name = "None"
	_emit({"type": "attack", "attack": attack, "name": attack_name, "duration": seconds})
	_set_state(STATE_ATTACKING, seconds)


func _tick_attack(delta: float) -> void:
	if attack == Attack.LASER_VOLLEY or attack == Attack.BOMB_THROWS:
		_shot_timer -= delta
		if _shots_left > 0 and _shot_timer <= 0.0:
			_shots_left -= 1
			_shot_index += 1
			_emit({
				"type": "shot",
				"attack": attack,
				"name": attack_name,
				"index": _shot_index,
				"total": _total_shots,
			})
			_shot_timer = _shot_interval
	if _shots_left <= 0 and state_timer <= 0.0:
		_enter_vulnerable()


func _enter_vulnerable() -> void:
	vulnerability_left = PHASE_VULN[phase]
	attack = Attack.NONE
	attack_name = ""
	_set_state(STATE_VULNERABLE, vulnerability_left)
	_emit({"type": "vulnerable", "duration": vulnerability_left})


func _advance_phase() -> void:
	phase += 1
	hp = maxi(1, int(float(PHASE_HP[phase]) * hp_scale))
	max_hp = hp
	vulnerability_left = 0.0
	_pattern_index = 0
	_shots_left = 0
	_set_state(STATE_TRANSITION, 1.4)
	_emit({"type": "phase_change", "phase": phase})
