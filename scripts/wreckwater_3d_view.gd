extends "res://scripts/bay_3d_view.gd"
## The same perspective window as Brasswater. Wreckwater owns its boat,
## fauna, currents, expedition and rig, including the light on the line.
const MODEL := "res://art/models/wreckwater.glb"
const SeaMotion = preload("res://scripts/boat_sea_motion.gd")
const Water = preload("res://scripts/wreckwater_environment.gd")

## Яку частку руху камери вбік видно в кожному шарі тла: 1 — летить разом із
## картою, 0 — стоїть на екрані. Ігрової карти це не змінює.
@export_range(0.0, 1.0, .01) var рух_неба: float = .04
@export_range(0.0, 1.0, .01) var рух_далекого_берега: float = .10
@export_range(0.0, 1.0, .01) var рух_променів: float = .45
## Три ряди скель у тлі, від ближнього до далекого.
@export var рух_скель: Vector3 = Vector3(.40, .29, .20)

var _width: float
## Pieces of scenery behind the canyon: [node, middle depth, share of movement].
var _remote: Array = []

# Defer the second viewport and the canyon until the first voyage.
func _ready() -> void:
	active = увімкнено and усе_в_3d and ResourceLoader.exists(MODEL)

func _build_backdrop(extent: Vector2i) -> void:
	_width = extent.x
	var area := Vector2(extent) - Vector2(0, State.SURFACE)
	_shafts = _sheet(true, area, -19)
	_below = _picture(self, -20)
	_above = _picture(self, -20)
	for paint in _paints:
		paint.set_shader_parameter("offshore", true)

func _eye_home() -> float:
	return _width * .5 * PX

func _eye_y(camera_y: float) -> float:
	# Keep the waterline at the horizon until the surface leaves the frame.
	# Then travel with the dive, even two thousand pixels down the canyon.
	var dive := maxf(0.0, camera_y - State.SURFACE)
	return EYE_HEIGHT - dive * PX - 18.0 * smoothstep(0.0, 400.0, dive)

func bring_to_life(renderer: Node2D, state: State) -> void:
	if not active:
		return
	if life == null:
		if not _build(MODEL):
			active = false
			return
		_build_backdrop(state.world_extent())
		life = OceanWeather.new()
		_view.add_child(life)
		life.gull_pace = швидкість_чайок
		life.build(renderer, state, _camera)
		_animate_materials(.72)
		_find_remote()
	# The surface coordinator restores the shore on each arrival.
	var surface := get_parent().get_node("Surface")
	for layer in ["Sky", "Shore", "Weather", "ShoreWeather", "SeaSurface", "DayNightCycle/Sun", "DayNightCycle/Moon", "DayNightCycle/Stars"]:
		surface.get_node(layer).hide()
	_shown = Vector3(INF, INF, INF)

func _find_remote() -> void:
	life._wall.set_shader_parameter("centre", (_width - State.VIEW.x) * .5)
	for row in range(3):
		for piece in _view.find_children("Basalt_%d_*" % row, "MeshInstance3D", true, false):
			_remote.append([piece, [30.0, 46.0, 68.0][row], рух_скель[row]])
	for id in ["Headland", "Lighthouse"]:
		for piece in _view.find_children(id, "MeshInstance3D", true, false):
			_remote.append([piece, 192.0, рух_далекого_берега])

## The eye goes only part of the way with the player, for the sake of the
## canyon. Whatever lies far behind it makes up the rest here, so that distant
## things hardly stir while the magnet swings from side to side.
func present(camera: Vector2, phase: float, time: float) -> void:
	if life != null:
		var aside := camera.x - (_width - State.VIEW.x) * .5
		for item in _remote:
			var shrink: float = DISTANCE / (DISTANCE + item[1])
			var seen := 1.0 - паралакс * (1.0 - shrink)
			(item[0] as Node3D).position.x = aside * PX * (seen - item[2]) / shrink
		life.sky_shift = aside * (1.0 - рух_неба)
		_shafts.material.set_shader_parameter("shift", aside * (1.0 - рух_променів))
		for paint in _paints:
			paint.set_shader_parameter("follow", aside * PX * (1.0 - паралакс))
	super.present(camera, phase, time)

class OceanWeather extends Life:
	func build(renderer: Node2D, state: State, camera: Camera3D) -> void:
		_renderer = renderer
		_state = state
		_camera = camera
		_build_weather(state.world_extent().x * PX)
		_wall = _paint(preload("res://scripts/wreckwater_distance.gdshader"))
		_wall.set_shader_parameter("far_life", Water.FAR_LIFE)
		_wall.set_shader_parameter("far_landscape", Water.FAR_LANDSCAPE)
		var sheet := QuadMesh.new()
		sheet.size = Vector2(900, 640)
		var distance := _piece(sheet, _wall, false)
		distance.position = Vector3(70, -280, -96)
		_sea.position.y = 0.0
		_sea_paint.set_shader_parameter("offshore", true)

	func present(view: Rect2, phase: float) -> void:
		_wall.set_shader_parameter("camera", view.position)
		_start(_state.phase)
		_wall.set_shader_parameter("sea_time", _state.phase)
		var above := view.position.y < State.SURFACE + 8.0
		for thing in _heaven:
			thing.visible = above
		_sea.visible = above
		if not above:
			_sun.hide()
			_moon.hide()
			return
		_present_sky(phase, _state.phase)
		_sea_paint.set_shader_parameter("ocean_motion", SeaMotion.field(_state.phase))
		_sea_paint.set_shader_parameter("swell_parameters", _renderer.boat_wave_parameters())
		_sea_paint.set_shader_parameter("lift", _renderer.surface_view.sea_lift())
