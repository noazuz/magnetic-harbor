extends Panel

const Tuning = preload("res://scripts/menu_tuning.gd")
const AudioCues = preload("res://scripts/harbor_sound.gd")
signal preview_sound
signal motion_changed(reduced: bool)
@onready var music: HSlider = $Music
@onready var effects: HSlider = $Effects
@onready var fullscreen: Button = $Fullscreen
@onready var motion: Button = $Motion
@onready var save_timer: Timer = $SaveTimer
var config_path := "user://preferences.cfg"
var audio: AudioCues
var reduced := false
var full := true

func setup(tuning: Tuning, sound: AudioCues) -> void:
	audio = sound
	var config := ConfigFile.new()
	if FileAccess.file_exists(config_path) and config.load(config_path) != OK:
		config.clear()
	for slider: HSlider in [music, effects]:
		slider.step = maxi(1, tuning.volume_step)
		slider.value_changed.connect(_volume_changed)
		slider.drag_ended.connect(_preview)
	music.set_value_no_signal(_read_volume(config, "music", tuning.music_volume))
	effects.set_value_no_signal(_read_volume(config, "effects", tuning.effects_volume))
	full = _read_toggle(config, "fullscreen", tuning.fullscreen)
	reduced = _read_toggle(config, "reduced_motion", tuning.reduced_motion)
	fullscreen.pressed.connect(toggle_fullscreen)
	motion.pressed.connect(_toggle_motion)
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
	$MusicValue.text = "%d%%" % music.value
	$EffectsValue.text = "%d%%" % effects.value
	audio.set_levels(music.value / 100.0, effects.value / 100.0)

func _volume_changed(_value: float) -> void:
	if audio.muted:
		audio.set_muted(false)
	_apply_volume()
	save_timer.start()
	if effects.has_focus() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		preview_sound.emit()

func _preview(changed: bool) -> void:
	if changed:
		preview_sound.emit()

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

func toggle_fullscreen() -> void:
	full = not full
	_apply_display()
	save_timer.start()

func _toggle_motion() -> void:
	reduced = not reduced
	_apply_motion()
	save_timer.start()

func _apply_motion() -> void:
	motion.text = "Reduced" if reduced else "Full"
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
	$Warning.visible = config.save(config_path) != OK

func _exit_tree() -> void:
	if is_instance_valid(save_timer) and not save_timer.is_stopped():
		flush()
