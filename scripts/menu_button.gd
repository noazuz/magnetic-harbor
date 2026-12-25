extends Button
## Title buttons keep their existing script API; the shared tactile component
## owns pressing, recoil and focus rendering without resizing the hit area.
const Tuning = preload("res://scripts/menu_tuning.gd")
signal highlighted
var tuning: Tuning
var reduced_motion := false

func setup(settings: Tuning) -> void:
	tuning = settings

func reset() -> void:
	var installer := get_node_or_null("/root/ButtonFeedback")
	if installer != null:
		installer.reset_button(self)
