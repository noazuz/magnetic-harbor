extends Control
## Модальне відкриття скрині. Рішення про збереження та паузу приймає Harbor.
signal reveal_completed
signal reveal_cue(id: String)

enum RevealState { CLOSED, DRAGGING, OPENING, RISING, FLYING, DONE, WAITING }

const BODY_SIZE := Vector2(96, 72)
const CAVITY := Vector2(49, 37)
const BOTTLE_ANCHOR := Vector2(16, 46)
## One rigid lid turning around its back rim (tools/chest_lid_art.py).
const LID_FRAMES := 36
## The lid rests a little short of its last frame, leaving room for the swing.
const LID_REST := 0.93
const DRAG_OPEN_LIMIT := 0.42

@export_group("Відкриття скрині")
@export_range(20.0, 100.0, 1.0, "suffix:px") var поріг_руху: float = 46.0
@export_range(0.10, 1.0, 0.01, "suffix:с") var відкрити_за: float = 0.62
@export_range(0.10, 1.0, 0.01, "suffix:с") var повернути_за: float = 0.24
@export_group("Поява мапи")
@export_range(0.2, 2.0, 0.02, "suffix:с") var підйом_за: float = 0.82
@export_range(0.2, 2.0, 0.02, "suffix:с") var пауза_знахідки: float = 0.72
@export_range(0.25, 2.0, 0.02, "suffix:с") var політ_за: float = 0.90
@export_range(0.12, 0.7, 0.01, "suffix:с") var поява_за: float = 0.28

@export_range(0.12, 0.7, 0.01, "suffix:с") var поява_кнопки_за: float = 0.28

@onready var continue_button: Button = $Panel/Continue
@onready var shade: ColorRect = $Dimmer
@onready var panel: Panel = $Panel
@onready var stage: Panel = $Panel/Scene
@onready var body: TextureRect = $Panel/Scene/Body
@onready var lid: Control = $Panel/Scene/Lid
@onready var lid_art: Node2D = $Panel/Scene/Lid/Artwork
@onready var lid_face: Sprite2D = $Panel/Scene/Lid/Artwork/Face
@onready var glow: TextureRect = $Panel/Scene/Glow
@onready var motes: CPUParticles2D = $Panel/Scene/Motes
@onready var bottle_clip: Control = $Panel/Scene/BottleClip
@onready var bottle: TextureRect = $Panel/Scene/BottleClip/Bottle
@onready var hint: Label = $Panel/Hint
@onready var title: Label = $Panel/Header

var state: RevealState = RevealState.CLOSED
var progress := 0.0
var _drag_start := Vector2.ZERO
var _drag_distance := 0.0
var _target := Vector2.ZERO
var _flight_from := Vector2.ZERO
var _motion: Tween
var _entrance: Tween
var _completed := false
var _bottle_rect := Rect2()
var _canvas_lid_rect := Rect2(9, 2, 80, 42)
var _continue_home := Vector2.ZERO
var _hint_full_width := 0.0
var _continue_ready := false
var _advance_pending := false
var _reveal_serial := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	lid_art.scale = lid.size / BODY_SIZE
	_bottle_rect = Rect2(bottle.position, bottle.size)
	panel.pivot_offset = panel.size * 0.5
	bottle.pivot_offset = bottle.size * 0.5
	_continue_home = continue_button.position
	_hint_full_width = hint.size.x
	continue_button.pressed.connect(_continue_pressed)
	reset_reveal()

## target_global is the destination center in viewport / canvas coordinates.
func open_reveal(target_global: Vector2) -> void:
	reset_reveal()
	_target = target_global
	show()
	set_process_input(true)
	shade.modulate.a = 0.0
	panel.modulate.a = 0.0
	panel.scale = Vector2.ONE * .8 * 0.96
	_entrance = create_tween().set_parallel(true)
	_entrance.tween_property(shade, "modulate:a", 1.0, поява_за)
	_entrance.tween_property(panel, "modulate:a", 1.0, поява_за)
	_entrance.tween_property(panel, "scale", Vector2.ONE*.8, поява_за).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Safe to call on a slot reset. Cancels without advancing the quest.
func reset_reveal() -> void:
	_reveal_serial += 1
	_advance_pending = false
	_hide_continue()
	hint.size.x = _hint_full_width
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if is_instance_valid(_motion):
		_motion.kill()
	if is_instance_valid(_entrance):
		_entrance.kill()
	if bottle.get_parent() != bottle_clip:
		bottle.reparent(bottle_clip, false)
	glow.modulate.a = 0.0
	motes.emitting = false
	bottle.position = _bottle_rect.position
	bottle.size = _bottle_rect.size
	bottle.scale = Vector2.ONE
	bottle.rotation = 0.0
	bottle.hide()
	shade.modulate.a = 1.0
	panel.modulate.a = 1.0
	panel.scale = Vector2.ONE*.8
	panel.show()
	_set_lid(0.0)
	state = RevealState.CLOSED
	_completed = false
	_drag_distance = 0.0
	title.text = "Sunken treasure"
	hint.text = "Grab the lid and drag upward"
	set_process_input(false)
	hide()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Only the ready, visible Continue can receive ordinary native mouse events.
	# The Harbor controller separately rejects all world input while this modal is open.
	if state == RevealState.WAITING and _continue_ready and not _advance_pending:
		if event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			return
		if event is InputEventKey and event.pressed and not event.echo:
			var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed:
				get_viewport().set_input_as_handled()
				_continue_pressed()
				return
	# Mandatory reveal is a modal. No cast, shop, shortcut or Esc reaches gameplay.
	get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and state == RevealState.CLOSED and _lid_hit(event.position):
			if is_instance_valid(_motion):
				_motion.kill()
			state = RevealState.DRAGGING
			_drag_distance = progress * поріг_руху / DRAG_OPEN_LIMIT
			_drag_start = _local_point(event.position) + Vector2(0.0, _drag_distance)
		elif not event.pressed and state == RevealState.DRAGGING:
			_update_drag(event.position)
			if _drag_distance >= поріг_руху:
				_commit_open()
			else:
				state = RevealState.CLOSED
				_motion = create_tween()
				_motion.tween_method(_set_lid, progress, 0.0, повернути_за).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	elif event is InputEventMouseMotion and state == RevealState.DRAGGING:
		_update_drag(event.position)
		# Past the balance point the lid carries itself over; no release needed.
		if _drag_distance >= поріг_руху:
			_commit_open()

func _local_point(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * point

func _lid_hit(point: Vector2) -> bool:
	var local := lid.get_global_transform_with_canvas().affine_inverse() * point
	var pixel := Vector2(local.x / lid.size.x, local.y / lid.size.y) * BODY_SIZE
	return _canvas_lid_rect.has_point(pixel)

func _update_drag(point: Vector2) -> void:
	_drag_distance = maxf(0.0, _drag_start.y - _local_point(point).y)
	_set_lid(clampf(_drag_distance / поріг_руху, 0.0, 1.0) * DRAG_OPEN_LIMIT)

func _set_lid(amount: float) -> void:
	progress = clampf(amount, 0.0, 1.0)
	lid_face.frame = roundi(progress * (LID_FRAMES - 1))
	# Light escapes as soon as the rim clears the front wall.
	glow.modulate.a = smoothstep(0.12, LID_REST, progress)

func _commit_open() -> void:
	state = RevealState.OPENING
	hint.text = "..."
	reveal_cue.emit("reel")
	motes.restart()
	_motion = create_tween()
	# One accelerating swing from wherever the hand left it, then a short settle.
	_motion.tween_method(_set_lid, progress, 1.0, відкрити_за).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_method(_set_lid, 1.0, LID_REST - 0.03, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_set_lid, LID_REST - 0.03, LID_REST, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_callback(_rise_bottle)

func _rise_bottle() -> void:
	state = RevealState.RISING
	title.text = "A message in a bottle"
	hint.text = "A rolled chart is sealed inside."
	bottle.show()
	var native_scale := body.size / BODY_SIZE
	var bottle_scale := bottle.size / Vector2(32, 48)
	var cavity := body.position + CAVITY * native_scale
	# Starts wholly below the rim: the clip and front wall reveal it, no fading.
	var initial := Vector2(cavity.x - BOTTLE_ANCHOR.x * bottle_scale.x, bottle_clip.size.y)
	var lifted := cavity - Vector2(0.0, 23.0) - BOTTLE_ANCHOR * bottle_scale
	bottle.position = initial
	bottle.rotation = -0.08
	reveal_cue.emit("pickup")
	_motion = create_tween()
	_motion.set_parallel(true)
	_motion.tween_property(bottle, "position", lifted, підйом_за).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(bottle, "rotation", 0.04, підйом_за).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion.chain().tween_interval(пауза_знахідки)
	_motion.chain().tween_callback(_offer_continue)

func _offer_continue() -> void:
	state = RevealState.WAITING
	_continue_ready = false
	hint.size.x = 252.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	continue_button.position = _continue_home + Vector2(0, 5.0)
	continue_button.modulate.a = 0.0
	continue_button.show()
	_motion = create_tween().set_parallel(true)
	_motion.tween_property(continue_button, "modulate:a", 1.0, поява_кнопки_за).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_motion.tween_property(continue_button, "position", _continue_home, поява_кнопки_за).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.chain().tween_callback(_ready_continue)

func _ready_continue() -> void:
	if not visible or state != RevealState.WAITING: return
	_continue_ready = true
	continue_button.position = _continue_home
	continue_button.modulate.a = 1.0
	continue_button.disabled = false
	continue_button.mouse_filter = Control.MOUSE_FILTER_STOP

func can_continue() -> bool:
	return visible and state == RevealState.WAITING and _continue_ready and not _advance_pending

func _continue_pressed() -> void:
	if not can_continue() or not ButtonFeedback.begin_activation(continue_button): return
	_advance_pending = true
	var accepted_serial := _reveal_serial
	reveal_cue.emit("shop_click")
	var accepted: bool = await ButtonFeedback.finish_activation(continue_button)
	if accepted_serial != _reveal_serial: return
	_advance_pending = false
	if not accepted or not can_continue(): return
	_hide_continue()
	_start_flight()

func _hide_continue() -> void:
	_continue_ready = false
	continue_button.disabled = true
	continue_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	continue_button.release_focus()
	continue_button.hide()
	continue_button.position = _continue_home
	continue_button.modulate.a = 0.0

func _start_flight() -> void:
	state = RevealState.FLYING
	var center := bottle.get_global_transform_with_canvas() * (bottle.size * 0.5)
	bottle.reparent(self, false)
	bottle.position = _local_point(center) - bottle.size * 0.5
	_flight_from = bottle.position + bottle.size * 0.5
	var final_pos := _local_point(_target)
	_motion = create_tween().set_parallel(true)
	_motion.tween_property(panel, "modulate:a", 0.0, політ_за * 0.47)
	_motion.tween_property(shade, "modulate:a", 0.0, політ_за * 0.60)
	_motion.tween_method(_fly.bind(final_pos), 0.0, 1.0, політ_за).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.chain().tween_callback(_finish_reveal)

func _fly(amount: float, final_pos: Vector2) -> void:
	var p := _flight_from.lerp(final_pos, amount) + Vector2(signf(final_pos.x-_flight_from.x)*20.0, -42.0) * sin(PI * amount)
	bottle.position = p - bottle.size * 0.5
	bottle.scale = Vector2.ONE * lerpf(1.0, 0.28, amount)
	bottle.rotation = sin(PI * amount) * -0.24

func _finish_reveal() -> void:
	if _completed:
		return
	_completed = true
	state = RevealState.DONE
	reveal_cue.emit("deposit")
	hide()
	set_process_input(false)
	reveal_completed.emit()
