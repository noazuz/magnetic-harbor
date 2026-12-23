extends Node2D
## Paint the entire bay onto the same grid as the sea. Native HUD is separate.
const SKY := preload("res://art/daybreak-sky.png")
const CLOUD := preload("res://art/daybreak-clouds.png")
const SHORE := preload("res://art/daybreak-estuary.png")
const PIER := preload("res://art/daybreak-pier.png")
# This layer is authored as pixel art, so motif coordinates are literal texels.
const VISIBLE_SHORE_DEPTH := 164
const CLOUD_COUNT := 9
const CLOUD_TILE := Vector2i(148, 28)
const CLOUD_HEIGHTS := [8, 21, 0, 29, 25, 5, 16, 3, 31]
const BIRD_COUNT := 4
const BIRD_EDGE_MARGIN := 16.0
const SMOKE_WISPS := 6
const BEACON_PERIOD_SECONDS := 5.4
const BEACON_ON_SECONDS := 1.45
var t := 0.0
var sky: Image
var clouds: Image
var pier: Image
var shore: Image
@onready var sky_sprite: Sprite2D = $Небо
@onready var shore_sprite: Sprite2D = $Берег
@onready var pier_sprite: Sprite2D = $Причал
@onready var cloud_sprite: Sprite2D = $Погода
@onready var air_sprite: Sprite2D = $РухНаБерезі
var cloud_texture: ImageTexture
var atmosphere_texture: ImageTexture
## Повільні хмари та далека погода не потребують оновлення разом з магнітом.
@export_range(8.0,30.0,1.0,"suffix:кадр/с") var частота_далекої_погоди: float = 15.0
var _weather_scratch: Image
var _sky_on_screen := true
var _weather_frame := -1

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
func present(time: float, origin: Vector2i) -> void:
	t = time
	_sky_on_screen = origin.y < sky.get_height()
	visible = origin.y<maxi(VISIBLE_SHORE_DEPTH, pier.get_height())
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
	if _weather_scratch == null:
		_weather_scratch = Image.create_empty(sky.get_width(), sky.get_height(), false, Image.FORMAT_RGBA8)
	var im := _weather_scratch
	im.fill(Color.TRANSPARENT)
	_paint_clouds(im)
	if cloud_texture == null:
		cloud_texture = ImageTexture.create_from_image(im)
		cloud_sprite.texture = cloud_texture
	else:
		cloud_texture.update(im)
	im.fill(Color.TRANSPARENT)
	_paint_weather(im)
	if atmosphere_texture == null:
		atmosphere_texture = ImageTexture.create_from_image(im)
		air_sprite.texture = atmosphere_texture
	else:
		atmosphere_texture.update(im)

func _paint_clouds(im: Image) -> void:
	for i in range(CLOUD_COUNT):
		var family := i%4
		var x := roundi(fposmod(i*131.61+12+t*(.83+family*.36), 1144.0))-156
		var y: int = CLOUD_HEIGHTS[i]
		im.blend_rect(clouds, Rect2i(Vector2i(0, family*CLOUD_TILE.y), CLOUD_TILE), Vector2i(x, y))
	for i in range(BIRD_COUNT):
		# Travel beyond both edges before wrapping; partial wings remain visible.
		var x := roundi(_bird_x(i,t))
		var y := roundi(37+i%3*3.1+sin(t*.64+i*1.7)*1.25)
		var flap := roundi(sin(t*(3.45+i*.15)+i))
		_bird_pixel(im,Vector2i(x,y+1),Color("#858796"))
		for dx in [-2,-1,1,2]:
			_bird_pixel(im,Vector2i(x+dx,y+flap),Color("#8c8d9b") if dx<0 else Color("#858796"))

func _paint_weather(im: Image) -> void:
	if fmod(t, BEACON_PERIOD_SECONDS)<BEACON_ON_SECONDS:
		im.set_pixel(526, 63, Color("#e9c99e"))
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
	for i in range(SMOKE_WISPS):
		var q := fposmod(t*.22+float(i)/SMOKE_WISPS, 1.0)
		var xx := roundi(27+q*(8+q*3)+sin(t*.40+q*5.7)*q*1.9)
		var yy := roundi(40-q*16)
		var v := Color("#ae9faa")
		v.a = (1.0-q)*.55
		im.fill_rect(Rect2i(xx, yy, 1+roundi(2*q), 1), v)

func _bird_x(index: int,time: float) -> float:
	return fposmod(173+index*18+time*(3.48+index*.21),float(sky.get_width())+2.0*BIRD_EDGE_MARGIN)-BIRD_EDGE_MARGIN

func _bird_pixel(im: Image,p: Vector2i,color: Color) -> void:
	if p.x>=0 and p.x<im.get_width() and p.y>=0 and p.y<im.get_height():
		im.set_pixelv(p,color)
func paint(im: Image) -> void:
	im.blit_rect(sky, Rect2i(Vector2i.ZERO, sky.get_size()), Vector2i(sky_sprite.position))
	var transparent := Image.create(sky.get_width(), sky.get_height(), false, Image.FORMAT_RGBA8)
	_paint_clouds(transparent)
	im.blend_rect(transparent, Rect2i(Vector2i.ZERO, transparent.get_size()), Vector2i(cloud_sprite.position))
	im.blend_rect(shore, Rect2i(Vector2i.ZERO, shore.get_size()), Vector2i(shore_sprite.position))
	transparent.fill(Color.TRANSPARENT)
	_paint_weather(transparent)
	im.blend_rect(transparent, Rect2i(Vector2i.ZERO, transparent.get_size()), Vector2i(air_sprite.position))
	im.blend_rect(pier, Rect2i(Vector2i.ZERO, pier.get_size()), Vector2i(pier_sprite.position))

## Renderer can paint both softly fading footprints without coupling to clock state.
func light_reflections() -> Array[Dictionary]:
	var day_night = get_node_or_null("ЦиклДняІНочі")
	if day_night == null:
		return []
	return day_night.light_reflections()
