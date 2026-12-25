extends SceneTree
## Targeted R29 real UI: quick tap, held Back comparison, pointer/keyboard focus.
const Installer := preload("res://scripts/button_feedback.gd")
const Motion := preload("res://scripts/button_tactile.gd")
const Tutorial := preload("res://scripts/tutorial_progress.gd")
var feedback: Installer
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

func key(k: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = k
	event.physical_keycode = k
	event.pressed = down
	root.push_input(event, true)

func tap(k: Key) -> void:
	key(k, true)
	key(k, false)

func mouse(button: Button, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = root.get_final_transform() * button.get_global_rect().get_center()
	event.global_position = event.position
	event.pressed = down
	root.push_input(event, false)

func click(button: Button) -> void:
	mouse(button, true)
	mouse(button, false)

func wait_page() -> void:
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5).timeout

func wait_shop() -> void:
	await create_timer(.55).timeout

func capture(name: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name+".png")) == OK, "Screenshot "+name)

func peak(effect: Motion) -> bool:
	return is_equal_approx(effect.visual.scale.x, .94) and is_equal_approx(effect.visual.position.y, 1.5)

func quick(button: Button, label: String, stays_visible := true) -> void:
	var effect := feedback.component(button)
	var rect := button.get_global_rect()
	var before: int = game.sfx.ui_activations
	mouse(button, true)
	mouse(button, false)
	check(game.sfx.ui_activations == before+1, "One accepted cue "+label)
	check(not effect.focus_ring.visible, "No persistent mouse ring "+label)
	check(button.get_global_rect() == rect, "Hit area unchanged "+label)
	if stays_visible:
		check(peak(effect), "Quick tap reaches full same mechanical peak "+label+str(effect.visual.scale)+str(effect.visual.position))

func hold(button: Button, label: String) -> void:
	var effect := feedback.component(button)
	var original := button.get_global_rect()
	mouse(button, true)
	for frame in range(40):
		if effect.visual.scale.x < .941 and effect.visual.position.y > 1.49:
			break
		await process_frame
	check(effect.visual.scale.x < .941 and effect.visual.position.y > 1.49, "Held exact Back motion "+label)
	check(button.get_global_rect() == original, "Original hitbox "+label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
	feedback = root.get_node_or_null("ButtonFeedback") as Installer
	check(feedback != null, "Global reusable installer")
	if feedback == null:
		quit(1)
		return
	root.child_entered_tree.connect(_prepare)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	menu = game.title_menu
	game.sfx.set_levels(0, .5)
	game.sfx.set_muted(false)
	feedback.set_reduced_motion(false)
	await create_timer(menu.tuning.intro_seconds+.3).timeout
	var start: Button = menu.start
	start.grab_focus()
	await process_frame
	check(not feedback.component(start).focus_ring.visible, "Programmatic/mouse default focus not outlined")
	tap(KEY_TAB)
	await process_frame
	var focused := root.gui_get_focus_owner() as Button
	check(feedback.keyboard_focus and focused != null and feedback.component(focused).focus_ring.visible, "Tab keeps accessible copper keyboard focus")
	await capture("keyboard-copper")
	quick(start, "Title Start")
	await capture("title-click-no-white")
	await wait_page()
	quick(menu.slot_buttons[0], "Voyage card")
	await wait_page()
	check(game.dialogue.visible, "Story gate unchanged")
	var d = game.dialogue
	d._voice_muted = true
	d.set_process(false)
	for i in range(800):
		if d.can_advance():
			break
		d._process(.05)
		if i%50==0:
			await process_frame
	d.set_process(true)
	check(d.can_advance(), "Continue waits for speech")
	var dialogue_box: StyleBox=d.continue_button.get_theme_stylebox("normal")
	check(feedback.component(d.continue_button).visual.get_theme_stylebox("normal")==dialogue_box, "Dialogue's own style retained")
	await hold(d.continue_button, "Continue")
	mouse(d.continue_button,false)
	check(d.current_page==1, "Dialogue accepts one page")
	tap(KEY_ALT)
	check(game.debug_menu.visible and paused, "Debug modal open")
	quick(game.debug_menu.coins_button, "Debug coins")
	await create_timer(.25).timeout
	quick(game.debug_menu.skip_button, "Debug skip", false)
	check(game.tutorial_stage()==Tutorial.Stage.COMPLETE and not paused, "Skip preserved")
	var shop = game.shop_ui
	quick(shop.open_button,"Shop open HUD",false)
	await create_timer(.3).timeout
	var category: Button=shop.chooser_buttons[0]
	await capture("chooser-before")
	quick(category,"Equipment card")
	await capture("chooser-after-click")
	await wait_shop()
	check(shop.back_button.visible,"Back visible")
	var back: Button=shop.back_button
	var buy: Button=shop.row_buttons[0]
	check(feedback.component(back).tuning==feedback.component(buy).tuning and feedback.component(back).tuning==feedback.component(start).tuning, "Every control uses one exact approved profile")
	await hold(buy,"Buy row")
	var before:int=game.sfx.ui_activations
	mouse(buy,false)
	check(game.sfx.ui_activations==before+1,"Accepted purchase cue once")
	await create_timer(.25).timeout
	await hold(back,"Back")
	await capture("back-held")
	mouse(back,false)
	await wait_shop()
	check(shop.category==shop.Category.CHOOSER,"Back action still correct")
	check(not feedback.component(category).focus_ring.visible,"Category focus not persistently outlined")
	await capture("chooser-return-no-white")
	quick(shop.close_button,"Shop close",false)
	var inventory=game.inventory_ui
	quick(inventory.open_button,"Inventory open HUD",false)
	await create_timer(.25).timeout
	var sold: Button=inventory.row_buttons[0]
	var effects:int=game.sfx.ui_activations
	click(sold)
	check(sold.disabled and game.sfx.ui_activations==effects and feedback.component(sold).visual.scale==Vector2.ONE, "Disabled control silent and stationary")
	quick(inventory.close_button,"Inventory close",false)
	tap(KEY_ESCAPE)
	await wait_page()
	quick(menu.pause_panel.get_node("Відновити"),"Pause resume")
	await wait_page()
	check(not feedback.keyboard_focus,"Mouse modality retained")
	print("R29_BUTTONS ",checks-failures,"/",checks,"; failures=",failures)
	quit(0 if failures==0 else 1)
