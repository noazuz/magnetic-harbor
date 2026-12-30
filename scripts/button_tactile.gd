extends Node
## Shared visual-only button feedback; the native control never moves.
const MotionTuning := preload("res://scripts/button_motion_tuning.gd")
const VISUAL_META := &"button_feedback_visual"

var target: Button
var tuning: MotionTuning
var visual: Button
var focus_ring: Panel
var motion: Tween
var reduced_motion := false
var keyboard_focus := false
var _press_active := false
var _quick_peak := false
var _draw_factor := 1.0
var _draw_shift := 0.0
var _parts: Array[Dictionary] = []
var _state := -1
var _text := ""
var _icon: Texture2D
var _focused := false
var _settling := false
var _activation_locked := false
var _dialogue_control:=false

func bind(button: Button, profile: MotionTuning, reduced: bool) -> void:
	target = button
	tuning = profile
	reduced_motion = reduced
	visual = Button.new()
	visual.name = "ButtonVisual"
	visual.set_meta(VISUAL_META, true)
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.focus_mode = Control.FOCUS_NONE
	visual.theme_type_variation = target.theme_type_variation
	visual.texture_filter = target.texture_filter
	target.add_child(visual)
	target.move_child(visual, 0)
	visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visual.pivot_offset = target.size * 0.5
	focus_ring = Panel.new()
	focus_ring.name = "FocusRing"
	focus_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_ring.focus_mode = Control.FOCUS_NONE
	visual.add_child(focus_ring)
	focus_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	focus_ring.hide()
	# Parent opacity still animates normally; hide only the native drawing.
	target.self_modulate.a = 0.0
	target.button_down.connect(depress)
	target.button_up.connect(release)
	target.resized.connect(_resized)
	target.visibility_changed.connect(_visibility)
	target.theme_changed.connect(_refresh_theme)
	_refresh_theme()
	_visibility()

func _process(_delta: float) -> void:
	sync_visual()

func _refresh_theme() -> void:
	if not is_instance_valid(target) or visual == null:
		return
	visual.theme_type_variation = target.theme_type_variation
	visual.texture_filter = target.texture_filter
	for property in ["alignment", "icon_alignment", "vertical_icon_alignment", "expand_icon", "clip_text", "flat", "text_direction", "language", "text_overrun_behavior", "autowrap_mode"]:
		visual.set(property, target.get(property))
	for key in ["icon_max_width", "h_separation", "outline_size"]:
		visual.add_theme_constant_override(key, target.get_theme_constant(key))
	visual.add_theme_font_size_override("font_size", target.get_theme_font_size("font_size"))
	visual.add_theme_font_override("font", target.get_theme_font("font"))
	visual.add_theme_color_override("font_outline_color", target.get_theme_color("font_outline_color"))
	# Native dialogue retains its original effective focus ring; other
	# controls use the dimensional brass focus outline from the new skin.
	var ancestor:Node=target
	var dialogue_control:=false
	while ancestor!=null:
		if ancestor.get_script()!=null and ancestor.get_script().resource_path=="res://scripts/harbor_dialogue.gd":
			dialogue_control=true
			break
		ancestor=ancestor.get_parent()
	_dialogue_control=dialogue_control
	focus_ring.add_theme_stylebox_override("panel", preload("res://scenes/ui/copper/button_focus.tres") if dialogue_control else preload("res://scenes/ui/brass_r102/button_focus.tres"))
	# Only the four sculpted shop categories use their own silhouette
	# navigation halo; other controls (especially dialogue) are untouched.
	if (target.has_meta("r105_sculpted_category") or target.has_meta("r110_sculpted_hud") or target.has_meta("r114_single_surface")) and target.has_theme_stylebox_override("focus"):
		focus_ring.add_theme_stylebox_override("panel",target.get_theme_stylebox("focus"))
	sync_visual(true)

func sync_visual(force := false) -> void:
	if not is_instance_valid(target) or visual == null:
		return
	var state: int = target.get_draw_mode()
	if _quick_peak and not target.disabled:
		state = BaseButton.DRAW_PRESSED
	var focused := target.has_focus() and keyboard_focus
	if not force and _state == state and _text == target.text and _icon == target.icon and _focused == focused:
		return
	_state = state
	_text = target.text
	_icon = target.icon
	_focused = focused
	visual.text = target.text
	visual.icon = target.icon
	if not _dialogue_control and target.clip_text:
		var font:=target.get_theme_font("font")
		var fs:=target.get_theme_font_size("font_size")
		var room:=maxf(2.0,target.size.x-7.0)
		if target.icon!=null:room=maxf(2.0,room-float(target.get_theme_constant("icon_max_width"))-3.0)
		while fs>7 and (font.get_string_size(target.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>room or font.get_height(fs)>target.size.y-2.0):fs-=1
		visual.add_theme_font_size_override("font_size",fs)
	visual.disabled = target.disabled
	var style: StringName = &"normal"
	var font_key: StringName = &"font_color"
	var icon_key: StringName = &"icon_normal_color"
	match state:
		BaseButton.DRAW_PRESSED:
			style = &"pressed"
			font_key = &"font_pressed_color"
			icon_key = &"icon_pressed_color"
		BaseButton.DRAW_HOVER:
			style = &"hover"
			font_key = &"font_hover_color"
			icon_key = &"icon_hover_color"
		BaseButton.DRAW_HOVER_PRESSED:
			style = &"hover_pressed"
			font_key = &"font_pressed_color"
			icon_key = &"icon_hover_pressed_color"
		BaseButton.DRAW_DISABLED:
			style = &"disabled"
			font_key = &"font_disabled_color"
			icon_key = &"icon_disabled_color"
	if focused and state == BaseButton.DRAW_NORMAL and target.has_theme_color("font_focus_color"):
		font_key = &"font_focus_color"
		icon_key = &"icon_focus_color"
	if state == BaseButton.DRAW_HOVER_PRESSED and target.has_theme_stylebox_override("pressed") and not target.has_theme_stylebox_override("hover_pressed"):
		style = &"pressed"
	if not target.has_theme_stylebox(style):
		style = &"pressed" if state == BaseButton.DRAW_HOVER_PRESSED else &"normal"
	visual.add_theme_stylebox_override("normal", target.get_theme_stylebox(style))
	visual.add_theme_stylebox_override("disabled", target.get_theme_stylebox("disabled"))
	visual.add_theme_color_override("font_color", target.get_theme_color(font_key))
	visual.add_theme_color_override("font_disabled_color", target.get_theme_color("font_disabled_color"))
	# Use focused/hover icon color only if authored; ordinary icons remain exact.
	visual.add_theme_color_override("icon_normal_color", target.get_theme_color(icon_key) if target.has_theme_color(icon_key) else Color.WHITE)
	visual.add_theme_color_override("icon_disabled_color", target.get_theme_color("icon_disabled_color"))
	focus_ring.visible = focused and not target.disabled
	if target.disabled and not _settling and _draw_factor < 1.0:
		settle_now()

func _visibility() -> void:
	if not is_instance_valid(target):
		return
	var shown := target.is_visible_in_tree()
	set_process(shown)
	if shown:
		sync_visual(true)
	else:
		settle_now()

func _resized() -> void:
	if is_instance_valid(visual):
		settle_now()
		visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		visual.pivot_offset = target.size * 0.5

func set_reduced_motion(value: bool) -> void:
	reduced_motion = value
	if value:
		settle_now()

func set_keyboard_focus(value: bool) -> void:
	if keyboard_focus == value:
		return
	keyboard_focus = value
	if is_instance_valid(target) and target.is_visible_in_tree():
		sync_visual(true)
	else:
		focus_ring.hide()

func _capture_parts() -> void:
	if not _parts.is_empty():
		return
	# Some native slot buttons have separately authored Labels and icons.
	# Keep their paths and source layout, move only non-interactive decoration.
	for child in target.get_children():
		if child == visual or child == self or child is BaseButton:
			continue
		if child is Control and child.mouse_filter == Control.MOUSE_FILTER_IGNORE and child.focus_mode == Control.FOCUS_NONE:
			_parts.append({"node": child, "position": child.position, "scale": child.scale, "pivot": child.pivot_offset})
		elif child is Node2D:
			_parts.append({"node": child, "position": child.position, "scale": child.scale, "pivot": Vector2.ZERO})

func _restore_parts() -> void:
	for part in _parts:
		var child = part.node
		if is_instance_valid(child):
			child.position = part.position
			child.scale = part.scale
	_parts.clear()

func _pose(factor: float, shift: float) -> void:
	_draw_factor = factor
	_draw_shift = shift
	if target.has_meta("r114_single_surface"):
		factor=lerpf(1.0,factor,.22)
		shift*=.22
	visual.scale = Vector2.ONE * factor
	visual.position = Vector2(0, shift)
	var center := target.size * 0.5
	for part in _parts:
		var child = part.node
		if is_instance_valid(child):
			var origin: Vector2 = part.position
			var pivot: Vector2 = part.pivot
			child.scale = Vector2(part.scale) * factor
			child.position = origin + (origin + pivot - center) * (factor - 1.0) + Vector2(0, shift)

func _set_factor(value: float) -> void:
	_pose(value, _draw_shift)

func _set_shift(value: float) -> void:
	_pose(_draw_factor, value)

func _cancel_motion() -> void:
	if motion != null and motion.is_valid():
		motion.kill()

func depress() -> void:
	if _activation_locked: return
	if not is_instance_valid(target) or target.disabled or not target.is_visible_in_tree():
		return
	_cancel_motion()
	_settling = false
	_quick_peak = false
	_press_active = true
	sync_visual(true)
	if reduced_motion:
		return
	_capture_parts()
	# R26: immediate physical response, then the short eased depression.
	_pose(lerpf(_draw_factor, tuning.масштаб_натискання, tuning.частка_миттєвої_реакції),
		lerpf(_draw_shift, tuning.зсув_натискання, tuning.частка_миттєвої_реакції))
	motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_method(_set_factor, _draw_factor, tuning.масштаб_натискання, tuning.час_натискання)
	motion.tween_method(_set_shift, _draw_shift, tuning.зсув_натискання, tuning.час_натискання)

func _end_quick_peak() -> void:
	_quick_peak = false
	sync_visual(true)

func release() -> void:
	if not is_instance_valid(target) or visual == null or not _press_active:
		return
	_press_active = false
	_cancel_motion()
	_settling = true
	if reduced_motion or not target.is_visible_in_tree():
		settle_now()
		return
	_capture_parts()
	# A fast tap must still reach exactly the held R26 Back pose. Previously
	# release cancelled depression at .979, making short clicks look weaker.
	var quick := _draw_factor > tuning.масштаб_натискання + 0.001 or _draw_shift < tuning.зсув_натискання - 0.01
	var hold_time := minf(tuning.час_піку_швидкого_натиску, tuning.час_відпускання * 0.5) if quick else 0.0
	if quick:
		_pose(tuning.масштаб_натискання, tuning.зсув_натискання)
		_quick_peak = true
	sync_visual(true)
	# Keep the full original .17s release budget: the peak hold borrows time
	# from recoil, rather than changing the action or introducing a long delay.
	var remaining := tuning.час_відпускання - hold_time
	var recoil := remaining * tuning.частка_відскоку
	var rest := remaining - recoil
	motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if quick and hold_time > 0.0:
		motion.tween_interval(hold_time)
		motion.chain().tween_callback(_end_quick_peak)
		motion.chain().tween_method(_set_factor, _draw_factor, tuning.масштаб_відскоку, recoil)
		motion.parallel().tween_method(_set_shift, _draw_shift, tuning.зсув_відскоку, recoil)
	else:
		_end_quick_peak()
		motion.tween_method(_set_factor, _draw_factor, tuning.масштаб_відскоку, recoil)
		motion.tween_method(_set_shift, _draw_shift, tuning.зсув_відскоку, recoil)
	motion.chain().tween_method(_set_factor, tuning.масштаб_відскоку, 1.0, rest).set_trans(Tween.TRANS_SINE)
	motion.parallel().tween_method(_set_shift, tuning.зсув_відскоку, 0.0, rest).set_trans(Tween.TRANS_SINE)
	motion.finished.connect(settle_now)

func settle_now() -> void:
	if visual == null:
		return
	_cancel_motion()
	_settling = false
	_press_active = false
	_quick_peak = false
	_draw_factor = 1.0
	_draw_shift = 0.0
	visual.scale = Vector2.ONE
	visual.position = Vector2.ZERO
	_restore_parts()

## Native release usually already began the recoil. Direct accepted
## keyboard activation uses the exact same native visual pose if needed.
func ensure_activation_release() -> void:
	if not _settling:
		if not _press_active: depress()
		release()
	_activation_locked=true

func activation_running() -> bool:
	return _settling and motion!=null and motion.is_valid() and motion.is_running()

func end_activation() -> void:
	_activation_locked=false
	if activation_running(): settle_now()
