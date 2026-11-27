class_name BattleAI
extends RefCounted
## Original implementation of the documented Mega Bomberman COM personalities.
## The Genesis manual assigns an AI style per selectable character; we mirror
## those nine styles with grid reasoning, blast-escape planning and pathfinding.

enum Style {
	BALANCED,       # Bomberman: offense + defense mixed
	DEFENSIVE,      # Grampa: survives, dodges
	ITEM_RUSHER,    # Big Bomber: grabs all items
	STRATEGIST,     # Bookworm: cunning trap setting
	CAUTIOUS,       # Bomber Lady: holds back, deceptive
	KAMIKAZE,       # Kamikaze: bombs everywhere, no self-preservation
	BLOCK_BUSTER,   # Construction: ignores opponents, destroys blocks
	AGGRESSIVE,     # Bonsaver: relentless accurate attacks
	AMBUSHER,       # Tiny: fast, sudden ambushes
}

const STYLE_NAMES := [
	"Bomberman", "Grampa", "Big Bomber", "Bookworm", "Bomber Lady",
	"Kamikaze", "Construction", "Bonsaver", "Tiny Bomber",
]

var style: int = Style.BALANCED
var think_timer: float = 0.0
var dir: Vector2i = Vector2i.ZERO
var want_bomb: bool = false
var goal: Vector2i = Vector2i.ZERO
var goal_timer: float = 0.0
var rng := RandomNumberGenerator.new()
## Optional explicit targets (used by arcade rivals/supports). When set, the
## brain hunts these entities instead of generic "player" actors.
var preferred_targets: Array = []


func _init(s: int = -1) -> void:
	rng.randomize()
	style = (s % 9) if s >= 0 else rng.randi() % 9
	think_timer = rng.randf() * 0.2


func reset() -> void:
	dir = Vector2i.ZERO
	want_bomb = false
	goal = Vector2i.ZERO
	think_timer = rng.randf() * 0.2


func think(me: Entity, ctx: Dictionary, delta: float) -> Dictionary:
	think_timer -= delta
	want_bomb = false
	if think_timer > 0.0:
		# Safety override between thinks: a new bomb may have appeared under us.
		var g0: Array = ctx.get("grid", [])
		var e0: Array = ctx.get("entities", [])
		if not g0.is_empty() and style != Style.KAMIKAZE:
			var here0 := Vector2i(me.gx, me.gy)
			var d0: Dictionary = _danger_map(e0, g0, int(ctx["cols"]), int(ctx["rows"]), here0)
			if d0.has(here0):
				var esc0: Vector2i = _escape_step(here0, d0, _range_of(me), g0,
					int(ctx["cols"]), int(ctx["rows"]), me.speed)
				if esc0 != Vector2i.ZERO: dir = esc0
		if absi(dir.x)>1 or absi(dir.y)>1 or (dir.x!=0 and dir.y!=0):
			print("BAD EARLY dir=", dir)
		return {"dir": dir, "bomb": false}
	think_timer = rng.randf() * 0.18 + 0.12

	var grid: Array = ctx["grid"]
	var entities: Array = ctx["entities"]
	var cols: int = ctx["cols"]
	var rows: int = ctx["rows"]
	var here := Vector2i(me.gx, me.gy)
	# Only nearby bombs can threaten us right now; distant ones are irrelevant
	# to an immediate dodge and would make the danger map expensive on a big grid.
	var danger: Dictionary = _danger_map(entities, grid, cols, rows, here)

	# 1. Survival first (except Kamikaze, which ignores its own danger).
	if style != Style.KAMIKAZE and danger.has(here):
		var safe: Vector2i = _nearest_safe(me, danger, grid, cols, rows)
		if safe != Vector2i(-1, -1):
			dir = _step_toward(here, safe, me, grid, danger, cols, rows)
			if absi(dir.x)>1 or absi(dir.y)>1 or (dir.x!=0 and dir.y!=0):
				print("BAD SURVIVAL dir=",dir," safe=",safe," here=",here)
			return {"dir": dir, "bomb": false}

	# 2. Personality-driven goal. Cached so the AI commits instead of
	# oscillating between targets every think.
	goal_timer -= delta
	if goal_timer <= 0.0 or goal == Vector2i(-1, -1):
		goal_timer = 0.5 + rng.randf() * 0.5
		match style:
			Style.ITEM_RUSHER:
				goal = _nearest_kind(entities, "powerup", here)
			Style.BLOCK_BUSTER:
				goal = _nearest_soft(grid, here, cols, rows)
			Style.DEFENSIVE, Style.CAUTIOUS:
				goal = _farthest_player(entities, here, me)
			Style.AGGRESSIVE, Style.KAMIKAZE:
				goal = _nearest_player(entities, here, me)
			Style.STRATEGIST:
				goal = _flank_player(entities, here, me, grid, cols, rows)
			Style.AMBUSHER:
				goal = _nearest_player(entities, here, me)
			_:
				goal = _mixed_goal(entities, grid, here, me, cols, rows)

	if goal == Vector2i(-1, -1):
		dir = _random_dir(me, grid, danger, cols, rows)
		if absi(dir.x)>1 or absi(dir.y)>1 or (dir.x!=0 and dir.y!=0):
			print("BAD RANDOM dir=",dir)
		return {"dir": dir, "bomb": false}

	dir = _step_toward(here, goal, me, grid, danger, cols, rows)
	if absi(dir.x)>1 or absi(dir.y)>1 or (dir.x!=0 and dir.y!=0):
		print("BAD STEP dir=",dir," goal=",goal," here=",here)
	if dir == Vector2i.ZERO:
		dir = _random_dir(me, grid, danger, cols, rows)
	if absi(dir.x)>1 or absi(dir.y)>1 or (dir.x!=0 and dir.y!=0):
		print("BAD RANDOM2 dir=",dir)

	# 3. Bomb decision is ATOMIC with the escape plan: when we bomb, `dir`
	# becomes the first step of a verified route out of the new blast.
	want_bomb = _should_bomb(me, here, danger, grid, entities, cols, rows)
	if want_bomb and style != Style.KAMIKAZE:
		var esc: Vector2i = _escape_step(here, danger, _range_of(me), grid, cols, rows, me.speed)
		if esc == Vector2i.ZERO:
			want_bomb = false
		else:
			dir = esc
	if absi(dir.x) > 1 or absi(dir.y) > 1 or (dir.x != 0 and dir.y != 0):
		print("BAD THINK dir=", dir, " goal=", goal, " here=", here, " safe? timer=", think_timer)
	return {"dir": dir, "bomb": want_bomb}


# ------------------------------------------------------------ danger map --
## Range is stored as the ENTITY PROPERTY `blast_range`. `data` is only an
## optional override. Reading data alone made every bomb look like range 2.
func _range_of(e: Entity) -> int:
	return int(e.data.get("blast_range", e.blast_range))


## Returns {cell: seconds_until_lethal}. `has(cell)` still works for callers
## that only need a boolean; time-aware callers use the float value.
func _danger_map(entities: Array, grid: Array, cols: int, rows: int,
		origin: Vector2i = Vector2i(-1, -1), radius: int = 16) -> Dictionary:
	var danger := {}
	var bombs: Array[Entity] = []
	for e in entities:
		if not e.alive: continue
		if e.kind == "bomb":
			if origin != Vector2i(-1, -1) and absi(e.gx - origin.x) + absi(e.gy - origin.y) > radius:
				continue
			bombs.append(e)
			var t: float = maxf(0.0, float(e.timer))
			for c in _blast_cells(Vector2i(e.gx, e.gy), _range_of(e), grid, cols, rows):
				danger[c] = minf(float(danger.get(c, INF)), t)
		elif e.kind == "blast":
			danger[Vector2i(e.gx, e.gy)] = 0.0
	# Chain reactions: model earlier detonation WITHOUT mutating real timers.
	var times := {}
	for e in bombs: times[e] = maxf(0.0, float(e.timer))
	var changed := true
	var guard := 0
	while changed and guard < 8:
		changed = false
		guard += 1
		for e in bombs:
			var t: float = float(times[e])
			for c in _blast_cells(Vector2i(e.gx, e.gy), _range_of(e), grid, cols, rows):
				for other in bombs:
					if other == e: continue
					if other.gx == c.x and other.gy == c.y:
						var earlier: float = t + 0.02
						if earlier < float(times[other]):
							times[other] = earlier
							for oc in _blast_cells(Vector2i(other.gx, other.gy), _range_of(other), grid, cols, rows):
								danger[oc] = minf(float(danger.get(oc, INF)), earlier)
							changed = true
	return danger


func _lethal(cell: Vector2i, danger: Dictionary, arrival: float) -> bool:
	return float(danger.get(cell, INF)) <= arrival + 0.12


## Cells that a NEW bomb at `here` would cover. Used for escape checks so an
## AI never steps into the bomb it just placed.
func _blast_cells(here: Vector2i, radius: int, grid: Array, cols: int, rows: int) -> Dictionary:
	var cells := {here: true}
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		for i in range(1, radius + 1):
			var c: Vector2i = here + d * i
			if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows: break
			var v: int = grid[c.y][c.x]
			if v == 1: break
			cells[c] = true
			if v == 2: break
	return cells


## First step of a real route out of the blast of a bomb placed at `here`.
## A plus-shaped blast covers every adjacent cell, so a one-step check can
## never succeed; this searches around the corner to a genuinely safe cell.
func _escape_step(here: Vector2i, danger: Dictionary, radius: int,
		grid: Array, cols: int, rows: int, speed: float = 7.0) -> Vector2i:
	var new_danger: Dictionary = _blast_cells(here, radius, grid, cols, rows)
	var queue: Array[Vector2i] = [here]
	var first_step := {}
	var seen := {here: true}
	var dist_map := {here: 0}
	var guard := 0
	var limit: int = mini(cols * rows, 3000)
	while not queue.is_empty() and guard < limit:
		guard += 1
		var cur: Vector2i = queue.pop_front()
		var dist: int = int(dist_map.get(cur, 0))
		var arrival: float = float(dist) / maxf(0.01, speed)
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var c: Vector2i = cur + d
			if seen.has(c) or not _passable(c, grid, cols, rows): continue
			if _lethal(c, danger, arrival + 1.0 / maxf(0.01, speed)): continue
			seen[c] = true
			dist_map[c] = dist + 1
			var step: Vector2i = c if cur == here else Vector2i(first_step[cur])
			first_step[c] = step
			if not new_danger.has(c): return step - here
			queue.push_back(c)
	return Vector2i.ZERO


func _passable(cell: Vector2i, grid: Array, cols: int, rows: int) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows:
		return false
	return grid[cell.y][cell.x] == 0


# BFS: find the next step from 'from' toward 'target', avoiding danger.
func _step_toward(from: Vector2i, target: Vector2i, me: Entity, grid: Array,
		danger: Dictionary, cols: int, rows: int) -> Vector2i:
	if from == target:
		return Vector2i.ZERO
	# Retarget unreachable/dangerous goals to the best adjacent open cell.
	if not _passable(target, grid, cols, rows) or _lethal(target, danger, 999.0):
		var alt := Vector2i(-1, -1)
		var alt_d: int = 9999
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var c: Vector2i = target + d
			if not _passable(c, grid, cols, rows): continue
			var dd: int = absi(c.x - from.x) + absi(c.y - from.y)
			if dd < alt_d: alt_d = dd; alt = c
		if alt == Vector2i(-1, -1): return Vector2i.ZERO
		target = alt
	var queue: Array[Vector2i] = [from]
	var visited := {}
	visited[from] = true
	var parent := {}
	var dist_map := {from: 0}
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	var found := false
	var guard := 0
	var limit: int = mini(cols * rows, 3000)
	var speed: float = maxf(0.01, float(me.speed))
	while not queue.is_empty() and guard < limit:
		guard += 1
		var cur: Vector2i = queue.pop_front()
		if cur == target:
			found = true
			break
		var dist: int = int(dist_map.get(cur, 0))
		for d in dirs:
			var nxt: Vector2i = cur + d
			if absi(nxt.x - from.x) + absi(nxt.y - from.y) > 40: continue
			if visited.has(nxt) or not _passable(nxt, grid, cols, rows): continue
			if style != Style.KAMIKAZE and _lethal(nxt, danger, float(dist + 1) / speed + 0.12):
				continue
			visited[nxt] = true
			parent[nxt] = cur
			dist_map[nxt] = dist + 1
			queue.push_back(nxt)
	if not found:
		return Vector2i.ZERO
	# Walk parents back to the first cell after `from`.
	var step: Vector2i = target
	while parent.has(step) and parent[step] != from:
		step = parent[step]
	if step == from:
		return Vector2i.ZERO
	var res: Vector2i = step - from
	return res


func _nearest_safe(me: Entity, danger: Dictionary, grid: Array, cols: int, rows: int) -> Vector2i:
	var here := Vector2i(me.gx, me.gy)
	var queue: Array[Vector2i] = [here]
	var visited := {}
	visited[here] = true
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	var guard := 0
	var limit: int = mini(cols * rows, 3000)
	while not queue.is_empty() and guard < limit:
		guard += 1
		var cur: Vector2i = queue.pop_front()
		if cur != here and not _lethal(cur, danger, float(guard) / maxf(0.01, me.speed)):
			return cur
		for d in dirs:
			var nxt: Vector2i = cur + d
			if visited.has(nxt) or not _passable(nxt, grid, cols, rows): continue
			if style != Style.KAMIKAZE and _lethal(nxt, danger, float(guard + 1) / maxf(0.01, me.speed)):
				continue
			visited[nxt] = true
			queue.push_back(nxt)
	return Vector2i(-1, -1)


func _random_dir(me: Entity, grid: Array, danger: Dictionary, cols: int, rows: int) -> Vector2i:
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	dirs.shuffle()
	for d in dirs:
		var n := Vector2i(me.gx + d.x, me.gy + d.y)
		if _passable(n, grid, cols, rows) and (style == Style.KAMIKAZE or not danger.has(n)):
			return d
	return Vector2i.ZERO


# ------------------------------------------------------------------ goals --
func _nearest_kind(entities: Array, kind: String, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd: int = 9999
	for e in entities:
		if not e.alive or e.kind != kind:
			continue
		var c := Vector2i(e.gx, e.gy)
		var d: int = absi(c.x - from.x) + absi(c.y - from.y)
		if d < bd:
			bd = d; best = c
	return best


func _nearest_player(entities: Array, from: Vector2i, me: Entity) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd: int = 9999
	var pool: Array = preferred_targets if not preferred_targets.is_empty() else entities
	for e in pool:
		if not e.alive or e == me: continue
		if preferred_targets.is_empty() and e.kind != "player": continue
		var c := Vector2i(e.gx, e.gy)
		var d: int = absi(c.x - from.x) + absi(c.y - from.y)
		# Prefer the primary target (usually the player) even when a support
		# is geographically closer, so rivals actually hunt the user.
		if preferred_targets.is_empty() == false and preferred_targets.size() > 0 and e == preferred_targets[0]:
			d -= 12
		if d < bd:
			bd = d; best = c
	return best


func _farthest_player(entities: Array, from: Vector2i, me: Entity) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd: int = -1
	var pool: Array = preferred_targets if not preferred_targets.is_empty() else entities
	for e in pool:
		if not e.alive or e == me: continue
		if preferred_targets.is_empty() and e.kind != "player": continue
		var c := Vector2i(e.gx, e.gy)
		var d: int = absi(c.x - from.x) + absi(c.y - from.y)
		if d > bd:
			bd = d; best = c
	return best


func _nearest_soft(grid: Array, from: Vector2i, cols: int, rows: int) -> Vector2i:
	## Return an EMPTY cell adjacent to a soft block. The block itself is not
	## passable, so targeting it made BFS fail and the AI wander.
	var best := Vector2i(-1, -1)
	var bd: int = 9999
	for y in range(1, rows - 1):
		for x in range(1, cols - 1):
			if grid[y][x] != 2: continue
			for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				var c := Vector2i(x + d.x, y + d.y)
				if c.x < 1 or c.y < 1 or c.x >= cols - 1 or c.y >= rows - 1: continue
				if grid[c.y][c.x] != 0: continue
				var dist: int = absi(c.x - from.x) + absi(c.y - from.y)
				if dist < bd: bd = dist; best = c
	return best


func _flank_player(entities: Array, from: Vector2i, me: Entity, grid: Array, cols: int, rows: int) -> Vector2i:
	var p := _nearest_player(entities, from, me)
	if p == Vector2i(-1, -1):
		return Vector2i(-1, -1)
	# Pick a cell adjacent to the player that is passable and farthest from
	# any live bomb; fall back to the first passable neighbour.
	var best := Vector2i(-1, -1)
	var best_score: int = -9999
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = p + d
		if not _passable(c, grid, cols, rows): continue
		var score: int = 100
		for b in entities:
			if b.alive and b.kind == "bomb":
				score -= 50 / (absi(b.gx - c.x) + absi(b.gy - c.y) + 1)
		if score > best_score: best_score = score; best = c
	if best != Vector2i(-1, -1): return best
	return p


func _mixed_goal(entities: Array, grid: Array, from: Vector2i, me: Entity, cols: int, rows: int) -> Vector2i:
	var r: float = rng.randf()
	if r < 0.55:
		var p := _nearest_player(entities, from, me)
		if p != Vector2i(-1, -1):
			return p
	elif r < 0.75:
		var item := _nearest_kind(entities, "powerup", from)
		if item != Vector2i(-1, -1):
			return item
	var sb := _nearest_soft(grid, from, cols, rows)
	if sb != Vector2i(-1, -1): return sb
	var p2 := _nearest_player(entities, from, me)
	return p2


func _should_bomb(me: Entity, here: Vector2i, danger: Dictionary, grid: Array,
		entities: Array, cols: int, rows: int) -> bool:
	for e in entities:
		if e.alive and e.kind == "bomb" and e.gx == here.x and e.gy == here.y:
			return false
	var r: int = _range_of(me)
	var hit := 0
	var soft_adj := 0
	var pool: Array = preferred_targets if not preferred_targets.is_empty() else entities
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		for i in range(1, r + 1):
			var c: Vector2i = here + d * i
			if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows:
				break
			var v: int = grid[c.y][c.x]
			if v == 1:
				break
			if v == 2:
				soft_adj += 1
				break
			for e in pool:
				if not e.alive or e == me or e.gx != c.x or e.gy != c.y: continue
				if preferred_targets.is_empty() and e.kind != "player": continue
				hit += 1
	var chance := 0.05
	match style:
		Style.KAMIKAZE: chance = 0.6
		Style.AGGRESSIVE: chance = 0.45 if hit > 0 else 0.15
		Style.BLOCK_BUSTER: chance = 0.5 if soft_adj > 0 else 0.02
		Style.STRATEGIST: chance = 0.4 if hit > 0 else 0.12
		Style.DEFENSIVE, Style.CAUTIOUS: chance = 0.12
		Style.ITEM_RUSHER: chance = 0.2 if soft_adj > 0 else 0.05
		Style.AMBUSHER: chance = 0.35 if hit > 0 else 0.1
		_: chance = 0.25 if (hit > 0 or soft_adj > 0) else 0.05
	if rng.randf() > chance:
		return false
	# Escape check INCLUDING the bomb we are about to place. A plus-shaped
	# blast covers every adjacent cell, so we must find a real route out.
	if style == Style.KAMIKAZE:
		return true
	return _escape_step(here, danger, r, grid, cols, rows, me.speed) != Vector2i.ZERO
