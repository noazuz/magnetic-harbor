@tool
extends Node2D
## Temporary rock art follows the same contours used by dive collision.

const Region = preload("res://scripts/voyage_region.gd")
const ROCK := Color("#263136")
const RIDGE := Color("#425456")

@export var region: Region
var texture: Texture2D:
	get: return region.вода if region != null else null

func _ready() -> void:
	queue_redraw()

## Follows the location scene's editor and live region binding contract.
func configure(profile: Region, _rebuild: bool = false) -> void:
	region = profile
	queue_redraw()

func _draw() -> void:
	if region == null or texture == null:
		return
	draw_texture(texture, Vector2.ZERO)
	var width := float(region.розмір_океану.x)
	var bottom := float(region.розмір_океану.y)
	if region.left_cliff.size() >= 2:
		_draw_rock(region.left_cliff, Vector2(0, bottom), Vector2(0, region.left_cliff[0].y))
	if region.right_cliff.size() >= 2:
		_draw_rock(region.right_cliff, Vector2(width, bottom), Vector2(width, region.right_cliff[0].y))
	if region.профіль_дна.size() >= 2:
		_draw_rock(region.профіль_дна, Vector2(width, bottom), Vector2(0, bottom))

func _draw_rock(contour: PackedVector2Array, far_end: Vector2, far_start: Vector2) -> void:
	var face := contour.duplicate()
	face.append(far_end)
	face.append(far_start)
	draw_colored_polygon(face, ROCK)
	draw_polyline(contour, RIDGE, 2.0)
