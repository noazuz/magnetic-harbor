@tool
extends Resource
## One authored sea location. Geography and the independent loot mix are data,
## while banking, upgrades, and the continuous cable stay in the common rig.
const Tuning = preload("res://scripts/harbor_tuning.gd")
const Catalog = preload("res://scripts/salvage_catalog.gd")
const BoatSeaMotion = preload("res://scripts/boat_sea_motion.gd")
@export_group("Місцевість")
@export var назва: String = "Wreckwater"
@export var вода: Texture2D
@export var човен: Texture2D
@export var небо: Texture2D
@export var горизонт: Texture2D
@export var розмір_океану := Vector2i(1408,4450)
## Native skiff sprite's hull centre, measured in the actual artwork.
@export_range(0.0,154.0,0.5) var центр_човна: float = 86.0
@export_range(0.0,154.0,1.0) var лівий_борт: float = 32.0
@export_range(0.0,154.0,1.0) var правий_борт: float = 140.0

@export var профіль_дна: PackedVector2Array
@export_group("Знахідки")
## Materials are stable inventory IDs. The repeated list is a weighted pool.
@export var ваги_знахідок := PackedInt32Array([0,4,0,4,2,3,4,0,5,1,4,3,2,0,4,5,3,0,2,4,1,0])
@export_group("Рух човна")
@export_range(0.0,2.0,0.1,"suffix:пікс") var амплітуда: float = 0.9
@export_range(0.1,4.0,0.05,"suffix:рад/с") var швидкість: float = 1.4
@export_range(0.0,1.0,0.1,"suffix: px") var амплітуда_гойдання: float = 1.0
@export_range(0.1,2.0,0.05,"suffix: рад/с") var частота_гойдання: float = 0.78
@export_group("Side rock contours (world coordinates)")
@export var left_cliff := PackedVector2Array()
@export var right_cliff := PackedVector2Array()
## Contours are sorted vertically; their outer faces are solid.
func cliff_at(y: float, left: bool) -> float:
	var points := left_cliff if left else right_cliff
	if points.is_empty(): return 0.0 if left else float(розмір_океану.x-1)
	if y<=points[0].y:return points[0].x
	if y>=points[-1].y:return points[-1].x
	var lo:=0
	var hi:=points.size()-1
	while hi-lo>1:
		var mid:=(hi+lo)>>1
		if points[mid].y<y:lo=mid
		else:hi=mid
	var a:=points[lo]
	var b:=points[hi]
	return lerpf(a.x,b.x,clampf((y-a.y)/maxf(1.0,b.y-a.y),0.0,1.0))

## Exact circle clearance against every intersecting contour segment.
func water_span(y: float, radius: float) -> Vector2:
	return Vector2(_circle_edge(y, radius, true), _circle_edge(y, radius, false))

func _circle_edge(y: float, radius: float, left: bool) -> float:
	var points := left_cliff if left else right_cliff
	var direction := 1.0 if left else -1.0
	var edge := cliff_at(y, left) + direction * radius
	if points.size() < 2 or radius <= 0.0:
		return edge
	var first := 0
	var last := points.size() - 1
	while last - first > 1:
		var middle := (first + last) / 2
		if points[middle].y < y - radius:
			first = middle
		else:
			last = middle
	for index in range(first, points.size() - 1):
		var a := points[index]
		var b := points[index + 1]
		if a.y > y + radius:
			break
		if b.y < y - radius:
			continue
		var slope := (b.x - a.x) / maxf(0.001, b.y - a.y)
		var low := maxf(-radius, a.y - y)
		var high := minf(radius, b.y - y)
		var offset := clampf(direction * slope * radius / sqrt(1.0 + slope * slope), low, high)
		var boundary := a.x + slope * (y + offset - a.y)
		var candidate := boundary + direction * sqrt(maxf(0.0, radius * radius - offset * offset))
		edge = maxf(edge, candidate) if left else minf(edge, candidate)
	return edge

func floor_clearance(x: float, radius: float) -> float:
	var ceiling := float(floor_height(x)) - radius
	for column in range(floori(x - radius), ceili(x + radius) + 1):
		var offset := clampf(float(column) - x, -radius, radius)
		var clearance := sqrt(maxf(0.0, radius * radius - offset * offset))
		ceiling = minf(ceiling, float(floor_height(column)) - clearance)
	return ceiling

func above_floor(point: Vector2, radius: float) -> bool:
	# Most actors are thousands of pixels above the bottom.
	var shallowest := float(розмір_океану.y - 160)
	for vertex in профіль_дна:
		shallowest = minf(shallowest, vertex.y)
	return point.y + radius < shallowest

func contains_water(point: Vector2, radius: float = 0.0) -> bool:
	if point.y < 92.0 + radius or (not above_floor(point, radius) and point.y > floor_clearance(point.x, radius)):
		return false
	var span := water_span(point.y, radius)
	return point.x >= span.x and point.x <= span.y

func floor_height(x: float) -> int:
	if профіль_дна.is_empty(): return розмір_океану.y-160
	for i in range(1,профіль_дна.size()):
		var a:=профіль_дна[i-1]
		var b:=профіль_дна[i]
		if x<=b.x:
			return roundi(lerpf(a.y,b.y,clampf((x-a.x)/maxf(1.0,b.x-a.x),0.0,1.0)))
	return roundi(профіль_дна[-1].y)
func boat_x_offset() -> float:
	return roundf(розмір_океану.x*0.5-центр_човна)
func bob_offset(time: float) -> float:
	return roundf(sin(time*швидкість)*амплітуда)
func sway_offset(time: float) -> float:
	return roundf(sin(time*частота_гойдання)*амплітуда_гойдання)
@export_range(0.0,3.0,0.1,"suffix: deg") var крен_човна: float = 1.8

## Same irregular swells as the two Wreckwater surface shaders.
func tidal_height(x:float,time:float,speed:float,amplitude:float) -> float:
	return BoatSeaMotion.height(x,time,speed,amplitude,BoatSeaMotion.field(time))

func boat_transform(time:float,speed:float,amplitude:float) -> Transform2D:
	var center:float=boat_x_offset()+центр_човна
	# A heavy hull responds to a wave just after its crest reaches it.
	var lag:=time-.24
	var wave:=BoatSeaMotion.field(lag)
	var front:=BoatSeaMotion.height(center-43.0,lag,speed,amplitude,wave)
	var back:=BoatSeaMotion.height(center+43.0,lag,speed,amplitude,wave)
	var mid:=BoatSeaMotion.height(center,lag,speed,amplitude,wave)
	var limit:=deg_to_rad(крен_човна)
	var pitch:=atan2(back-front,86.0)*1.5+limit*(.50*BoatSeaMotion.correlated(lag,3.1,97)+.30*BoatSeaMotion.correlated(lag,6.3,17))
	var roll:=limit*tanh(pitch/maxf(.001,limit))
	var pivot:=Vector2(центр_човна,92.0)
	var sway:=BoatSeaMotion.surge(lag,частота_гойдання)*амплітуда_гойдання
	var heave:float=(front+back)*.31+mid*.38
	var shift:=Vector2(boat_x_offset()+sway,heave)+pivot-pivot.rotated(roll)
	return Transform2D(roll,shift)

func buoy_target(time:float,speed:float,amplitude:float) -> float:
	var delayed:=boat_transform(time-.24,speed,amplitude).get_rotation()
	var older:=boat_transform(time-.54,speed,amplitude).get_rotation()
	var limit:=maxf(.001,deg_to_rad(крен_човна))
	return BoatSeaMotion.buoy(time,delayed/limit,(delayed-older)/(.30*limit))

@export_group("Random stock - all flooded water")
## Only the tiny starter quota is reachable with basic gear. Every other
## find samples the entire actual legal water area, across all depths.
@export_range(1,8,1) var starter_scrap_count:int=3
@export_range(8,72,1) var open_water_stock_count:int=56
@export_range(0.0,1.0,.01) var open_water_scrap_fraction:float=.35
@export_range(40.0,150.0,1.0) var starter_depth_limit:float=94.0
## Time margin for the BASIC, near-surface starter placement only.
@export_range(.35,.80,.01) var starter_time_fraction:float=.70
## Repeated IDs establish probability, not guaranteed occurrence.
@export var cargo_pool:=PackedInt32Array([6,7,8,9,10,11,12,13,14,15,6,7,8,9,11,15])

@export_group("Scenic contact footprints")
## Rectangles generated from the actual opaque pixels of each static prop
## or the full swept drawing envelope of each moving decoration.
@export var decor_footprints:=PackedVector4Array()
@export var loot_half_extents:=PackedVector2Array()
@export var crab_sites:=PackedVector2Array()
@export var kelp_sites:=PackedVector2Array()

func loot_half_size(kind:int) -> Vector2:
	return loot_half_extents[kind] if kind>=0 and kind<loot_half_extents.size() else Vector2(13,13)

func decor_rect(raw:Vector4) -> Rect2:
	return Rect2(Vector2(raw.x,raw.y),Vector2(raw.z,raw.w))

func decor_clear(point:Vector2,half:Vector2) -> bool:
	var left := point.x - half.x
	var right := point.x + half.x
	var top := point.y - half.y
	var bottom := point.y + half.y
	for raw in decor_footprints:
		if right <= raw.x or left >= raw.x + raw.z:
			continue
		if bottom > raw.y and top < raw.y + raw.w:
			return false
	return true

func material_pool(starter:bool) -> PackedInt32Array:
	var result:=PackedInt32Array()
	var configured:PackedInt32Array=ваги_знахідок if starter else cargo_pool
	for kind in configured:
		if (starter and kind>=0 and kind<Catalog.SCRAP_COUNT) or (not starter and Catalog.is_cargo(kind)):
			result.append(kind)
	if result.is_empty():
		for kind in range(0 if starter else Catalog.SCRAP_COUNT,Catalog.SCRAP_COUNT if starter else Catalog.COUNT):
			result.append(kind)
	return result

## Every new nonstarter rolls independently between both weighted pools;
## no depth rule determines the material. Starter items stay ordinary.
func sample_kind(starter:bool,rng:RandomNumberGenerator) -> int:
	var ordinary:=starter or rng.randf()<open_water_scrap_fraction
	var pool:=material_pool(ordinary)
	return pool[rng.randi_range(0,pool.size()-1)]

func for_dive(base: Tuning) -> Tuning:
	var local: Tuning=base.duplicate(true)
	var starters:=clampi(starter_scrap_count,1,8)
	var slots:=starters+clampi(open_water_stock_count,8,72)
	local.spawn_capacity=slots
	local.starter_quota=starters
	local.shallow_drift_sites=PackedInt32Array()
	local.initial_debris_sites=PackedInt32Array()
	# Storage and editor compatibility arrays only; random spawn never
	# uses these placeholder positions. Expand with the editable stock.
	local.spawn_kinds.resize(slots)
	local.spawn_x.resize(slots)
	local.height_above_bed.resize(slots)
	local.suspended_depth.resize(slots)
	for i in range(slots):
		local.initial_debris_sites.append(i)
		if i<starters:local.shallow_drift_sites.append(i)
		var pool:=material_pool(i<starters)
		local.spawn_kinds[i]=pool[i%pool.size()]
		local.spawn_x[i]=704.0
		local.height_above_bed[i]=14.0
		local.suspended_depth[i]=100.0
	local.left_water_limit=12.0
	local.random_spawn_positions=true
	local.bottom_right_spawn_weight=0.0
	return local

@export_group("Underwater atmosphere")
@export_range(0.0, 0.8, 0.01) var bubble_opacity := 0.24
