@tool
extends ColorRect
## The renderer passes the presented magnet position in cave coordinates.

@export_range(16.0, 400.0, 1.0, "suffix:px") var light_radius: float = 110.0:
	set(value):
		light_radius = value
		_update_light()

var _magnet_position := Vector2(761.0, 81.0)

func _ready() -> void:
	_update_light()

func set_magnet_position(position_in_cave: Vector2) -> void:
	_magnet_position = position_in_cave
	_update_light()

func _update_light() -> void:
	var mask := material as ShaderMaterial
	if mask == null:
		return
	mask.set_shader_parameter("light_center", _magnet_position)
	mask.set_shader_parameter("light_radius", maxf(1.0, light_radius))
