@tool
extends Node2D
const Region = preload("res://scripts/voyage_region.gd")
@export var місцевість: Region = preload("res://balance/wreckwater.tres")
func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	var actual=get_node_or_null("Wreckwater")
	if actual==null:
		return
	actual.set("профіль_локації",місцевість)
	actual.call("_present_editor")
