
extends SceneTree
## Focused R34 native GUI entry-path test, with isolated user settings.
var checks := 0
var fails := 0
var game
var menu
var feedback
var directory := "user://quiet-buttons-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(label)

func _prepare(node: Node) -> void:
	if node.get_script() != null and node.get_script().resource_path == "res://scripts/harbor.gd":
		node.save_path = ""
		node.slot_directory_override = directory

func pointer(p: Vector2, mask: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = p
	event.global_position = p
	event.button_mask = mask
	root.push_input(event, false)

func mouse(p: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = p
	event.global_position = p
	event.pressed = down
	root.push_input(event, false)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)

func point(control: Control, fraction: float = .5) -> Vector2:
	var rect := control.get_global_rect()
	return root.get_final_transform() * (rect.position + rect.size * Vector2(fraction, .5))

func click(control: Control, fraction: float = .5) -> void:
	var p := point(control, fraction)
	pointer(p)
	mouse(p, true)
	mouse(p, false)

func count() -> Vector2i:
	return Vector2i(game.sfx.ui_activations, game.sfx.ui_playbacks)

func quiet(before: Vector2i, label: String) -> void:
	check(count() == before, label + ": zero accepted click and playback increment")

func test_slider(slider: HSlider, label: String) -> void:
	var before := count()
	var initial := slider.value
	click(slider, .2 if initial > 50 else .8)
	await process_frame
	check(not is_equal_approx(initial, slider.value), label + ": real track click moves value")
	quiet(before,label + " track click")
	slider.grab_focus()
	initial = slider.value
	key(KEY_RIGHT,true)
	key(KEY_RIGHT,false)
	await process_frame
	check(not is_equal_approx(initial, slider.value), label + ": real keyboard value change")
	quiet(before,label + " keyboard adjustment")
	var start := point(slider, .3)
	var dest := point(slider, .65)
	pointer(start)
	mouse(start, true)
	await process_frame
	initial = slider.value
	pointer(dest, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	mouse(dest, false)
	await process_frame
	check(not is_equal_approx(initial, slider.value), label + ": real drag moves value")
	quiet(before,label + " drag and release")

func accepted(control: Button, label: String) -> void:
	var before := count()
	click(control)
	check(count() == before + Vector2i(1, 1), label + ": exactly one shared click immediately")
	check(game.sfx.last_ui_playback_usec >= game.sfx.last_ui_activation_usec, label + ": playback starts in acceptance")
	check(game.sfx.last_ui_playback_usec-game.sfx.last_ui_activation_usec < 10000, label + ": cue dispatch within 10ms")
	await create_timer(.3).timeout

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	menu = game.title_menu
	await create_timer(menu.tuning.intro_seconds + .3).timeout
	game.sfx.set_muted(false)
	feedback = root.get_node("ButtonFeedback")
	var voice: AudioStreamPlayer = game.sfx.voices.shop_click
	check(voice.bus == "UI", "UI bus remains separate")
	check(voice.stream.resource_path.ends_with("panel_close.ogg"), "same approved click sample")
	check(is_equal_approx(game.sfx.base_volume.shop_click, db_to_linear(-21.0)), "shared click base -21 dB")
	check(is_equal_approx(voice.pitch_scale, 1.08), "click pitch unchanged")
	var settings: Button
	for child in menu.home.find_children("*","Button",true,false):
		if child.text == "Settings": settings = child
	check(settings != null, "actual title Settings button found")
	if settings == null:
		quit(1)
		return
	await accepted(settings,"Open Settings")
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5+.25).timeout
	var prefs = menu.preferences
	check(prefs.is_visible_in_tree(), "actual Settings open")
	await test_slider(prefs.music,"Music")
	await test_slider(prefs.effects,"Effects")
	check(is_equal_approx(game.sfx.music_level,prefs.music.value/100.0), "music control still applies level")
	check(is_equal_approx(game.sfx.effects_level,prefs.effects.value/100.0), "effects control still applies level")
	check(is_equal_approx(voice.volume_linear,db_to_linear(-21.0)*game.sfx.effects_level),"quiet gain still follows effects level")
	await accepted(prefs.motion, "Reduced motion button")
	print("R34 quieter UI and silent sliders %d/%d checks; %d failed" % [checks-fails,checks,fails])
	quit(0 if fails == 0 else 1)

