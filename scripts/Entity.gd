class_name Entity
extends RefCounted
## Minimal entity record. The original game used a linked list with a state
## handler pointer at +2, a timer at +0x24 and a data pointer at +0x20.
## This is an original implementation of that *idea*, not a copy of its code.

var kind: String = ""        # player / bomb / blast / enemy / powerup / crystal / fragment / coin
var gx: int = 0              # grid column
var gy: int = 0              # grid row
var px: float = 0.0          # interpolated pixel position
var py: float = 0.0
var state: String = "idle"   # state-handler name
var timer: float = 0.0       # countdown / lifetime
var blast_range: int = 2
var speed: float = 6.0
var dir: Vector2i = Vector2i.ZERO
var variant: int = 0         # enemy AI style / powerup type
var alive: bool = true
var data: Dictionary = {}


func _init(k: String, cell_x: int, cell_y: int) -> void:
	kind = k
	gx = cell_x
	gy = cell_y
	px = float(cell_x)
	py = float(cell_y)


func cell() -> Vector2i:
	return Vector2i(gx, gy)
