extends SceneTree
const TutorialHelper := preload("res://tests/tutorial_test_helpers.gd")
const TutorialProgress := preload("res://scripts/tutorial_progress.gd")
## In-memory launch through the project's real entry point. An optional output
## directory captures the four screens with a native graphics driver.
var game
var menu
var failures := 0
var checks := 0
var settings_file := "user://menu-test-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]

func _initialize() -> void:
	call_deferred("_run")

func _prepare(node: Node) -> void:
	if not node.has_node("ШарМеню/ГоловнеМеню"):
		return
	node.save_path = ""
	node.get_node("ШарМеню/ГоловнеМеню/Налаштування").config_path = settings_file

func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func _settle() -> void:
	await create_timer(menu.tuning.page_seconds * 2.5).timeout

func _capture(screen: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(args[0].path_join(screen + ".png")) == OK, "Save " + screen)

func _click(button: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = down
		root.push_input(event, true)

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	menu = game.title_menu
	if not menu.visible or game.save_path != "":
		push_error("Title not shown at launch or test profile was not bound")
		quit(1)
		return
	await create_timer(1.0).timeout
	_check(game.slots.first_run and not game.is_processing(), "Fresh title keeps gameplay idle")
	_check(menu.start.has_focus() and menu.start.scale.x > 1.0, "Start focused and highlighted")
	_check(menu.panorama.elapsed > 0.0, "Animated scene runs on title")
	var title_music: AudioStreamPlayer = game.sfx.menu_music
	_check(title_music.playing and title_music.volume_linear > 0.0, "Menu music is audible")
	_check(title_music.stream != game.sfx.music.stream and title_music.stream.loop, "Distinct menu loop")
	_check(not game.sfx.music.playing, "Gameplay music waits for a slot")
	var playback := title_music.stream.instantiate_playback()
	playback.start(title_music.stream.get_length() - 0.03)
	playback.mix_audio(1.0, 8192)
	_check(playback.is_playing() and playback.get_loop_count() > 0, "Menu music loops across the seam")
	await _capture("title")
	_key(KEY_P)
	_check(not game.save_ui.is_open, "Dock shortcuts blocked")
	_key(KEY_DOWN)
	_check(menu.get_node("ГоловнийЕкран/Налаштування").has_focus(), "Keyboard reaches Settings")
	_key(KEY_ENTER)
	_check(game.sfx.voices.shop_click.playing, "Enter plays the button sound")
	await _settle()
	_check(menu.preferences.visible, "Settings page")
	await _capture("settings")
	_key(KEY_LEFT)
	_check(menu.preferences.music.value == 45, "Keyboard adjusts volume")
	_click(menu.preferences.fullscreen)
	_check(not menu.preferences.full, "Windowed mode")
	_key(KEY_F11)
	_check(menu.preferences.full, "F11 and Settings agree")
	menu.preferences.music.value = 0
	_check(is_zero_approx(title_music.volume_linear), "Zero music silences the loop")
	menu.preferences.music.value = 30
	menu.preferences.effects.value = 65
	_click(menu.preferences.motion)
	await _settle()
	_check(not menu.panorama.is_processing(), "Reduced motion stops panorama")
	_check(is_equal_approx(game.sfx.music_level, 0.3), "Live soundtrack level")
	_key(KEY_ESCAPE)
	await _settle()
	var config := ConfigFile.new()
	_check(config.load(settings_file) == OK and config.get_value("audio", "effects") == 65, "Preferences written")
	_click(menu.get_node("ГоловнийЕкран/Вихід"))
	await _settle()
	_check(menu.exit_prompt.visible, "Exit confirmation")
	await _capture("quit")
	_key(KEY_ESCAPE)
	await _settle()
	var saved = game.slots.new_slot(0)
	saved.tutorial_progress=TutorialProgress.completed()
	var cargo: Array[int] = [0, 1]
	saved.coins = 12345
	saved.land(cargo)
	_click(menu.start)
	await _settle()
	_check(menu.voyages.visible and menu.slot_buttons.size() == 3, "Three slots")
	_check(menu.slot_buttons[0].get_node("Статистика/Монети").text == "12.35k", "Long coin balance fits")
	_check(not menu.slot_buttons[1].get_node("Статистика").visible, "Empty slot hides totals")
	await _capture("voyages")
	cargo.assign([0])
	saved.land(cargo)
	_click(menu.slot_buttons[0])
	_check(menu.visible and not menu.leaving and not game.slot_error.is_empty(), "Changed slot needs a new choice")
	_click(menu.slot_buttons[0])
	_check(game.sfx.voices.shop_click.playing, "Voyage plays a single launch cue")
	await _settle()
	_check(not menu.visible and game.ledger.total_quantity() == 3, "Load saved voyage")
	_check(not game.dialogue.visible and game.is_processing(), "Progressed slot never repeats introduction")
	_check(game.is_processing() and game.mode == game.SURFACE_AIM, "Return to dock without casting")
	_check(title_music.volume_linear > 0.0 and game.sfx.music.volume_linear > 0.0, "Crossfade overlaps the two songs")
	await create_timer(menu.tuning.crossfade_seconds).timeout
	_check(title_music.stream_paused and game.sfx.music.playing, "Gameplay takes over")
	var position: float = game.sfx.music.get_playback_position()
	_key(KEY_ESCAPE)
	await _settle()
	_check(menu.visible and menu.start.text == "Resume", "Pause at the dock")
	_check(not menu.voyages.visible and menu.pause_panel.visible and not menu.home.visible, "Slot panel cleared on pause")
	await create_timer(menu.tuning.crossfade_seconds).timeout
	_check(game.sfx.music.playing and not game.sfx.music.stream_paused, "Pause retains harbor music")
	_click(menu.get_node("Пауза/Відновити"))
	await _settle()
	_check(not menu.visible and game.ledger.total_quantity() == 3, "Resume same game")
	_check(game.sfx.music_starts == 1 and game.sfx.music.get_playback_position() >= position, "Soundtrack resumes in place")
	for i in [1, 2]:
		change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
		await scene_changed
		game = current_scene
		menu = game.title_menu
		await _settle()
		_check(menu.preferences.reduced and menu.preferences.music.value == 30, "Settings restored")
		_click(menu.start)
		await _settle()
		_click(menu.slot_buttons[i])
		await _settle()
		_check(not menu.visible and game.slots.active_slot == i, "Start in empty slot %d" % (i + 1))
		_check(game.ledger.total_quantity() == 0 and game.mode == game.SURFACE_AIM, "Fresh voyage")
		_check(game.dialogue.visible and await TutorialHelper.complete(game.dialogue,self), "New voyage completes mandatory opening")
	DirAccess.remove_absolute(settings_file)
	_key(KEY_ESCAPE)
	await _settle()
	_click(menu.get_node("ГоловнийЕкран/Вихід"))
	await _settle()
	_click(menu.get_node("ЗапитВиходу/Завершити"))
	_check(menu.leaving and menu.exit_prompt.visible, "Confirmed exit from the dock")
	print("TITLE_MENU ", checks - failures, "/", checks)
	if failures:
		quit(1)
		return
	await create_timer(menu.tuning.fade_seconds + 1.0).timeout
	push_error("Game still running after the exit fade")
	quit(1)
