extends Button
## Keep all button feedback on the same interruptible tween.
const Tuning = preload("res://scripts/menu_tuning.gd")
signal highlighted
var tuning: Tuning
var reduced_motion := false
var motion: Tween

func setup(settings: Tuning) -> void:
	tuning = settings
	pivot_offset = size * 0.5
	resized.connect(_center_pivot)
	mouse_entered.connect(_hover)
	mouse_exited.connect(_rest)
	focus_entered.connect(_hover)
	focus_exited.connect(_rest)
	button_down.connect(_press)
	button_up.connect(_rest)
	visibility_changed.connect(reset)

func _center_pivot() -> void:
	pivot_offset = size * 0.5

func reset() -> void:
	if motion:
		motion.kill()
	scale = Vector2.ONE
	modulate = Color.WHITE

func _hover() -> void:
	if not disabled and is_visible_in_tree():
		highlighted.emit()
		_animate(tuning.hover_scale, tuning.hover_light, tuning.hover_seconds)

func _rest() -> void:
	if (is_hovered() or has_focus()) and not disabled:
		_animate(tuning.hover_scale, tuning.hover_light, tuning.hover_seconds)
	else:
		_animate(1.0, 1.0, tuning.hover_seconds)

func _press() -> void:
	_animate(tuning.press_scale, 1.0 / tuning.hover_light, tuning.press_seconds)

func _animate(zoom: float, brightness: float, duration: float) -> void:
	if motion:
		motion.kill()
	motion = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var target := Vector2.ONE if reduced_motion else Vector2.ONE * zoom
	motion.tween_property(self, "scale", target, duration)
	motion.tween_method(_set_brightness, modulate.r, brightness, duration)

func _set_brightness(value: float) -> void:
	modulate = Color(value, value, value, modulate.a)
