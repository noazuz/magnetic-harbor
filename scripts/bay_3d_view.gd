extends Node2D
## The first location as a real 3D bay. Presentation only: the bed, the crane,
## finds and collisions stay exactly where the painted bay has them.
## Turn `увімкнено` off in scenes/locations/brasswater.tscn and the painted bay
## is back, nothing else has to be changed.
const State = preload("res://scripts/dive_state.gd")
const SURFACE_SHADER = preload("res://scripts/bay_3d_surface.gdshader")
const BACKDROP_SHADER = preload("res://scripts/bay_3d_backdrop.gdshader")
const Life = preload("res://scripts/bay_3d_life.gd")
const MODEL_PATH := "res://art/models/brasswater_bay.glb"
## One unit of the model is ten pixels; the plane z = 0 shows them one to one.
const PX := .1
const DISTANCE := 65.0
const NEAR := 40.0
const FAR := 1700.0
const EYE_HEIGHT := 2.2
## The eye stands here, across the pier, wherever the player looks.
const EYE_X := 40.96
const TITLE_PARALLAX := .55
## Top of the roof chimney and hub of the winch, in pixels of the scene.
const CHIMNEY := Vector2(35,39)
const WINCH := Vector2(101,74)

## Вимкни, щоб повернути стару намальовану бухту.
@export var увімкнено: bool = true
## Скільки точок 3D-картинки припадає на піксель сцени. Менше — швидше.
@export_range(1.0,3.0,.25) var деталізація: float = 2.0
## 0 — берег і далеке дно нерухомі відносно карти. Більше — вони дужче тягнуться
## за камерою гравця.
@export_range(0.0,1.0,.05) var паралакс: float = 0.0
## У скільки разів чайки швидші за намальованих.
@export_range(1.0,15.0,.5) var швидкість_чайок: float = 6.0
## Як часто оновлюється вода, поки камера стоїть.
@export_range(2.0,30.0,1.0,"suffix:кадр/с") var частота_води: float = 12.0
@export var тіні: bool = true
## Знахідки, риби, хвилі, небо й ефекти теж тривимірні. Вимкни, щоб повернути
## намальовані шари на тлі 3D-бухти.
@export var усе_в_3d: bool = true
## Кадрів 3D-сцени за секунду, поки гравець стоїть на пірсі. Під час занурення
## сцена йде разом з екраном.
@export_range(12.0,60.0,1.0,"suffix:кадр/с") var частота_сцени: float = 30.0

var active := false
## The living 3D layer; null while the drawn sprites are used.
var life: Life
var _view: SubViewport
var _camera: Camera3D
var _title_view: SubViewport
var _title_camera: Camera3D
var _sun: DirectionalLight3D
var _environment: Environment
var _paints: Array[ShaderMaterial] = []
var _glows: Array[ShaderMaterial] = []
var _sea: MeshInstance3D
var _weed: ShaderMaterial
var _above: Sprite2D
var _below: Sprite2D
var _open_water: ColorRect
var _shafts: ColorRect
var _shown := Vector3(INF,INF,INF)
var _drawn_at := -INF
## The sky picture reaches slightly below the water line.
var _sky_edge: float = State.SURFACE

func _ready() -> void:
	active=увімкнено and ResourceLoader.exists(MODEL_PATH) and _build()
	if active: _replace_painting()

func _build(model_path: String = MODEL_PATH) -> bool:
	var scene:=load(model_path) as PackedScene
	if scene==null: return false
	_build_stage()
	var bay:=scene.instantiate()
	_view.add_child(bay)
	_paint(bay)
	return true

## The empty 3D world: its picture, the camera and the sun.
func _build_stage() -> void:
	_view=SubViewport.new()
	_view.size=Vector2i(Vector2(State.VIEW)*деталізація)
	_view.own_world_3d=true
	_view.transparent_bg=true
	_view.msaa_3d=Viewport.MSAA_2X
	_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera=Camera3D.new()
	_camera.projection=Camera3D.PROJECTION_FRUSTUM
	_environment=Environment.new()
	_environment.background_mode=Environment.BG_CLEAR_COLOR
	_environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_camera.environment=_environment
	_view.add_child(_camera)
	_sun=DirectionalLight3D.new()
	_sun.shadow_enabled=тіні
	_sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance=165.0
	_sun.shadow_bias=.08
	_view.add_child(_sun)

## One shader for the whole bay keeps haze and light the same everywhere.
func _paint(bay: Node) -> void:
	var ready: Dictionary={}
	var foam:=Shader.new()
	foam.code=SURFACE_SHADER.code.replace("render_mode cull_disabled;","render_mode cull_disabled;\n#define SOFT_EDGE")
	for node in bay.find_children("*","MeshInstance3D",true,false):
		var piece:=node as MeshInstance3D
		for i in range(piece.mesh.get_surface_count()):
			var old:=piece.mesh.surface_get_material(i) as BaseMaterial3D
			var id: String=old.resource_name
			if not ready.has(id):
				var paint:=ShaderMaterial.new()
				paint.shader=foam if id=="foam" else SURFACE_SHADER
				if old.albedo_texture!=null: paint.set_shader_parameter("grain",old.albedo_texture)
				paint.set_shader_parameter("is_water",id=="water")
				if id=="glow": _glows.append(paint)
				ready[id]=paint
				_paints.append(paint)
			piece.set_surface_override_material(i,ready[id])
		if piece.name in ["WaterSurface","Foam","PierFoam"]: piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if piece.name=="WaterSurface": _sea=piece
		if piece.name=="Seaweed":
			# Its own paint: the trees share the leaf material but do not sway.
			_weed=(piece.get_surface_override_material(0) as ShaderMaterial).duplicate()
			piece.set_surface_override_material(0,_weed)
			_paints.append(_weed)

## The painted layers stay in the scene, untouched, only hidden.
func _replace_painting() -> void:
	var location:=get_parent()
	location.get_node("Seabed").hide()
	location.get_node("DistantShelf/Plane").hide()
	location.get_node("DistantShelf/ForegroundEdge").hide()
	var surface:=location.get_node("Surface")
	var pier:=surface.get_node("Pier") as Sprite2D
	var size: Vector2i=pier.texture.get_size()
	pier.texture=ImageTexture.create_from_image(Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8))
	var shore:=surface.get_node("Shore") as Sprite2D
	size=shore.texture.get_size()
	shore.texture=ImageTexture.create_from_image(Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8))
	surface.set("bay_3d",self)
	_sky_edge=maxf(State.SURFACE,float((surface.get_node("Sky") as Sprite2D).texture.get_height()))
	var depth: float=State.MAP.y-State.SURFACE
	_open_water=_sheet(false,Vector2(State.MAP.x,depth),-20)
	_shafts=_sheet(true,Vector2(State.MAP.x,depth),-18)
	_below=_picture(self,-19)
	# Above the water the bay stands before the sky, the sun and the clouds.
	_above=_picture(surface,0)
	surface.move_child(_above,shore.get_index())

func _sheet(shafts: bool, area: Vector2, depth: int) -> ColorRect:
	var sheet:=ColorRect.new()
	sheet.position=Vector2(0,State.SURFACE)
	sheet.size=area
	sheet.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sheet.z_index=depth
	var paint:=ShaderMaterial.new()
	paint.shader=BACKDROP_SHADER
	paint.set_shader_parameter("size",area)
	paint.set_shader_parameter("shafts_only",shafts)
	sheet.material=paint
	add_child(sheet)
	return sheet

func _picture(parent: Node, depth: int) -> Sprite2D:
	var picture:=Sprite2D.new()
	picture.centered=false
	picture.z_index=depth
	picture.texture=_view.get_texture()
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	picture.region_enabled=true
	picture.scale=Vector2.ONE/деталізація
	parent.add_child(picture)
	return picture

## Called once the game exists. From here on nothing in the bay is a drawing.
func bring_to_life(renderer: Node2D, state: State) -> void:
	if not active or not усе_в_3d or life!=null: return
	life=Life.new()
	_view.add_child(life)
	life.gull_pace=швидкість_чайок
	life.build(renderer,state,_camera)
	_animate_materials(1.0)
	var surface:=get_parent().get_node("Surface")
	for layer in ["Sky","Weather","ShoreWeather","DayNightCycle/Sun","DayNightCycle/Moon","DayNightCycle/Stars"]: surface.get_node(layer).hide()

func _animate_materials(sway: float) -> void:
	_weed.set_shader_parameter("sway",sway)
	var water: Array=[]
	for paint in _paints:
		paint.set_shader_parameter("living",1.0)
		if paint.get_shader_parameter("is_water"): water.append(paint)
	life.share_water(water)

## Follow the camera of the game; redraw only when the picture would change.
func present(camera: Vector2, phase: float, time: float) -> void:
	if not active or not is_visible_in_tree(): return
	var view:=Vector2(State.VIEW)
	var cut:=clampf(_sky_edge-camera.y,0.0,view.y)
	_above.visible=cut>0.0
	_above.position=camera
	_above.region_rect=Rect2(0,0,view.x*деталізація,cut*деталізація)
	_below.position=camera+Vector2(0,cut)
	_below.region_rect=Rect2(0,cut*деталізація,view.x*деталізація,(view.y-cut)*деталізація)
	if _open_water != null: _open_water.material.set_shader_parameter("sea_time",time)
	_shafts.material.set_shader_parameter("sea_time",time)
	var pose:=Vector3(camera.x,camera.y,phase*900.0)
	var idle:=pose.distance_to(_shown)<.02
	if life!=null:
		# Something always moves here, but a paused game needs no new picture.
		var still: bool=life.at_rest() and camera.distance_to(Vector2(_shown.x,_shown.y))<.001 and absf(pose.z-_shown.z)<1.0
		if still and time>=_drawn_at and time-_drawn_at<.9/частота_сцени: return
	elif idle and (cut<=0.0 or time-_drawn_at<1.0/частота_води) and time>=_drawn_at: return
	_shown=pose
	_drawn_at=time
	_aim(camera,view,_camera,_eye_home(),паралакс)
	_light(phase)
	for paint in _paints:
		paint.set_shader_parameter("sea_time",time)
		paint.set_shader_parameter("eye",_camera.position)
	if life!=null: life.present(Rect2(camera,view),phase)
	_view.render_target_update_mode=SubViewport.UPDATE_ONCE

## The title screen has a camera and a picture of its own in the same world, so
## leaving it never disturbs the picture of the game. Null: use the painting.
func title_picture() -> Texture2D:
	if life==null: return null
	if _title_view==null:
		_title_view=SubViewport.new()
		_title_view.size=_view.size
		_title_view.world_3d=_view.find_world_3d()
		_title_view.msaa_3d=_view.msaa_3d
		_title_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		add_child(_title_view)
		_title_camera=Camera3D.new()
		_title_camera.projection=Camera3D.PROJECTION_FRUSTUM
		_title_camera.environment=_environment
		_title_view.add_child(_title_camera)
	return _title_view.get_texture()

## Draws the title view: `window` is what it shows, in pixels of the scene.
## Returns the tint which the hour of the day lays over the picture.
func present_title(window: Rect2, phase: float, sun_at: Vector2, time: float, swing: float) -> Color:
	var clock=life.day_clock()
	var hour: float=clock.phase
	clock.phase=phase
	clock.sync_current_clock()
	clock.sun.position=sun_at
	var tint: Color=clock.world.modulate
	_aim(window.position,window.size,_title_camera,State.MAP.x*.5*PX,TITLE_PARALLAX)
	_light(phase)
	for paint in _paints:
		paint.set_shader_parameter("sea_time",time)
		paint.set_shader_parameter("eye",_title_camera.position)
	life.present_title(window,_title_camera,phase,time,swing)
	clock.phase=hour
	clock.sync_current_clock()
	_title_view.render_target_update_mode=SubViewport.UPDATE_ONCE
	# The game must draw its own view anew afterwards.
	_shown=Vector3(INF,INF,INF)
	_drawn_at=-INF
	return tint

func rest_title() -> void:
	if _title_view!=null: _title_view.render_target_update_mode=SubViewport.UPDATE_DISABLED

## Where the lamp of the lighthouse stands in the title picture, from 0 to 1.
func title_beacon() -> Vector2:
	var lamp:=_view.find_child("LighthouseLamp",true,false) as Node3D
	if lamp==null: return Vector2(-1,-1)
	return _title_camera.unproject_position(lamp.global_position)/Vector2(_title_view.size)

## An off-axis window: whatever lies in the plane of the game lands on its own
## pixel, while everything behind it moves with true perspective.
func _aim(camera: Vector2, view: Vector2, eye_of: Camera3D, home: float, follow: float) -> void:
	var middle:=Vector2(camera.x+view.x*.5,State.SURFACE-camera.y-view.y*.5)*PX
	var eye:=Vector2(lerpf(home,middle.x,follow),_eye_y(camera.y))
	eye_of.position=Vector3(eye.x,eye.y,DISTANCE)
	var ratio:=NEAR/DISTANCE
	eye_of.set_frustum(view.y*PX*ratio,(middle-eye)*ratio,NEAR,FAR)
	_sea.visible=eye.y>.3

## Where the eye stands when it does not follow the player.
func _eye_home() -> float:
	return EYE_X

## A following eye also sinks after the magnet, never above its own horizon.
func _eye_y(camera_y: float) -> float:
	return EYE_HEIGHT+minf(0.0,(State.SURFACE-camera_y)*PX-1.0)*.8*паралакс

func _light(phase: float) -> void:
	var altitude:=sin(TAU*phase)
	var day:=smoothstep(-.16,.30,altitude)
	var dusk:=1.0-smoothstep(0.0,.26,absf(altitude))
	# The sun crosses the sky from left to right, always a little on our side.
	var from:=Vector3(-.85*cos(TAU*phase),.75+.35*absf(altitude),.72).normalized()
	_sun.look_at_from_position(from*50.0,Vector3.ZERO)
	_sun.light_color=Color(.62,.76,1.0).lerp(Color(1.0,.90,.74),day).lerp(Color(1.0,.72,.50),dusk*.6)
	_sun.light_energy=lerpf(.42,1.08,day)
	_environment.ambient_light_color=Color(.50,.60,.86).lerp(Color(.76,.80,.90),day)
	_environment.ambient_light_energy=lerpf(.46,.68,day)
	for paint in _glows: paint.set_shader_parameter("glow",lerpf(1.0,.55,day))
	var air:=Color("5d6f97").lerp(Color("cfa6a2"),day)
	for paint in _paints: paint.set_shader_parameter("air",air)
	if life!=null: life.set_air(air)
