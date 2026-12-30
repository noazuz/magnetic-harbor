extends "res://scripts/bay_3d_view.gd"
## The open sea: no shore, no rock, only water and sky to the horizon. Nothing
## here is a model; the ocean, the weather and the deep are grown in code.
const SeaMotion = preload("res://scripts/boat_sea_motion.gd")
const Water = preload("res://scripts/wreckwater_environment.gd")

## Яку частку руху камери вбік видно в небі: 0 — стоїть на екрані.
@export_range(0.0, 1.0, .01) var рух_неба: float = .03
## Рядок сцени, на якому лежить горизонт.
@export_range(0.0, 80.0, 1.0, "suffix:пкс") var горизонт: float = 30.0

var _width: float

func _ready() -> void:
	active = увімкнено and усе_в_3d

func _eye_home() -> float:
	return _width * .5 * PX

## The eye keeps its height over the waves until they leave the frame, then
## sinks together with the magnet.
func _eye_y(camera_y: float) -> float:
	var dive := maxf(0.0, camera_y - State.SURFACE)
	return (State.SURFACE - горизонт) * PX - dive * PX - 22.0 * smoothstep(0.0, 400.0, dive)

func bring_to_life(renderer: Node2D, state: State) -> void:
	if not active: return
	if life == null:
		_width = state.world_extent().x
		_build_stage()
		_sun.shadow_enabled = false
		_below = _picture(self, -20)
		_above = _picture(self, -20)
		life = OpenOcean.new()
		_view.add_child(life)
		life.gull_pace = швидкість_чайок
		life.level = горизонт
		life.build(renderer, state, _camera)
		_sea = life._sea
	var surface := get_parent().get_node("Surface")
	for layer in ["Sky", "Shore", "Weather", "ShoreWeather", "SeaSurface", "DayNightCycle/Sun", "DayNightCycle/Moon", "DayNightCycle/Stars"]:
		surface.get_node(layer).hide()
	_shown = Vector3(INF, INF, INF)

func present(camera: Vector2, phase: float, time: float) -> void:
	if not active or life == null or not is_visible_in_tree(): return
	var view := Vector2(State.VIEW)
	var cut := clampf(_sky_edge - camera.y, 0.0, view.y)
	_above.visible = cut > 0.0
	_above.position = camera
	_above.region_rect = Rect2(0, 0, view.x * деталізація, cut * деталізація)
	_below.position = camera + Vector2(0, cut)
	_below.region_rect = Rect2(0, cut * деталізація, view.x * деталізація, (view.y - cut) * деталізація)
	var pose := Vector3(camera.x, camera.y, phase * 900.0)
	# A paused game needs no new picture; on deck half the frames are enough.
	var still: bool = life.at_rest() and camera.distance_to(Vector2(_shown.x, _shown.y)) < .001 and absf(pose.z - _shown.z) < 1.0
	if still and time >= _drawn_at and time - _drawn_at < .9 / частота_сцени: return
	_shown = pose
	_drawn_at = time
	_aim(camera, view, _camera, _eye_home(), паралакс)
	_light(phase)
	life.sky_shift = (camera.x - (_width - view.x) * .5) * (1.0 - рух_неба)
	life.present(Rect2(camera, view), phase)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE

class OpenOcean extends Life:
	const WATER = preload("res://scripts/open_sea_water.gdshader")
	const HEAVEN = preload("res://scripts/open_sea_sky.gdshader")
	const DEEP = preload("res://scripts/open_sea_depths.gdshader")
	const RAIN = preload("res://scripts/open_sea_rain.gdshader")
	const SPRAY := 90
	var level := 30.0
	var _deck: ShaderMaterial
	var _curtains: Array[MeshInstance3D] = []

	func build(renderer: Node2D, state: State, camera: Camera3D) -> void:
		_renderer = renderer
		_state = state
		_camera = camera
		_width = state.world_extent().x * PX
		gull_rise = 66.0
		var billows := _billows()
		_gulls = _crowd(Models.gull(), _object({"flap": .55, "grime": 0.0, "drown": 0.0}), GULLS, false)
		_build_air(billows)
		_build_ocean(billows)
		_wall = _paint(DEEP)
		_clocks.append(_wall)
		_wall.set_shader_parameter("far_life", Water.FAR_LIFE)
		_wall.set_shader_parameter("centre", (state.world_extent().x - State.VIEW.x) * .5)
		var sheet := QuadMesh.new()
		sheet.size = Vector2(1100, 1000)
		var deep := _piece(sheet, _wall, false)
		# Just in front of the first wave, so its edge is the edge of the sea.
		deep.position = Vector3(_width * .5, -480, -.02)
		_wall.render_priority = 3
		for i in range(4):
			var paint := _paint(RAIN)
			_clocks.append(paint)
			paint.set_shader_parameter("density", [1.0, .8, .62, .46][i])
			paint.render_priority = 2
			var veil := QuadMesh.new()
			veil.size = Vector2(500, 120)
			var curtain := _piece(veil, paint, false)
			curtain.position = Vector3(_width * .5, 58, [-1.5, -11.0, -27.0, -58.0][i])
			_curtains.append(curtain)
		var drop := SphereMesh.new()
		drop.radius = 1.0
		drop.height = 2.0
		drop.radial_segments = 8
		drop.rings = 4
		var mist := _paint(PUFF)
		mist.set_shader_parameter("sharp", 0.0)
		mist.render_priority = 1
		_puffs = _crowd(drop, mist, SPRAY, false)

	func _build_air(billows: Texture2D) -> void:
		_sky_paint = _paint(HEAVEN)
		_sky_paint.set_shader_parameter("level", level)
		_clocks.append(_sky_paint)
		var sheet := QuadMesh.new()
		sheet.size = Vector2(6000, 1500)
		var sky := _piece(sheet, _sky_paint, false)
		sky.position = Vector3(_width * .5, 700, -1550)
		var cover := Shader.new()
		cover.code = HEAVEN.code.replace("shadows_disabled;", "shadows_disabled;\n#define CLOUDS")
		_deck = _paint(cover)
		_deck.set_shader_parameter("level", level)
		_deck.set_shader_parameter("billows", billows)
		_deck.render_priority = -1
		_clocks.append(_deck)
		var clouds := _piece(sheet, _deck, false)
		clouds.position = Vector3(_width * .5, 700, -1300)
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.radial_segments = 40
		ball.rings = 20
		var gold := _paint(ORB)
		gold.render_priority = -2
		_sun = _piece(ball, gold, false)
		var stone := _paint(ORB)
		stone.render_priority = -2
		stone.set_shader_parameter("is_moon", true)
		_moon = _piece(ball, stone, false)
		# The shared sky code also speaks to a cloud sheet; ours is told below.
		_cloud_paint = ShaderMaterial.new()
		_heaven = [sky, clouds, _hosts[_gulls]]

	## Rows crowd together near the boat and spread out towards the horizon.
	func _build_ocean(billows: Texture2D) -> void:
		_sea_paint = _paint(WATER)
		_clocks.append(_sea_paint)
		_sea_paint.set_shader_parameter("billows", billows)
		_sea_paint.set_shader_parameter("ripples", _ripples())
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var columns := 150
		var rows := 74
		var depths: Array[float] = []
		for row in range(rows): depths.append(.42 * row + 1450.0 * pow(float(row) / (rows - 1), 5.2))
		# Far rows first: a wave is painted over whatever it hides.
		for row in range(rows - 1, -1, -1):
			for i in range(columns + 1):
				tool.set_normal(Vector3.UP)
				tool.add_vertex(Vector3(-1.0 + 2.0 * i / columns, 0, -depths[row]))
		var wide := columns + 1
		for row in range(rows - 1):
			for i in range(columns):
				var a := row * wide + i
				for index in [a, a + wide, a + 1, a + 1, a + wide, a + wide + 1]: tool.add_index(index)
		_sea = _piece(tool.commit(), _sea_paint, false)
		_sea_paint.render_priority = 0
		_sea.custom_aabb = AABB(Vector3(-400, -20, -1600), Vector3(1200, 60, 1620))

	func _ripples() -> Texture2D:
		var noise := FastNoiseLite.new()
		noise.seed = 77
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = .021
		noise.fractal_octaves = 4
		var picture := noise.get_seamless_image(256, 256)
		picture.convert(Image.FORMAT_RGBA8)
		picture.bump_map_to_normal_map(5.0)
		picture.generate_mipmaps(true)
		return ImageTexture.create_from_image(picture)

	func _start(now: float) -> void:
		_step = clampf(now - _last, 0.0, .1) if _last >= 0.0 else 0.0
		_last = now
		for paint in _clocks:
			paint.set_shader_parameter("sea_time", now)
			paint.set_shader_parameter("eye", _camera.position)
		_puff_count = 0

	func present(view: Rect2, phase: float) -> void:
		var now := _state.phase
		_start(now)
		var storm: float = _renderer.expedition.storm
		var flash: float = _renderer.expedition.lightning()
		var altitude := sin(TAU * phase)
		var day := smoothstep(-.16, .30, altitude)
		for paint in [_wall, _sea_paint, _sky_paint, _deck] + _curtains.map(func(c): return c.material_override):
			paint.set_shader_parameter("storm", storm)
			paint.set_shader_parameter("flash", flash)
			paint.set_shader_parameter("day", day)
		_wall.set_shader_parameter("camera", view.position)
		var above := view.position.y < State.SURFACE + 8.0
		for thing in _heaven: thing.visible = above
		for curtain in _curtains: curtain.visible = above and storm > .02
		_sea.visible = above
		_puffs.visible_instance_count = 0
		if not above:
			_sun.hide()
			_moon.hide()
			return
		_present_sky(phase, now)
		_present_weather(phase, storm, flash)
		_present_ocean(day, storm)
		if storm > .15: _present_spray(view, now, storm)
		_puffs.visible_instance_count = _puff_count

	func _present_weather(phase: float, storm: float, flash: float) -> void:
		var clock = day_clock()
		var dusk := 1.0 - smoothstep(0.0, .26, absf(sin(TAU * phase)))
		_sky_paint.set_shader_parameter("dusk", dusk)
		for id in ["tint", "shift", "sun_at", "moon_at", "sun", "moon"]:
			_deck.set_shader_parameter(id, _sky_paint.get_shader_parameter(id))
		_deck.set_shader_parameter("dusk", dusk)
		_deck.set_shader_parameter("bolt", smoothstep(.22, .6, flash))
		_deck.set_shader_parameter("bolt_at", (_width / PX - State.VIEW.x) * .5 + State.VIEW.x * (.12 + .76 * _renderer.expedition.bolt_place()))
		# Clouds close over the sun, and birds know better than to stay.
		var clear := 1.0 - smoothstep(.15, .7, storm)
		_orb(_sun, clock.sun.position + Vector2(sky_shift, 0), 13.5, clock.sun.self_modulate.a * clear)
		_orb(_moon, clock.moon.position + Vector2(sky_shift, 0), 9.5, clock.moon.self_modulate.a * clear)
		_hosts[_gulls].visible = storm < .35

	func _present_ocean(day: float, storm: float) -> void:
		var tint: Color = day_clock().sky.self_modulate
		var low := Color(.90, .765, .69) * tint
		var high := Color(.42, .53, .70) * tint
		var dim := clampf(tint.g * 1.05, .52, 1.0)
		_sea_paint.set_shader_parameter("horizon", low.lerp(Color(.235, .27, .30) * dim, storm))
		_sea_paint.set_shader_parameter("zenith", high.lerp(Color(.17, .20, .235) * dim, storm))
		for paint in [_sea_paint, _wall]:
			paint.set_shader_parameter("ocean_motion", SeaMotion.field(_state.phase))
			paint.set_shader_parameter("swell_parameters", _renderer.boat_wave_parameters())
			paint.set_shader_parameter("lift", _renderer.surface_view.sea_lift())

	## Wind tears the tops off the waves and throws them down the sea.
	func _present_spray(view: Rect2, now: float, storm: float) -> void:
		var swell: Vector2 = _renderer.boat_wave_parameters()
		var field := SeaMotion.field(now)
		var lift: float = _renderer.surface_view.sea_lift()
		for i in range(SPRAY):
			var life_time := .8 + .5 * fposmod(i * .618, 1.0)
			var beat := now / life_time + i * .377
			var turn := floorf(beat)
			var u := beat - turn
			var chance := fposmod(sin(turn * 12.99 + i * 78.23) * 43758.5, 1.0)
			var born := now - u * life_time
			var x := view.position.x - 30.0 + chance * (view.size.x + 40.0)
			var tide := SeaMotion.height(x, born, swell.x, swell.y, field)
			var top := -SeaMotion.sea_line(tide, lift) - lift
			if top < swell.y * 1.5: continue
			var push := fposmod(chance * 37.7, 1.0)
			var spot := Vector2(x + u * (26.0 + 46.0 * push), State.SURFACE - lift - top - 9.0 * push * sin(PI * minf(1.0, u * 1.3)) + 13.0 * u * u)
			_puff(spot, .4, .5 + 1.7 * push * (.5 + u), Color(.86, .92, .93, .62 * storm * (1.0 - u)))
