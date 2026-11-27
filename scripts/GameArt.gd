class_name GameArt
extends RefCounted
## Loads the generated 48x48 per-asset PNGs. Every sprite maps 1:1 to a grid
## cell, so placement needs no arbitrary scaling. Missing files fall back to
## null and callers draw their procedural shape instead.

const DIR := "res://assets/generated/"
const NAMES := [
    "bomb", "blast",
    "power_bomb", "power_fire", "power_speed", "power_vest", "power_life",
    "crystal", "fragment", "coin", "egg",
    "tile_solid", "tile_soft", "tile_floor",
    "player", "enemy_wander", "enemy_chase", "enemy_jump", "boss", "mount",
]

var textures: Dictionary = {}


func _init() -> void:
    for n in NAMES:
        var name_str: String = str(n)
        var path: String = DIR + name_str + ".png"
        if ResourceLoader.exists(path):
            var t := load(path) as Texture2D
            if t != null:
                textures[name_str] = t
    print("GameArt: loaded ", textures.size(), "/", NAMES.size(), " sprites")


func has(name: String) -> bool:
    return textures.has(name)


func tex(name: String) -> Texture2D:
    return textures.get(name, null)


func draw_centered(canvas: CanvasItem, name: String, center: Vector2, cell: float = 48.0) -> bool:
    var t := tex(name)
    if t == null:
        return false
    var s := Vector2(cell, cell)
    canvas.draw_texture_rect(t, Rect2(center - s * 0.5, s), false)
    return true
