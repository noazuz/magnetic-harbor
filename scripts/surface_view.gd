extends Node2D
## Paint the entire bay onto the same grid as the sea. Native HUD is separate.
const Region = preload("res://scripts/voyage_region.gd")
const BoatSeaMotion = preload("res://scripts/boat_sea_motion.gd")
const Boat3DView = preload("res://scripts/boat_3d_view.gd")
const PixelCanvas = preload("res://scripts/pixel_canvas.gd")
const SKY := preload("res://art/daybreak-sky.png")
const CLOUD := preload("res://art/daybreak-clouds.png")
const SHORE := preload("res://art/daybreak-estuary.png")
const PIER := preload("res://art/daybreak-pier.png")
# This layer is authored as pixel art, so motif coordinates are literal texels.
const VISIBLE_SHORE_DEPTH := 164
const CLOUD_COUNT := 9
const CLOUD_TILE := Vector2i(148, 28)
const GULL_TILE := Vector2i(9, 6)
const CLOUD_HEIGHTS := [8, 21, 0, 29, 25, 5, 16, 3, 31]
const BIRD_COUNT := 4
const BIRD_EDGE_MARGIN := 16.0
# Connected 9-pixel silhouettes: the shoulder-to-body seam is never transparent.
const GULL_FRAMES := [
	["w.......w", "ww.....ww", ".wwbbbww.", "..wwbww..", "...bbb...", "....d...."],
	[".........", "w.......w", "wwwwbwwww", ".dddbddd.", "...bbb...", "....d...."],
	[".........", ".........", "...bbb...", "..wwbww..", ".wwdbdww.", "ww.....ww"]
]
const SMOKE_WISPS := 6
const BEACON_PERIOD_SECONDS := 5.4
const BEACON_ON_SECONDS := 1.45
var t := 0.0
var sky: Image
var clouds: Image
var pier: Image
var shore: Image
@onready var sky_sprite: Sprite2D = $Sky
@onready var shore_sprite: Sprite2D = $Shore
@onready var pier_sprite: Sprite2D = $Pier
@onready var cloud_sprite: Sprite2D = $Weather
@onready var air_sprite: Sprite2D = $ShoreWeather
## The 3D Wreckwater vessel; absent in the harbor.
@onready var boat_3d: Boat3DView = pier_sprite.get_node_or_null("Boat3D")
## Swelling sea edge over the horizon; absent in the harbor.
@onready var sea_surface: ColorRect = get_node_or_null("SeaSurface")
## Cloud families in rows, then the three gull poses.
var air_sheet: ImageTexture
var _cloud_layer := PixelCanvas.new()
var _air_layer := PixelCanvas.new()
## Повільні хмари та далека погода не потребують оновлення разом з магнітом.
@export_range(8.0,30.0,1.0,"suffix:кадр/с") var частота_далекої_погоди: float = 15.0
var _sky_on_screen := true
var _region: Region
var _harbor_pier_texture: Texture2D
var _harbor_pier_image: Image
var _harbor_sky_texture: Texture2D
var _harbor_shore_texture: Texture2D
var _harbor_sky_image: Image
var _harbor_shore_image: Image

var _weather_frame := -1
## Set by the 3D bay while it stands in for the painted shore and pier.
var bay_3d: Node2D

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sky = SKY.duplicate()
	clouds = CLOUD.duplicate()
	shore = SHORE.duplicate()
	pier = PIER.duplicate()
	for im in [sky, clouds, shore, pier]:
		if im.is_compressed():
			im.decompress()
		if im.get_format() != Image.FORMAT_RGBA8:
			im.convert(Image.FORMAT_RGBA8)
	var sheet := Image.create_empty(CLOUD_TILE.x,CLOUD_TILE.y*4+GULL_TILE.y,false,Image.FORMAT_RGBA8)
	sheet.blit_rect(clouds,Rect2i(0,0,CLOUD_TILE.x,CLOUD_TILE.y*4),Vector2i.ZERO)
	for pose in range(GULL_FRAMES.size()):
		_paint_gull(sheet,Vector2i(pose*GULL_TILE.x+4,CLOUD_TILE.y*4+2),pose)
	air_sheet = ImageTexture.create_from_image(sheet)
	_cloud_layer.bind(cloud_sprite,sky.get_size())
	_air_layer.bind(air_sprite,sky.get_size())
func set_voyage_region(profile: Region) -> void:
	if _harbor_pier_texture==null:
		_harbor_pier_texture=pier_sprite.texture
		_harbor_pier_image=pier
		_harbor_sky_texture=sky_sprite.texture
		_harbor_shore_texture=shore_sprite.texture
		_harbor_sky_image=sky
		_harbor_shore_image=shore
	_region=profile
	if boat_3d!=null: boat_3d.set_active(profile!=null)
	if sea_surface!=null: sea_surface.visible=profile!=null
	shore_sprite.show()
	sky_sprite.texture=_harbor_sky_texture if profile==null else profile.небо
	shore_sprite.texture=_harbor_shore_texture if profile==null else profile.горизонт
	sky=_harbor_sky_image if profile==null else profile.небо.get_image()
	shore=_harbor_shore_image if profile==null else profile.горизонт.get_image()
	pier_sprite.position.x=0.0 if profile==null else profile.boat_x_offset()
	_cloud_layer.bind(cloud_sprite,sky.get_size())
	_air_layer.bind(air_sprite,sky.get_size())
	pier_sprite.texture=_harbor_pier_texture if profile==null else boat_3d.blank
	pier=_harbor_pier_image if profile==null else boat_3d.blank.get_image()
	pier_sprite.rotation=0.0
	pier_sprite.position.y=0.0
	_weather_frame=-1
	var sky_clock=get_node("DayNightCycle")
	sky_clock.set_region(profile!=null)

## How far the visible sea stands above the painted waterline.
func sea_lift() -> float:
	return (_region.запас_води if _region!=null and _region.запас_води>4.0 else boat_3d.рівень_води) if uses_boat_3d() and sea_surface!=null else 0.0

func uses_boat_3d() -> bool:
	return boat_3d!=null and boat_3d.active

func region_ready(profile:Region) -> bool:
	var sky_clock=get_node("DayNightCycle")
	return _region==profile and sky_sprite.texture!=null and shore_sprite.texture!=null and pier_sprite.texture!=null and _weather_frame>=0 and sky_clock.presented_ocean==(profile!=null) and is_equal_approx(sky_clock.presented_phase,sky_clock.phase)

func present(time: float, origin: Vector2i) -> void:
	t = time
	_sky_on_screen=origin.y<sky.get_height()
	visible=origin.y<maxi(VISIBLE_SHORE_DEPTH,pier.get_height()) or bool(get_parent().world_state.plunging)
	# Physical anchor and day/night clock keep advancing in their owners.
	# Do not update unseen boat textures, lamp, foam or shader parameters.
	if not visible:return
	var sky_clock=get_node("DayNightCycle")
	sky_clock.sync_current_clock()
	var state=get_parent().get("world_state")
	pier_sprite.transform=Transform2D.IDENTITY if _region==null else state.boat_pose
	# All visible sea surfaces consume the same smooth field as boat physics.
	var ocean_motion:=BoatSeaMotion.field(time) if _region!=null else Vector4.ZERO
	var wave_strip:ColorRect=get_parent().get("wave_strip")
	if is_instance_valid(wave_strip):
		var wave_material:=wave_strip.material as ShaderMaterial
		if wave_material!=null:
			wave_material.set_shader_parameter("ocean_surface",_region!=null)
			wave_material.set_shader_parameter("ocean_motion",ocean_motion)
			wave_material.set_shader_parameter("sea_lift",sea_lift())
	if sea_surface!=null and sea_surface.visible:
		var sea:=sea_surface.material as ShaderMaterial
		var swell:Vector2=get_parent().boat_wave_parameters()
		sea.set_shader_parameter("phase_seconds",time)
		sea.set_shader_parameter("ocean_motion",ocean_motion)
		sea.set_shader_parameter("travel_speed",swell.x)
		sea.set_shader_parameter("crest_amplitude",swell.y)
		sea.set_shader_parameter("sea_lift",sea_lift())
		sea.set_shader_parameter("strip_origin",sea_surface.position)
		sea.set_shader_parameter("strip_size",sea_surface.size)
	var contact_material := pier_sprite.material as ShaderMaterial
	if contact_material != null:
		contact_material.set_shader_parameter("phase_seconds", time)
		var wave_parameters:Vector2=get_parent().boat_wave_parameters()
		contact_material.set_shader_parameter("travel_speed",wave_parameters.x)
		contact_material.set_shader_parameter("crest_amplitude",wave_parameters.y)
	if _region!=null:
		var day_night = get_node_or_null("DayNightCycle")
		boat_3d.set_sea_lift(sea_lift())
		boat_3d.present(state,day_night.phase if day_night!=null else 0.25,time,get_parent().boat_wave_parameters(),ocean_motion)
	_sky_on_screen = origin.y < sky.get_height()
	visible = origin.y<maxi(VISIBLE_SHORE_DEPTH, pier.get_height()) or bool(get_parent().world_state.plunging)
## Sky, shoreline and pier are different editable sprites. The two sparse moving
## layers stay pixel-sized; the large, static water image is never copied for them.
func draw_air() -> void:
	# The pier has much deeper piles than the sky. Do not redraw two full sky
	# textures just because those piles can still be seen underwater.
	if not visible or not _sky_on_screen:
		return
	var frame_id := floori(t * maxf(1.0, частота_далекої_погоди))
	if frame_id == _weather_frame:
		return
	_weather_frame = frame_id
	if not cloud_sprite.visible: return
	_cloud_layer.begin(Vector2i.ZERO,sky.get_size())
	_paint_clouds(_cloud_layer)
	if _region == null:
		_air_layer.begin(Vector2i.ZERO,sky.get_size())
		_paint_weather(_air_layer)

func _paint_clouds(im: PixelCanvas) -> void:
	for i in range(CLOUD_COUNT):
		var family := i%4
		var x := roundi(fposmod(i*131.61+12+t*(.83+family*.36), float(sky.get_width())+184.0))-156
		var y: int = CLOUD_HEIGHTS[i]
		im.stamp(air_sheet, Rect2i(Vector2i(0, family*CLOUD_TILE.y), CLOUD_TILE), Vector2i(x, y))
	for i in range(BIRD_COUNT):
		# Travel beyond both edges before wrapping; partial wings remain visible.
		var x := roundi(_bird_x(i,t))
		var y := roundi(37+i%3*3.1+sin(t*.64+i*1.7)*1.25)
		var flap := sin(t*(3.45+i*.15)+i)
		var pose := 0 if flap > 0.36 else (2 if flap < -0.36 else 1)
		im.stamp(air_sheet, Rect2i(Vector2i(pose*GULL_TILE.x,CLOUD_TILE.y*4),GULL_TILE), Vector2i(x-4,y-2))

func _paint_weather(im: PixelCanvas) -> void:
	if bay_3d!=null:
		_paint_smoke(im,bay_3d.CHIMNEY)
		return
	if fmod(t, BEACON_PERIOD_SECONDS)<BEACON_ON_SECONDS:
		im.set_pixelv(Vector2i(526, 63), Color("#e9c99e"))
	var bx := roundi(570+sin(t*.024)*37)
	var by := 90+roundi(sin(t*.96)*.52)
	im.fill_rect(Rect2i(bx, by-8, 1, 8), Color("#7e8b91"))
	for j in range(6):
		var w := 1+j/2
		im.fill_rect(Rect2i(bx-w, by-6+j, w, 1), Color("#d4bea7"))
		if j>2:
			im.fill_rect(Rect2i(bx+1, by-6+j, j/2, 1), Color("#b8a7a4"))
	im.fill_rect(Rect2i(bx-4, by, 8, 1), Color("#72858b"))
	im.fill_rect(Rect2i(bx-2, by+1, 5, 1), Color("#859394"))
	_paint_smoke(im,Vector2(27,40))

func _paint_smoke(im: PixelCanvas, from: Vector2) -> void:
	for i in range(SMOKE_WISPS):
		var q := fposmod(t*.22+float(i)/SMOKE_WISPS, 1.0)
		var xx := roundi(from.x+q*(8+q*3)+sin(t*.40+q*5.7)*q*1.9)
		var yy := roundi(from.y-q*16)
		var v := Color("#ae9faa")
		v.a = (1.0-q)*.55
		im.fill_rect(Rect2i(xx, yy, 1+roundi(2*q), 1), v)

func _bird_x(index: int,time: float) -> float:
	return fposmod(173+index*18+time*(3.48+index*.21),float(sky.get_width())+2.0*BIRD_EDGE_MARGIN)-BIRD_EDGE_MARGIN

## The three hand-drawn wing positions are small, legible, and fully connected.
func _paint_gull(im: Image, center: Vector2i, pose: int) -> void:
	var rows: Array = GULL_FRAMES[pose]
	var feather := Color("#9297a2")
	var body := Color("#b4b2b4")
	var shadow := Color("#757e91")
	for row in range(rows.size()):
		var line: String = rows[row]
		for column in range(line.length()):
			var mark := line[column]
			if mark != ".":
				_bird_pixel(im,center+Vector2i(column-4,row-2),body if mark == "b" else (shadow if mark == "d" else feather))

func _bird_pixel(im: Image,p: Vector2i,color: Color) -> void:
	if p.x>=0 and p.x<im.get_width() and p.y>=0 and p.y<im.get_height():
		im.set_pixelv(p,color)
## Renderer can paint both softly fading footprints without coupling to clock state.
func light_reflections() -> Array[Dictionary]:
	var day_night = get_node_or_null("DayNightCycle")
	if day_night == null:
		return []
	return day_night.light_reflections()
