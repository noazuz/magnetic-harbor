extends Panel

const Tuning = preload("res://scripts/menu_tuning.gd")
const AudioCues = preload("res://scripts/harbor_sound.gd")
signal motion_changed(reduced: bool)
@onready var music: HSlider = $Музика
@onready var effects: HSlider = $Ефекти
@onready var fullscreen: Button = $ПовнийЕкран
@onready var motion: Button = $Рух
@onready var save_timer: Timer = $ТаймерЗбереження
var config_path := "user://preferences.cfg"
var audio: AudioCues
var reduced := false
var full := true

var _button_change_pending := false

func _reserve_setting(button: Button) -> bool:
	if _button_change_pending:
		return false
	if button == null:
		return true
	var feedback := get_node_or_null("/root/ButtonFeedback")
	if feedback == null or not feedback.begin_activation(button):
		return false
	_button_change_pending = true
	return true

func _wait_setting(button: Button) -> bool:
	if button == null:
		return true
	var feedback := get_node_or_null("/root/ButtonFeedback")
	if feedback == null:
		_button_change_pending = false
		return false
	var accepted: bool = await feedback.finish_activation(button)
	_button_change_pending = false
	return accepted

func setup(tuning: Tuning, sound: AudioCues) -> void:
	audio = sound
	var config := ConfigFile.new()
	if FileAccess.file_exists(config_path) and config.load(config_path) != OK:
		config.clear()
	for slider: HSlider in [music, effects]:
		slider.step = maxi(1, tuning.volume_step)
		slider.value_changed.connect(_volume_changed)
	music.set_value_no_signal(_read_volume(config, "music", tuning.music_volume))
	effects.set_value_no_signal(_read_volume(config, "effects", tuning.effects_volume))
	full = _read_toggle(config, "fullscreen", tuning.fullscreen)
	reduced = _read_toggle(config, "reduced_motion", tuning.reduced_motion)
	fullscreen.pressed.connect(toggle_fullscreen.bind(fullscreen))
	motion.pressed.connect(_toggle_motion.bind(motion))
	save_timer.wait_time = tuning.settings_save_delay
	save_timer.timeout.connect(flush)
	_apply_volume()
	_apply_display()
	_apply_motion()

func _read_volume(config: ConfigFile, key: String, fallback: int) -> float:
	var value: Variant = config.get_value("audio", key, fallback)
	if value is int or value is float:
		return clampf(value, 0.0, 100.0)
	return fallback

func _read_toggle(config: ConfigFile, key: String, fallback: bool) -> bool:
	var value: Variant = config.get_value("display", key, fallback)
	return value if value is bool else fallback

func _apply_volume() -> void:
	$РівеньМузики.text = "%d%%" % music.value
	$РівеньЕфектів.text = "%d%%" % effects.value
	audio.set_levels(music.value / 100.0, effects.value / 100.0)

func _volume_changed(_value: float) -> void:
	if audio.muted:
		audio.set_muted(false)
	_apply_volume()
	save_timer.start()
	# Slider movement, track clicks and keyboard edits intentionally remain silent.

func _apply_display() -> void:
	fullscreen.text = "On" if full else "Off"
	if Engine.is_embedded_in_editor() or DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	var requested := Window.MODE_FULLSCREEN if full else Window.MODE_WINDOWED
	if window.mode != requested:
		window.mode = requested
		if not full:
			window.move_to_center()

func toggle_fullscreen(origin: Button = null) -> void:
	if not _reserve_setting(origin):
		return
	if origin != null:
		# Finish the visible press before resizing the native window.
		audio.cue("shop_click")
		if not await _wait_setting(origin):
			return
	full = not full
	_apply_display()
	save_timer.start()
	# For the direct F11 shortcut there is no visible press to wait for;
	# play after the display switch to avoid an interrupted native voice.
	if origin == null:
		audio.cue("shop_click")

func _toggle_motion(origin: Button = null) -> void:
	if not _reserve_setting(origin):
		return
	audio.cue("shop_click")
	if not await _wait_setting(origin):
		return
	reduced = not reduced
	_apply_motion()
	save_timer.start()

func _apply_motion() -> void:
	motion.text = "Reduced" if reduced else "Full"
	var installer := get_node_or_null("/root/ButtonFeedback")
	if installer != null:
		installer.set_reduced_motion(reduced)
	motion_changed.emit(reduced)

func flush() -> void:
	save_timer.stop()
	if config_path.is_empty():
		return
	var config := ConfigFile.new()
	config.set_value("audio", "music", int(music.value))
	config.set_value("audio", "effects", int(effects.value))
	config.set_value("display", "fullscreen", full)
	config.set_value("display", "reduced_motion", reduced)
	$Попередження.visible = config.save(config_path) != OK

func _exit_tree() -> void:
	if is_instance_valid(save_timer) and not save_timer.is_stopped():
		flush()
