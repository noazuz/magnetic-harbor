extends Node2D
## Composes the low-resolution bay, fauna, cable and loot. Rendering never mutates
## the dive, credits money, or advances a timer. Pixel offsets are sprite geometry.
const State = preload("res://scripts/dive_state.gd")
const SurfaceView = preload("res://scripts/surface_view.gd")
const DistantShelf = preload("res://scripts/distant_shelf.gd")
const PixelCanvas = preload("res://scripts/pixel_canvas.gd")
const OceanLife = preload("res://scripts/ocean_life.gd")
const SeaMotion = preload("res://scripts/boat_sea_motion.gd")
const Region = preload("res://scripts/voyage_region.gd")
const LocationScene = preload("res://scripts/location_scene.gd")
const BG = preload("res://art/brasswater.png")
const OBJECTS = preload("res://art/salvage.png")
const Catalog = preload("res://scripts/salvage_catalog.gd")
const CARGO_OBJECTS:Texture2D = preload("res://art/lost_cargo.png")
# Each material is a real 3D modeled object baked from 120 distinct views.
# Frame columns and material/depth rows keep both textures under 4096px.
const MESH_MOTION:Texture2D = preload("res://art/salvage_mesh_motion_r100.png")
const MESH_CARRIED:Texture2D = preload("res://art/salvage_mesh_carry_r100.png")
const MESH_FRAMES := 120
const MESH_PERIODS := [14.2,17.0,12.7,15.0,14.1,13.7,17.2,18.0,16.8,17.1,18.1,15.3,19.8,16.7,19.4,17.3]
const ART_TILE := 32
const CARRIED_TILE := 21
const MATERIAL_COUNT := Catalog.COUNT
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
var region_draw_serial:int=0
var last_drawn_region:String=""
var chart: Image
var atlas: Image
var cargo_atlas:Image
var legacy_loose_texture:Texture2D
@onready var brasswater_location: LocationScene = $"BrasswaterHarbor"
@onready var wreckwater_location: LocationScene = $"Wreckwater"
@onready var open_sea_location: LocationScene = $"OpenSea"
@onready var far_sea_location: LocationScene = $"FarSea"
var active_location: LocationScene
@onready var display: Sprite2D = $SeaweedAndBubbles
@onready var effects: Sprite2D = $SplashAndCatch
@onready var treasure_sprite: Sprite2D = $Chest
@onready var treasure_link: Line2D = $ChestAttachment
@onready var schools: Node2D = brasswater_location.get_node("Schools")
@onready var berths: Node2D = $SalvageSites
@onready var surface_view: SurfaceView = brasswater_location.surface_view
@onready var wave_strip: ColorRect = brasswater_location.wave_strip
@onready var water_sprite = brasswater_location.get_node("Seabed")
var _harbor_water_texture: Texture2D
var _harbor_floor: PackedInt32Array
@onready var ocean_environment = wreckwater_location.get_node("UnderwaterWorld")
var _region: Region
@onready var ocean_life: OceanLife = wreckwater_location.get_node("OceanLife")
@onready var line_hunters = wreckwater_location.get_node("LineHunters")
@onready var expedition = wreckwater_location.get_node("Expedition")
@onready var depth_light = wreckwater_location.get_node("DepthLight")

var school_fish: Array = []
var berth_sprites: Array[Sprite2D] = []
const ACTIVE_MARGIN:=52.0
var perf_stock_drawn:=0
var perf_harbor_fish:=0
var _school_state:Dictionary={}
var _harbor_clock:=0.0
var _local_dt:=0.0
var _last_present_phase:float=-1.0
var _kelp_local:Dictionary={}
var _vent_local:Dictionary={}
var _garden_local:Dictionary={}

func _ensure_berth_pool(site_count:int)->void:
	# Storage identities persist offscreen. Only native visual nodes grow.
	while berth_sprites.size()<site_count:
		var slot:=Marker2D.new()
		slot.name="Site%02d" % (berth_sprites.size()+1)
		slot.set_meta("_authored_berth_position",Vector2.ZERO)
		berths.add_child(slot)
		var find:=Sprite2D.new()
		find.name="Salvage"
		find.texture=legacy_loose_texture
		find.region_enabled=true
		find.scale=Vector2(.75,.75)
		find.hide()
		slot.add_child(find)
		berth_sprites.append(find)

func _harbor_time(clocks:Dictionary,id:int)->float:
	var t:=float(clocks.get(id,0.0))+_local_dt
	clocks[id]=t
	return t

var frame_fx := PixelCanvas.new()
var water_fx := PixelCanvas.new()
## Частота оновлення анімованого піксельного шару, кадрів/с.
@export_range(10, 60, 1, "suffix:кадр/с") var частота_малювання: float = 30.0
## Густина об’ємних хвиль біля поверхні; нуль вимикає їх.
@export_range(0, 140, 1) var кількість_хвиль: int = 94
## Кількість світлових смуг під поверхнею.
@export_range(0, 90, 1) var кількість_каустик: int = 32
## Швидкість набігання об’ємних хвиль, у пікселях за секунду.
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
@onready var distant_shelf: DistantShelf = brasswater_location.get_node("DistantShelf")

## The 3D bay; inactive when the painted one is switched back on.
@onready var bay_3d = brasswater_location.get_node("Bay3D")
@onready var wreck_3d = wreckwater_location.get_node("Wreckwater3D")

var carried_sheet: ImageTexture
func bind(state: State) -> void:
	world_state = state
	brasswater_location.bind(self,state)
	wreckwater_location.bind(self,state)
	open_sea_location.bind(self,state)
	far_sea_location.bind(self,state)
	active_location=brasswater_location
	wreckwater_location.deactivate()
	open_sea_location.deactivate()
	far_sea_location.deactivate()
	bay_3d.bring_to_life(self,state)
	for location in [far_sea_location,open_sea_location,wreckwater_location]:
		_use_waters(location)
		ocean_life.bind(state)
		line_hunters.bind(state)
		expedition.bind(state)
	var bundle := _read_art(BG)
	chart = bundle.get_region(Rect2i(0, 0, State.MAP.x, State.MAP.y))
	world_state.floor_points.resize(State.MAP.x)
	for x in range(State.MAP.x):
		var p := bundle.get_pixel(x, State.MAP.y+OCCLUDER_ROWS)
		world_state.floor_points[x] = p.r8+p.g8*256
	distant_shelf.bind(state, water_sprite.texture)
	_harbor_water_texture=water_sprite.texture
	_harbor_floor=world_state.floor_points.duplicate()
	atlas = _read_art(OBJECTS)
	cargo_atlas=_read_art(CARGO_OBJECTS.get_image())
	var carried_cells:=Image.create_empty(MATERIAL_COUNT*CARRIED_TILE,State.DEPTH_BANDS*CARRIED_TILE,false,Image.FORMAT_RGBA8)
	# Separate atlases: 0..5 retain the original salvage/animation sheet;
	# 6..15 use the authored four depth bands in the new cargo sheet.
	for band in range(State.DEPTH_BANDS):
		for idx in range(MATERIAL_COUNT):
			var source:Image=cargo_atlas if Catalog.is_cargo(idx) else atlas
			var column:int=idx-Catalog.SCRAP_COUNT if Catalog.is_cargo(idx) else idx
			var carried:=source.get_region(Rect2i(column*ART_TILE,band*ART_TILE,ART_TILE,ART_TILE))
			carried.resize(CARRIED_TILE,CARRIED_TILE,Image.INTERPOLATE_NEAREST)
			carried_cells.blit_rect(carried,Rect2i(0,0,CARRIED_TILE,CARRIED_TILE),Vector2i(idx,band)*CARRIED_TILE)
	carried_sheet=ImageTexture.create_from_image(carried_cells)
	for school in schools.get_children():
		school_fish.append(school.get_children())
	# One native visual per actual stock identity. Additional authored markers
	# stay hidden when a designer chooses a smaller layout. A larger Inspector
	# layout gets matching native nodes, so no collectible can be invisible.
	var site_count: int = world_state.tuning.spawn_kinds.size()
	for i in range(berths.get_child_count()):
		var find := berths.get_child(i).get_child(0) as Sprite2D
		if legacy_loose_texture==null:legacy_loose_texture=find.texture
		find.hide()
		if i < site_count:
			berth_sprites.append(find)
	_ensure_berth_pool(site_count)
	# Only the transparent effects are generated; all authored art stays in real scene nodes.
	water_fx.bind(display,State.MAP)
	frame_fx.bind(effects,State.MAP)

## Predators, gear, light and the 3D view belong to the hunting water in use.
## The harbor keeps Wreckwater's, which then stands idle.
func _use_waters(location: LocationScene) -> void:
	ocean_life=location.get_node("OceanLife")
	line_hunters=location.get_node("LineHunters")
	expedition=location.get_node("Expedition")
	depth_light=location.get_node("DepthLight")
	wreck_3d=location.get_node("Wreckwater3D" if location==wreckwater_location else "OpenSea3D")

## Switch only the authored geography. Existing sprite/rig/HUD instances survive.
func lively_bay() -> bool:
	return bay_3d.life!=null and active_location==brasswater_location

## The 3D bay shows these layers itself; every other place still needs them.
func _show_flat_layers() -> void:
	var flat:=not lively_bay()
	berths.visible=flat
	effects.visible=flat
	display.visible=flat and not world_state.is_ocean_region()
	schools.visible=display.visible
	treasure_sprite.self_modulate.a=1.0 if flat else 0.0
	treasure_link.self_modulate.a=treasure_sprite.self_modulate.a

func boat_wave_parameters() -> Vector2:
	return Vector2(швидкість_поверхневих_хвиль,амплітуда_хвиль*(_region.висота_хвиль if _region!=null else 1.0)*(1.0+expedition.storm*expedition.налаштування.хвилі_шторму))

func set_voyage_region(profile: Region) -> void:
	last_drawn_region=""
	_last_present_phase=-1.0
	# Keep one continuous celestial clock while moving between independently
	# owned scenes. The inactive scene cannot draw or process.
	var phase:float=active_location.clock_phase() if is_instance_valid(active_location) else brasswater_location.clock_phase()
	_region=profile
	# Both hunting waters are built alike.
	var in_wreck:=profile!=null
	if in_wreck: _use_waters(far_sea_location if world_state.is_far_sea() else (open_sea_location if world_state.is_open_sea() else wreckwater_location))
	else: _use_waters(wreckwater_location)
	active_location=wreck_3d.get_parent() if in_wreck else brasswater_location
	for location in [brasswater_location,wreckwater_location,open_sea_location,far_sea_location]:
		if location!=active_location: location.deactivate()
	surface_view=active_location.surface_view
	wave_strip=active_location.wave_strip
	if profile!=null: ocean_environment=active_location.get_node("UnderwaterWorld")
	water_sprite=brasswater_location.get_node("Seabed") if profile==null else ocean_environment
	if profile!=null:
		ocean_environment.configure(profile)
		world_state.floor_points.resize(world_state.world_extent().x)
		for x in range(world_state.world_extent().x):
			world_state.floor_points[x]=profile.floor_height(x)
	else:
		world_state.floor_points=_harbor_floor.duplicate()
	distant_shelf.visible=profile==null
	ocean_life.visible=in_wreck
	schools.visible=profile==null
	active_location.activate(profile,phase)
	if in_wreck: wreck_3d.bring_to_life(self,world_state)
	ocean_environment.visible=profile!=null and not (in_wreck and wreck_3d.active)
	display.visible=profile==null
	wave_strip.size.x=float(world_state.world_extent().x)
	frame_fx.bind(effects,world_state.world_extent())
	var waves:=wave_strip.material as ShaderMaterial
	if waves!=null:
		waves.set_shader_parameter("pier_mask",surface_view.pier_sprite.texture)
		waves.set_shader_parameter("strip_size",Vector2(float(world_state.world_extent().x),wave_strip.size.y))
	treasure_sprite.hide()
	treasure_link.hide()

func _read_art(resource: Image) -> Image:
	var raw: Image = resource.duplicate()
	if raw.is_compressed():
		raw.decompress()
	if raw.get_format() != Image.FORMAT_RGBA8:
		raw.convert(Image.FORMAT_RGBA8)
	return raw


func _plot_pixel(im: PixelCanvas, pos: Vector2i, color: Color) -> void:
	if pos.x >= 0 and pos.x < im.get_width() and pos.y >= 0 and pos.y < im.get_height():
		im.set_pixelv(pos, color)

func _pixel_line(im: PixelCanvas, a: Vector2i, b: Vector2i, c: Color) -> void:
	var n := maxi(absi(b.x-a.x), absi(b.y-a.y))
	if n == 0:
		_plot_pixel(im, a, c)
		return
	for k in range(n+1):
		_plot_pixel(im, Vector2i(Vector2(a).lerp(Vector2(b), float(k)/n).round()), c)

func _fill(im: PixelCanvas, x: int, y: int, w: int, h: int, color: Color) -> void:
	im.fill_rect(Rect2i(x, y, w, h), color)

## Stable per-instance phase, direction and material inertia. The baked
## trajectory already changes yaw, pitch and roll together; time advances
## smoothly with a gentle irregular swell instead of a new random frame.
func mesh_period(kind:int,site:int)->float:
	var seed:=fposmod(sin(float(site)*12.9898+float(kind)*78.233)*43758.5453,1.0)
	return float(MESH_PERIODS[clampi(kind,0,MESH_PERIODS.size()-1)])*lerpf(.94,1.06,seed)

func mesh_frame(kind:int,site:int,elapsed:float)->int:
	var seed:=fposmod(sin(float(site)*25.731+float(kind)*47.119+2.0)*23984.36,1.0)
	var direction:float=-1.0 if seed<.5 else 1.0
	var wobble:=.095*sin(elapsed*.31+seed*TAU)+.046*sin(elapsed*.17+seed*TAU*2.1)
	var cycles:=seed+direction*(elapsed/mesh_period(kind,site)+wobble)
	return floori(fposmod(cycles,1.0)*float(MESH_FRAMES))

func mesh_motion_region(kind:int,band:int,site:int,elapsed:float,tile:int)->Rect2i:
	return Rect2i(mesh_frame(kind,site,elapsed)*tile,(band*MATERIAL_COUNT+kind)*tile,tile,tile)

func _draw_carried_find(im: PixelCanvas, idx: int, pos: Vector2i, opacity: float, site:int=-1) -> void:
	if opacity <= 0.0:
		return
	var size := Vector2i(CARRIED_TILE,CARRIED_TILE)
	var band:=world_state._depth_band(pos.y)
	if pos.y>State.SURFACE and site>=0:
		im.stamp(MESH_CARRIED,mesh_motion_region(idx,band,site,_held_time(site),CARRIED_TILE),pos-size/2,opacity)
	else:
		# Air and dock retain the existing approved R97 textures.
		im.stamp(carried_sheet,Rect2i(Vector2i(idx,band)*CARRIED_TILE,size),pos-size/2,opacity)

## A caught find spins down in a moment and then stays clamped to the magnet.
const CLAMP_SECONDS := .16
func _held_time(site:int)->float:
	var age:=maxf(0.0,world_state.phase-float(world_state.caught_at.get(site,world_state.phase)))
	return world_state.water.elapsed-age+CLAMP_SECONDS*(1.0-exp(-age/CLAMP_SECONDS))

func _horizontal_stroke(im: PixelCanvas, x: int, y: int, w: int, c: Color) -> void:
	im.fill_rect(Rect2i(x, y, w, 1), c)

func _draw_water_life(im: PixelCanvas) -> void:
	if not bay_3d.active: _draw_depth_garden(im)
	if _raster_origin().y<State.SURFACE+80.0:
		_draw_surface_reflections(im)
		_draw_caustics(im)
	if not bay_3d.active: _draw_kelp(im)
	_draw_vent_bubbles(im)

## Sparse distant spines and little coral/kelp colonies, tucked against the
## terrain behind the interactable objects. Only the transparent art layer is
## painted; the floor contour and salvage remain exactly as before.
var _garden_strength := -1.0
var _garden_marks: Dictionary = {}
var _garden_drawn: Array = []
func _draw_depth_garden(im: PixelCanvas) -> void:
	var strength := clampf(виразність_донних_силуетів, 0.0, 1.0)
	if strength <= 0.0:
		return
	# Most growth is baked on the distant parallax shelf. Leave only two living
	# sprigs among the near rocks, well apart from each other and from the loot.
	var view:=Rect2(Vector2(_raster_origin()),Vector2(State.VIEW)).grow(ACTIVE_MARGIN)
	var colonies := [Vector2i(180, 8), Vector2i(744, 9)]
	for i: int in range(colonies.size()):
		var site: Vector2i = colonies[i]
		var base_y: int = world_state._bed(site.x)
		if not view.has_point(Vector2(site.x,base_y)):continue
		var time:=_harbor_time(_garden_local,i)
		if base_y < State.SURFACE + 35.0:
			continue
		if _garden_strength!=strength:
			_garden_strength=strength
			_garden_marks.clear()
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
			# A sprig has three possible leans. Work each out once, then repeat it.
			var pose := Vector3i(i,stem,sway)
			if _garden_marks.has(pose):
				for mark: Array in _garden_marks[pose]:
					im.set_pixelv(mark[0],mark[1])
				continue
			_garden_drawn=[]
			var bend := root + Vector2i(direction, -floori(length * 0.45))
			var tip := root + Vector2i(direction * (2 + stem % 2) + sway, -length)
			_depth_growth_line(im, root, bend, tint, opacity)
			_depth_growth_line(im, bend, tip, tint, opacity * 0.86)
			_depth_growth_line(im, bend, bend + Vector2i(-direction * 3, -2 - stem % 2), tint, opacity * 0.75)
			_depth_growth_pixel(im, tip, soft_tip, opacity * 0.73)
			_garden_marks[pose]=_garden_drawn

func _depth_growth_pixel(im: PixelCanvas, p: Vector2i, tint: Color, opacity: float) -> void:
	if p.x < 0 or p.x >= State.MAP.x or p.y <= State.SURFACE + 14.0:
		return
	# The foreground sediment and its collision roof never get painted over.
	if p.y < world_state._bed(p.x) and opacity > 0.0:
		var ink := Color.TRANSPARENT.lerp(tint,minf(opacity,1.0))
		_garden_drawn.append([p,ink])
		im.set_pixelv(p,ink)

func _depth_growth_line(im: PixelCanvas, a: Vector2i, b: Vector2i, tint: Color, opacity: float) -> void:
	var length := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if length <= 0:
		_depth_growth_pixel(im, a, tint, opacity)
		return
	for step: int in range(length + 1):
		var point := Vector2i(Vector2(a).lerp(Vector2(b), float(step) / length).round())
		_depth_growth_pixel(im, point, tint, opacity)

## Move the three rolling wave trains on the GPU. The material never alters
## the collision/aim surface or edits the authored ocean pixels.
func _present_waves(cam: Vector2i) -> void:
	var sea_mesh: bool = world_state.is_hunting_region() and wreck_3d.active
	wave_strip.visible = cam.y < State.SURFACE + wave_strip.size.y and кількість_хвиль > 0 and not lively_bay() and not sea_mesh
	if not wave_strip.visible:
		return
	var wave_material := wave_strip.material as ShaderMaterial
	wave_material.set_shader_parameter("phase_seconds",world_state.phase)
	wave_material.set_shader_parameter("pier_world_offset",surface_view.pier_sprite.position)
	if wave_material.get_shader_parameter("pier_mask")!=surface_view.pier_sprite.texture:
		wave_material.set_shader_parameter("pier_mask",surface_view.pier_sprite.texture)
	wave_material.set_shader_parameter("pier_roll",surface_view.pier_sprite.rotation)
	wave_material.set_shader_parameter("travel_speed",швидкість_поверхневих_хвиль)
	wave_material.set_shader_parameter("crest_amplitude",boat_wave_parameters().y)
	wave_material.set_shader_parameter("crest_density",float(кількість_хвиль))

## Sun and moon retain their own reflection, independent of the swell shader.
func _draw_surface_reflections(im: PixelCanvas) -> void:
	var time := world_state.phase
	for source: Dictionary in surface_view.light_reflections():
		var strength := clampf(яскравість_відбиття, 0.0, 1.0) * float(source["strength"])
		if strength > 0.001:
			_draw_light_path(im, time, float(source["x"]), source["color"], strength)

func _draw_light_path(im: PixelCanvas, time: float, source_x: float, light_color: Color, reflection_opacity: float) -> void:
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
func _surface_glint(im:PixelCanvas, x:int, y:int, width:int, tint:Color, alpha:float) -> void:
	if width<=0 or y<0 or y>=im.get_height():
		return
	var left := maxi(0,x)
	var right := mini(im.get_width(),x+width)
	if right>left:
		im.fill_rect(Rect2i(left,y,right-left,1),Color(tint,alpha))

func _draw_caustics(im: PixelCanvas) -> void:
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

func _fish_x(group: int, member: int, time: float) -> float:
	if group<FISH_TRANSIT_GROUPS:
		var half_span:=(float(world_state.world_extent().x)+2.0*SCHOOL_OFFSCREEN_MARGIN)*.5
		var angle:float=(time*float(TRANSIT_SPEED[group])+float(TRANSIT_OFFSETS[group])-member*18.0)/maxf(1.0,half_span)
		if group%2!=0:angle+=PI
		return float(world_state.world_extent().x)*.5-half_span*cos(angle)+sin(time*.83+member*.91)*2.0
	return _local_school_center(group,time).x+cos(TAU*time/LOCAL_ORBIT_SECONDS+group*.81+member*.56)*LOCAL_SWIM_RADIUS+float(member-1)*12.0

func _fish_center(group: int, member: int, time: float) -> Vector2:
	var x: float
	var y: float
	if group<FISH_TRANSIT_GROUPS:
		var travel_length := float(world_state.world_extent().x)+2.0*SCHOOL_OFFSCREEN_MARGIN
		var half_span:=travel_length*.5
		# Smooth continuous turns beyond the visible world on both sides;
		# school member offsets are phase offsets, never flips or wrap jumps.
		var angle:float=(time*float(TRANSIT_SPEED[group])+float(TRANSIT_OFFSETS[group])-member*18.0)/maxf(1.0,half_span)
		if group%2!=0:angle+=PI
		x = float(world_state.world_extent().x)*.5-half_span*cos(angle)
		y = TRANSIT_LANES[group]+sin(time*.29+member*.43+group)*5.0+float(member%2)*7.0
		x += sin(time*.83+member*.91)*2.0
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
		var px := clampf(x+dx,0.0,float(world_state.world_extent().x-1))
		var ix := floori(px)
		var floor_y := lerpf(float(world_state.floor_points[ix]),float(world_state.floor_points[mini(ix+1,world_state.world_extent().x-1)]),px-ix)
		floor_limit = minf(floor_limit,floor_y-FISH_DEPTH_SAFETY)
	return Vector2(x,clampf(y,State.SURFACE+18.0,floor_limit))

func _fish_pose(group: int, member: int, time: float) -> Dictionary:
	var position := _fish_center(group,member,time)
	# The first original atlas bank faces right. For every group, orient
	# from the actual continuous velocity (including a reversal).
	var facing_right := _fish_x(group,member,time+.02)>=_fish_x(group,member,time-.02)
	return {"position":position,"right":facing_right,"frame":posmod(floori(time*(5.5+member*.1)+member),4)}

func _effect_pixel(im: PixelCanvas, p: Vector2i, tint: Color, opacity: float) -> void:
	if opacity<=0.0 or p.x<0 or p.y<0 or p.x>=im.get_width() or p.y>=im.get_height():
		return
	im.set_pixelv(p,tint if opacity>=1.0 else Color.TRANSPARENT.lerp(tint,opacity))

func _vent_age(index: int,time: float) -> float:
	return fposmod(time*(.07+(index%3)*.013)+index*.237,1.0)

func _vent_opacity(age: float) -> float:
	return smoothstep(0.0,EFFECT_FADE_FRACTION,age)*(1.0-smoothstep(1.0-EFFECT_FADE_FRACTION,1.0,age))


func _present_fish() -> void:
	perf_harbor_fish=0
	if world_state.is_ocean_region():return
	var view:=Rect2(Vector2(_raster_origin()),Vector2(State.VIEW)).grow(ACTIVE_MARGIN)
	for group in range(school_fish.size()):
		for member in range(school_fish[group].size()):
			var sprite:=school_fish[group][member] as Sprite2D
			var key:=Vector2i(group,member)
			if not _school_state.has(key):
				_school_state[key]={"time":world_state.phase,"pose":_fish_pose(group,member,world_state.phase)}
			var saved:Dictionary=_school_state[key]
			var pose:Dictionary=saved.pose
			var point:Vector2=pose.position
			sprite.visible=view.has_point(point)
			if not sprite.visible:continue
			perf_harbor_fish+=1
			saved.time=float(saved.time)+_local_dt
			pose=_fish_pose(group,member,float(saved.time))
			saved.pose=pose
			var species:=0 if group in [1,4] else 1
			var body_size:=FISH_BODY_SIZE if species==0 else Vector2i(12,7)
			var atlas_x: int=(0 if pose.right else 96)+24*int(pose.frame)
			sprite.region_rect=Rect2(Vector2(atlas_x,180+species*16),Vector2(body_size))
			sprite.position=(pose.position as Vector2).round()

# Each original integer pose fits inside this fixed patch, including frond tips.
const KELP_PATCH := Vector2i(36, 40)
const KELP_MARGIN := Vector2i(17, 36)
## The sway is one closed loop. Every pose is painted once, on first use, and
## then only copied; a sheet row of KELP_COLUMNS plants shares one upload.
const KELP_STEPS := 96
const KELP_COLUMNS := 7
var _kelp_poses: Dictionary = {}
var _kelp_shown := PackedInt32Array()
var _kelp_sheet: Image
var _kelp_texture: ImageTexture

func _draw_kelp(im: PixelCanvas) -> void:
	if _kelp_sheet==null or _kelp_shown.size()!=кількість_водоростей:
		_kelp_shown.resize(кількість_водоростей)
		_kelp_shown.fill(-1)
		_kelp_sheet=Image.create_empty(KELP_PATCH.x*KELP_COLUMNS,KELP_PATCH.y*maxi(1,ceili(float(кількість_водоростей)/KELP_COLUMNS)),false,Image.FORMAT_RGBA8)
		_kelp_texture=ImageTexture.create_from_image(_kelp_sheet)
	var visible_rect := Rect2i(_raster_origin(), State.VIEW)
	var active_rect := visible_rect.grow(int(ACTIVE_MARGIN))
	var changed := false
	for i in range(кількість_водоростей):
		var x := 8+i*37+(i%3)*3
		var anchor := Vector2i(x, world_state._bed(x)+2)
		var bounds := Rect2i(anchor-KELP_MARGIN, KELP_PATCH)
		if not active_rect.intersects(bounds):
			continue
		var local_time:=_harbor_time(_kelp_local,i)
		if not visible_rect.intersects(bounds):continue
		var cell := Rect2i(Vector2i(i%KELP_COLUMNS,i/KELP_COLUMNS)*KELP_PATCH,KELP_PATCH)
		var step := floori(fposmod(local_time*1.3/TAU,1.0)*KELP_STEPS)%KELP_STEPS
		if _kelp_shown[i]!=step:
			_kelp_shown[i]=step
			var key := i*KELP_STEPS+step
			var patch: Image = _kelp_poses.get(key)
			if patch==null:
				patch=_paint_kelp(i,anchor,(float(step)+.5)/KELP_STEPS*TAU)
				_kelp_poses[key]=patch
			_kelp_sheet.blit_rect(patch,Rect2i(Vector2i.ZERO,KELP_PATCH),cell.position)
			changed=true
		im.stamp(_kelp_texture,cell,bounds.position)
	if changed:_kelp_texture.update(_kelp_sheet)

func _paint_kelp(i: int, anchor: Vector2i, sway: float) -> Image:
	var patch := Image.create_empty(KELP_PATCH.x, KELP_PATCH.y, false, Image.FORMAT_RGBA8)
	var origin := anchor-KELP_MARGIN
	var height := 12+(i*11)%22
	var base := Color("#447777") if i%3 else Color("#4c807a")
	for blade in range(2):
		var prev := Vector2i(anchor.x+blade*2, anchor.y)
		for j in range(1, 7):
			var q := j/6.0
			var dx := (blade*2-1)*q*5+sin(q*4.4+sway+i*.62+blade)*q*(3.5+i%3)
			var v := Vector2i(anchor.x+blade*2+roundi(dx), anchor.y-roundi(q*(height-blade*4)))
			_kelp_line(patch, origin, prev+Vector2i(1, 0), v+Vector2i(1, 0), base)
			_kelp_line(patch, origin, prev, v, Color("#68968a") if (j+blade)%3 == 0 else Color("#56877f"))
			if j == 2 or j == 4:
				_kelp_line(patch, origin, v, v+Vector2i(3 if blade else -3, -3), base)
			prev = v
	return patch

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

const VENTS := [55,174,297,473,603,714,866,937]
func _draw_vent_bubbles(im: PixelCanvas) -> void:
	# Lifetime envelope: emissions grow in, drift continuously, then dissolve.
	# A particle can respawn at its vent only while its opacity is zero.
	var view:=Rect2(Vector2(_raster_origin()),Vector2(State.VIEW)).grow(ACTIVE_MARGIN)
	for i in range(кількість_бульбашок):
		var vent: int = VENTS[i%8]
		var origin:=Vector2(vent,world_state._bed(vent))
		if not view.intersects(Rect2(origin-Vector2(12,118),Vector2(38,124))):continue
		var local_time:=_harbor_time(_vent_local,i)
		var q := _vent_age(i,local_time)
		var opacity := _vent_opacity(q)
		var x := roundi(vent+q*12+sin(local_time*1.25+i*1.7+q*6)*(1+q*4))
		var y := world_state._bed(vent)-6-roundi(q*(64+i%4*15))
		var tint := Color("#84aaa2") if i%3==0 else Color("#5f9293")
		_effect_pixel(im,Vector2i(x,y-1),tint,opacity)
		if i%3==0:
			_effect_pixel(im,Vector2i(x-1,y),Color("#6f9a9a"),opacity)
			_effect_pixel(im,Vector2i(x+1,y),Color("#547f87"),opacity)
			_effect_pixel(im,Vector2i(x,y+1),Color("#547f87"),opacity)

const CARRY_CLUSTER_RADIUS := 24.0
func _fit_carry_terrain(point:Vector2)->Vector2:
	var pos:=point
	var cargo_left:float=world_state.tuning.left_water_limit if world_state.hook.y>=State.SURFACE else 0.0
	pos.x=clampf(pos.x,cargo_left,world_state.world_extent().x-16)
	if world_state.in_labyrinth(world_state.hook): return world_state.constrain_salvage(pos,8.0)
	pos.y=minf(pos.y,world_state._cargo_ceiling(pos.x))
	if world_state.is_ocean_region() and pos.y>=State.SURFACE:
		pos=world_state.constrain_salvage(pos,12.0)
	return pos

# Tethered cargo must stay in the same local connected water as its magnet.
# The loose-salvage projection may jump across a ledge to distant open water.
func _carry_path_clear(hook:Vector2, point:Vector2) -> bool:
	if point.distance_squared_to(hook)>CARRY_CLUSTER_RADIUS*CARRY_CLUSTER_RADIUS: return false
	if not world_state.is_ocean_region(): return true
	var distance:=point.distance_to(hook)
	if distance<.01: return true
	var steps:=maxi(1,ceili(distance/3.0))
	for i in range(1,steps+1):
		var at:=hook.lerp(point,float(i)/steps)
		if at.y<State.SURFACE or world_state.in_labyrinth(at): continue
		var span:Vector2=world_state.ocean_water_span(at.y,0.0)
		if at.x<span.x-.02 or at.x>span.y+.02 or at.y>world_state._bed(at.x)+.02:
			return false
	return true

func _carry_candidate(hook:Vector2, desired:Vector2)->bool:
	# The item must fit at the requested point, never be moved sideways along
	# the entire rock contour by the free-object projector.
	if _fit_carry_terrain(desired).distance_squared_to(desired)>.25: return false
	return _carry_path_clear(hook,desired)

func _close_carry_pose(point:Vector2)->Vector2:
	var hook:Vector2=world_state.hook
	var desired:=hook+(point-hook).limit_length(CARRY_CLUSTER_RADIUS)
	if _carry_candidate(hook,desired): return desired
	# Compress locally toward the puck, retaining the original cargo seat.
	for factor:float in [.85,.70,.55,.40,.25,.10,0.0]:
		var candidate:=hook.lerp(desired,factor)
		if _carry_candidate(hook,candidate): return candidate
	# The smaller magnet sometimes fits beneath a ledge where the sprite
	# cannot. Find a nearby full-footprint point, or overlap the magnet.
	var fitted:=_fit_carry_terrain(hook)
	if _carry_path_clear(hook,fitted): return fitted
	for offset:Vector2 in [Vector2(0,8),Vector2(-8,8),Vector2(8,8),Vector2(0,-8),Vector2(-8,0),Vector2(8,0)]:
		var candidate:=hook+offset
		if _carry_candidate(hook,candidate): return candidate
	return hook

func _attachment(index: int, slot: int) -> Vector2:
	# One compact, staggered group on the actual magnet. Its shape follows
	# movement continuously; terrain only squeezes each local offset.
	var side:=0.0 if slot==0 else (-1.0 if slot%2 else 1.0)
	var angle:=sin(world_state.phase*2.9-slot*.65)*minf(2.5,1.0+slot*.45)+world_state.tilt*.105
	var pos:=world_state.hook+world_state.cargo_attachment_offset+Vector2(side*(6.0+minf(slot*1.2,7.0))+angle,floori((slot+1)/2.0)*3.0)
	var coast_at_pickup:Vector2=world_state.caught_from.get(index,world_state.hook)
	var slope:=world_state._bed(coast_at_pickup.x+12)-world_state._bed(coast_at_pickup.x-12)
	var tuck_side:=1.0 if slope>=0 else -1.0
	if slot>0 and slot%2==0:tuck_side=-tuck_side
	var clearance:=INF if world_state.in_labyrinth(world_state.hook) else world_state.floor_for_magnet(world_state.hook.x)-world_state.hook.y
	var tuck:=1.0-smoothstep(0.0,22.0,clearance)
	var side_pose:=world_state.hook+Vector2(tuck_side*(8.0+minf(slot*1.1,6.0))+angle,2.0+slot*.65)
	pos=_close_carry_pose(pos.lerp(side_pose,tuck))
	var captured:float=world_state.caught_at.get(index,world_state.phase)
	var from:Vector2=world_state.caught_from.get(index,pos)
	var age:=maxf(0.0,world_state.phase-captured)
	var eased:=smoothstep(0.0,.24,age)
	# Retain the original brief attraction from the loose object's position.
	# Once hooked, the settled cluster must stay near the moving magnet.
	var attached:=from.lerp(pos,eased)
	var settle:=sin(maxf(0,age-.14)*22.0)*exp(-maxf(0,age-.14)*9.0)*minf(1,age*5.0)
	attached+=Vector2(clampf(-world_state.vel.x*.018,-1.7,1.7)*eased,settle*1.65)
	return _close_carry_pose(attached)

func _draw_actor(im: PixelCanvas) -> void:
	var p := Vector2i(world_state.hook.round())
	# Splashes and the aim mark sit on the visible sea, not the painted line.
	var sea_top:float=State.SURFACE-surface_view.sea_lift()
	var snapped := world_state.mode == State.SNAPPED
	if snapped and world_state.clock < .24:
		for i in range(5):
			var direction := Vector2.from_angle(TAU*i/5.0+.16)
			var start := world_state.abort_from+Vector2(0,-12)+direction*(3+world_state.clock/.24*12)
			_pixel_line(im,Vector2i(start.round()),Vector2i((start+direction*3).round()),Color("#dfc39c"))
	if world_state.mode in [State.DESCENDING, State.DIVING] and (world_state.mode != State.DIVING or world_state.vel.length()>18):
		for j in range(1, world_state.trail.size(), 2):
			var tp := Vector2i(world_state.trail[j].round())
			if tp.y>State.SURFACE+7 and tp.distance_to(p)>4:
				var x := tp.x+roundi(sin(world_state.phase*4.1+j)*2)
				_horizontal_stroke(im, x, tp.y-j/2, 1+j%3, Color("#94b6aa") if j<4 else Color("#638a91"))
	if world_state.splash_time>0:
		var t := 1-world_state.splash_time/world_state.tuning.splash_seconds
		for side in [-1, 1]:
			var x := roundi(world_state.splash_pos.x+side*(3+t*32))
			_horizontal_stroke(im, x, roundi(sea_top+t*3), maxi(2, 8-roundi(t*6)), Color("#d4dbba") if t<.45 else Color("#9bbeb0"))
			for j in range(3):
				var u := minf(1, t*(1.5+j*.27))
				if u<1:
					var pos := world_state.splash_pos+Vector2(side*(2+u*(14+j*5)), sea_top-State.SURFACE-(7+j*2)*sin(PI*u))
					_plot_pixel(im, Vector2i(pos.round()), Color("#d0dbc2"))
		# A second, weaker ring trails the initial splash instead of a single expanding dash.
		if t>.15 and t<.88:
			var wt := (t-.15)/.73
			for s in [-1, 1]:
				var x2 := roundi(world_state.splash_pos.x+s*(1+wt*22.0))
				_horizontal_stroke(im, x2, roundi(sea_top+2+wt*2.5), 2+roundi(2*(1-wt)), Color("#a1c2b1"))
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
		if world_state.mode == State.DIVING and world_state.lifting and world_state.hook.y<State.SURFACE:
			handoff = smoothstep(0.0,12.0,world_state.hook.distance_to(world_state.home_anchor))
		for j in range(world_state.carry.size()-1,-1,-1):
			_draw_carried_find(im, world_state.water.kind(world_state.carry[j]), Vector2i(_attachment(world_state.carry[j],j).round()), handoff, world_state.carry[j])
	if world_state.mode == State.SURFACE_AIM and not world_state.crossing.active():
		# Copper plumb marker sits on the actual ripple being chosen, not on a bottom item.
		var x := roundi(world_state.aim_marker_x)
		# On the open sea the mark rides the waves instead of a level line.
		if world_state.is_open_sea():
			var wave := boat_wave_parameters()
			sea_top=State.SURFACE+SeaMotion.sea_line(SeaMotion.height(x,world_state.phase,wave.x,wave.y,SeaMotion.field(world_state.phase)),surface_view.sea_lift())
		var y := roundi(sea_top-7+sin(world_state.phase*3)*1.2)
		for j in range(4):
			_horizontal_stroke(im, x-3+j, y+j, 7-2*j, Color("#59686a"))
			if j<3:
				_horizontal_stroke(im, x-2+j, y+j, 5-2*j, Color("#e9c896"))
		_horizontal_stroke(im, x-9, roundi(sea_top+1), 5, Color("#e4c997"))
		_horizontal_stroke(im, x+5, roundi(sea_top+1), 5, Color("#e4c997"))
	if world_state.mode != State.SURFACE_AIM and not world_state.is_ocean_region():
		var wheel := Vector2i(bay_3d.WINCH) if bay_3d.active else Vector2i(90,74)
		var dir := -1 if world_state.lifting else 1
		var arm := Vector2i(roundi(2*cos(world_state.phase*8*dir)), roundi(2*sin(world_state.phase*8*dir)))
		_pixel_line(im, wheel, wheel+arm, Color("#c8aa80"))

## Only texture sampling is pixel-snapped. All world layers share this smooth GPU transform.
func place_camera() -> void:
	position = -world_state.camera_offset * State.WORLD_SCALE
	if distant_shelf.is_visible_in_tree():distant_shelf.place_camera(world_state.camera_offset)
	if active_location==wreck_3d.get_parent():
		if wreck_3d.active:
			wreck_3d.present(world_state.camera_offset,active_location.clock_phase(),world_state.phase)
		else:
			ocean_environment.cover_camera(world_state.camera_offset)
		depth_light.cover_camera(world_state.camera_offset)
	if active_location==brasswater_location: bay_3d.present(world_state.camera_offset,active_location.clock_phase(),world_state.phase)

func _raster_origin() -> Vector2i:
	return Vector2i(world_state.camera_offset.round()).clamp(Vector2i(0,-roundi(world_state.sky_room())), world_state.world_extent()-State.VIEW)

## A held item, its magnet, and their trail are presented at the same cadence.
## Do not repaint the seafloor, bubbles, fauna or weather just to move the rig.
func _present_treasure() -> void:
	if world_state.is_ocean_region():
		treasure_sprite.hide()
		treasure_link.hide()
		return
	var landing: bool=world_state.treasure_recovered and world_state.phase-world_state.treasure_banked_at<world_state.налаштування_скрині.час_посадки
	treasure_sprite.visible=not world_state.treasure_recovered or (world_state.has_method("treasure_on_dock") and world_state.treasure_on_dock())
	treasure_link.visible=treasure_sprite.visible and world_state.treasure_attached and world_state.phase-world_state.treasure_attach_time>=.10
	if not treasure_sprite.visible:
		return
	treasure_sprite.position=world_state.treasure_pose().round()
	treasure_sprite.rotation=world_state.treasure_rotation()
	if treasure_link.visible:
		# A small iron attachment visibly joins the swinging cargo to the
		# same magnet socket as normal scrap, never to the camera.
		var socket: Vector2=(world_state.hook+world_state.cargo_attachment_offset).round()
		var eyelet:=treasure_sprite.position+Vector2(0,-8).rotated(treasure_sprite.rotation)
		treasure_link.points=PackedVector2Array([socket,eyelet.round()])
	var depth := clampf((treasure_sprite.position.y-State.SURFACE)/390.0,0.0,1.0)
	var tint:=Color.WHITE.lerp(Color(0.58,0.77,0.78),depth*0.8)
	if world_state.treasure_attached:
		var attach_age: float=world_state.phase-world_state.treasure_attach_time
		tint=tint.lerp(Color(1.0,.86,.55),maxf(0.0,1.0-attach_age/.6)*.48)
	elif landing:
		var progress: float=clampf((world_state.phase-world_state.treasure_banked_at)/world_state.налаштування_скрині.час_посадки,0.0,1.0)
		tint=tint.lerp(Color(1.0,.91,.63),sin(PI*progress)*.40)
	treasure_sprite.modulate=tint

## The 3D vessel alone follows every display frame; nothing else is redrawn.
func present_vessel() -> void:
	surface_view.present(world_state.phase,_raster_origin())

func present_motion(with_vessel: bool = true) -> void:
	if world_state.is_hunting_region():
		line_hunters.present()
		expedition.present()
	# At 60Hz the same pixel pose, cable anchor, wave contact and spool
	# update together; expensive weather/stock raster remains at its old rate.
	if world_state.is_ocean_region():
		if with_vessel: surface_view.present(world_state.phase,_raster_origin())
		_present_waves(_raster_origin())
	_present_treasure()
	if lively_bay(): return
	var origin := _raster_origin()
	frame_fx.begin(origin,State.VIEW)
	_draw_actor(frame_fx)

## Full resources and at least a freshly presented target frame are required.
## Texture import is synchronous, but upload/presentation has its own barrier.
func region_ready(destination:String) -> bool:
	if world_state==null or world_state.current_region_id!=destination or last_drawn_region!=destination:return false
	if active_location==null or not active_location.is_visible_in_tree() or not surface_view.region_ready(_region) or water_sprite.texture==null or world_state.water.sites.is_empty():return false
	if _region==null and water_sprite.texture!=_harbor_water_texture:return false
	if ocean_life.visible!=world_state.is_hunting_region() or distant_shelf.visible!=(_region==null):return false
	if wave_strip.visible and wave_strip.material.get_shader_parameter("pier_mask")!=surface_view.pier_sprite.texture:return false
	return world_state.camera_offset.distance_to(world_state.surface_camera_offset())<.5

func render_frame() -> void:
	_present_treasure()
	_show_flat_layers()
	var cam := _raster_origin()
	place_camera()
	_local_dt=clampf(world_state.phase-_last_present_phase,0.0,.08) if _last_present_phase>=0 else 0.0
	_last_present_phase=world_state.phase
	if not world_state.is_ocean_region():
		water_fx.begin(cam,State.VIEW)
	surface_view.present(world_state.phase, cam)
	surface_view.draw_air()
	_present_waves(cam)
	if lively_bay():
		region_draw_serial+=1
		last_drawn_region=world_state.current_region_id
		return
	if distant_shelf.visible: distant_shelf.animate(world_state.phase)
	if world_state.is_ocean_region():
		if world_state.is_hunting_region():
			if not wreck_3d.active: ocean_environment.present(world_state.phase, Vector2(cam), Vector2(State.VIEW))
			ocean_life.present(world_state.phase, cam)
			line_hunters.present()
			expedition.present()
		active_location.get_node("OceanCurrents").present(world_state.water.current_field,world_state.water.elapsed,Rect2(Vector2(cam),Vector2(State.VIEW)))
	else:
		_draw_water_life(water_fx)
		_present_fish()
	perf_stock_drawn=0
	var stock_count:int=world_state.water.sites.size()
	_ensure_berth_pool(stock_count)
	var visible_stock:=Rect2(Vector2(cam),Vector2(State.VIEW)).grow(ACTIVE_MARGIN)
	# A resting find is tested by its anchor alone, before any other work.
	var near_stock:=visible_stock.grow(24.0)
	var stock:=world_state.water.sites
	for i in range(berth_sprites.size()):
		var item:Sprite2D=berth_sprites[i]
		if i>=stock_count:
			item.hide()
			continue
		var site:=stock[i]
		if site.stage==State.WaterStock.Stage.LOOSE and not near_stock.has_point(site.anchor):
			if item.visible:item.hide()
			continue
		var opacity:float=world_state.water.visibility(i)
		if opacity<=0.0:
			# A reused/camera-culled sprite must not retain yesterday's
			# full-opacity face when a new zero-opacity reveal is born.
			item.self_modulate.a=0.0
			item.hide()
			continue
		# Cheap static envelope before calculating any bob, collision or pose.
		var envelope:=Rect2(site.anchor-Vector2(24,24),Vector2(48,48))
		if site.stage!=State.WaterStock.Stage.LOOSE:
			envelope=envelope.merge(Rect2(site.origin-Vector2(24,24),Vector2(48,48)))
		if not visible_stock.intersects(envelope):
			item.hide()
			continue
		var at_world := world_state._item_pos(i)
		if not visible_stock.has_point(at_world):
			item.hide()
			continue
		perf_stock_drawn+=1
		var p := Vector2i(at_world.round())
		var material:int=world_state.water.kind(i)
		var cargo:=Catalog.is_cargo(material)
		var water := world_state.water
		var stage: int = site.stage
		var floating: bool = not water.is_grounded(i) and (world_state.tuning.random_spawn_positions or world_state.tuning.suspended_depth[i]>0.0) and stage in [State.WaterStock.Stage.LOOSE,State.WaterStock.Stage.ARRIVING]
		var motion:=floating and at_world.y>State.SURFACE
		var target_texture:Texture2D=MESH_MOTION if motion else (CARGO_OBJECTS if cargo else legacy_loose_texture)
		if item.texture!=target_texture:item.texture=target_texture
		var column:int=material-Catalog.SCRAP_COUNT if cargo else material
		var band:=world_state._depth_band(p.y)
		item.region_rect=Rect2(mesh_motion_region(material,band,i,water.elapsed,ART_TILE)) if motion else Rect2(column*ART_TILE,band*ART_TILE,ART_TILE,ART_TILE)
		# One continuous anchor for display and gameplay; never round the floating pose.
		item.global_position = to_global(at_world)
		var tilt: float = world_state.течія_знахідок.lean(i,material,water.elapsed,floating)
		# Lost items follow their own physical trajectory; don't make them bounce
		# through a planted/seabed pose. Arrival rotations grow with visibility.
		item.rotation = (tilt*opacity if not motion else 0.0) if not water.is_grounded(i) and stage in [State.WaterStock.Stage.LOOSE,State.WaterStock.Stage.ARRIVING] else 0.0
		if not world_state.is_ocean_region() and not floating:
			var bottom := world_state._bed(at_world.x)
			var distance_to_bed := float(bottom)-at_world.y
			if distance_to_bed>=0.0 and distance_to_bed<15.0:
				var shadow := 0.22*(1.0-smoothstep(5.0,15.0,distance_to_bed))*opacity
				_surface_glint(water_fx,p.x-3,roundi(bottom),7,Color("#263f47"),shadow)
		# Commit the new material, position and faded alpha before showing
		# a recycled sprite, including re-entry after offscreen culling.
		item.self_modulate.a = opacity
		item.show()
		var flash := fposmod(world_state.phase*.68+i*1.39, 5.1)
		if not world_state.is_ocean_region() and not cargo and opacity>=1 and flash<.16:
			var dx: int = [-4, 4, -5, 0, -1, -4][material]
			var dy: int = [-4, -1, -4, -5, -6, -4][material]
			_horizontal_stroke(water_fx, p.x+dx, p.y+dy, 2, Color("#96aba1"))
	frame_fx.begin(cam,State.VIEW)
	_draw_actor(frame_fx)
	region_draw_serial+=1
	last_drawn_region=world_state.current_region_id
