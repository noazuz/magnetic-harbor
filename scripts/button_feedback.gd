extends Node
## Install one tactile presentation for any native authored or dynamic Button.
## Sound remains action-confirmed: rejected commands must never play a click.
const Tactile := preload("res://scripts/button_tactile.gd")
const MotionTuning := preload("res://scripts/button_motion_tuning.gd")
const COMPONENT_NAME := &"ButtonMotion"
const GROUP_NAME := &"tactile_buttons"
@export var профіль_кнопок: MotionTuning = preload("res://balance/button_motion.tres")
var reduced_motion := false
var keyboard_focus := false
var _pending_button: WeakRef
var _activation_epoch := 0
var _pending_visibility: Callable
var _pending_exit: Callable
var last_activation_usec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_node_added)

func _input(event: InputEvent) -> void:
	# The accepted operation owns its visible origin until recoil is done.
	# Do not let a second shortcut or click navigate behind that control.
	if has_pending_activation() and event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch):
		get_viewport().set_input_as_handled()
		return
	# Pointer clicks can leave native keyboard focus for accessibility, but
	# must never leave a visible focus outline. Tab/navigation opts in.
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		set_keyboard_focus(false)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key == KEY_TAB and not event.alt_pressed and not event.ctrl_pressed:
			set_keyboard_focus(true)
		elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and get_viewport().gui_get_focus_owner() is Button:
			set_keyboard_focus(true)
		elif key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
			var previous := get_viewport().gui_get_focus_owner()
			if previous != null:
				_focus_after_navigation.call_deferred(weakref(previous))

func _focus_after_navigation(previous: WeakRef) -> void:
	var current := get_viewport().gui_get_focus_owner()
	if current is Button and current != previous.get_ref():
		set_keyboard_focus(true)

func set_keyboard_focus(value: bool) -> void:
	if keyboard_focus == value:
		return
	keyboard_focus = value
	for effect in get_tree().get_nodes_in_group(GROUP_NAME):
		effect.set_keyboard_focus(value)


func _node_added(node: Node) -> void:
	if node is Control:
		_clear_tooltip_ref.call_deferred(weakref(node))
	if node is Button and not node.has_meta(Tactile.VISUAL_META):
		# The scene's _ready and all authored theme setup run before mirroring.
		_attach_ref.call_deferred(weakref(node))

func _attach_ref(reference: WeakRef) -> void:
	var button := reference.get_ref() as Button
	if button != null:
		attach_button(button)

func attach_button(button: Button, profile: MotionTuning = null) -> Tactile:
	if not is_instance_valid(button) or not button.is_inside_tree() or button.has_meta(Tactile.VISUAL_META):
		return null
	var existing := component(button)
	if existing != null:
		return existing
	var feedback := Tactile.new()
	feedback.name = COMPONENT_NAME
	button.add_child(feedback)
	feedback.add_to_group(GROUP_NAME)
	feedback.bind(button, profile if profile != null else профіль_кнопок, reduced_motion)
	feedback.set_keyboard_focus(keyboard_focus)
	return feedback

func component(button: Button) -> Tactile:
	if not is_instance_valid(button):
		return null
	return button.get_node_or_null(NodePath(COMPONENT_NAME)) as Tactile

func reset_button(button: Button) -> void:
	var feedback := component(button)
	if feedback != null:
		feedback.settle_now()

func set_reduced_motion(value: bool) -> void:
	reduced_motion = value
	for feedback in get_tree().get_nodes_in_group(GROUP_NAME):
		feedback.set_reduced_motion(value)

## Call only after the action is actually accepted. Existing domain events
## (purchase, sale, save, panel open, etc.) already map to the same voice.
func accepted(sound: Node, cue_id: String = "shop_click") -> void:
	if is_instance_valid(sound) and sound.has_method("cue"):
		sound.cue(cue_id)

## Hover labels are deliberately absent throughout the game.
func _clear_tooltip_ref(reference: WeakRef) -> void:
	var control:=reference.get_ref() as Control
	if is_instance_valid(control): control.tooltip_text=""

func _release_pending(epoch: int) -> void:
	if epoch != _activation_epoch or _pending_button==null: return
	var button := _pending_button.get_ref() as Button
	_pending_button=null
	_activation_epoch+=1
	if not is_instance_valid(button): return
	if button.visibility_changed.is_connected(_pending_visibility):
		button.visibility_changed.disconnect(_pending_visibility)
	if button.tree_exiting.is_connected(_pending_exit):
		button.tree_exiting.disconnect(_pending_exit)
	var feedback:=component(button)
	if is_instance_valid(feedback):
		feedback.end_activation()

func _pending_visibility_changed(epoch: int) -> void:
	if epoch != _activation_epoch or _pending_button==null: return
	var button := _pending_button.get_ref() as Button
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		_release_pending(epoch)

func has_pending_activation() -> bool:
	if _pending_button==null: return false
	_pending_visibility_changed(_activation_epoch)
	return _pending_button!=null

## Reserve an accepted visible source after the caller has checked its
## domain guards. Programmatic/hotkey actions have no visible origin.
func begin_activation(button: Button=null) -> bool:
	if button==null: return not has_pending_activation()
	if has_pending_activation() or not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		return false
	_pending_button=weakref(button)
	_activation_epoch+=1
	_pending_visibility=_pending_visibility_changed.bind(_activation_epoch)
	_pending_exit=_release_pending.bind(_activation_epoch)
	button.visibility_changed.connect(_pending_visibility)
	button.tree_exiting.connect(_pending_exit)
	last_activation_usec=Time.get_ticks_usec()
	var feedback:=attach_button(button)
	if feedback!=null: feedback.ensure_activation_release()
	return true

## The actual existing Back tween owns timing; no duplicate easing or
## arbitrary delay. Keep the source visible until it has settled.
func finish_activation(button: Button=null) -> bool:
	if button==null: return true
	if not has_pending_activation() or _pending_button.get_ref()!=button: return false
	var epoch:=_activation_epoch
	var feedback:=component(button)
	var deadline:=Time.get_ticks_msec()+1000
	while epoch==_activation_epoch and is_instance_valid(button) and button.is_visible_in_tree() and is_instance_valid(feedback) and feedback.activation_running() and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	# The old source may have vanished and a new action may already own
	# the lock, even if the same button is visible again after reopening.
	if epoch!=_activation_epoch: return false
	var valid:=is_instance_valid(button) and button.is_visible_in_tree()
	_release_pending(epoch)
	return valid
