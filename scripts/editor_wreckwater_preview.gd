@tool
extends Node2D
## Opens the same current Wreckwater resource in the Godot editor, without
## creating a game controller, loading a save, or advancing any simulation.
const Region = preload("res://scripts/voyage_region.gd")
@export var місцевість: Region = preload("res://balance/wreckwater.tres")
func _ready() -> void:
	if not Engine.is_editor_hint(): return
	місцевість.changed.connect(_present)
	_present()
func _present() -> void:
	if місцевість == null: return
	var world_width := float(місцевість.вода.get_width())
	var boat_x: float = місцевість.boat_x_offset()
	$Море.texture = місцевість.вода
	$Небо.texture = місцевість.небо
	$Горизонт.texture = місцевість.горизонт
	$Човен.position.x = boat_x
	$Човен.texture = місцевість.човен
	var contact := $Човен.material as ShaderMaterial
	contact.set_shader_parameter("world_origin",Vector2(boat_x,0))
	$Хвилі.size.x = world_width
	var waves := $Хвилі.material as ShaderMaterial
	waves.set_shader_parameter("pier_mask",$Човен.texture)
	waves.set_shader_parameter("pier_world_offset",$Човен.position)
	waves.set_shader_parameter("strip_size",Vector2(world_width,26))
	$Інтерфейс.position = Vector2((world_width-704.0)*0.5,0)
	$ПрикладЗдобичі.налаштування_локації = місцевість
	$ПрикладЗдобичі.queue_redraw()
