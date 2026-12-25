extends Control
## One scene for the initial title and the paused dock. The game owns all saves.
const Tuning = preload("res://scripts/menu_tuning.gd")
const TitleButton = preload("res://scripts/menu_button.gd")
const Shop = preload("res://scripts/upgrade_shop.gd")
@export var tuning: Tuning = preload("res://balance/menu.tres")

@onready var panorama = $Панорама
@onready var home: Control = $ГоловнийЕкран
@onready var start: Button = $ГоловнийЕкран/Почати
@onready var voyages: Panel = $Подорожі
@onready var preferences = $Налаштування
@onready var exit_prompt: Panel = $ЗапитВиходу
@onready var shade: ColorRect = $Тінь
@onready var slot_buttons: Array[Button] = [$Подорожі/Комірка1, $Подорожі/Комірка2, $Подорожі/Комірка3]
@onready var focus_sound: AudioStreamPlayer = $Аудіо/Фокус
@onready var accept_sound: AudioStreamPlayer = $Аудіо/Підтвердження
@onready var back_sound: AudioStreamPlayer = $Аудіо/Назад
@onready var launch_sound: AudioStreamPlayer = $Аудіо/Початок
var game
var page: Control
var intro: Tween
var return_focus: Button
@onready var pause_panel: Panel = $Пауза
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
	preferences.setup(tuning, game.sfx)
	game.save_ui.reparent(self, false)
	game.save_ui.hide()
	game.save_ui.overlay.visibility_changed.connect(_save_panel_closed)
	$Пауза/Відновити.pressed.connect(_dismiss.bind($Пауза/Відновити))
	$Пауза/Завантажити.pressed.connect(_open_saves.bind($Пауза/Завантажити))
	$Пауза/Налаштування.pressed.connect(_open_page.bind(preferences, $Пауза/Налаштування, preferences.music, $Пауза/Налаштування))
	$Пауза/ГоловнеМеню.pressed.connect(_return_to_title.bind($Пауза/ГоловнеМеню))
	$Пауза/Вихід.pressed.connect(_confirm_exit.bind($Пауза/Вихід))
	start.pressed.connect(_start.bind(start))
	$ГоловнийЕкран/Налаштування.pressed.connect(_open_page.bind(preferences, $ГоловнийЕкран/Налаштування, preferences.music, $ГоловнийЕкран/Налаштування))
	$ГоловнийЕкран/Вихід.pressed.connect(_confirm_exit.bind($ГоловнийЕкран/Вихід))
	$Подорожі/Назад.pressed.connect(_back.bind($Подорожі/Назад))
	$Налаштування/Назад.pressed.connect(_back.bind($Налаштування/Назад))
	$ЗапитВиходу/Скасувати.pressed.connect(_back.bind($ЗапитВиходу/Скасувати))
	$ЗапитВиходу/Завершити.pressed.connect(_quit.bind($ЗапитВиходу/Завершити))
	for i in slot_buttons.size():
		slot_buttons[i].pressed.connect(_choose.bind(i, slot_buttons[i]))

func _set_motion(reduced: bool) -> void:
	panorama.set_process(visible and not reduced)
	for button in buttons:
		button.reduced_motion = reduced
		button.reset()

func _accept() -> void:
	game.sfx.cue("shop_click")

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
		$Пауза/Відновити.grab_focus()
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

## Reserve only actual native button activations. Direct keyboard shortcuts and
## programmatic navigation keep their existing immediate path.
func _reserve_button(button: Button) -> bool:
	if button == null:
		return true
	var feedback := get_node_or_null("/root/ButtonFeedback")
	return feedback != null and feedback.begin_activation(button)

func _wait_button(button: Button) -> bool:
	if button == null:
		return true
	var feedback := get_node_or_null("/root/ButtonFeedback")
	if feedback == null:
		return false
	return await feedback.finish_activation(button)

func _start(origin: Button = null) -> void:
	if resuming:
		_dismiss(origin)
		return
	var click_played := false
	if origin != null:
		if changing_page or leaving or not _reserve_button(origin):
			return
		_finish_intro()
		changing_page = true
		_accept()
		click_played = true
		# Slot listing can read several disk files. Never put it ahead of the
		# accepted native click or interrupt the visible mechanical recoil.
		if not await _wait_button(origin):
			changing_page = false
			return
		changing_page = false
	_refresh_voyages()
	var preferred: Button = $Подорожі/Назад
	for button in slot_buttons:
		if not button.disabled:
			preferred = button
			break
	var active: int = game.slots.active_slot
	if active >= 0 and not slot_buttons[active].disabled:
		preferred = slot_buttons[active]
	_open_page(voyages, start, preferred, null, not click_played)

func _refresh_voyages(message: String = "") -> void:
	slot_rows = game.slot_rows()
	$Подорожі/Попередження.text = message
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
		button.get_node("Назва").text = row.label
		button.get_node("Дія").text = action
		button.get_node("Статистика").visible = row.status == "ready"
		button.get_node("Статистика/Монети").text = Shop.compact_int(row.coins)
		button.get_node("Статистика/Запас").text = Shop.compact_int(row.stock)

func _choose(index: int, origin: Button = null) -> void:
	if leaving or changing_page or page != voyages or index < 0 or index >= slot_buttons.size() or index >= slot_rows.size():
		return
	if slot_buttons[index].disabled:
		return
	var revision: String = str(slot_rows[index].revision)
	var click_played := false
	if origin != null:
		if not visible or resuming:
			return
		# Read-only acceptance check before the click. The real start below
		# rechecks the same revision, so the visual wait cannot overwrite a
		# slot that another process changed in the meantime.
		var info: Dictionary = game.slots.slot_info(index)
		if str(info.get("revision", "")) != revision or str(info.get("status", "")) not in ["ready", "empty"]:
			game.slot_error = "Slot changed. Choose again."
			_refresh_voyages(game.slot_error)
			return
		if not _reserve_button(origin):
			return
		_finish_intro()
		changing_page = true
		_accept()
		click_played = true
		if not await _wait_button(origin):
			changing_page = false
			return
		changing_page = false
	if game.start_voyage(index, revision):
		_dismiss_reserved(null, not click_played)
	else:
		_refresh_voyages(game.slot_error)

func _confirm_exit(origin: Button = null) -> void:
	$ЗапитВиходу/Запитання.text = "Exit the game?"
	if resuming and game.slots.active_slot < 0:
		$ЗапитВиходу/Запитання.text = "Exit without saving?"
	_open_page(exit_prompt, $Пауза/Вихід if resuming else $ГоловнийЕкран/Вихід, $ЗапитВиходу/Скасувати, origin)

func _open_page(next: Control, source: Button, focus: Control, origin: Button = null, audible: bool = true) -> void:
	if changing_page or leaving or not _reserve_button(origin):
		return
	return_focus = source
	_finish_intro()
	changing_page = true
	if audible: _accept()
	if not await _wait_button(origin):
		changing_page = false
		return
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

func _back(origin: Button = null) -> void:
	if changing_page or leaving or not _reserve_button(origin):
		return
	_finish_intro()
	changing_page = true
	_accept()
	if not await _wait_button(origin):
		changing_page = false
		return
	# Persist settings after the accepted sound and recoil, before hiding.
	if page == preferences and not preferences.save_timer.is_stopped():
		preferences.flush()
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

func _dismiss(origin: Button = null) -> void:
	if leaving or changing_page or not _reserve_button(origin):
		return
	_dismiss_reserved(origin)

func _dismiss_reserved(origin: Button, audible: bool = true) -> void:
	_finish_intro()
	leaving = true
	if audible: _accept()
	if not await _wait_button(origin):
		leaving = false
		return
	if not resuming:
		game.sfx.play_harbor_music(tuning.crossfade_seconds)
	game.show_harbor()
	if not await game.prepare_region_view():
		leaving=false
		game.region_ready_pending=false
		game.slot_error="Location could not be presented. Try again."
		return
	var fade := create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(self, "modulate:a", 0.0, tuning.fade_seconds)
	await fade.finished
	hide()
	panorama.set_process(false)
	game.resume_harbor()

func _quit(origin: Button = null) -> void:
	if leaving or changing_page or not _reserve_button(origin):
		return
	_finish_intro()
	leaving = true
	_accept()
	if not await _wait_button(origin):
		leaving = false
		return
	game.sfx.fade_out(tuning.fade_seconds)
	var fade := create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(self, "modulate:a", 0.0, tuning.fade_seconds)
	await fade.finished
	get_tree().quit()

func _open_saves(origin: Button = null, audible: bool = true) -> void:
	if changing_page or leaving or not resuming or game.save_ui.is_open or not _reserve_button(origin):
		return
	if origin != null:
		_finish_intro()
		changing_page = true
		# Domain cue once, at accepted activation; actual overlay stays hidden
		# until the native Load button has completely recoiled.
		if audible: game.sfx.cue("save_open")
		if not await _wait_button(origin):
			changing_page = false
			return
		changing_page = false
	pause_panel.hide()
	game.save_ui.show()
	game.save_ui.set_open(true, origin == null and audible)

func _save_panel_closed() -> void:
	if resuming and game.save_ui.visible and not game.save_ui.is_open:
		game.save_ui.hide()
		pause_panel.show()
		$Пауза/Завантажити.grab_focus()

func _return_to_title(origin: Button = null) -> void:
	if changing_page or leaving:
		return
	if origin != null:
		# A blocked current file already needs the saves fallback; open it
		# with its own accepted cue, without redundantly attempting a write.
		if game.slots.active_slot >= 0 and game.ledger.persistence_blocked:
			game.slot_error = game.ledger.last_error
			_open_saves(origin)
			return
		if not _reserve_button(origin):
			return
		_finish_intro()
		changing_page = true
		_accept()
		if not await _wait_button(origin):
			changing_page = false
			return
		changing_page = false
		# Checkpoint I/O cannot delay the original click. A subsequently
		# failed checkpoint opens the save panel without a duplicate voice.
		if game._checkpoint_leaving_slot():
			game.open_menu(false)
		else:
			_open_saves(null, false)
		return
	if game._checkpoint_leaving_slot():
		_finish_intro()
		changing_page = true
		_accept()
		changing_page = false
		game.open_menu(false)
	else:
		_open_saves()

func _process(delta: float) -> void:
	if not visible or not home.visible:
		return
	logo_clock += delta
	var pointer: Vector2 = ($ГоловнийЕкран/Логотип.get_local_mouse_position() - Vector2(320, 81)) / Vector2(142, 58)
	var hovering := pointer.abs().x <= 1.0 and pointer.abs().y <= 1.0
	var target := Vector2(sin(logo_clock * TAU / tuning.logo_period), cos(logo_clock * 0.76)) * 0.025
	if hovering:
		target = pointer * deg_to_rad(tuning.title_tilt_degrees)
	var response := 1.0 - exp(-tuning.title_follow_speed * delta)
	logo_tilt = Vector2.ZERO if preferences.reduced else logo_tilt.lerp(target, response)
	logo_highlight = lerpf(logo_highlight, 1.0 if hovering else 0.0, response)
	var face: ShaderMaterial = $ГоловнийЕкран/Логотип/Зображення.material
	face.set_shader_parameter("thickness", tuning.title_thickness)
	face.set_shader_parameter("tilt", logo_tilt)
	face.set_shader_parameter("highlight", logo_highlight)
