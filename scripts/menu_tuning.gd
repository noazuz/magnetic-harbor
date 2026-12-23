extends Resource
## Shared by the title screen and the dock pause menu.
@export_group("First launch")
@export_range(0, 100, 1, "suffix:%") var music_volume := 85
@export_range(0, 100, 1, "suffix:%") var effects_volume := 90
@export var fullscreen := true
@export var reduced_motion := false
@export_range(1, 10, 1, "suffix:%") var volume_step := 5
@export_range(0.05, 1.0, 0.05, "suffix:s") var settings_save_delay := 0.25

@export_group("Transitions")
@export_range(0.05, 1.5, 0.01, "suffix:s") var intro_seconds := 0.58
@export_range(0.05, 0.8, 0.01, "suffix:s") var page_seconds := 0.22
@export_range(0.0, 0.2, 0.01, "suffix:s") var stagger_seconds := 0.065
@export_range(0.05, 1.0, 0.01, "suffix:s") var fade_seconds := 0.34
@export_range(0.0, 45.0, 1.0, "suffix:px") var rise := 14.0
@export_range(0.0, 0.9, 0.01) var shade_opacity := 0.48

@export_group("Buttons")
@export_range(0.04, 0.5, 0.01, "suffix:s") var hover_seconds := 0.16
@export_range(0.02, 0.25, 0.01, "suffix:s") var press_seconds := 0.075
@export_range(1.0, 1.1, 0.005) var hover_scale := 1.04
@export_range(0.85, 1.0, 0.005) var press_scale := 0.95
@export_range(1.0, 1.5, 0.01) var hover_light := 1.18

@export_group("Music")
@export var menu_music: AudioStream
@export_range(-50, 0, 0.5, "suffix:dB") var menu_music_db := -11.0
@export_range(0.05, 5.0, 0.05, "suffix:s") var music_intro_seconds := 0.8
@export_range(0.05, 5.0, 0.05, "suffix:s") var crossfade_seconds := 1.35

@export_group("Menu audio")
@export var focus_sound: AudioStream = preload("res://assets/audio/shop_open.ogg")
@export var accept_sound: AudioStream = preload("res://assets/audio/pickup.ogg")
@export var back_sound: AudioStream = preload("res://assets/audio/panel_close.ogg")
@export var launch_sound: AudioStream = preload("res://assets/audio/bank.ogg")
@export_range(-50, 0, 1, "suffix:dB") var focus_db := -26.0
@export_range(-50, 0, 1, "suffix:dB") var accept_db := -15.0
@export_range(-50, 0, 1, "suffix:dB") var back_db := -17.0
@export_range(-50, 0, 1, "suffix:dB") var launch_db := -15.0
@export_range(0.5, 2.0, 0.01) var focus_pitch := 1.42
@export_range(0.5, 2.0, 0.01) var accept_pitch := 1.08
@export_range(0.5, 2.0, 0.01) var back_pitch := 0.95
@export_range(0.5, 2.0, 0.01) var launch_pitch := 1.2

@export_group("Harbor panorama")
@export_range(0, 10, 0.1, "suffix:px/s") var cloud_speed := 1.7
@export_range(0, 30, 0.1, "suffix:px/s") var gull_speed := 9.0
@export_range(0.25, 6, 0.05, "suffix:s") var wingbeat_period := 1.55
@export_range(0, 10, 0.1, "suffix:°") var swing_angle := 4.0
@export_range(0.5, 15, 0.1, "suffix:s") var swing_period := 4.5
@export_range(0.5, 15, 0.1, "suffix:s") var beacon_period := 5.4
@export_range(0, 4, 0.05) var wave_speed := 1.0
@export_range(0, 2, 0.05) var ripple_strength := 1.0
@export_range(0, 1, 0.05) var sunlight := 0.9
@export var horizon_color := Color("#6b949e")
@export var deep_water_color := Color("#0b2b38")
@export var reflection_color := Color("#ffd991")

@export_group("Title lettering")
@export_range(1, 12, 0.1) var logo_period := 5.6
@export_range(0, 8, 0.25) var logo_lift := 2.75

@export_group("Menu sunlight")
@export_range(2.0, 12.0, 0.1) var sun_shimmer_period := 5.8
@export_range(0.0, 0.5, 0.01) var sun_shimmer_strength := 0.27

@export_group("Title perspective")
@export_range(3, 32, 1) var title_tilt_degrees := 23.0
@export_range(2, 20, 0.5) var title_follow_speed := 8.0
@export_group("Pier")
@export_range(0, 5, 0.1) var pier_tide_height := 2.4

@export_range(0, 18, 0.5) var title_thickness := 10.0
