extends "res://scripts/bay_3d_view.gd"
## The open sea: no shore, only water and sky to the horizon, and sunken
## mountains far below (tools/open_sea_terrain.mjs). The ocean, the weather and
## the deep are grown in code.
const ISLET = preload("res://scripts/open_sea_islet.gdshader")
const ROCK = preload("res://scripts/open_sea_rock.gdshader")
const SMOKE = preload("res://scripts/open_sea_smoke.gdshader")
const SeaMotion = preload("res://scripts/boat_sea_motion.gd")
const Water = preload("res://scripts/wreckwater_environment.gd")

## Яку частку руху камери вбік видно в небі: 0 — стоїть на екрані.
@export_range(0.0, 1.0, .01) var рух_неба: float = .03
## Рядок сцени, на якому лежить горизонт.
@export_range(0.0, 80.0, 1.0, "suffix:пкс") var горизонт: float = 30.0

## Модель дна: гори Open Sea або острівці; порожньо — сама вода.
@export_file("*.glb") var рельєф: String = "res://art/models/open_sea.glb"
## Русалка та міни печер живуть лише в Open Sea.
@export var мешканці_печер: bool = true

const AbyssProps = preload("res://scripts/abyss_props.gd")
## The living islet, its chains and the rubble: only in the last sea.
var _props: AbyssProps
const MERMAID := "res://art/models/mermaid.glb"
const MERMAID_SKIN = preload("res://scripts/open_sea_mermaid.gdshader")
var _mermaid: Node3D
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
		_raise_terrain()
		if мешканці_печер:
			_invite_mermaid()
			_lay_mines()
	var surface := get_parent().get_node("Surface")
	for layer in ["Sky", "Shore", "Weather", "ShoreWeather", "SeaSurface", "DayNightCycle/Sun", "DayNightCycle/Moon", "DayNightCycle/Stars"]:
		surface.get_node(layer).hide()
	_shown = Vector3(INF, INF, INF)

## The mountains come after the sheet of water, which knows no depth.
func _raise_terrain() -> void:
	if not ResourceLoader.exists(рельєф): return
	var land: Node3D = (load(рельєф) as PackedScene).instantiate()
	_view.add_child(land)
	_bumps = life.stone_bumps() as Texture2D
	var airy := not land.find_children("Islet_*", "MeshInstance3D", true, false).is_empty()
	paint_land(land, airy)
	_dress(land)

var _bumps: Texture2D

func stage() -> SubViewport:
	return _view

## Where a point of the 3D sea is seen, in pixels of the game.
func on_screen(point: Vector3) -> Vector2:
	var view := Vector2(State.VIEW)
	var camera: Vector2 = life._state.camera_offset
	var eye := Vector2(lerpf(_eye_home(), (camera.x + view.x * .5) * PX, паралакс), _eye_y(camera.y))
	var seen := eye + (Vector2(point.x, point.y) - eye) * DISTANCE / (DISTANCE - point.z)
	return Vector2(seen.x / PX, State.SURFACE - seen.y / PX)

## Gives every piece of a landscape its shader; returns the new materials.
func paint_land(land: Node3D, airy: bool) -> Array[ShaderMaterial]:
	var paints: Dictionary = {}
	var bumps := _bumps
	for node in land.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var old := piece.mesh.surface_get_material(0) as BaseMaterial3D
		# Only rock that breaks the surface has to know where the water ends.
		var shore := airy and old.resource_name == "rock" and piece.get_aabb().end.y > -2.0
		var kind := old.resource_name + ("_shore" if shore else "")
		if not paints.has(kind):
			var paint := ShaderMaterial.new()
			paint.render_priority = 4
			paint.set_shader_parameter("bumps", bumps)
			paint.set_shader_parameter("grain", old.albedo_texture)
			paint.set_shader_parameter("sway", 1.0 if old.resource_name == "leaf" else 0.0)
			paint.set_shader_parameter("rough", 1.0 if old.resource_name == "rock" else 0.0)
			paint.set_shader_parameter("ember", .85 if old.resource_name == "glow" else 0.0)
			paints[kind] = paint
			if old.resource_name in ["islet", "grass"]:
				paint.render_priority = 0
				paint.shader = ISLET
				life.join_islets(paint)
			else:
				life.join_land(paint, shore)
		if old.resource_name in ["islet", "grass"]: life.join_air(piece)
		piece.set_surface_override_material(0, paints[kind])
	var all: Array[ShaderMaterial] = []
	all.assign(paints.values())
	return all

## What of a rock stands in the air is drawn a second time, as an islet.
func paint_back(land: Node3D) -> Array[ShaderMaterial]:
	var paint := ShaderMaterial.new()
	paint.shader = ISLET
	paint.set_shader_parameter("bumps", _bumps)
	for node in land.find_children("Rock_*", "MeshInstance3D", true, false):
		var under := node as MeshInstance3D
		var old := under.mesh.surface_get_material(0) as BaseMaterial3D
		paint.set_shader_parameter("grain", old.albedo_texture)
		var back := MeshInstance3D.new()
		back.mesh = _dry_part(under)
		back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if back.mesh.get_surface_count() == 0:
			back.free()
			continue
		land.add_child(back)
		back.transform = under.transform
		life.join_air(back)
		back.set_surface_override_material(0, paint)
	life.join_islets(paint)
	return [paint]

## Only the triangles that may ever come out of the water: the back, and the tail
## that swings. The rest would be thrown away pixel by pixel.
const WET := -12.0
const TAIL := -12.0
static func _dry_part(rock: MeshInstance3D) -> ArrayMesh:
	var all := rock.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = all[Mesh.ARRAY_VERTEX]
	var order := PackedInt32Array()
	var was: Variant = all[Mesh.ARRAY_INDEX]
	var count: int = was.size() if was != null else points.size()
	for i in range(0, count, 3):
		var keep := false
		for k in range(i, i + 3):
			var n: int = was[k] if was != null else k
			var at := rock.transform * points[n]
			keep = keep or at.y > WET or at.x < TAIL
		if not keep: continue
		for k in range(i, i + 3): order.append(was[k] if was != null else k)
	all[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	if not order.is_empty(): mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	return mesh

func _dress(land: Node3D) -> void:
	var bumps := _bumps
	var moorings := land.find_children("Buoy_*", "Node3D", true, false)
	if not moorings.is_empty(): life.moor_buoys(moorings.map(func(n): return n.position), bumps)
	var column := QuadMesh.new()
	column.size = Vector2(9, 22)
	for vent in land.find_children("Vent_*", "Node3D", true, false):
		var smoke := ShaderMaterial.new()
		smoke.shader = SMOKE
		smoke.render_priority = 5
		smoke.set_shader_parameter("bumps", bumps)
		smoke.set_shader_parameter("own", vent.position.x)
		life.join_smoke(smoke)
		var plume := MeshInstance3D.new()
		plume.mesh = column
		plume.material_override = smoke
		plume.position = Vector3(0, 10.6, 0)
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vent.add_child(plume)

## She floats in the great hall of the labyrinth, in front of its far wall.
func _invite_mermaid() -> void:
	if not ResourceLoader.exists(MERMAID): return
	_mermaid = (load(MERMAID) as PackedScene).instantiate()
	_view.add_child(_mermaid)
	for node in _mermaid.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.extra_cull_margin = 4.0
		var paint := ShaderMaterial.new()
		paint.shader = MERMAID_SKIN
		paint.render_priority = 5
		paint.set_shader_parameter("hair", 1.0 if node.name == "Hair" else 0.0)
		life.join_smoke(paint)
		piece.set_surface_override_material(0, paint)

func _present_mermaid(camera: Vector2, time: float) -> void:
	if _mermaid == null: return
	var state = life._state
	var at: Vector2 = state.mermaid.tuning.місце
	_mermaid.visible = state.mermaid.here() and Rect2(camera, State.VIEW).grow(160.0).has_point(at)
	if not _mermaid.visible: return
	var place: Vector2 = state.mermaid.place()
	# She turns towards the magnet that has come to see her.
	var look := clampf((state.hook.x - at.x) / 120.0, -1.0, 1.0)
	_mermaid.position = Vector3(place.x * PX, (State.SURFACE - place.y) * PX, -2.6)
	_mermaid.rotation = Vector3(.03 * sin(time * .6), look * .38, .035 * sin(time * .47))
	_mermaid.scale = Vector3.ONE * state.mermaid.tuning.зріст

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
	# Asked twice within one frame: the picture is already ordered.
	if time == _drawn_at and pose == _shown: return
	# A paused game needs no new picture; on deck half the frames are enough.
	var still: bool = life.at_rest() and camera.distance_to(Vector2(_shown.x, _shown.y)) < .001 and absf(pose.z - _shown.z) < 1.0
	if still and time >= _drawn_at and time - _drawn_at < .9 / частота_сцени: return
	_shown = pose
	_drawn_at = time
	_aim(camera, view, _camera, _eye_home(), паралакс)
	_light(phase)
	life.sky_shift = (camera.x - (_width - view.x) * .5) * (1.0 - рух_неба)
	_present_mermaid(camera, life._state.phase)
	_present_mines(camera)
	var abyss = life._renderer.expedition.abyss
	if abyss != null and not мешканці_печер:
		if _props == null:
			_props = AbyssProps.new()
			_props.build(self, _view, abyss)
		_props.present(camera, life._state.phase, abyss)
	life.present(Rect2(camera, view), phase)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE

## Horned iron on a chain. A few bodies are enough: they follow the picture.
const MINES := 8
var _mines: Array[MeshInstance3D] = []
var _chains: Array[MeshInstance3D] = []

func _lay_mines() -> void:
	var body := Mine.body()
	var link := Mine.links()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://scripts/open_sea_mine.gdshader")
	paint.render_priority = 5
	for i in range(MINES):
		for kind in range(2):
			var piece := MeshInstance3D.new()
			piece.mesh = [body, link][kind]
			piece.material_override = paint
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piece.hide()
			_view.add_child(piece)
			[_mines, _chains][kind].append(piece)

func _present_mines(camera: Vector2) -> void:
	if _mines.is_empty(): return
	var frame := Rect2(camera, State.VIEW).grow(40.0)
	var used := 0
	for mine in life._renderer.expedition.dangers.mines:
		if used == MINES: break
		var root: Vector2 = mine.home + Vector2(0, mine.chain)
		if mine.gone or not (frame.has_point(mine.pos) or frame.has_point(root) or frame.has_point(mine.home.lerp(root, .5))): continue
		var at := Vector3(mine.pos.x * PX, (State.SURFACE - mine.pos.y) * PX, -.4)
		var foot := Vector3(root.x * PX, (State.SURFACE - root.y) * PX, -1.6)
		foot += (foot - at).normalized() * .8
		_mines[used].transform = Transform3D(Basis.from_euler(Vector3(.25, mine.phase + mine.pos.x * .02, (mine.pos.x - mine.home.x) * .05)), at)
		var way := foot - at
		_chains[used].transform = Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())).scaled_local(Vector3(1, way.length() / Mine.LENGTH, 1)), at)
		used += 1
	for i in range(MINES):
		_mines[i].visible = i < used
		_chains[i].visible = i < used

class Mine:
	const Build = preload("res://scripts/bay_3d_models.gd")
	const LENGTH := 10.0

	static func body() -> ArrayMesh:
		var b = Build.Builder.new()
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.radial_segments = 22
		ball.rings = 11
		b.add(ball, func(p: Vector3): return Color("4b4a45").lerp(Color("8a5132"), clampf(.5 + .5 * sin(p.x * 4.1 + p.y * 2.7) * cos(p.z * 3.7 - p.y * 1.9), 0.0, 1.0) * .75), .3)
		b.add(Buoy._drum(1.03, 1.03, .16, 22), Color("5d5a50"), .5)
		for i in range(8):
			var a := TAU * i / 8.0
			b.add(Buoy._drum(.05, .05, .24, 6), Color("a08c5c"), .6, Vector3(cos(a), 0, sin(a)) * 1.02)
		# Horns: brass caps on lead stubs, all round.
		for tier in [[.92, 1, 0.0], [.45, 5, 0.0], [-.30, 6, .5], [-.80, 3, .2]]:
			for i in range(tier[1]):
				var a: float = TAU * (i + tier[2]) / tier[1]
				var y: float = tier[0]
				var out := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y)).normalized()
				var turn := Quaternion(Vector3.UP, out).get_euler()
				b.add(Buoy._drum(.12, .17, .34, 8), Color("3a3c3a"), .3, out * 1.1, turn)
				b.add(Buoy._drum(.03, .12, .20, 8), Color("c89a4c"), .7, out * 1.34, turn)
		return b.finish()

	static func links() -> ArrayMesh:
		var b = Build.Builder.new()
		var ring := TorusMesh.new()
		ring.inner_radius = .10
		ring.outer_radius = .20
		ring.rings = 8
		ring.ring_segments = 5
		var count := 26
		for i in range(count):
			b.add(ring, Color("6a5a48") if i % 3 else Color("7d4c30"), .3, Vector3(0, 1.0 + (LENGTH - 1.0) * (i + .5) / count, 0), Vector3(PI * .5, PI * .5 * (i % 2), 0), Vector3(1, 1, 1.25))
		return b.finish()

class OpenOcean extends Life:
	const WATER = preload("res://scripts/open_sea_water.gdshader")
	const HEAVEN = preload("res://scripts/open_sea_sky.gdshader")
	const DEEP = preload("res://scripts/open_sea_depths.gdshader")
	const RAIN = preload("res://scripts/open_sea_rain.gdshader")
	const SPRAY := 90
	var level := 30.0
	var _deck: ShaderMaterial
	var _curtains: Array[MeshInstance3D] = []
	var _land: Array[ShaderMaterial] = []
	var _islets: Array[ShaderMaterial] = []
	var _sheet: MeshInstance3D
	## Rock drawn over the near sheet of water, and the faster solid kind which
	## hides the water behind it. The second serves whenever no wave is in sight.
	var _veiled: Shader
	var _solid_rock: Shader
	var _shore_rock: Shader
	var _shores: Array[ShaderMaterial] = []
	var _dived := false
	var _buoys: Array[Buoy] = []

	func join_land(paint: ShaderMaterial, shore: bool = false) -> void:
		if _veiled == null:
			_solid_rock = ROCK
			_veiled = Shader.new()
			_veiled.code = ROCK.code.replace("cull_disabled;", "cull_disabled, depth_draw_always;\n#define VEILED")
			# Compiled with the location, not in the middle of the first dive.
			var early := _paint(ROCK)
			var speck := _piece(QuadMesh.new(), early, false)
			speck.position = Vector3(_width * .5, 30, -1590)
			_heaven.append(speck)
		if shore:
			if _shore_rock == null:
				_shore_rock = Shader.new()
				_shore_rock.code = _veiled.code.replace("#define VEILED", "#define VEILED\n#define SHALLOWS")
			paint.shader = _shore_rock
			_shores.append(paint)
		else: paint.shader = _veiled
		_land.append(paint)
		_clocks.append(paint)

	## The dry half of the islets: shown with the sky, gone under water.
	func join_islets(paint: ShaderMaterial) -> void:
		_islets.append(paint)
		_clocks.append(paint)

	func join_air(piece: MeshInstance3D) -> void:
		_heaven.append(piece)

	## Six buoys ride the swell; each lamp keeps its own rhythm after dusk.
	func moor_buoys(places: Array, bumps: Texture2D) -> void:
		var body := _object({"drown": 0.0, "grime": .55})
		var wet := ShaderMaterial.new()
		wet.render_priority = 4
		wet.set_shader_parameter("bumps", bumps)
		wet.set_shader_parameter("rough", 0.0)
		join_land(wet)
		var link := Buoy.rope()
		for i in range(places.size()):
			var one := Buoy.new()
			one.anchor = places[i]
			one.lamp = [Color(1.0, .34, .22), Color(1.0, .80, .42), Color(.42, 1.0, .62)][i % 3]
			one.float_ = _piece(Buoy.model([Color("b2463a"), Color("d09a3e"), Color("3d8a72")][i % 3]), body, false)
			one.belly = _piece(Buoy.keel(), wet, false)
			one.chain = _piece(link, wet, false)
			var glow := ShaderMaterial.new()
			glow.shader = preload("res://scripts/open_sea_lamp.gdshader")
			glow.set_shader_parameter("ink", Vector3(one.lamp.r, one.lamp.g, one.lamp.b))
			var pane := QuadMesh.new()
			pane.size = Vector2(13, 13)
			one.halo = _piece(pane, glow, false)
			_buoys.append(one)

	func _present_buoys(view: Rect2, now: float, day: float, storm: float) -> void:
		var swell: Vector2 = _renderer.boat_wave_parameters()
		var field := SeaMotion.field(now)
		var lift: float = _renderer.surface_view.sea_lift()
		var middle := (view.position.x + view.size.x * .5) * PX
		for i in range(_buoys.size()):
			var one := _buoys[i]
			var near := absf(one.anchor.x - middle) < 52.0
			for part in [one.float_, one.belly, one.chain, one.halo]: part.visible = near
			if not near: continue
			var x: float = one.anchor.x * 10.0 + one.anchor.z * 5.2
			var level_at := func(at: float) -> float: return -SeaMotion.sea_line(SeaMotion.height(at, now, swell.x, swell.y, field), lift) * PX
			var y: float = level_at.call(x)
			var lean := clampf(atan((level_at.call(x + 14.0) - level_at.call(x - 14.0)) / 2.8) * .8 + .07 * sin(now * 1.3 + i * 2.1), -.5, .5)
			var pose := Transform3D(Basis(Vector3.BACK, lean) * Basis(Vector3.RIGHT, .05 * sin(now * 1.1 + i)) * Basis(Vector3.UP, sin(now * .11 + i) * 1.4), Vector3(one.anchor.x, y - .15, one.anchor.z))
			one.float_.transform = pose
			one.belly.transform = pose
			var top := pose * Vector3(0, -2.5, 0)
			var way := top - one.anchor
			one.chain.transform = Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())).scaled_local(Vector3(1, way.length(), 1)), (top + one.anchor) * .5)
			var dark := maxf(1.0 - day, storm * .75)
			var beat := fposmod(now * .42 + i * .37, 1.0)
			var blink := smoothstep(0.0, .06, beat) * (1.0 - smoothstep(.20, .38, beat)) * smoothstep(.15, .5, dark)
			one.halo.visible = blink > .01
			one.halo.position = pose * Vector3(0, 5.05, 0)
			(one.halo.material_override as ShaderMaterial).set_shader_parameter("power", blink)

	func _present_gulls(now: float) -> void:
		super(now)
		# The sea is wide: birds beyond the frame come back on its other side.
		var middle := _camera.position.x
		for i in range(GULLS):
			var pose := _gulls.get_instance_transform(i)
			pose.origin.x = middle + wrapf(pose.origin.x - middle, -88.0, 88.0)
			_gulls.set_instance_transform(i, pose)

	func join_smoke(paint: ShaderMaterial) -> void:
		_clocks.append(paint)

	## Cracks and grit of broken stone: slopes in the colours, height in alpha.
	func stone_bumps() -> Texture2D:
		var noise := FastNoiseLite.new()
		noise.seed = 4107
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = .013
		noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		noise.fractal_octaves = 5
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = 22.0
		var height := noise.get_seamless_image(256, 256)
		var picture: Image = height.duplicate()
		picture.convert(Image.FORMAT_RGBA8)
		picture.bump_map_to_normal_map(7.0)
		picture.convert(Image.FORMAT_RGBA8)
		height.convert(Image.FORMAT_L8)
		var bytes := picture.get_data()
		var levels := height.get_data()
		for i in range(levels.size()): bytes[i * 4 + 3] = levels[i]
		picture = Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, bytes)
		picture.generate_mipmaps()
		return ImageTexture.create_from_image(picture)

	## Deep down the water steps back behind every mountain.
	func _dive(deep: bool) -> void:
		if deep == _dived or _veiled == null: return
		_dived = deep
		for paint in _land: paint.shader = _solid_rock if deep else (_shore_rock if paint in _shores else _veiled)
		_sheet.position = Vector3(_width * .5, 0, -1250) if deep else Vector3(_width * .5, -480, -.02)
		_sheet.scale = Vector3.ONE * (22.0 if deep else 1.0)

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
		_sheet = _piece(sheet, _wall, false)
		# Just in front of the first wave, so its edge is the edge of the sea.
		_sheet.position = Vector3(_width * .5, -480, -.02)
		_wall.render_priority = 3
		for i in range(4):
			var paint := _paint(RAIN)
			_clocks.append(paint)
			paint.set_shader_parameter("density", [1.0, .8, .62, .46][i])
			paint.render_priority = 2
			var veil := QuadMesh.new()
			veil.size = Vector2(_width + 260.0, 120)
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
		for crowd in [_puffs, _gulls]: crowd.custom_aabb = AABB(Vector3(-200, -80, -1400), Vector3(_width + 400.0, 400, 1420))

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
		_sea.custom_aabb = AABB(Vector3(-900, -20, -1600), Vector3(_width + 1800.0, 60, 1620))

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
		for paint in [_wall, _sea_paint, _sky_paint, _deck] + _land + _islets + _curtains.map(func(c): return c.material_override):
			paint.set_shader_parameter("storm", storm)
			paint.set_shader_parameter("flash", flash)
			paint.set_shader_parameter("day", day)
		_wall.set_shader_parameter("camera", view.position)
		var above := view.position.y < State.SURFACE + 8.0
		for thing in _heaven: thing.visible = above
		for curtain in _curtains: curtain.visible = above and storm > .02
		_sea.visible = above
		_dive(not above)
		for one in _buoys:
			if not above:
				for part in [one.float_, one.belly, one.chain, one.halo]: part.hide()
		_puffs.visible_instance_count = 0
		if not above:
			_sun.hide()
			_moon.hide()
			return
		_present_sky(phase, now)
		_present_weather(phase, storm, flash)
		_present_ocean(day, storm)
		if storm > .15: _present_spray(view, now, storm)
		_present_buoys(view, now, day, storm)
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
		for paint in [_sea_paint] + _islets: paint.set_shader_parameter("horizon", low.lerp(Color(.235, .27, .30) * dim, storm))
		_sea_paint.set_shader_parameter("zenith", high.lerp(Color(.17, .20, .235) * dim, storm))
		for paint in [_sea_paint, _wall] + _islets + _shores:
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

## A riveted steel buoy with a lamp cage, and the ballast it carries below.
class Buoy:
	const Build = preload("res://scripts/bay_3d_models.gd")
	var anchor := Vector3.ZERO
	var lamp := Color.WHITE
	var float_: MeshInstance3D
	var belly: MeshInstance3D
	var chain: MeshInstance3D
	var halo: MeshInstance3D

	static func _drum(top: float, bottom: float, height: float, sides: int = 18) -> CylinderMesh:
		var drum := CylinderMesh.new()
		drum.top_radius = top
		drum.bottom_radius = bottom
		drum.height = height
		drum.radial_segments = sides
		drum.rings = 1
		return drum

	static func model(ink: Color) -> ArrayMesh:
		var b = Build.Builder.new()
		var pale := Color("d9d2bd")
		b.add(_drum(1.75, 1.75, 1.3), ink, .35, Vector3(0, .35, 0))
		b.add(_drum(1.86, 1.86, .22), Build.IRON, .4, Vector3(0, 1.0, 0))
		b.add(_drum(1.86, 1.86, .22), Build.IRON, .4, Vector3(0, -.3, 0))
		b.add(_drum(.95, 1.75, .55), pale, .3, Vector3(0, 1.35, 0))
		b.add(_drum(.62, .95, 1.1), ink, .3, Vector3(0, 2.1, 0))
		for i in range(4):
			var a := TAU * i / 4.0 + .4
			var foot := Vector3(cos(a) * 1.15, 1.4, sin(a) * 1.15)
			var head := Vector3(cos(a) * .52, 4.4, sin(a) * .52)
			b.add(Build._pipe([foot, head], .09, 6), Build.IRON, .4)
			b.add(Build._pipe([head, Vector3(cos(a) * .5, 5.5, sin(a) * .5)], .06, 6), Build.BRASS, .5)
		b.add(_drum(.72, .72, .16), Build.BRASS, .6, Vector3(0, 4.45, 0))
		b.add(_drum(.34, .34, .9, 10), Color("ffe2a4"), .8, Vector3(0, 5.0, 0))
		b.add(_drum(.10, .74, .5), Build.BRASS, .6, Vector3(0, 5.7, 0))
		b.add(_drum(.22, .55, .7, 12), Build.BRASS, .7, Vector3(0, 3.5, 0))
		return b.finish()

	static func rope() -> ArrayMesh:
		var b = Build.Builder.new()
		b.add(_drum(.13, .13, 1.0, 6), Color("39454a"), .2)
		return b.finish()

	static func keel() -> ArrayMesh:
		var b = Build.Builder.new()
		b.add(_drum(1.74, 1.7, .7), Color("7a4038"), .2, Vector3(0, -.45, 0))
		b.add(_drum(1.7, .8, 1.2), Color("7a4038"), .2, Vector3(0, -1.4, 0))
		b.add(_drum(.5, .5, .7, 10), Color("4a5458"), .2, Vector3(0, -2.2, 0))
		return b.finish()
