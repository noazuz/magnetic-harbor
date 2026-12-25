extends SceneTree
## Real title/slot/dialogue/debug/inventory controls in isolated memory saves.
const Motion := preload("res://scripts/button_tactile.gd")
const Feedback := preload("res://scripts/button_feedback.gd")
var feedback: Feedback
var game
var menu
var checks := 0
var failures := 0
var output := ""

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _prepare(node: Node) -> void:
	if node.get_script() != null and node.get_script().resource_path == "res://scripts/harbor.gd":
		node.save_path = ""

func key_event(k: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = k
	event.physical_keycode = k
	event.pressed = down
	root.push_input(event, true)

func tap(k: Key) -> void:
	key_event(k, true)
	key_event(k, false)

func mouse(control: Control, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = root.get_final_transform() * control.get_global_rect().get_center()
	event.global_position = event.position
	event.pressed = down
	root.push_input(event, false)

func click(control: Control) -> void:
	mouse(control, true)
	mouse(control, false)

func wait_page() -> void:
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5).timeout

func capture(label: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png")) == OK, "Screenshot "+label)

func inspect_press(button: Button, label: String, keyboard := false) -> void:
	var effect := feedback.component(button)
	check(effect != null and effect.visual != null, "Single tactile component "+label)
	if effect == null:
		return
	var box := button.get_global_rect()
	var before: int = game.sfx.ui_activations
	var prior: Array[Dictionary] = []
	for child in button.get_children():
		if child is Control and child != effect.visual and child.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			prior.append({"node": child, "position": child.position, "scale": child.scale})
	if keyboard:
		button.grab_focus()
		key_event(KEY_ENTER, true)
	else:
		mouse(button, true)
	await create_timer(.10).timeout
	# On a heavily loaded frame, a timer may run before its bound tween.
	for frame in range(20):
		if effect.visual.scale.x < .96 and effect.visual.position.y > .9:
			break
		await process_frame
	check(effect.visual.scale.x < .96 and effect.visual.position.y > .9, "R26 physical depression "+label+str(effect.visual.scale))
	check(button.get_global_rect() == box and button.scale.is_equal_approx(Vector2.ONE), "Native hit box unchanged "+label)
	check(game.sfx.ui_activations == before, "Held input silent "+label)
	for part in prior:
		check(part.node.scale.x < part.scale.x and part.node.position != part.position, "Slot child art tracks same depression "+label)
	await capture(label+"-pressed")
	if keyboard:
		key_event(KEY_ENTER, false)
	else:
		mouse(button, false)
	check(game.sfx.ui_activations == before + 1, "Exactly one accepted sound "+label)
	await create_timer(.25).timeout
	check(effect.visual.scale.is_equal_approx(Vector2.ONE) and effect.visual.position.is_equal_approx(Vector2.ZERO), "Settles to exact position "+label)
	for part in prior:
		check(part.node.scale.is_equal_approx(part.scale) and part.node.position.is_equal_approx(part.position), "Authored child layout restored "+label)
	await capture(label+"-settled")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
	feedback = root.get_node_or_null("ButtonFeedback") as Feedback
	if feedback == null:
		push_error("Autoload is missing")
		quit(1)
		return
	root.child_entered_tree.connect(_prepare)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	menu = game.title_menu
	game.sfx.set_levels(0.0, .5)
	game.sfx.set_muted(false)
	feedback.set_reduced_motion(false)
	await create_timer(menu.tuning.intro_seconds + .3).timeout
	var total := 0
	for button in game.find_children("*", "Button", true, false):
		if button.has_meta(Motion.VISUAL_META):
			continue
		total += 1
		var effect := feedback.component(button)
		check(effect != null and effect.visual.get_parent() == button, "All native controls covered: "+str(button.get_path()))
	check(total >= 45, "Complete authored button coverage")
	await inspect_press(menu.start, "title-start", true)
	await wait_page()
	await inspect_press(menu.slot_buttons[0], "voyage-card")
	await wait_page()
	check(game.dialogue.visible, "Story appears")
	var d = game.dialogue
	d._voice_muted = true
	d.set_process(false)
	for index in range(800):
		if d.can_advance():
			break
		d._process(.05)
		if index % 50 == 0:
			await process_frame
	check(d.can_advance(), "Speech gate kept")
	d.set_process(true)
	var dialogue_style: StyleBox = d.continue_button.get_theme_stylebox("normal")
	var dialog_motion := feedback.component(d.continue_button)
	check(dialog_motion.visual.get_theme_stylebox("normal") == dialogue_style, "Dialogue preserves authored distinct style")
	await inspect_press(d.continue_button, "dialogue-continue")
	check(d.current_page == 1 and d.visible, "Actual Continue advances one page")
	tap(KEY_ALT)
	check(game.debug_menu.visible and paused, "Debug shows while tree paused")
	await inspect_press(game.debug_menu.coins_button, "debug-coins")
	check(game.ledger.coins == 100000, "Debug transaction unchanged")
	await inspect_press(game.debug_menu.skip_button, "debug-skip")
	check(not paused and not d.visible, "Skip returns to free play")
	var inventory = game.inventory_ui
	await inspect_press(inventory.open_button, "inventory-open")
	await create_timer(.25).timeout
	var disabled: Button = inventory.row_buttons[0]
	var disabled_motion := feedback.component(disabled)
	var initial: int = game.sfx.ui_activations
	mouse(disabled, true)
	await create_timer(.10).timeout
	mouse(disabled, false)
	check(disabled.disabled and disabled_motion.visual.scale == Vector2.ONE and game.sfx.ui_activations == initial, "Disabled row silent and unmoving")
	var delivered: Array[int] = [0, 0]
	game.ledger.land(delivered)
	inventory.refresh()
	await inspect_press(inventory.row_buttons[0], "inventory-sell")
	await inspect_press(inventory.close_button, "inventory-close")
	tap(KEY_ESCAPE)
	await wait_page()
	await inspect_press(menu.pause_panel.get_node("Завантажити"), "pause-load")
	await create_timer(.25).timeout
	var saves = game.save_ui
	await inspect_press(saves.slot_buttons[0]["save"], "save-button")
	if saves.confirm_open:
		await inspect_press(saves.confirm_cancel, "save-cancel")
	await inspect_press(saves.close_button, "save-close")
	await inspect_press(menu.pause_panel.get_node("Відновити"), "pause-resume")
	await wait_page()
	# A newly created button needs no per-scene script; its accepted sound is
	# explicit because a raw pressed signal can be rejected by the controller.
	var dynamic := Button.new()
	dynamic.name = "ТестМапи"
	dynamic.text = "Map"
	dynamic.position = Vector2(470, 70)
	dynamic.size = Vector2(100, 28)
	dynamic.theme = menu.theme
	game.hud.add_child(dynamic)
	dynamic.pressed.connect(func(): feedback.accepted(game.sfx))
	await process_frame
	await inspect_press(dynamic, "future-map")
	feedback.set_reduced_motion(true)
	var dynamic_motion := feedback.component(dynamic)
	initial = game.sfx.ui_activations
	mouse(dynamic, true)
	await create_timer(.10).timeout
	check(dynamic_motion.visual.scale == Vector2.ONE and game.sfx.ui_activations == initial, "Reduced motion remains accessible")
	mouse(dynamic, false)
	check(game.sfx.ui_activations == initial + 1, "Reduced motion retains one accepted sound")
	dynamic.queue_free()
	print("ALL_BUTTONS: ", checks-failures, "/", checks, " passed; ", failures, " failures; ", total, " authored buttons")
	quit(0 if failures == 0 else 1)
