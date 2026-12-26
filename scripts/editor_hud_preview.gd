@tool
extends Node
## Show the real current map button for editing the visual layout without
## changing the actual progression-gated button or starting the game.
var _sample: Control

func _ready() -> void:
	if Engine.is_editor_hint():
		call_deferred("_preview_map")

func _preview_map() -> void:
	if not is_inside_tree(): return
	var hud := get_parent()
	var source := hud.get_node_or_null("MapButton") as Control
	if source == null or is_instance_valid(_sample): return
	_sample = source.duplicate(0) as Control
	_sample.name = "MapPreview"
	_sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sample.focus_mode = Control.FOCUS_NONE
	_sample.show()
	hud.add_child(_sample)
	# No owner: never serialized into the playable HUD scene.
