extends Node2D
## Composes the low-resolution bay, fauna, cable and loot. Rendering never mutates
## the dive, credits money, or advances a timer. Pixel offsets are sprite geometry.
const State = preload("res://scripts/dive_state.gd")
const SurfaceView = preload("res://scripts/surface_view.gd")
const BG = preload("res://art/brasswater.png")
const OBJECTS = preload("res://art/salvage.png")
const ART_TILE := 32
const LOOSE_TILE := 24
const OPACITY_STEPS := 20
const DOCK_HANDOFF_START := .78
const HARDWARE_FADE_START := .66
const CARRIED_TILE := 21
const MATERIAL_COUNT := 6
const OCCLUDER_ROWS := 166
const WAVELET_COUNT := 94
const CAUSTIC_COUNT := 32
const KELP_COUNT := 26
const VENT_PARTICLES := 43
const ROPE_SEGMENTS := 17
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
const EFFECT_MARGIN := 24.0
const EFFECT_FADE_FRACTION := .18

var world_state: State
var chart: Image
var foreground: Image
var atlas: Image
var frame: Image
@onready var display: Sprite2D = $ВодоростіТаБульбашки
@onready var effects: Sprite2D = $БризкиТаУлов
@onready var schools: Node2D = $Зграї
@onready var berths: Node2D = $МісцяЗнахідок
@onready var seabed: Sprite2D = $МорськеДно
@onready var surface_view: SurfaceView = $НадВодою
var effects_texture: ImageTexture
var school_fish: Array = []
var berth_sprites: Array[Sprite2D] = []
var frame_fx: Image
## Частота оновлення анімованого піксельного шару, кадрів/с.
@export_range(10, 60, 1, "suffix:кадр/с") var частота_малювання: float = 30.0
## Кількість ліній світла біля поверхні води.
@export_range(0, 140, 1) var кількість_хвиль: int = 94
## Кількість світлових смуг під поверхнею.
@export_range(0, 90, 1) var кількість_каустик: int = 32
## Кількість кущів ламінарії, що рухаються разом із течією.
@export_range(0, 26, 1) var кількість_водоростей: int = 26
## Кількість бульбашок у бухті.
@export_range(0, 128, 1) var кількість_бульбашок: int = 43

var screen_texture: ImageTexture
var small_finds: Array[Image] = []
var carried_finds: Array[Image] = []
var arrival_skins: Array[Image] = []
func bind(state: State) -> void:
	world_state = state
	var bundle := _read_art(BG)
	chart = bundle.get_region(Rect2i(0, 0, State.MAP.x, State.MAP.y))
	foreground = bundle.get_region(Rect2i(0, State.MAP.y, State.MAP.x, OCCLUDER_ROWS))
	world_state.floor_points.resize(State.MAP.x)
	for x in range(State.MAP.x):
		var p := bundle.get_pixel(x, State.MAP.y+OCCLUDER_ROWS)
		world_state.floor_points[x] = p.r8+p.g8*256
	atlas = _read_art(OBJECTS)
	# Cache 6 x 4 depth-graded scaled cells once, never resize during play.
	for band in range(State.DEPTH_BANDS):
		for idx in range(MATERIAL_COUNT):
			var src := atlas.get_region(Rect2i(idx*ART_TILE, band*ART_TILE, ART_TILE, ART_TILE))
			var carried := src.duplicate()
			src.resize(LOOSE_TILE, LOOSE_TILE, Image.INTERPOLATE_NEAREST)
			carried.resize(CARRIED_TILE, CARRIED_TILE, Image.INTERPOLATE_NEAREST)
			for opacity_index in range(OPACITY_STEPS+1):
				arrival_skins.append(_with_opacity(src, float(opacity_index)/OPACITY_STEPS))
			small_finds.append(src)
			carried_finds.append(carried)
	for school in schools.get_children():
		school_fish.append(school.get_children())
	for slot in berths.get_children():
		berth_sprites.append(slot.get_child(0) as Sprite2D)
	# Only the transparent effects are rasterized; all authored art stays in real scene nodes.
	frame = Image.create(State.MAP.x, State.MAP.y, false, Image.FORMAT_RGBA8)
	frame_fx = Image.create(State.MAP.x, State.MAP.y, false, Image.FORMAT_RGBA8)
	var viewport_image := Image.create(State.VIEW.x,State.VIEW.y,false,Image.FORMAT_RGBA8)
	screen_texture = ImageTexture.create_from_image(viewport_image)
	effects_texture = ImageTexture.create_from_image(viewport_image)
	display.texture = screen_texture
	effects.texture = effects_texture

func _read_art(resource: Image) -> Image:
	var raw: Image = resource.duplicate()
	if raw.is_compressed():
		raw.decompress()
	if raw.get_format() != Image.FORMAT_RGBA8:
		raw.convert(Image.FORMAT_RGBA8)
	return raw


func _plot_pixel(im: Image, pos: Vector2i, color: Color) -> void:
	if pos.x >= 0 and pos.x < im.get_width() and pos.y >= 0 and pos.y < im.get_height():
		im.set_pixelv(pos, color)

func _pixel_line(im: Image, a: Vector2i, b: Vector2i, c: Color) -> void:
	var n := maxi(absi(b.x-a.x), absi(b.y-a.y))
	if n == 0:
		_plot_pixel(im, a, c)
		return
	for k in range(n+1):
		_plot_pixel(im, Vector2i(Vector2(a).lerp(Vector2(b), float(k)/n).round()), c)

func _fill(im: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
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

func _draw_find(im: Image, idx: int, pos: Vector2i, attached := false, opacity := 1.0) -> void:
	if opacity <= 0.0:
		return
	var skin := world_state._depth_band(pos.y)*MATERIAL_COUNT+idx
	var cell: Image = (carried_finds if attached else small_finds)[skin]
	if opacity < .999:
		cell = _with_opacity(cell,opacity) if attached else arrival_skins[skin*(OPACITY_STEPS+1)+clampi(roundi(opacity*OPACITY_STEPS),0,OPACITY_STEPS)]
	im.blend_rect(cell, Rect2i(Vector2i.ZERO, cell.get_size()), pos-cell.get_size()/2)

func _horizontal_stroke(im: Image, x: int, y: int, w: int, c: Color) -> void:
	im.fill_rect(Rect2i(x, y, w, 1), c)

func _draw_water_life(im: Image) -> void:
	_draw_wavelets(im)
	_draw_caustics(im)
	_draw_kelp(im)
	_draw_vent_bubbles(im)

func _draw_wavelets(im: Image) -> void:
	# Continuous waves cross the whole world. Their padded wrap is never visible.
	for i in range(кількість_хвиль):
		var x := roundi(fposmod(i*67+world_state.phase*(1.3+i%4), State.MAP.x+EFFECT_MARGIN*2.0)-EFFECT_MARGIN)
		var y := 93+i%9+roundi(sin(world_state.phase*1.4+i)*1.2)
		var width := 2+roundi((sin(world_state.phase*1.5+i*.8)+1)*(2+i%4))
		var opacity := smoothstep(125.0, 157.0, float(x))
		_effect_stroke(im, Vector2i(x,y), width, Color("#96bab0") if i%4==0 else Color("#6fa4a2"), opacity)
	for i in range(22):
		var x := roundi(460+sin(i*25.7+world_state.phase*.8)*(5+i*1.25))
		var y := 93+i+roundi(sin(world_state.phase*.7+i*.71)*1.2)
		var width := 2+roundi((sin(world_state.phase*2.1+i)+1)*(2+i%5))
		_horizontal_stroke(im,x-width/2,y,width,Color("#d2c9a8") if i%3 else Color("#e4d2af"))

func _draw_caustics(im: Image) -> void:
	# Padded wrap, with a soft reduction in reflected light near the pier.
	for i in range(кількість_каустик):
		var cx := roundi(fposmod(161+i*39+world_state.phase*(1+i%2), State.MAP.x+EFFECT_MARGIN*2.0)-EFFECT_MARGIN)
		var cy := 104+(i*17)%64+roundi(sin(world_state.phase*.8+i)*2)
		var opacity := maxf(smoothstep(118.0,157.0,float(cx)),smoothstep(131.0,150.0,float(cy)))
		var color := Color("#64a39e") if cy<121 else (Color("#478d93") if cy<146 else Color("#3e8290"))
		var bend := roundi(2*sin(world_state.phase*1.2+i))
		for k in range(5):
			_effect_pixel(im,Vector2i(cx+k,cy+roundi(float(k)*bend/4.0)),color,opacity)
		_effect_stroke(im,Vector2i(cx+4,cy+bend),4+i%7,color,opacity)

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
	for x in range(width):
		_effect_pixel(im,p+Vector2i(x,0),tint,opacity)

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

func _draw_kelp(im: Image) -> void:
	# Kelp blades are segmented (root fixed, tip moves); two leaf tones belong in the local water.
	for i in range(кількість_водоростей):
		var x := 8+i*37+(i%3)*3
		var y := world_state._bed(x)+2
		var height := 12+(i*11)%22
		for blade in range(2):
			var prev := Vector2i(x+blade*2, y)
			for j in range(1, 7):
				var q := j/6.0
				var dx := (blade*2-1)*q*5+sin(q*4.4+world_state.phase*1.3+i*.62+blade)*q*(3.5+i%3)
				var v := Vector2i(x+blade*2+roundi(dx), y-roundi(q*(height-blade*4)))
				var base := Color("#447777") if i%3 else Color("#4c807a")
				_pixel_line(im, prev+Vector2i(1, 0), v+Vector2i(1, 0), base)
				_pixel_line(im, prev, v, Color("#68968a") if (j+blade)%3 == 0 else Color("#56877f"))
				if j in [2, 4]:
					_pixel_line(im, v, v+Vector2i(3 if blade else -3, -3), base)
				prev = v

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

func _draw_float(im: Image) -> void:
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

func _draw_actor(im: Image) -> void:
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
			_draw_find(im,world_state.tuning.spawn_kinds[world_state.carry[j]],Vector2i(_attachment(world_state.carry[j],j).round()),true,handoff)
	if world_state.mode == State.SURFACE_AIM:
		# Copper plumb marker sits on the actual ripple being chosen, not on a bottom item.
		var x := roundi(world_state.surface_x)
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

func render_frame() -> void:
	var cam := Vector2i(world_state.camera_offset.round()).clamp(Vector2i.ZERO, State.MAP-State.VIEW)
	position = -Vector2(cam)*State.WORLD_SCALE
	frame.fill(Color.TRANSPARENT)
	frame_fx.fill(Color.TRANSPARENT)
	surface_view.present(world_state.phase, cam)
	surface_view.draw_air()
	_draw_water_life(frame)
	_present_fish()
	for i in range(berth_sprites.size()):
		var opacity: float = world_state.water.visibility(i)
		var item: Sprite2D = berth_sprites[i]
		item.visible = opacity > 0.0
		if not item.visible:
			continue
		var p := Vector2i(world_state._item_pos(i).round())
		var material := world_state.tuning.spawn_kinds[i]
		item.region_rect = Rect2(material*ART_TILE,world_state._depth_band(p.y)*ART_TILE,ART_TILE,ART_TILE)
		item.global_position = to_global(Vector2(p))
		item.self_modulate.a = opacity
		var flash := fposmod(world_state.phase*.68+i*1.39, 5.1)
		if opacity>=1 and flash<.16:
			var dx: int = [-4, 4, -5, 0, -1, -4][material]
			var dy: int = [-4, -1, -4, -5, -6, -4][material]
			_horizontal_stroke(frame_fx, p.x+dx, p.y+dy, 2, Color("#96aba1"))
	_draw_actor(frame_fx)
	var region := Rect2i(cam,State.VIEW)
	display.position = Vector2(cam)
	effects.position = Vector2(cam)
	screen_texture.update(frame.get_region(region))
	effects_texture.update(frame_fx.get_region(region))
