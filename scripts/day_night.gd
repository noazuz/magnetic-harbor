extends Node2D
## Cosmetic real-time clock, deliberately separate from dive time and saves.
## Sunrise=0, noon=.25, dusk=.5, midnight=.75.
@export_group("Час доби")
@export var цикл_увімкнений: bool = true
@export_range(10.0, 3600.0, 1.0, "or_greater", "suffix:с") var тривалість_доби: float = 600.0
@export_range(0.0, 1.0, 0.001) var початкова_фаза: float = 0.18

@export_group("Сонце та місяць")
@export_range(0.0, 960.0, 1.0, "suffix:пкс") var лівий_край_дуги: float = 92.0
@export_range(0.0, 960.0, 1.0, "suffix:пкс") var правий_край_дуги: float = 620.0
@export_range(40.0, 93.0, 1.0, "suffix:пкс") var висота_горизонту: float = 82.0
@export_range(10.0, 80.0, 1.0, "suffix:пкс") var підйом_світил: float = 57.0
@export_range(0.0, 1.0, 0.01) var яскравість_зірок: float = 0.75

@export_group("Освітлення світу")
@export var денне_світло: Color = Color(1.0, 1.0, 1.0, 1.0)
## Зберігає читабельність знахідок та дна: ніч лише прохолодніша.
@export var нічне_світло: Color = Color(0.77, 0.87, 1.0, 1.0)
@export var світло_світанку_й_заходу: Color = Color(1.0, 0.88, 0.79, 1.0)
@export_group("Колір неба")
@export var денне_небо: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var нічне_небо: Color = Color(0.37, 0.49, 0.76, 1.0)
@export var сутінкове_небо: Color = Color(1.0, 0.70, 0.62, 1.0)

const HORIZON_FADE := 0.17
const DAY_BLEND_LOW := -0.16
const DAY_BLEND_HIGH := 0.30
const TWILIGHT_WIDTH := 0.26

var phase: float = 0.0
var region_ocean:=false
var presented_phase:float=-1.0
var presented_ocean:=false
@onready var sky: Sprite2D = get_node("../Небо") as Sprite2D
@onready var world: Node2D = get_parent().get_parent() as Node2D
@onready var sun: Sprite2D = $Сонце
@onready var moon: Sprite2D = $Місяць
@onready var stars: Sprite2D = $Зорі

func _ready() -> void:
	var star_glow:=ShaderMaterial.new()
	star_glow.shader=preload("res://scripts/gameplay_stars_r37.gdshader")
	stars.material=star_glow
	phase = fposmod(початкова_фаза, 1.0)
	_present()

func _process(delta: float) -> void:
	if цикл_увімкнений and is_finite(delta):
		phase = fposmod(phase + maxf(0.0, delta) / maxf(1.0, тривалість_доби), 1.0)
	_present()

## Never reset or run a second clock when the geography changes. Push the
## current global celestial/lighting state into the new textures immediately.
func set_region(ocean:bool) -> void:
	region_ocean=ocean
	_present()

func sync_current_clock() -> void:
	_present()

func _present() -> void:
	presented_phase=phase
	presented_ocean=region_ocean
	var altitude := sin(TAU * phase)
	var daylight := smoothstep(DAY_BLEND_LOW, DAY_BLEND_HIGH, altitude)
	var twilight := 1.0 - smoothstep(0.0, TWILIGHT_WIDTH, absf(altitude))
	var world_light := нічне_світло.lerp(денне_світло, daylight).lerp(світло_світанку_й_заходу, twilight * 0.72)
	var sky_light := нічне_небо.lerp(денне_небо, daylight).lerp(сутінкове_небо, twilight * 0.86)
	# Apply only in the world hierarchy; native HUD is on a separate CanvasLayer.
	world_light.a = 1.0
	world.modulate = world_light
	sky_light.a = 1.0
	sky.self_modulate = sky_light
	# A far island is opaque to the celestial disks, but its fog colors
	# naturally darken with the light. The harbor's original shore stays intact.
	var shore:=get_parent().get("shore_sprite") as Sprite2D
	if is_instance_valid(shore) and shore.texture!=null:
		if region_ocean:
			shore.self_modulate=Color(.46,.58,.76,1.0).lerp(Color.WHITE,daylight).lerp(Color(1.0,.83,.73,1.0),twilight*.37)
		else:
			shore.self_modulate=Color.WHITE
	# The sprites swap halves below the horizon at zero opacity.
	_move_celestial(sun, phase)
	_move_celestial(moon, fposmod(phase + 0.5, 1.0))
	stars.self_modulate.a = яскравість_зірок * smoothstep(0.05, 0.60, -altitude)

func _move_celestial(body: Sprite2D, orbit: float) -> void:
	var elevation := sin(TAU * orbit)
	var progress := clampf(orbit * 2.0, 0.0, 1.0)
	body.position = Vector2(lerpf(лівий_край_дуги, правий_край_дуги, progress), висота_горизонту - підйом_світил * maxf(0.0, elevation))
	body.self_modulate.a = smoothstep(0.0, HORIZON_FADE, elevation)

## Independent light footprints for the CPU water reflection renderer.
## Both strengths become exactly zero at wrap, so neither footprint teleports.
func light_reflections() -> Array[Dictionary]:
	if not is_instance_valid(sun) or not is_instance_valid(moon):
		return []
	return [
		{"x": sun.position.x, "strength": sun.self_modulate.a * 0.80, "color": Color("#ebc38e")},
		{"x": moon.position.x, "strength": moon.self_modulate.a * 0.34, "color": Color("#b5d3dd")}
	]
