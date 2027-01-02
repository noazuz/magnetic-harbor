extends SceneTree
## Bakes the expedition's 3D finds into turning atlases, like the r100 salvage.
## godot --path . --windowed --resolution 320x180 --script tools/expedition_models.gd
## Add "-- compass" to bake only the three parts of the storm compass,
## or "-- sea" for the sixteen finds of the open sea.
const Models = preload("res://scripts/find_models.gd")
const SeaModels = preload("res://scripts/sea_find_models.gd")
const SEA_COUNT := 16
## Kind of the first open sea find in expedition.gd; it sets the tumbling.
const FIRST_SEA := 11
const COUNT := 7
const TILE := 32
const CARRIED := 24
const WRECK_CELL := Vector2i(176,128)
const COLUMNS := 10
const OVERSAMPLE := 8
var view: SubViewport
var camera: Camera3D

func _initialize() -> void:
	bake()

func _bake_compass() -> void:
	var kinds:=[Models.Kind.CARD,Models.Kind.GIMBAL,Models.Kind.BOWL]
	var motion:=Image.create_empty(Models.FRAMES*TILE,kinds.size()*TILE,false,Image.FORMAT_RGBA8)
	var carried:=Image.create_empty(Models.FRAMES*CARRIED,kinds.size()*CARRIED,false,Image.FORMAT_RGBA8)
	for row in range(kinds.size()):
		var model:=_stage(kinds[row])
		await _sheet(model,kinds[row],motion,Vector2i(TILE,TILE),Models.FRAMES,Models.FRAMES,2.30,Vector2i(0,row*TILE))
		await _sheet(model,kinds[row],carried,Vector2i(CARRIED,CARRIED),Models.FRAMES,Models.FRAMES,2.30,Vector2i(0,row*CARRIED))
		model.free()
	motion.save_png("res://art/storm-compass-motion.png")
	carried.save_png("res://art/storm-compass-carry.png")
	print("baked")
	quit()

func _bake_sea() -> void:
	var motion:=Image.create_empty(Models.FRAMES*TILE,SEA_COUNT*TILE,false,Image.FORMAT_RGBA8)
	var carried:=Image.create_empty(Models.FRAMES*CARRIED,SEA_COUNT*CARRIED,false,Image.FORMAT_RGBA8)
	var icons:=Image.create_empty(SEA_COUNT*TILE,TILE,false,Image.FORMAT_RGBA8)
	for row in range(SEA_COUNT):
		var model:=SeaModels.build(row)
		view.add_child(model)
		await _sheet(model,FIRST_SEA+row,motion,Vector2i(TILE,TILE),Models.FRAMES,Models.FRAMES,2.30,Vector2i(0,row*TILE))
		await _sheet(model,FIRST_SEA+row,carried,Vector2i(CARRIED,CARRIED),Models.FRAMES,Models.FRAMES,2.30,Vector2i(0,row*CARRIED))
		model.basis=Basis.from_euler(Vector3(.24,-.45,-.06))
		icons.blit_rect(await _shoot(Vector2i(TILE,TILE),2.20),Rect2i(0,0,TILE,TILE),Vector2i(row*TILE,0))
		model.free()
		print("sea ",row)
	motion.save_png("res://art/open-sea-finds-motion.png")
	carried.save_png("res://art/open-sea-finds-carry.png")
	icons.save_png("res://art/open-sea-finds-icons.png")
	print("baked")
	quit()

func bake() -> void:
	view=SubViewport.new()
	view.own_world_3d=true
	view.transparent_bg=true
	view.msaa_3d=Viewport.MSAA_4X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.position.z=6.0
	view.add_child(camera)
	var air:=Environment.new()
	air.background_mode=Environment.BG_COLOR
	air.background_color=Color(0,0,0,0)
	air.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color=Color("#a9c2c4")
	air.ambient_light_energy=.50
	camera.environment=air
	_light(Vector3(-.95,-.55,0),Color("#fff0d6"),.86,true)
	_light(Vector3(.35,2.3,0),Color("#7fb4c0"),.30,false)
	if "compass" in OS.get_cmdline_user_args():
		_bake_compass()
		return
	if "sea" in OS.get_cmdline_user_args():
		_bake_sea()
		return
	var motion:=Image.create_empty(Models.FRAMES*TILE,COUNT*TILE,false,Image.FORMAT_RGBA8)
	var carried:=Image.create_empty(Models.FRAMES*CARRIED,COUNT*CARRIED,false,Image.FORMAT_RGBA8)
	var icons:=Image.create_empty(COUNT*TILE,TILE,false,Image.FORMAT_RGBA8)
	for kind in range(COUNT):
		var model:=_stage(kind)
		await _sheet(model,kind,motion,Vector2i(TILE,TILE),Models.FRAMES,Models.FRAMES,2.30,Vector2i(0,kind*TILE))
		await _sheet(model,kind,carried,Vector2i(CARRIED,CARRIED),Models.FRAMES,Models.FRAMES,2.30,Vector2i(0,kind*CARRIED))
		# The calm three-quarter pose of the bags and the log, slightly larger.
		model.basis=Basis.from_euler(Vector3(.30,-.55,-.06))
		icons.blit_rect(await _shoot(Vector2i(TILE,TILE),2.02),Rect2i(0,0,TILE,TILE),Vector2i(kind*TILE,0))
		model.free()
	var wreck:=Image.create_empty(COLUMNS*WRECK_CELL.x,6*WRECK_CELL.y,false,Image.FORMAT_RGBA8)
	var hull:=_stage(Models.Kind.WRECK)
	await _sheet(hull,Models.Kind.WRECK,wreck,WRECK_CELL,Models.WRECK_FRAMES,COLUMNS,WRECK_CELL.y/Models.WRECK_SCALE,Vector2i.ZERO)
	motion.save_png("res://art/expedition-finds-motion.png")
	carried.save_png("res://art/expedition-finds-carry.png")
	icons.save_png("res://art/expedition-finds-icons.png")
	wreck.save_png("res://art/expedition-wreck.png")
	print("baked")
	quit()

func _light(turn: Vector3, ink: Color, energy: float, shadow: bool) -> void:
	var lamp:=DirectionalLight3D.new()
	lamp.rotation=turn
	lamp.light_color=ink
	lamp.light_energy=energy
	lamp.shadow_enabled=shadow
	lamp.directional_shadow_max_distance=14.0
	view.add_child(lamp)

func _stage(kind: int) -> Node3D:
	var model:=Models.build(kind)
	view.add_child(model)
	return model

func _sheet(model: Node3D, kind: int, sheet: Image, cell: Vector2i, frames: int, columns: int, span: float, corner: Vector2i) -> void:
	for i in range(frames):
		model.basis=Models.pose(kind,float(i)/frames)
		sheet.blit_rect(await _shoot(cell,span),Rect2i(Vector2i.ZERO,cell),corner+Vector2i(i%columns,i/columns)*cell)

func _shoot(cell: Vector2i, span: float) -> Image:
	view.size=cell*OVERSAMPLE
	camera.size=span
	await process_frame
	await RenderingServer.frame_post_draw
	var shot:=view.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	# The render is premultiplied over nothing: average it, then divide back.
	for step in range(3): shot.resize(shot.get_width()/2,shot.get_height()/2,Image.INTERPOLATE_BILINEAR)
	for y in range(cell.y):
		for x in range(cell.x):
			var ink:=shot.get_pixel(x,y)
			if ink.a<.45: shot.set_pixel(x,y,Color(0,0,0,0))
			else: shot.set_pixel(x,y,Color(minf(1,ink.r/ink.a),minf(1,ink.g/ink.a),minf(1,ink.b/ink.a),1.0))
	return shot
