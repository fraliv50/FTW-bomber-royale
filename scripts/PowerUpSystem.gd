class_name PowerUpSystem
extends RefCounted
## Trimmed resource pool for the rival/filler arcade redesign.
## Only these resources exist. Enemies may take only the common ones.

enum Type {
	BOMB,        # +1 bomb (max 10)
	FLAME,       # +1 blast range (plus-shape, 2..15)
	VEST,        # blast invincibility, 15s
	SKATE_25,    # +25% speed, 15s
	SKATE_50,    # +50% speed, 15s
	ONEUP,       # +1 life (stored indefinitely)
	HEART,       # +1 HP: survive one extra blast
	BRICK,       # walk through soft blocks, 15s
	BOMB_WALK,   # walk over bombs, 15s
	REVERSE,     # rivals attack the marked target for 15s (rarest)
}

const NAMES := [
	"Bomb", "Flame", "Vest", "Skate25", "Skate50",
	"1UP", "Heart", "Brick", "BombWalk", "Reverse",
]

const COMMON: Array[int] = [Type.BOMB, Type.FLAME, Type.SKATE_25]
const MAX_BOMBS := 10
const MAX_RANGE := 15
const TIMED := 15.0

var active: Dictionary = {}   # Type -> remaining seconds


func update(delta: float) -> void:
	for k in active.keys():
		active[k] -= delta
		if active[k] <= 0.0:
			active.erase(k)


func is_active(t: int) -> bool:
	return active.has(t)


func apply(t: int) -> Dictionary:
	var out := {"type": t, "name": NAMES[t % NAMES.size()]}
	match t:
		Type.BOMB:
			out["max_bombs"] = 1
		Type.FLAME:
			out["blast_range"] = 1
		Type.VEST:
			active[Type.VEST] = TIMED
			out["invincible"] = TIMED
		Type.SKATE_25:
			active[Type.SKATE_25] = TIMED
			out["speed"] = 1.25
			out["speed_duration"] = TIMED
		Type.SKATE_50:
			active[Type.SKATE_50] = TIMED
			out["speed"] = 1.5
			out["speed_duration"] = TIMED
		Type.ONEUP:
			out["lives"] = 1
		Type.HEART:
			active[Type.HEART] = 9999.0
			out["shield"] = true
		Type.BRICK:
			active[Type.BRICK] = TIMED
			out["pass_soft"] = true
			out["pass_soft_duration"] = TIMED
		Type.BOMB_WALK:
			active[Type.BOMB_WALK] = TIMED
			out["pass_bomb"] = true
			out["pass_bomb_duration"] = TIMED
		Type.REVERSE:
			active[Type.REVERSE] = TIMED
			out["reverse"] = TIMED
	return out


## Rarity weights per stage. Later stages allow bigger drops but Reverse stays
## extremely rare. Returns an array of type indices with repeats as weights.
static func drop_pool(stage_index: int) -> Array[int]:
	var s: int = clampi(stage_index, 0, 5)
	var pool: Array[int] = []
	# Common: always plentiful.
	for i in range(6): pool.append(Type.BOMB)
	for i in range(5): pool.append(Type.FLAME)
	for i in range(4): pool.append(Type.SKATE_25)
	# Uncommon.
	for i in range(2): pool.append(Type.BRICK)
	for i in range(2): pool.append(Type.BOMB_WALK)
	pool.append(Type.VEST)
	pool.append(Type.HEART)
	# Rare.
	pool.append(Type.SKATE_50)
	pool.append(Type.ONEUP)
	# Legendary: one chance in ~120 drops.
	if s >= 1:
		pool.append(Type.REVERSE)
		if s >= 3:
			pool.append(Type.REVERSE)
	return pool
