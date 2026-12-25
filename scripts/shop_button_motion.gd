extends Button
## Compatibility adapter for shop tests and Inspector; feedback is shared globally.
const Tactile := preload("res://scripts/button_tactile.gd")
const MotionTuning := preload("res://scripts/button_motion_tuning.gd")
@export var налаштування_натискання: MotionTuning = preload("res://balance/button_motion.tres")
var feedback: Tactile
var visual: Button:
	get: return feedback.visual if feedback != null else null
var focus_ring: Panel:
	get: return feedback.focus_ring if feedback != null else null

func _ready() -> void:
	var installer := get_node_or_null("/root/ButtonFeedback")
	if installer != null:
		feedback = installer.attach_button(self, налаштування_натискання)
