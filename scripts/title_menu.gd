extends Control
## One scene for the initial title and the paused dock. The game owns all saves.
const Tuning = preload("res://scripts/menu_tuning.gd")
const TitleButton = preload("res://scripts/menu_button.gd")
const Shop = preload("res://scripts/upgrade_shop.gd")
@export var tuning: Tuning = preload("res://balance/menu.tres")

@onready var panorama = $Panorama
@onready var home: Control = $Home
@onready var start: Button = $Home/Start
@onready var voyages: Panel = $Voyages
@onready var preferences = $Settings
@onready var exit_prompt: Panel = $ExitPrompt
@onready var shade: ColorRect = $Shade
@onready var slot_buttons: Array[Button] = [$Voyages/Slot1, $Voyages/Slot2, $Voyages/Slot3]
@onready var focus_sound: AudioStreamPlayer = $Audio/Focus
@onready var accept_sound: AudioStreamPlayer = $Audio/Accept
@onready var back_sound: AudioStreamPlayer = $Audio/Back
@onready var launch_sound: AudioStreamPlayer = $Audio/Launch
var game
var page: Control
var intro: Tween
var return_focus: Button
@onready var pause_panel: Panel = $Pause
var logo_clock := 0.0
var logo_tilt := Vector2.ZERO
var logo_highlight := 0.0
var resuming := false
var leaving := false
var changing_page := false
var slot_rows: Array[Dictionary] = []
var buttons: Array[TitleButton] = []

func setup(director) -> void:
	game = director
	for button: Button in find_children("*", "Button", true, false):
		if button is TitleButton:
			buttons.append(button)
			button.setup(tuning)
			button.highlighted.connect(_highlight)
	panorama.configure(tuning)
	focus_sound.stream = tuning.focus_sound
	focus_sound.pitch_scale = tuning.focus_pitch
	accept_sound.stream = tuning.accept_sound
	accept_sound.pitch_scale = tuning.accept_pitch
	back_sound.stream = tuning.back_sound
	back_sound.pitch_scale = tuning.back_pitch
	launch_sound.stream = tuning.launch_sound
	launch_sound.pitch_scale = tuning.launch_pitch
	preferences.motion_changed.connect(_set_motion)
	preferences.preview_sound.connect(_accept)
	preferences.setup(tuning, game.sfx)
	game.save_ui.reparent(self, false)
	game.save_ui.hide()
	game.save_ui.overlay.visibility_changed.connect(_save_panel_closed)
	$Pause/Resume.pressed.connect(_dismiss)
	$Pause/Load.pressed.connect(_open_saves)
	$Pause/Settings.pressed.connect(_open_page.bind(preferences, $Pause/Settings, preferences.music))
	$Pause/Main.pressed.connect(_return_to_title)
	$Pause/Exit.pressed.connect(_confirm_exit)
	start.pressed.connect(_start)
	$Home/Settings.pressed.connect(_open_page.bind(preferences, $Home/Settings, preferences.music))
	$Home/Exit.pressed.connect(_confirm_exit)
	$Voyages/Back.pressed.connect(_back)
	$Settings/Back.pressed.connect(_back)
	$Settings/Motion.pressed.connect(_accept)
	$Settings/Fullscreen.pressed.connect(_accept)
	$ExitPrompt/Cancel.pressed.connect(_back)
	$ExitPrompt/Quit.pressed.connect(_quit)
	for i in slot_buttons.size():
		slot_buttons[i].pressed.connect(_choose.bind(i))

func _set_motion(reduced: bool) -> void:
	panorama.set_process(visible and not reduced)
	for button in buttons:
		button.reduced_motion = reduced
		button.reset()

func _sound(player: AudioStreamPlayer, gain: float) -> void:
	if not game.sfx.muted and player.stream and preferences.effects.value > 0:
		player.volume_db = gain + linear_to_db(preferences.effects.value / 100.0)
		player.play()

func _highlight() -> void:
	if not changing_page and not leaving and not focus_sound.playing:
		_sound(focus_sound, tuning.focus_db)

func _accept() -> void:
	_sound(accept_sound, tuning.accept_db)

func open(at_dock: bool) -> void:
	resuming = at_dock
	var music_fade := tuning.crossfade_seconds if at_dock else tuning.music_intro_seconds
	if not at_dock:
		game.sfx.play_menu_music(tuning.menu_music, tuning.menu_music_db, music_fade)
	leaving = false
	changing_page = true
	start.text = "Resume" if at_dock else "Start"
	voyages.hide()
	preferences.hide()
	exit_prompt.hide()
	panorama.visible = not at_dock
	shade.color.a = tuning.shade_opacity if at_dock else 0.0
	page = pause_panel if at_dock else home
	page.modulate.a = 1.0
	home.visible = not at_dock
	pause_panel.visible = at_dock
	show()
	_set_motion(preferences.reduced)
	if at_dock:
		$Pause/Resume.grab_focus()
	else:
		start.grab_focus()
	var duration := tuning.page_seconds if at_dock else tuning.intro_seconds
	intro = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	intro.tween_property(self, "modulate:a", 1.0, duration).from(0.0)
	if not preferences.reduced and not at_dock:
		for child: Control in home.get_children():
			var delay := child.get_index() * tuning.stagger_seconds
			intro.tween_property(child, "position:y", child.position.y, duration).from(child.position.y + tuning.rise).set_delay(delay)
			intro.tween_property(child, "modulate:a", 1.0, duration).from(0.0).set_delay(delay)
	changing_page = false

func _finish_intro() -> void:
	if intro.is_running():
		intro.custom_step(maxf(tuning.page_seconds, tuning.intro_seconds) + home.get_child_count() * tuning.stagger_seconds)

func _start() -> void:
	if resuming:
		_dismiss()
		return
	_refresh_voyages()
	var preferred: Button = $Voyages/Back
	for button in slot_buttons:
		if not button.disabled:
			preferred = button
			break
	var active: int = game.slots.active_slot
	if active >= 0 and not slot_buttons[active].disabled:
		preferred = slot_buttons[active]
	_open_page(voyages, start, preferred)

func _refresh_voyages(message: String = "") -> void:
	slot_rows = game.slot_rows()
	$Voyages/Warning.text = message
	for i in slot_buttons.size():
		var button := slot_buttons[i]
		var row := slot_rows[i]
		var action := "Continue"
		if row.state == "empty":
			action = "New game"
		elif row.state == "damaged":
			action = "Unavailable"
		button.disabled = row.state == "damaged"
		button.accessibility_name = "%s, %s" % [row.label, action]
		button.get_node("Name").text = row.label
		button.get_node("Action").text = action
		button.get_node("Stats").visible = row.status == "ready"
		button.get_node("Stats/Coins").text = Shop.compact_int(row.coins)
		button.get_node("Stats/Stock").text = Shop.compact_int(row.stock)

func _choose(index: int) -> void:
	if leaving or changing_page or page != voyages:
		return
	if game.start_voyage(index, slot_rows[index].revision):
		_dismiss()
	else:
		_refresh_voyages(game.slot_error)
		_sound(back_sound, tuning.back_db)

func _confirm_exit() -> void:
	$ExitPrompt/Question.text = "Exit the game?"
	if resuming and game.slots.active_slot < 0:
		$ExitPrompt/Question.text = "Exit without saving?"
	_open_page(exit_prompt, $Pause/Exit if resuming else $Home/Exit, $ExitPrompt/Cancel)

func _open_page(next: Control, source: Button, focus: Control) -> void:
	if changing_page or leaving:
		return
	return_focus = source
	_accept()
	_switch_to(next, focus)

func _switch_to(next: Control, focus: Control) -> void:
	_finish_intro()
	changing_page = true
	var duration := tuning.page_seconds
	var transition := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	transition.tween_property(page, "modulate:a", 0.0, duration)
	transition.parallel().tween_property(shade, "color:a", 0.0 if next == home else tuning.shade_opacity, duration)
	await transition.finished
	page.hide()
	page = next
	page.show()
	focus.grab_focus()
	changing_page = false
	# A quick Back or slot click can finish this entrance before fading out.
	intro = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	intro.tween_property(page, "modulate:a", 1.0, duration).from(0.0)
	if not preferences.reduced:
		intro.tween_property(page, "position:y", page.position.y, duration).from(page.position.y + tuning.rise)

func _back() -> void:
	if changing_page or leaving:
		return
	if page == preferences and not preferences.save_timer.is_stopped():
		preferences.flush()
	_sound(back_sound, tuning.back_db)
	_switch_to(pause_panel if resuming else home, return_focus)

func cancel() -> void:
	if changing_page or leaving:
		return
	if game.save_ui.is_open:
		if game.save_ui.confirm_open:
			game.save_ui.close_confirmation()
		else:
			game.save_ui.set_open(false)
	elif page != home and page != pause_panel:
		_back()
	elif resuming:
		_dismiss()
	else:
		_confirm_exit()

func _dismiss() -> void:
	if leaving or changing_page:
		return
	_finish_intro()
	leaving = true
	_sound(launch_sound, tuning.launch_db)
	if not resuming:
		game.sfx.play_harbor_music(tuning.crossfade_seconds)
	game.show_harbor()
	var fade := create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(self, "modulate:a", 0.0, tuning.fade_seconds)
	await fade.finished
	hide()
	panorama.set_process(false)
	game.resume_harbor()

func _quit() -> void:
	if leaving or changing_page:
		return
	_finish_intro()
	leaving = true
	_sound(back_sound, tuning.back_db)
	game.sfx.fade_out(tuning.fade_seconds)
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, tuning.fade_seconds)
	await fade.finished
	get_tree().quit()

func _open_saves() -> void:
	pause_panel.hide()
	game.save_ui.show()
	game.save_ui.set_open(true)

func _save_panel_closed() -> void:
	if resuming and game.save_ui.visible and not game.save_ui.is_open:
		game.save_ui.hide()
		pause_panel.show()
		$Pause/Load.grab_focus()

func _return_to_title() -> void:
	_accept()
	if game._checkpoint_leaving_slot():
		game.open_menu(false)
	else:
		_open_saves()

func _process(delta: float) -> void:
	if not visible or not home.visible:
		return
	logo_clock += delta
	var pointer: Vector2 = ($Home/Logo.get_local_mouse_position() - Vector2(320, 81)) / Vector2(142, 58)
	var hovering := pointer.abs().x <= 1.0 and pointer.abs().y <= 1.0
	var target := Vector2(sin(logo_clock * TAU / tuning.logo_period), cos(logo_clock * 0.76)) * 0.025
	if hovering:
		target = pointer * deg_to_rad(tuning.title_tilt_degrees)
	var response := 1.0 - exp(-tuning.title_follow_speed * delta)
	logo_tilt = Vector2.ZERO if preferences.reduced else logo_tilt.lerp(target, response)
	logo_highlight = lerpf(logo_highlight, 1.0 if hovering else 0.0, response)
	var face: ShaderMaterial = $Home/Logo/Face.material
	face.set_shader_parameter("thickness", tuning.title_thickness)
	face.set_shader_parameter("tilt", logo_tilt)
	face.set_shader_parameter("highlight", logo_highlight)
