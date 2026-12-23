extends Node2D
## Composes the low-resolution bay, fauna, cable and loot. Rendering never mutates
## the dive, credits money, or advances a timer. Pixel offsets are sprite geometry.
const State = preload("res://scripts/dive_state.gd")
const SurfaceView = preload("res://scripts/surface_view.gd")
const DistantShelf = preload("res://scripts/distant_shelf.gd")
const ActorFxTiles = preload("res://scripts/actor_fx_tiles.gd")
const BG = preload("res://art/brasswater.png")
const OBJECTS = preload("res://art/salvage.png")
const ART_TILE := 32
const DOCK_HANDOFF_START := .78
const CARRIED_TILE := 21
const MATERIAL_COUNT := 6
const OCCLUDER_ROWS := 166
const SCHOOL_COUNT := 6
const FISH_TRANSIT_GROUPS := 3
const FISH_GROUP_MEMBERS := [3, 4, 3, 3, 4, 3]
const FISH_BODY_SIZE := Vector2i(20, 12)
# A school enters/leaves only after its trailing member has gone beyond the map.
const SCHOOL_OFFSCREEN_MARGIN := 112.0
const FISH_DEPTH_SAFETY := 22.0
const TRANSIT_SPEED := [23.0, 18.0, 27.0]
const TRANSIT_LANES := [137.0, 173.0, 198.0]
const TRANSIT_OFFSETS := [90.0, 646.0, 1010.0]
const LOCAL_SITES_A := [Vector2(325, 210), Vector2(545, 264), Vector2(718, 318)]
const LOCAL_SITES_B := [Vector2(480, 231), Vector2(725, 307), Vector2(866, 361)]
const LOCAL_LINGER_SECONDS := 17.0
const LOCAL_TRAVEL_SECONDS := 15.0
const LOCAL_SWIM_RADIUS := 24.0
const LOCAL_ORBIT_SECONDS := 11.0
const EFFECT_FADE_FRACTION := .18

var world_state: State
var chart: Image
var atlas: Image
var frame: Image
@onready var display: Sprite2D = $ВодоростіТаБульбашки
@onready var effects: Sprite2D = $БризкиТаУлов
@onready var schools: Node2D = $Зграї
@onready var berths: Node2D = $МісцяЗнахідок
@onready var surface_view: SurfaceView = $НадВодою
var school_fish: Array = []
var berth_sprites: Array[Sprite2D] = []
var frame_fx := ActorFxTiles.new()
## Частота оновлення анімованого піксельного шару, кадрів/с.
@export_range(10, 60, 1, "suffix:кадр/с") var частота_малювання: float = 30.0
## Кількість ліній світла біля поверхні води.
@export_range(0, 140, 1) var кількість_хвиль: int = 94
## Кількість світлових смуг під поверхнею.
@export_range(0, 90, 1) var кількість_каустик: int = 32
## Швидкість набігання гребінців по поверхні, у пікселях за секунду.
@export_range(0.0, 12.0, 0.25, "suffix:пікс/с") var швидкість_поверхневих_хвиль: float = 4.0
## Вертикальна амплітуда гребеня; не впливає на фізичний рівень води.
@export_range(0.0, 3.0, 0.25, "suffix:пікс") var амплітуда_хвиль: float = 1.2
## Інтенсивність рухомої сонячної доріжки на поверхні.
@export_range(0.0, 1.0, 0.05) var яскравість_відбиття: float = 0.85
## Швидкість повільніших підводних відблисків.
@export_range(0.0, 5.0, 0.1, "suffix:пікс/с") var швидкість_підводних_відблисків: float = 1.5
## Прозорість підводних світлових смужок.
@export_range(0.0, 1.0, 0.05) var сила_підводних_відблисків: float = 0.70
## Яскравість двох невеликих колоній біля переднього краю; далекий план налаштовується окремо.
@export_range(0.0, 1.0, 0.05) var виразність_донних_силуетів: float = 0.72

## Кількість кущів ламінарії, що рухаються разом із течією.
@export_range(0, 26, 1) var кількість_водоростей: int = 26
## Кількість бульбашок у бухті.
@export_range(0, 128, 1) var кількість_бульбашок: int = 43

## Декоративна фауна дна: маршрути, темп кроків і паузи.
@onready var distant_shelf: DistantShelf = $ДалекаМілина

var screen_texture: ImageTexture
var carried_finds: Array[Image] = []
func bind(state: State) -> void:
	world_state = state
	var bundle := _read_art(BG)
	chart = bundle.get_region(Rect2i(0, 0, State.MAP.x, State.MAP.y))
	world_state.floor_points.resize(State.MAP.x)
	for x in range(State.MAP.x):
		var p := bundle.get_pixel(x, State.MAP.y+OCCLUDER_ROWS)
		world_state.floor_points[x] = p.r8+p.g8*256
	distant_shelf.bind(state, ($МорськеДно as Sprite2D).texture)
	atlas = _read_art(OBJECTS)
	# Cache 6 x 4 depth-graded scaled cells once, never resize during play.
	for band in range(State.DEPTH_BANDS):
		for idx in range(MATERIAL_COUNT):
			# Loose finds are native Sprite2Ds. Only the carried copies are CPU-stamped.
			var carried := atlas.get_region(Rect2i(idx*ART_TILE, band*ART_TILE, ART_TILE, ART_TILE))
			carried.resize(CARRIED_TILE, CARRIED_TILE, Image.INTERPOLATE_NEAREST)
			carried_finds.append(carried)
	for school in schools.get_children():
		school_fish.append(school.get_children())
	for slot in berths.get_children():
		berth_sprites.append(slot.get_child(0) as Sprite2D)
	# Only the transparent effects are rasterized; all authored art stays in real scene nodes.
	frame = Image.create(State.MAP.x, State.MAP.y, false, Image.FORMAT_RGBA8)
	frame_fx.bind(effects,State.MAP)
	var viewport_image := Image.create(State.VIEW.x,State.VIEW.y,false,Image.FORMAT_RGBA8)
	screen_texture = ImageTexture.create_from_image(viewport_image)
	display.texture = screen_texture

func _read_art(resource: Image) -> Image:
	var raw: Image = resource.duplicate()
	if raw.is_compressed():
		raw.decompress()
	if raw.get_format() != Image.FORMAT_RGBA8:
		raw.convert(Image.FORMAT_RGBA8)
	return raw


func _plot_pixel(im: Variant, pos: Vector2i, color: Color) -> void:
	if pos.x >= 0 and pos.x < im.get_width() and pos.y >= 0 and pos.y < im.get_height():
		im.set_pixelv(pos, color)

func _pixel_line(im: Variant, a: Vector2i, b: Vector2i, c: Color) -> void:
	var n := maxi(absi(b.x-a.x), absi(b.y-a.y))
	if n == 0:
		_plot_pixel(im, a, c)
		return
	for k in range(n+1):
		_plot_pixel(im, Vector2i(Vector2(a).lerp(Vector2(b), float(k)/n).round()), c)

func _fill(im: Variant, x: int, y: int, w: int, h: int, color: Color) -> void:
	im.fill_rect(Rect2i(x, y, w, h), color)

func _with_opacity(src: Image, amount: float) -> Image:
	var result: Image = src.duplicate()
	for y in range(src.get_height()):
		for x in range(src.get_width()):
			var pixel := src.get_pixel(x, y)
			if pixel.a > 0:
				pixel.a *= amount
				result.set_pixel(x, y, pixel)
	return result

func _draw_carried_find(im: Variant, idx: int, pos: Vector2i, opacity: float) -> void:
	if opacity <= 0.0:
		return
	var skin := world_state._depth_band(pos.y)*MATERIAL_COUNT+idx
	var cell: Image = carried_finds[skin]
	if opacity < .999:
		cell = _with_opacity(cell,opacity)
	im.blend_rect(cell, Rect2i(Vector2i.ZERO, cell.get_size()), pos-cell.get_size()/2)

func _horizontal_stroke(im: Variant, x: int, y: int, w: int, c: Color) -> void:
	im.fill_rect(Rect2i(x, y, w, 1), c)

func _draw_water_life(im: Image) -> void:
	_draw_depth_garden(im)
	_draw_wavelets(im)
	_draw_caustics(im)
	_draw_kelp(im)
	_draw_vent_bubbles(im)

## Sparse distant spines and little coral/kelp colonies, tucked against the
## terrain behind the interactable objects. Only the transparent art layer is
## painted; the floor contour and salvage remain exactly as before.
func _draw_depth_garden(im: Image) -> void:
	var strength := clampf(виразність_донних_силуетів, 0.0, 1.0)
	if strength <= 0.0:
		return
	# Most growth is baked on the distant parallax shelf. Leave only two living
	# sprigs among the near rocks, well apart from each other and from the loot.
	var time := world_state.phase
	var colonies := [Vector2i(180, 8), Vector2i(744, 9)]
	for i: int in range(colonies.size()):
		var site: Vector2i = colonies[i]
		var base_y: int = world_state._bed(site.x)
		if base_y < State.SURFACE + 35.0:
			continue
		var depth := clampf((float(base_y) - 180.0) / 380.0, 0.0, 1.0)
		var tint := Color("#6a8b84").lerp(Color("#406e79"), depth * 0.55)
		var soft_tip := Color("#839889").lerp(Color("#59838a"), depth * 0.64)
		var opacity := strength * 0.55
		for stem: int in range(3):
			var x := site.x + (stem - 1) * 3
			var root := Vector2i(x, world_state._bed(x) - 1)
			var length := maxi(4, site.y - stem * 2 + ((i + stem) % 3))
			var direction := -1 if (i + stem) % 2 == 0 else 1
			var sway := roundi(sin(time * 0.63 + stem * 0.73 + i * 2.0))
			var bend := root + Vector2i(direction, -floori(length * 0.45))
			var tip := root + Vector2i(direction * (2 + stem % 2) + sway, -length)
			_depth_growth_line(im, root, bend, tint, opacity)
			_depth_growth_line(im, bend, tip, tint, opacity * 0.86)
			_depth_growth_line(im, bend, bend + Vector2i(-direction * 3, -2 - stem % 2), tint, opacity * 0.75)
			_depth_growth_pixel(im, tip, soft_tip, opacity * 0.73)

func _depth_growth_pixel(im: Image, p: Vector2i, tint: Color, opacity: float) -> void:
	if p.x < 0 or p.x >= State.MAP.x or p.y <= State.SURFACE + 14.0:
		return
	# The foreground sediment and its collision roof never get painted over.
	if p.y < world_state._bed(p.x):
		_effect_pixel(im, p, tint, opacity)

func _depth_growth_line(im: Image, a: Vector2i, b: Vector2i, tint: Color, opacity: float) -> void:
	var length := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if length <= 0:
		_depth_growth_pixel(im, a, tint, opacity)
		return
	for step: int in range(length + 1):
		var point := Vector2i(Vector2(a).lerp(Vector2(b), float(step) / length).round())
		_depth_growth_pixel(im, point, tint, opacity)

## Crests glint only briefly; their phase, depth and spacing stay independent.
## The waterline remains a gameplay constant: these are translucent brush marks only.
func _draw_wavelets(im: Image) -> void:
	var time := world_state.phase
	var count := ceili(кількість_хвиль * 0.48)
	const MARGIN := 16.0
	const WARM_WATER := Color("#92b6ab")
	const COOL_WATER := Color("#78a6a6")
	var span := float(State.MAP.x) + 2.0 * MARGIN
	for i in range(count):
		# Incommensurate seeds distribute little crests without a visible tile or lanes.
		var seed := float(i+1)
		var depth := fposmod(0.37 + seed * 0.618034, 1.0)
		var phase_offset := fposmod(seed * 0.754878, 1.0) * TAU
		var pace := 0.48 + 0.32 * depth
		var u := fposmod(seed*0.414214 + 0.064*sin(seed*2.3),1.0)
		var x := fposmod(u*span + time*швидкість_поверхневих_хвиль*pace,span)-MARGIN
		var light := 0.5 + 0.5*sin(phase_offset + time*(0.54+0.21*depth) - x*0.014)
		var presence := smoothstep(0.18,0.93,light)*smoothstep(129.0,157.0,x)
		if presence < 0.015:
			continue
		var depth_y := 1.6 + 8.4*depth*depth
		var sway := sin(phase_offset + time*0.37)*амплітуда_хвиль*0.26
		var y := roundi(State.SURFACE + depth_y + sway)
		var w := 4 + roundi((2.0+depth*3.0)*light)
		var tint := COOL_WATER.lerp(WARM_WATER,light)
		_paint_ripple_face(im,Vector2i(roundi(x),y),w,depth,presence,tint)
	# Both sources become visible through the actual day/night transition.
	for source: Dictionary in surface_view.light_reflections():
		var strength := clampf(яскравість_відбиття, 0.0, 1.0) * float(source["strength"])
		if strength > 0.001:
			_draw_light_path(im, time, float(source["x"]), source["color"], strength)

## A small, asymmetrical facet, not a foam-outline or three parallel lines.
## The lit shoulder rolls down into the water; a more distant ripple loses
## the bottom plane in haze. No height is applied to the actual cast surface.
func _paint_ripple_face(im:Image, crest:Vector2i, width:int, depth:float, light:float, sun_color:Color) -> void:
	var radius := maxi(3, roundi(width * (0.75 + depth * 0.52)))
	var height := (1.2 + depth * 3.4) * (0.55 + light * 0.45)
	var rim := sun_color.lerp(Color("#e2d4a8"), 0.32)
	for column in range(-radius, radius + 1):
		var along := float(column) / radius
		var arch := maxf(0.0, 1.0 - along * along)
		var ridge := crest.y - roundi(height * arch * (1.0 - 0.38 * along))
		var thickness := roundi(height * arch)
		var x := crest.x + column
		for row in range(thickness + 1):
			var slope := float(row) / maxi(1, thickness)
			var tint := Color("#78aeaa").lerp(Color("#244e60"), slope)
			_surface_glint(im, x, ridge + row, 1, tint, light * arch * (0.48 - 0.16 * slope))
		if along > -0.74 and along < 0.26:
			_surface_glint(im, x, ridge, 1, rim, light * arch * 0.67)

func _draw_light_path(im: Image, time: float, source_x: float, light_color: Color, reflection_opacity: float) -> void:
	const GLINTS := 14
	const WATER_LIGHT := Color("#a2b5ac")
	for i in range(GLINTS):
		var seed := float(i+1)
		var depth := fposmod(seed*0.618034,1.0)
		var phase_offset := fposmod(seed*0.414214,1.0)*TAU
		var shine := 0.5+0.5*sin(phase_offset+time*(0.51+0.23*depth))
		var alpha := reflection_opacity*(0.14+0.22*(1.0-depth))*smoothstep(0.08,0.92,shine)
		if alpha < 0.012:
			continue
		var spread := 2.6+depth*11.8
		var side := (2.0*fposmod(seed*0.754878,1.0)-1.0)*spread
		var x := source_x+side+sin(phase_offset+time*0.27)*1.8
		var y := State.SURFACE+1.0+depth*15.0+sin(phase_offset+time*0.24)*0.35
		var width := 2+roundi(shine*(1.9+1.1*depth))
		_surface_glint(im,roundi(x)-floori(width*0.5),roundi(y),width,WATER_LIGHT.lerp(light_color,0.58),alpha)

## CanvasItem blends the straight-alpha mark into the ocean; do not darken RGB
## a second time as highlights fade. Each crest costs one native fill.
func _surface_glint(im:Image, x:int, y:int, width:int, tint:Color, alpha:float) -> void:
	if width<=0 or y<0 or y>=im.get_height():
		return
	var left := maxi(0,x)
	var right := mini(im.get_width(),x+width)
	if right>left:
		im.fill_rect(Rect2i(left,y,right-left,1),Color(tint,alpha))

func _draw_caustics(im: Image) -> void:
	# Light focuses on different planes below the surface. No repeated rows,
	# no six-pixel staircase, no white tail; just a few slow refracted facets.
	var time := world_state.phase
	var span := float(State.MAP.x)+32.0
	for i: int in range(кількість_каустик):
		var seed := float(i+1)
		var depth := fposmod(seed * 0.618034 + 0.07,1.0)
		var phase_offset := TAU*fposmod(seed*0.754878,1.0)
		var intensity := smoothstep(0.22,0.92,0.5+0.5*sin(time*(0.38+depth*0.17)+phase_offset))
		var x := fposmod(span*fposmod(0.27+seed*0.414214,1.0)+time*швидкість_підводних_відблисків*(0.75-depth*0.35),span)-16.0
		var alpha := сила_підводних_відблисків*intensity*smoothstep(121.0,153.0,x)*(0.28-0.11*depth)
		if alpha<0.014:
			continue
		var y := roundi(State.SURFACE+11.0+51.0*depth+1.8*sin(time*0.25+phase_offset))
		var left := roundi(x)
		var length := 2+roundi(intensity*(1.0+2.0*depth))
		var tint := Color("#74b3af").lerp(Color("#558e9b"),depth)
		_surface_glint(im,left,y,length,tint,alpha)
		_surface_glint(im,left+length-1,y+1,2,tint,alpha*0.43)

## The x coordinate of a local school's center follows a continuous dwell-travel
## cycle. Easing has zero derivative at both ends and the orbit does not reset.
func _local_school_center(group: int, time: float) -> Vector2:
	var pair := group-FISH_TRANSIT_GROUPS
	var leg := LOCAL_LINGER_SECONDS+LOCAL_TRAVEL_SECONDS
	var cycle := fposmod(time+pair*14.75,leg*2.0)
	var returning := cycle>=leg
	var within_leg := fposmod(cycle,leg)
	var from: Vector2 = LOCAL_SITES_B[pair] if returning else LOCAL_SITES_A[pair]
	var to: Vector2 = LOCAL_SITES_A[pair] if returning else LOCAL_SITES_B[pair]
	var travel := smoothstep(0.0,LOCAL_TRAVEL_SECONDS,maxf(0.0,within_leg-LOCAL_LINGER_SECONDS))
	return from.lerp(to,travel)

func _fish_center(group: int, member: int, time: float) -> Vector2:
	var x: float
	var y: float
	if group<FISH_TRANSIT_GROUPS:
		var travel_length := float(State.MAP.x)+2.0*SCHOOL_OFFSCREEN_MARGIN
		var progress := fposmod(time*TRANSIT_SPEED[group]+TRANSIT_OFFSETS[group],travel_length)
		var direction := 1.0 if group%2==0 else -1.0
		x = (-SCHOOL_OFFSCREEN_MARGIN+progress if direction>0 else State.MAP.x+SCHOOL_OFFSCREEN_MARGIN-progress)
		x -= member*18.0*direction
		y = TRANSIT_LANES[group]+sin(time*.34+member*.43+group)*5.0+float(member%2)*7.0
		x += sin(time*.83+member*.91)*3.0
	else:
		var center := _local_school_center(group,time)
		# Neighbors swim a small continuous ellipse while their school migrates.
		var angle := TAU*time/LOCAL_ORBIT_SECONDS+group*.81+member*.56
		x = center.x+cos(angle)*LOCAL_SWIM_RADIUS+float(member-1)*12.0
		y = center.y+sin(angle)*8.0+float(member%2)*6.0
	# Fractional lookahead along the sediment roof keeps fish above it at all x,
	# including turns on the slope, without dropping or respawning a school.
	var floor_limit := INF
	for dx in [-10.0,0.0,10.0]:
		var px := clampf(x+dx,0.0,float(State.MAP.x-1))
		var ix := floori(px)
		var floor_y := lerpf(float(world_state.floor_points[ix]),float(world_state.floor_points[mini(ix+1,State.MAP.x-1)]),px-ix)
		floor_limit = minf(floor_limit,floor_y-FISH_DEPTH_SAFETY)
	return Vector2(x,clampf(y,State.SURFACE+18.0,floor_limit))

func _fish_pose(group: int, member: int, time: float) -> Dictionary:
	var position := _fish_center(group,member,time)
	var facing_right := group%2==0
	if group>=FISH_TRANSIT_GROUPS:
		# The same centered sprite pivots in place at natural reversals; no
		# position derived from direction, so the tail cannot teleport.
		facing_right = _fish_center(group,member,time+.02).x>=_fish_center(group,member,time-.02).x
	return {"position":position,"right":facing_right,"frame":posmod(floori(time*(5.5+member*.1)+member),4)}

func _effect_pixel(im: Image, p: Vector2i, tint: Color, opacity: float) -> void:
	if opacity<=0.0 or p.x<0 or p.y<0 or p.x>=im.get_width() or p.y>=im.get_height():
		return
	im.set_pixelv(p,tint if opacity>=1.0 else im.get_pixelv(p).lerp(tint,clampf(opacity,0.0,1.0)))

func _effect_stroke(im: Image, p: Vector2i, width: int, tint: Color, opacity: float) -> void:
	if width <= 0 or opacity <= 0.0 or p.y < 0 or p.y >= im.get_height():
		return
	# Water glints are horizontal one-pixel ribbons painted onto a clear layer.
	# One native fill paints the same isolated stroke as lerping every empty texel.
	# An occasional overlap simply keeps the topmost glint; no script loop/GPU readback.
	var start := maxi(0, p.x)
	var end := mini(im.get_width(), p.x+width)
	if end > start:
		var ink := tint if opacity >= 1.0 else Color.TRANSPARENT.lerp(tint, opacity)
		im.fill_rect(Rect2i(start,p.y,end-start,1), ink)

func _vent_age(index: int,time: float) -> float:
	return fposmod(time*(.07+(index%3)*.013)+index*.237,1.0)

func _vent_opacity(age: float) -> float:
	return smoothstep(0.0,EFFECT_FADE_FRACTION,age)*(1.0-smoothstep(1.0-EFFECT_FADE_FRACTION,1.0,age))


func _present_fish() -> void:
	for group in range(school_fish.size()):
		for member in range(school_fish[group].size()):
			var sprite := school_fish[group][member] as Sprite2D
			var pose := _fish_pose(group, member, world_state.phase)
			var species := 0 if group in [1,4] else 1
			var body_size := FISH_BODY_SIZE if species == 0 else Vector2i(12,7)
			var atlas_x := (0 if pose.right else 96) + 24*int(pose.frame)
			sprite.region_rect = Rect2(Vector2(atlas_x, 180+species*16), Vector2(body_size))
			sprite.position = (pose.position as Vector2).round()

# Each original integer pose fits inside this fixed patch, including frond tips.
const KELP_PATCH := Vector2i(36, 40)
const KELP_MARGIN := Vector2i(17, 36)
var _kelp_stamps: Dictionary = {}


func _draw_kelp(im: Image) -> void:
	# Native compositing preserves the previous water-life pass and its layering.
	var visible_rect := Rect2i(_raster_origin(), State.VIEW)
	for i in range(кількість_водоростей):
		var x := 8+i*37+(i%3)*3
		var y := world_state._bed(x)+2
		var anchor := Vector2i(x, y)
		var bounds := Rect2i(anchor-KELP_MARGIN, KELP_PATCH)
		if not visible_rect.intersects(bounds):
			continue
		var height := 12+(i*11)%22
		var pose: Array[Vector2i] = []
		for blade in range(2):
			pose.append(Vector2i(x+blade*2, y))
			for j in range(1, 7):
				var q := j/6.0
				var dx := (blade*2-1)*q*5+sin(q*4.4+world_state.phase*1.3+i*.62+blade)*q*(3.5+i%3)
				pose.append(Vector2i(x+blade*2+roundi(dx), y-roundi(q*(height-blade*4))))
		var stamp: Dictionary = _kelp_stamps.get(i, {})
		if stamp.is_empty():
			stamp = {"image": Image.create(KELP_PATCH.x, KELP_PATCH.y, false, Image.FORMAT_RGBA8), "pose": []}
			_kelp_stamps[i] = stamp
		var patch: Image = stamp["image"]
		if stamp["pose"] != pose:
			patch.fill(Color.TRANSPARENT)
			var base := Color("#447777") if i%3 else Color("#4c807a")
			for blade in range(2):
				var offset := blade*7
				for j in range(1, 7):
					var prev := pose[offset+j-1]
					var v := pose[offset+j]
					_kelp_line(patch, bounds.position, prev+Vector2i(1, 0), v+Vector2i(1, 0), base)
					_kelp_line(patch, bounds.position, prev, v, Color("#68968a") if (j+blade)%3 == 0 else Color("#56877f"))
					if j == 2 or j == 4:
						_kelp_line(patch, bounds.position, v, v+Vector2i(3 if blade else -3, -3), base)
			stamp["pose"] = pose
		# Clip world edges explicitly; visible viewport clipping still happens in the
		# original final screen crop, so crossing a camera edge cannot change pixels.
		var clipped := bounds.intersection(Rect2i(Vector2i.ZERO, im.get_size()))
		if clipped.has_area():
			im.blend_rect(patch, Rect2i(clipped.position-bounds.position, clipped.size), clipped.position)


func _kelp_line(patch: Image, origin: Vector2i, a: Vector2i, b: Vector2i, color: Color) -> void:
	# Round absolute world coordinates first, exactly like _pixel_line did.
	# Translating before lerp could subtly change half-pixel ties at world edges.
	var n := maxi(absi(b.x-a.x), absi(b.y-a.y))
	if n == 0:
		patch.set_pixelv(a-origin, color)
		return
	for k in range(n+1):
		var point := Vector2i(Vector2(a).lerp(Vector2(b), float(k)/n).round())
		patch.set_pixelv(point-origin, color)

func _draw_vent_bubbles(im: Image) -> void:
	# Lifetime envelope: emissions grow in, drift continuously, then dissolve.
	# A particle can respawn at its vent only while its opacity is zero.
	for i in range(кількість_бульбашок):
		var vent: int = [55,174,297,473,603,714,866,937][i%8]
		var q := _vent_age(i,world_state.phase)
		var opacity := _vent_opacity(q)
		var x := roundi(vent+q*12+sin(world_state.phase*1.25+i*1.7+q*6)*(1+q*4))
		var y := world_state._bed(vent)-6-roundi(q*(64+i%4*15))
		var tint := Color("#84aaa2") if i%3==0 else Color("#5f9293")
		_effect_pixel(im,Vector2i(x,y-1),tint,opacity)
		if i%3==0:
			_effect_pixel(im,Vector2i(x-1,y),Color("#6f9a9a"),opacity)
			_effect_pixel(im,Vector2i(x+1,y),Color("#547f87"),opacity)
			_effect_pixel(im,Vector2i(x,y+1),Color("#547f87"),opacity)

func _draw_float(im: Variant) -> void:
	var x := roundi(world_state.entry.x)
	var y := roundi(State.SURFACE+sin(world_state.phase*3.0)*1.15)
	_fill(im, x-4, y-2, 9, 4, Color("#52696c"))
	_fill(im, x-3, y-3, 7, 3, Color("#c69870"))
	_horizontal_stroke(im, x-2, y-3, 4, Color("#e1bd92"))
	_horizontal_stroke(im, x-3, y+1, 6, Color("#809a96"))

func _attachment(index: int, slot: int) -> Vector2:
	# Stagger each find into a compact cluster rather than stacking its icon in the HUD.
	var side := 0.0 if slot == 0 else (-1.0 if slot%2 else 1.0)
	var angle := sin(world_state.phase*2.9-slot*.65)*minf(2.5, 1.0+slot*.45)+world_state.tilt*.105
	var pos := world_state.hook+world_state.cargo_attachment_offset+Vector2(side*(6+slot*1.8)+angle, floori((slot+1)/2.0)*4)
	# Tuck gradually toward a side picked at collection, not from the changing
	# terrain under the travelling puck. No side can flip when the slope changes.
	var coast_at_pickup: Vector2 = world_state.caught_from.get(index,world_state.hook)
	var slope := world_state._bed(coast_at_pickup.x+12)-world_state._bed(coast_at_pickup.x-12)
	var tuck_side := 1.0 if slope>=0 else -1.0
	if slot>0 and slot%2==0:
		tuck_side=-tuck_side
	var clearance := world_state.floor_for_magnet(world_state.hook.x)-world_state.hook.y
	var tuck := 1.0-smoothstep(0,22.0,clearance)
	var side_pose := Vector2(world_state.hook.x+tuck_side*(12.0+3.0*slot)+angle,world_state.hook.y+2.0+slot*.8)
	pos=pos.lerp(side_pose,tuck)
	pos.x=clampf(pos.x,world_state.tuning.left_water_limit,State.MAP.x-16)
	pos.y=minf(pos.y,world_state._cargo_ceiling(pos.x))
	var captured: float = world_state.caught_at.get(index, world_state.phase)
	var from: Vector2 = world_state.caught_from.get(index, pos)
	var age := maxf(0.0, world_state.phase-captured)
	var eased := smoothstep(0.0, .24, age)
	var attached := from.lerp(pos, eased)
	# A soft mechanical settle, bounded so that an item never pops through sediment.
	var settle := sin(maxf(0, age-.14)*22.0)*exp(-maxf(0, age-.14)*9.0)*minf(1, age*5.0)
	attached += Vector2(clampf(-world_state.vel.x*.018, -1.7, 1.7)*eased, settle*1.65)
	attached.y = minf(attached.y, world_state._cargo_ceiling(attached.x))
	return attached

func _draw_actor(im: Variant) -> void:
	var p := Vector2i(world_state.hook.round())
	var snapped := world_state.mode == State.SNAPPED
	if world_state.mode in [State.DESCENDING, State.DIVING, State.SNAPPED]:
		_draw_float(im)
	if snapped and world_state.clock < .24:
		for i in range(5):
			var direction := Vector2.from_angle(TAU*i/5.0+.16)
			var start := world_state.abort_from+Vector2(0,-12)+direction*(3+world_state.clock/.24*12)
			_pixel_line(im,Vector2i(start.round()),Vector2i((start+direction*3).round()),Color("#dfc39c"))
	if world_state.mode in [State.DESCENDING, State.DIVING, State.RETURNING] and (world_state.mode != State.DIVING or world_state.vel.length()>18):
		for j in range(1, world_state.trail.size(), 2):
			var tp := Vector2i(world_state.trail[j].round())
			if tp.y>State.SURFACE+7 and tp.distance_to(p)>4:
				var x := tp.x+roundi(sin(world_state.phase*4.1+j)*2)
				_horizontal_stroke(im, x, tp.y-j/2, 1+j%3, Color("#94b6aa") if j<4 else Color("#638a91"))
	if world_state.splash_time>0:
		var t := 1-world_state.splash_time/world_state.tuning.splash_seconds
		for side in [-1, 1]:
			var x := roundi(world_state.splash_pos.x+side*(3+t*32))
			_horizontal_stroke(im, x, roundi(State.SURFACE+t*3), maxi(2, 8-roundi(t*6)), Color("#d4dbba") if t<.45 else Color("#9bbeb0"))
			for j in range(3):
				var u := minf(1, t*(1.5+j*.27))
				if u<1:
					var pos := world_state.splash_pos+Vector2(side*(2+u*(14+j*5)), -(7+j*2)*sin(PI*u))
					_plot_pixel(im, Vector2i(pos.round()), Color("#d0dbc2"))
		# A second, weaker ring trails the initial splash instead of a single expanding dash.
		if t>.15 and t<.88:
			var wt := (t-.15)/.73
			for s in [-1, 1]:
				var x2 := roundi(world_state.splash_pos.x+s*(1+wt*22.0))
				_horizontal_stroke(im, x2, roundi(State.SURFACE+2+wt*2.5), 2+roundi(2*(1-wt)), Color("#a1c2b1"))
	# Tiny bubbles climb and curl off the reel end, fading quickly as it clears the surface.
	if world_state.mode == State.DIVING and world_state.lifting and world_state.hook.y>State.SURFACE+8:
		for j in range(4):
			var u := fposmod(world_state.phase*1.6+j*.253, 1.0)
			var b := world_state.hook+Vector2(sin(u*PI*1.3+j*1.6)*(1+u*5), 7+u*11)
			if b.y<world_state._bed(b.x)-1:
				_plot_pixel(im, Vector2i(b.round()), Color("#a6c1ad") if u<.43 else Color("#6e9997"))
	if world_state.pickup_time>0 and not snapped:
		var q := 1-world_state.pickup_time/world_state.tuning.pickup_seconds
		for j in range(5):
			var a := TAU*j/5.0+.4
			var arc := a+q*.48
			var radius := 5+12*sin(minf(1.0, q*1.9)*PI*.5)
			var pos := world_state.pickup_pos.lerp(world_state.hook, .30*q)+Vector2(cos(arc), sin(arc)*.72)*radius-Vector2(0, 3*q)
			_horizontal_stroke(im, roundi(pos.x), roundi(pos.y), 2 if q<.5 else 1, Color("#bfcbad") if q<.52 else Color("#709a96"))
	if not snapped:
		var handoff := 1.0
		if world_state.mode == State.RETURNING:
			var home_phase := (world_state.clock-world_state.return_span)/world_state.tuning.dock_lift_seconds
			handoff = 1.0-smoothstep(DOCK_HANDOFF_START,1.0,home_phase)
		for j in range(world_state.carry.size()-1,-1,-1):
			_draw_carried_find(im, world_state.tuning.spawn_kinds[world_state.carry[j]], Vector2i(_attachment(world_state.carry[j],j).round()), handoff)
	if world_state.mode == State.SURFACE_AIM:
		# Copper plumb marker sits on the actual ripple being chosen, not on a bottom item.
		var x := roundi(world_state.aim_marker_x)
		var y := roundi(State.SURFACE-7+sin(world_state.phase*3)*1.2)
		for j in range(4):
			_horizontal_stroke(im, x-3+j, y+j, 7-2*j, Color("#59686a"))
			if j<3:
				_horizontal_stroke(im, x-2+j, y+j, 5-2*j, Color("#e9c896"))
		_horizontal_stroke(im, x-9, roundi(State.SURFACE+1), 5, Color("#e4c997"))
		_horizontal_stroke(im, x+5, roundi(State.SURFACE+1), 5, Color("#e4c997"))
	if world_state.mode != State.SURFACE_AIM:
		var wheel := Vector2i(90, 74)
		var dir := -1 if world_state.lifting or world_state.mode == State.RETURNING else 1
		var arm := Vector2i(roundi(2*cos(world_state.phase*8*dir)), roundi(2*sin(world_state.phase*8*dir)))
		_pixel_line(im, wheel, wheel+arm, Color("#c8aa80"))

## Only texture sampling is pixel-snapped. All world layers share this smooth GPU transform.
func place_camera() -> void:
	position = -world_state.camera_offset * State.WORLD_SCALE
	distant_shelf.place_camera(world_state.camera_offset)

func _raster_origin() -> Vector2i:
	return Vector2i(world_state.camera_offset.round()).clamp(Vector2i.ZERO, State.MAP-State.VIEW)

## A held item, its magnet, and their trail are presented at the same cadence.
## Do not repaint the seafloor, bubbles, fauna or weather just to move the rig.
func present_motion() -> void:
	var origin := _raster_origin()
	frame_fx.begin(origin,State.VIEW)
	_draw_actor(frame_fx)
	effects.position = Vector2(origin)
	frame_fx.present(origin)

func render_frame() -> void:
	var cam := _raster_origin()
	place_camera()
	frame.fill(Color.TRANSPARENT)
	surface_view.present(world_state.phase, cam)
	surface_view.draw_air()
	distant_shelf.animate(world_state.phase)
	_draw_water_life(frame)
	_present_fish()
	for i in range(berth_sprites.size()):
		var opacity: float = world_state.water.visibility(i)
		var item: Sprite2D = berth_sprites[i]
		item.visible = opacity > 0.0
		if not item.visible:
			continue
		var at_world := world_state._item_pos(i)
		var p := Vector2i(at_world.round())
		var material := world_state.tuning.spawn_kinds[i]
		item.region_rect = Rect2(material*ART_TILE,world_state._depth_band(p.y)*ART_TILE,ART_TILE,ART_TILE)
		# One continuous anchor for display and gameplay; never round the floating pose.
		item.global_position = to_global(at_world)
		var water = world_state.water
		var stage: int = water.sites[i].stage
		var floating: bool = world_state.tuning.suspended_depth[i]>0.0 and stage in [State.WaterStock.Stage.LOOSE,State.WaterStock.Stage.ARRIVING]
		var tilt: float = world_state.течія_знахідок.lean(i,material,water.elapsed,floating)
		# Lost items follow their own physical trajectory; don't make them bounce
		# through a planted/seabed pose. Arrival rotations grow with visibility.
		item.rotation = tilt*opacity if stage in [State.WaterStock.Stage.LOOSE,State.WaterStock.Stage.ARRIVING] else 0.0
		var bottom := world_state._bed(at_world.x)
		var distance_to_bed := float(bottom)-at_world.y
		if not floating and distance_to_bed>=0.0 and distance_to_bed<15.0:
			var shadow := 0.22*(1.0-smoothstep(5.0,15.0,distance_to_bed))*opacity
			_surface_glint(frame,p.x-3,roundi(bottom),7,Color("#263f47"),shadow)
		item.self_modulate.a = opacity
		var flash := fposmod(world_state.phase*.68+i*1.39, 5.1)
		if opacity>=1 and flash<.16:
			var dx: int = [-4, 4, -5, 0, -1, -4][material]
			var dy: int = [-4, -1, -4, -5, -6, -4][material]
			_horizontal_stroke(frame, p.x+dx, p.y+dy, 2, Color("#96aba1"))
	frame_fx.begin(cam,State.VIEW)
	_draw_actor(frame_fx)
	var region := Rect2i(cam,State.VIEW)
	display.position = Vector2(cam)
	effects.position = Vector2(cam)
	screen_texture.update(frame.get_region(region))
	frame_fx.present(cam)
