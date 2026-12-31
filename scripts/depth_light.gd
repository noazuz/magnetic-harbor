extends Node2D
## Darkness and light of the deep. The water gets darker with depth, and light
## sources collected by scripts/expedition.gd bring it back: a half-resolution
## pass finds where light arrives, a full one relights the finished picture.
## Things that shine by themselves are drawn above it, in the Shine child.
const State = preload("res://scripts/dive_state.gd")
const LIGHT_SHADER := preload("res://scripts/depth_light.gdshader")
const DARK_SHADER := preload("res://scripts/depth_darkness.gdshader")
const MARGIN := 8.0
const COARSE := 2
const MAX_LIGHTS := 14
var _map: SubViewport
var _light: ShaderMaterial
var _dark: ShaderMaterial
var _pane: ColorRect
var _size := Vector2.ZERO
var _places: Array[Vector4] = []
var _colors: Array[Vector4] = []
var _prepared: Resource

func _ready() -> void:
	_size=Vector2(State.VIEW)+Vector2.ONE*MARGIN*2.0
	_light=ShaderMaterial.new()
	_light.shader=LIGHT_SHADER
	_dark=ShaderMaterial.new()
	_dark.shader=DARK_SHADER
	_map=SubViewport.new()
	_map.size=Vector2i(_size)/COARSE
	_map.disable_3d=true
	_map.gui_disable_input=true
	_map.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_map)
	var sheet:=ColorRect.new()
	sheet.size=Vector2(_map.size)
	sheet.material=_light
	_map.add_child(sheet)
	_pane=ColorRect.new()
	_pane.size=_size
	_pane.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_pane.material=_dark
	add_child(_pane)
	_light.set_shader_parameter("size",_size)
	_dark.set_shader_parameter("size",_size)
	_dark.set_shader_parameter("light_map",_map.get_texture())
	_dark.set_shader_parameter("surface_y",float(State.SURFACE))
	_pane.hide()

## Cliffs cast shadows; their outline is the one collisions use.
func configure(profile: Resource) -> void:
	if profile==_prepared: return
	_prepared=profile
	var extent: Vector2i=profile.розмір_океану
	var sides:=Image.create(1,extent.y,false,Image.FORMAT_RGF)
	for y in range(extent.y): sides.set_pixel(0,y,Color(profile.cliff_at(y,true),profile.cliff_at(y,false),0.0))
	var ground:=Image.create(extent.x,1,false,Image.FORMAT_RF)
	for x in range(extent.x): ground.set_pixel(x,0,Color(float(profile.floor_height(x)),0.0,0.0))
	_light.set_shader_parameter("contours",ImageTexture.create_from_image(sides))
	var bed:=ImageTexture.create_from_image(ground)
	_light.set_shader_parameter("floor_map",bed)
	_dark.set_shader_parameter("floor_map",bed)
	_dark.set_shader_parameter("world_width",float(extent.x))
	_light.set_shader_parameter("world_size",Vector2(extent))
	# Passages inside a mountain let the light through.
	var maze=profile.лабіринт
	_light.set_shader_parameter("maze",maze.walls if maze!=null else null)
	var area:=Vector4(maze.walls_area.position.x,maze.walls_area.position.y,maze.walls_area.size.x,maze.walls_area.size.y) if maze!=null else Vector4.ZERO
	_light.set_shader_parameter("maze_area",area)
	_dark.set_shader_parameter("maze_area",area)

func clear() -> void:
	_places.clear()
	_colors.clear()

func add_light(at: Vector2, radius: float, strength: float, ink: Color) -> void:
	if strength<=.004 or _places.size()>=MAX_LIGHTS: return
	_places.append(Vector4(at.x,at.y,radius,strength))
	_colors.append(Vector4(ink.r,ink.g,ink.b,1.0))

func set_lamp(at: Vector2, power: float, radius: float, swing: float) -> void:
	_light.set_shader_parameter("lamp",at)
	_dark.set_shader_parameter("lamp",at)
	_light.set_shader_parameter("lamp_power",power)
	_light.set_shader_parameter("lamp_radius",radius)
	_light.set_shader_parameter("lamp_swing",swing)

func set_depths(from: float, full: float, strength: float) -> void:
	_dark.set_shader_parameter("dark_from",from)
	_dark.set_shader_parameter("dark_full",full)
	_dark.set_shader_parameter("darkness",strength)

func present(wanted: bool, time: float) -> void:
	_pane.visible=wanted
	if not wanted:
		_map.render_target_update_mode=SubViewport.UPDATE_DISABLED
		return
	var places:=_places.duplicate()
	var colors:=_colors.duplicate()
	places.resize(MAX_LIGHTS)
	colors.resize(MAX_LIGHTS)
	_light.set_shader_parameter("light_count",_places.size())
	_light.set_shader_parameter("lights",places)
	_light.set_shader_parameter("light_colors",colors)
	_light.set_shader_parameter("elapsed",time)
	_dark.set_shader_parameter("elapsed",time)

## Follows every camera frame. The coarse grid stays fixed in the world, so the
## glow never shimmers while the view scrolls.
func cover_camera(camera: Vector2) -> void:
	if not _pane.visible: return
	var corner:=(camera/COARSE).floor()*COARSE-Vector2.ONE*MARGIN
	_pane.position=corner
	_light.set_shader_parameter("origin",corner)
	_dark.set_shader_parameter("origin",corner)
	_map.render_target_update_mode=SubViewport.UPDATE_ONCE
