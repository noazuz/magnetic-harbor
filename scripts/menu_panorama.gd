extends Node2D

const Tuning = preload("res://scripts/menu_tuning.gd")
const CloudAtlas: Image = preload("res://art/daybreak-clouds.png")
@onready var clouds: Node2D = $Clouds
@onready var birds: Node2D = $Seagulls
@onready var cable: Node2D = $Dock/Cable
@onready var beacon: Sprite2D = $Lighthouse
@onready var water: ShaderMaterial = $Water.material
@onready var sun: Sprite2D = $Sun
@onready var halo: Sprite2D = $Glow
@onready var piles: ShaderMaterial = $Dock.material
var tuning: Tuning
var elapsed := 0.0

func _ready() -> void:
	# Gameplay imports the cloud atlas as an Image for its CPU weather layer.
	var sky_texture := ImageTexture.create_from_image(CloudAtlas)
	for cloud: Sprite2D in clouds.get_children():
		cloud.texture = sky_texture
	set_process(false)

func configure(settings: Tuning) -> void:
	tuning = settings
	piles.set_shader_parameter("tide_height", tuning.pier_tide_height)
	water.set_shader_parameter("tide_height", tuning.pier_tide_height)
	water.set_shader_parameter("sun_x", $Sun.position.x)
	water.set_shader_parameter("strength", tuning.ripple_strength)
	water.set_shader_parameter("sunlight", tuning.sunlight)
	water.set_shader_parameter("horizon", tuning.horizon_color)
	water.set_shader_parameter("deep", tuning.deep_water_color)
	water.set_shader_parameter("glint", tuning.reflection_color)

func _process(delta: float) -> void:
	elapsed += delta
	var angle := TAU * elapsed / tuning.sun_shimmer_period
	var dimming := tuning.sun_shimmer_strength * (0.5 - 0.34 * cos(angle) - 0.16 * cos(angle * 1.73))
	var pulse := 1.0 - dimming
	halo.scale = Vector2(2.35, 1.32) * (0.70 + pulse * 0.45)
	halo.modulate.a = 1.0 - dimming * 1.65
	sun.modulate = Color(1.30 - dimming * 0.64, 1.21 - dimming * 1.55, 1.17 - dimming * 2.05, 1.0)
	piles.set_shader_parameter("clock", elapsed * tuning.wave_speed)
	water.set_shader_parameter("sunlight", tuning.sunlight * (1.0 - dimming * 0.55))
	water.set_shader_parameter("clock", elapsed * tuning.wave_speed)
	cable.rotation = deg_to_rad(tuning.swing_angle) * sin(TAU * elapsed / tuning.swing_period)
	var light := maxf(0.0, cos(TAU * elapsed / tuning.beacon_period))
	beacon.modulate.a = pow(light, 8.0)
	for cloud: Sprite2D in clouds.get_children():
		cloud.position.x += delta * tuning.cloud_speed * cloud.scale.x
		var half_width := cloud.get_rect().size.x * cloud.scale.x * 0.5
		if cloud.position.x > $Water.size.x + half_width:
			cloud.position.x = -half_width
	birds.position.x += delta * tuning.gull_speed
	if birds.position.x > $Water.size.x + 48:
		birds.position.x = -48
	for bird: Line2D in birds.get_children():
		var flap := sin(TAU * elapsed / tuning.wingbeat_period + bird.get_index())
		bird.scale.y = 0.82 + 0.37 * flap
		bird.rotation = 0.08 * flap
