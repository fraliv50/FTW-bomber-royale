class_name FaithfulData
extends RefCounted
## Data-only model of the full game structure. Mechanics and progression are
## faithful to the documented original; all presentation uses our own assets.

# Section sizes observed in the ROM: 16x13, 32x13, 16x26 tiles.
const SMALL := Vector2i(16, 13)
const WIDE := Vector2i(32, 13)
const TALL := Vector2i(16, 26)

# Large original worlds for the local-view camera. The legacy SMALL/WIDE/TALL
# constants above are kept as section identities and for the arena menu text.
const WORLD_LARGE := Vector2i(48, 32)
const WORLD_HUGE := Vector2i(64, 48)
const WORLD_FINAL := Vector2i(80, 56)

const AREAS := [
	{
		"name": "JAMMIN' JUNGLE", "theme": 0, "hazard": "vines",
		"sections": [[WIDE, SMALL], [TALL, SMALL], [SMALL, WIDE, SMALL]],
		"enemies": ["snail", "red_imp", "hop_robot", "ghost", "armored"],
		"boss": "apes",
	},
	{
		"name": "VEXIN' VOLCANO", "theme": 1, "hazard": "lava",
		"sections": [[WIDE, SMALL], [SMALL, TALL], [SMALL, SMALL, WIDE]],
		"enemies": ["red_imp", "hop_robot", "armored", "splitter", "fire_turret"],
		"boss": "pyramid",
	},
	{
		"name": "SLAMMIN' SEA", "theme": 2, "hazard": "water",
		"sections": [[SMALL, TALL], [WIDE, SMALL], [SMALL, SMALL, TALL]],
		"enemies": ["ghost", "submarine", "fish", "chaser", "armored"],
		"boss": "crab",
	},
	{
		"name": "CRANKIN' CASTLE", "theme": 3, "hazard": "dark",
		"sections": [[WIDE, SMALL], [SMALL, SMALL, SMALL], [TALL, SMALL]],
		"enemies": ["ghost", "armored", "chaser", "hop_robot", "splitter"],
		"boss": "bat",
	},
	{
		"name": "THRASHIN' TUNDRA", "theme": 4, "hazard": "ice",
		"sections": [[SMALL, TALL], [WIDE, SMALL], [TALL, SMALL, SMALL]],
		"enemies": ["snail", "chaser", "armored", "hop_robot", "submarine"],
		"boss": "ice_queen",
	},
]

# 10 battle stages with distinct arena modifiers.
const BATTLE_STAGES := [
	{"name": "Standard", "mod": "none", "size": SMALL},
	{"name": "Trapdoors", "mod": "trapdoor", "size": SMALL},
	{"name": "Conveyors", "mod": "conveyor", "size": SMALL},
	{"name": "Arrows", "mod": "arrow", "size": SMALL},
	{"name": "No Blocks", "mod": "noblocks", "size": SMALL},
	{"name": "Max Fire", "mod": "maxfire", "size": SMALL},
	{"name": "Wide Arena", "mod": "none", "size": WIDE},
	{"name": "Tall Arena", "mod": "none", "size": TALL},
	{"name": "Block Maze", "mod": "maze", "size": SMALL},
	{"name": "Final Arena", "mod": "trapdoor", "size": WIDE},
]

# Rival/filler arcade ladder. Replaces the old 5-areas x 3-stages structure.
const ARCADE_STAGES := [
	{"name": "FIRST CONTACT", "size": Vector2i(24, 16), "rivals": 1, "tough": 0,
	 "fillers": 0, "range_cap": 4, "rival_range": 2},
	{"name": "OPEN SEASON", "size": Vector2i(32, 20), "rivals": 3, "tough": 0,
	 "fillers": 2, "range_cap": 6, "rival_range": 2},
	{"name": "HUNTERS", "size": Vector2i(40, 26), "rivals": 5, "tough": 1,
	 "fillers": 4, "range_cap": 8, "rival_range": 3},
	{"name": "THE SWARM", "size": Vector2i(48, 32), "rivals": 7, "tough": 2,
	 "fillers": 6, "range_cap": 10, "rival_range": 3},
	{"name": "LAST STAND", "size": Vector2i(48, 32), "rivals": 11, "tough": 3,
	 "fillers": 8, "range_cap": 12, "rival_range": 4},
]

const FINAL_STAGE := {
	"name": "THE RED RIVAL", "size": WORLD_FINAL, "rivals": 1, "tough": 1,
	"fillers": 12, "range_cap": 15, "rival_range": 15,
}

static func arcade_stage(index: int) -> Dictionary:
	return ARCADE_STAGES[clampi(index, 0, ARCADE_STAGES.size() - 1)]


# Enemy archetypes derived from the documented behaviours.
const ENEMY_TYPES := {
	"snail":      {"variant": 0, "speed": 1.6, "hp": 1, "ai": "wander", "note": "slow aimless"},
	"red_imp":    {"variant": 1, "speed": 3.6, "hp": 1, "ai": "chase",  "note": "lured by bombs"},
	"chaser":     {"variant": 1, "speed": 4.4, "hp": 1, "ai": "chase",  "note": "fast pursuer"},
	"hop_robot":  {"variant": 2, "speed": 3.0, "hp": 1, "ai": "jump",   "note": "hops over blocks"},
	"ghost":      {"variant": 0, "speed": 2.6, "hp": 1, "ai": "phase",  "note": "flies, briefly invulnerable"},
	"armored":    {"variant": 2, "speed": 2.2, "hp": 2, "ai": "wander", "note": "takes two hits"},
	"splitter":   {"variant": 0, "speed": 3.2, "hp": 1, "ai": "chase",  "note": "splits on death"},
	"submarine":  {"variant": 1, "speed": 2.0, "hp": 1, "ai": "phase",  "note": "safe while submerged"},
	"fish":       {"variant": 2, "speed": 3.8, "hp": 1, "ai": "phase",  "note": "floats over blocks"},
	"fire_turret":{"variant": 1, "speed": 0.0, "hp": 2, "ai": "turret", "note": "stationary shooter"},
}

const BOSSES := {
	"apes":      {"hp": 8,  "phases": 2, "attacks": ["charge", "bomb"]},
	"pyramid":   {"hp": 10, "phases": 3, "attacks": ["laser", "jump", "lava"]},
	"crab":      {"hp": 12, "phases": 2, "attacks": ["bubbles", "charge"]},
	"bat":       {"hp": 12, "phases": 3, "attacks": ["split", "gust", "flame"]},
	"ice_queen": {"hp": 14, "phases": 3, "attacks": ["crown", "snow"]},
	"bagura":    {"hp": 18, "phases": 3, "attacks": ["laser", "flame", "bomb"]},
}

const DISEASES := ["slow", "super_speed", "reverse", "no_bomb", "unstable", "min_fire", "premature", "delayed", "perpetual", "swap"]

# Theme descriptors derived from the seven reference map thumbnails in
# assets/new_assets/maps/. They encode the crate density and colour mood of
# each map; no original map art or level data is used. Indexed by the same
# theme IDs used by AREAS (0-4), final boss (5) and battle (6).
const MAP_THEMES := [
	{"name": "OVERGROWN ARENA",  "density": 0.60, "tint": Color(0.10, 0.36, 0.12, 0.06)},  # x6 green/grey
	{"name": "EMBER COURT",      "density": 0.45, "tint": Color(0.50, 0.24, 0.06, 0.07)},  # x7 gold/brown
	{"name": "FLOODED VAULT",    "density": 0.75, "tint": Color(0.03, 0.32, 0.58, 0.07)},  # x1 blue
	{"name": "IRON KEEP",        "density": 0.55, "tint": Color(0.22, 0.26, 0.36, 0.08)},  # x3 steel
	{"name": "GLACIER RUN",      "density": 0.68, "tint": Color(0.16, 0.42, 0.56, 0.06)},  # x5 green/cyan
	{"name": "CRYSTAL THRONE",   "density": 0.62, "tint": Color(0.36, 0.12, 0.46, 0.07)},  # x4 dark
	{"name": "VERDANT COLOSEUM", "density": 0.52, "tint": Color(0.08, 0.36, 0.12, 0.06)},  # x2 green
]

static func area(i: int) -> Dictionary:
	return AREAS[i % AREAS.size()]

static func stage_count(area_index: int) -> int:
	return area(area_index)["sections"].size()


static func section_count(area_index: int, stage_index: int) -> int:
	var stages: Array = area(area_index)["sections"]
	return (stages[stage_index % stages.size()] as Array).size()

static func map_theme(index: int) -> Dictionary:
	return MAP_THEMES[index % MAP_THEMES.size()]


static func section_size(area_index: int, stage_index: int, section_index: int) -> Vector2i:
	var a := area(area_index)
	var stages: Array = a["sections"]
	var st: Array = stages[stage_index % stages.size()]
	return st[section_index % st.size()]


## Every arcade section uses a large world. Keeping the size deterministic per
## section avoids a mid-stage resize when the section index advances.
static func world_size(area_index: int, stage_index: int, section_index: int) -> Vector2i:
	return WORLD_LARGE


## Battle arena sizes: the wide/tall/final stages stay visually distinct.
static func battle_world_size(stage_index: int) -> Vector2i:
	var i: int = stage_index % BATTLE_STAGES.size()
	return WORLD_HUGE if (i == 6 or i == 7 or i == 9) else WORLD_LARGE
