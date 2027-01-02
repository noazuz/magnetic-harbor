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
@export var небо: Texture2D
@export var горизонт: Texture2D
@export var розмір_океану := Vector2i(1408,4450)
## Hull centre inside the 154 px wide boat frame.
@export_range(0.0,154.0,0.5) var центр_човна: float = 86.0

@export var профіль_дна: PackedVector2Array:
	set(value):
		профіль_дна=value
		_floor_ready=false
## Ходи всередині гори, яких не описують боки та дно; порожньо, якщо їх немає.
@export var лабіринт: Resource
@export_group("Знахідки")
## Materials are stable inventory IDs. The repeated list is a weighted pool.
@export var ваги_знахідок := PackedInt32Array([0,4,0,4,2,3,4,0,5,1,4,3,2,0,4,5,3,0,2,4,1,0])
@export_group("Рух човна")
@export_range(0.0,2.0,0.1,"suffix:пікс") var амплітуда: float = 0.9
@export_range(0.1,4.0,0.05,"suffix:рад/с") var швидкість: float = 1.4
@export_range(0.0,1.0,0.1,"suffix: px") var амплітуда_гойдання: float = 1.0
@export_range(0.1,2.0,0.05,"suffix: рад/с") var частота_гойдання: float = 0.78
## Висота хвиль у спокійну погоду відносно Wreckwater.
@export_range(0.5,5.0,0.05) var висота_хвиль: float = 1.0
## Наскільки середній рівень води піднято, щоб западини не оголювали тло.
@export_range(1.0,60.0,0.5,"suffix:пкс") var запас_води: float = 4.0
## На скільки вище стоїть камера над човном, щоб було видно більше неба.
@export_range(0.0,140.0,1.0,"suffix:пкс") var небо_над_човном: float = 0.0
@export_group("Спорядження в цій місцевості")
## Тутешня безодня набагато глибша: ліска, заряд і рух множаться лише тут.
@export_range(1.0,8.0,.1) var множник_ліски: float = 1.0
@export_range(1.0,8.0,.1) var множник_заряду: float = 1.0
@export_range(1.0,4.0,.1) var множник_занурення: float = 1.0
@export_range(1.0,4.0,.1) var множник_підйому: float = 1.0
@export_group("Side rock contours (world coordinates)")
@export var left_cliff := PackedVector2Array():
	set(value):
		left_cliff=value
		_left_rows=PackedInt32Array()
		_open_bands.clear()
@export var right_cliff := PackedVector2Array():
	set(value):
		right_cliff=value
		_right_rows=PackedInt32Array()
		_open_bands.clear()
## Exact native open-water classification for foreground cable occlusion.
@export var rope_foreground_mask: Texture2D
## Monotone old-to-new world depth knots; current compact Wreckwater retains
## whole authored native material strips. Saved old stock maps only once.
@export var legacy_depth_map := PackedVector2Array()
func remap_legacy_depth(y:float) -> float:
	if legacy_depth_map.size()<2:return y
	if y<=legacy_depth_map[0].x:return legacy_depth_map[0].y
	for index in range(1,legacy_depth_map.size()):
		var a:Vector2=legacy_depth_map[index-1]
		var b:Vector2=legacy_depth_map[index]
		if y<=b.x:return lerpf(a.y,b.y,clampf((y-a.x)/maxf(1.0,b.x-a.x),0.0,1.0))
	return legacy_depth_map[-1].y

# --- Derived lookup tables -------------------------------------------------
# Terrain is queried hundreds of times per frame. These tables only skip the
# searching; every answer is computed from the same authored vertices.
# Assigning a source property above discards its table.
const DECOR_ROW:=64.0
var _left_rows:=PackedInt32Array()
var _right_rows:=PackedInt32Array()
var _floor_ready:=false
var _floor_shallowest:=0.0
var _floor_deepest:=0.0
var _floor_columns:=PackedFloat32Array()
var _decor_rows:Array[PackedVector4Array]=[]
var _tallest_loot:=-1.0
const OPEN_BAND:=16.0
var _open_bands:=PackedVector2Array()

## For each whole row: the last contour vertex strictly above it.
func _index_contour(points:PackedVector2Array)->PackedInt32Array:
	var rows:=PackedInt32Array()
	rows.resize(maxi(1,ceili(points[-1].y)+2))
	var at:=0
	for y in range(rows.size()):
		while at<points.size()-2 and points[at+1].y<float(y):at+=1
		rows[y]=at
	return rows

func _index_floor()->void:
	_floor_ready=true
	_floor_shallowest=float(розмір_океану.y-160)
	for vertex in профіль_дна:
		_floor_shallowest=minf(_floor_shallowest,vertex.y)
	_floor_deepest=_floor_shallowest if профіль_дна.is_empty() else 0.0
	for vertex in профіль_дна:
		_floor_deepest=maxf(_floor_deepest,vertex.y)
	_floor_columns.resize(розмір_океану.x)
	for x in range(розмір_океану.x):
		_floor_columns[x]=float(floor_height(float(x)))

## Nothing above this depth can touch the sea bed.
func shallowest_floor()->float:
	if not _floor_ready:_index_floor()
	return _floor_shallowest

## The very bottom of the location, for regions whose bed rises into hills.
func deepest_floor()->float:
	if not _floor_ready:_index_floor()
	return _floor_deepest

func _index_decor()->void:
	_decor_rows.clear()
	_decor_rows.resize(maxi(1,ceili(float(розмір_океану.y)/DECOR_ROW)+1))
	for raw in decor_footprints:
		for row in range(_decor_row(raw.y),_decor_row(raw.y+raw.w)+1):
			_decor_rows[row].append(raw)

func _decor_row(y:float)->int:
	return clampi(floori(y/DECOR_ROW),0,_decor_rows.size()-1)

## Innermost wall positions inside each band of rows.
func _index_open_bands()->void:
	_open_bands.resize(maxi(1,ceili(float(розмір_океану.y)/OPEN_BAND)+1))
	for band in range(_open_bands.size()):
		var top:=float(band)*OPEN_BAND
		_open_bands[band]=Vector2(maxf(cliff_at(top,true),cliff_at(top+OPEN_BAND,true)),minf(cliff_at(top,false),cliff_at(top+OPEN_BAND,false)))
	# A wall is straight between vertices, so only they can protrude further.
	for vertex in left_cliff:
		var band:=clampi(floori(vertex.y/OPEN_BAND),0,_open_bands.size()-1)
		_open_bands[band].x=maxf(_open_bands[band].x,vertex.x)
	for vertex in right_cliff:
		var band:=clampi(floori(vertex.y/OPEN_BAND),0,_open_bands.size()-1)
		_open_bands[band].y=minf(_open_bands[band].y,vertex.x)

func open_columns(top:float,bottom:float)->Vector2:
	if _open_bands.is_empty():_index_open_bands()
	var last:=_open_bands.size()-1
	var span:=Vector2(-INF,INF)
	for band in range(clampi(floori(top/OPEN_BAND),0,last),clampi(floori(bottom/OPEN_BAND),0,last)+1):
		span.x=maxf(span.x,_open_bands[band].x)
		span.y=minf(span.y,_open_bands[band].y)
	return span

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
	var count := points.size()
	if count < 2 or radius <= 0.0:
		return cliff_at(y, left) + direction * radius
	var rows := _left_rows if left else _right_rows
	if rows.is_empty():
		rows = _index_contour(points)
		if left: _left_rows = rows
		else: _right_rows = rows
	var first := rows[clampi(floori(y - radius), 0, rows.size() - 1)]
	while first < count - 2 and points[first + 1].y < y - radius:
		first += 1
	# The same segment and interpolation as cliff_at, without a second search.
	var edge: float
	if y <= points[0].y:
		edge = points[0].x
	elif y >= points[count - 1].y:
		edge = points[count - 1].x
	else:
		var at := first
		while at < count - 2 and points[at + 1].y < y:
			at += 1
		var upper := points[at]
		var lower := points[at + 1]
		edge = lerpf(upper.x, lower.x, clampf((y - upper.y) / maxf(1.0, lower.y - upper.y), 0.0, 1.0))
	edge += direction * radius
	for index in range(first, count - 1):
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
	if not _floor_ready:_index_floor()
	var ceiling := float(floor_height(x)) - radius
	var width := _floor_columns.size()
	for column in range(floori(x - radius), ceili(x + radius) + 1):
		var offset := clampf(float(column) - x, -radius, radius)
		var clearance := sqrt(maxf(0.0, radius * radius - offset * offset))
		var bed := _floor_columns[column] if column >= 0 and column < width else float(floor_height(column))
		ceiling = minf(ceiling, bed - clearance)
	return ceiling

func above_floor(point: Vector2, radius: float) -> bool:
	# Most actors are thousands of pixels above the bottom.
	if not _floor_ready:_index_floor()
	return point.y + radius < _floor_shallowest

func contains_water(point: Vector2, radius: float = 0.0) -> bool:
	if point.y < 92.0 + radius or (not above_floor(point, radius) and point.y > floor_clearance(point.x, radius)):
		return false
	var span := water_span(point.y, radius)
	return point.x >= span.x and point.x <= span.y

func floor_height(x: float) -> int:
	if профіль_дна.is_empty(): return розмір_океану.y-160
	var hi:=профіль_дна.size()-1
	if hi<1 or x>профіль_дна[hi].x: return roundi(профіль_дна[-1].y)
	var lo:=0
	while hi-lo>1:
		var mid:=(hi+lo)>>1
		if профіль_дна[mid].x<x:lo=mid
		else:hi=mid
	var a:=профіль_дна[lo]
	var b:=профіль_дна[hi]
	return roundi(lerpf(a.y,b.y,clampf((x-a.x)/maxf(1.0,b.x-a.x),0.0,1.0)))
func boat_x_offset() -> float:
	return roundf(розмір_океану.x*0.5-центр_човна)
func bob_offset(time: float) -> float:
	return roundf(sin(time*швидкість)*амплітуда)
func sway_offset(time: float) -> float:
	return roundf(sin(time*частота_гойдання)*амплітуда_гойдання)

@export_group("Surface vessel steering")
@export_range(10.0,240.0,1.0) var boat_cruise_speed:=98.0
@export_range(.5,12.0,.1) var boat_acceleration:=2.8
@export_range(.5,12.0,.1) var boat_braking:=4.6
@export_range(90.0,300.0,1.0) var boat_bank_margin:=120.0

## Same irregular swells as the two Wreckwater surface shaders.
func tidal_height(x:float,time:float,speed:float,amplitude:float) -> float:
	return BoatSeaMotion.height(x,time,speed,amplitude,BoatSeaMotion.field(time))

## Where the boat frame stands: steering plus a slow sideways surge. Heave,
## pitch and roll belong to the 3D hull itself.
func boat_drift(time:float,travel_x:float=0.0) -> float:
	return boat_x_offset()+travel_x+BoatSeaMotion.surge(time-.24,частота_гойдання)*амплітуда_гойдання

@export_group("Random stock - all flooded water")
## Only the tiny starter quota is reachable with basic gear. Every other
## find samples the entire actual legal water area, across all depths.
@export_range(1,8,1) var starter_scrap_count:int=3
@export_range(8,160,1) var open_water_stock_count:int=56
@export_range(0.0,1.0,.01) var open_water_scrap_fraction:float=.35
## Без брухту з гавані: навіть речі біля поверхні — вантаж із Wreckwater.
@export var лише_вантаж: bool=false
@export_range(40.0,150.0,1.0) var starter_depth_limit:float=94.0
## Time margin for the BASIC, near-surface starter placement only.
@export_range(.35,.80,.01) var starter_time_fraction:float=.70
## Repeated IDs establish probability, not guaranteed occurrence.
@export var cargo_pool:=PackedInt32Array([6,7,8,9,10,11,12,13,14,15,6,7,8,9,11,15])

@export_group("Scenic contact footprints")
## Rectangles generated from the actual opaque pixels of each static prop
## or the full swept drawing envelope of each moving decoration.
@export var decor_footprints:=PackedVector4Array():
	set(value):
		decor_footprints=value
		_decor_rows.clear()
## Lights of the living rock: x, y, reach and 1 for the ember of a hot vent,
## 0 for a cold glow. Written by the terrain generator of the location.
@export var glow_sites:=PackedVector4Array()
@export var loot_half_extents:=PackedVector2Array():
	set(value):
		loot_half_extents=value
		_tallest_loot=-1.0
@export var crab_sites:=PackedVector2Array()
@export var kelp_sites:=PackedVector2Array()

## Upper bound of loot_half_size().y, for cheap overlap rejection.
func tallest_loot_half() -> float:
	if _tallest_loot<0.0:
		_tallest_loot=13.0
		for half in loot_half_extents:_tallest_loot=maxf(_tallest_loot,half.y)
	return _tallest_loot

func loot_half_size(kind:int) -> Vector2:
	return loot_half_extents[kind] if kind>=0 and kind<loot_half_extents.size() else Vector2(13,13)

func decor_rect(raw:Vector4) -> Rect2:
	return Rect2(Vector2(raw.x,raw.y),Vector2(raw.z,raw.w))

func decor_clear(point:Vector2,half:Vector2) -> bool:
	var left := point.x - half.x
	var right := point.x + half.x
	var top := point.y - half.y
	var bottom := point.y + half.y
	if _decor_rows.is_empty():_index_decor()
	for row in range(_decor_row(top),_decor_row(bottom)+1):
		for raw in _decor_rows[row]:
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
	var ordinary:=not лише_вантаж and (starter or rng.randf()<open_water_scrap_fraction)
	var pool:=material_pool(ordinary)
	return pool[rng.randi_range(0,pool.size()-1)]

func for_dive(base: Tuning) -> Tuning:
	var local: Tuning=base.duplicate(true)
	var starters:=clampi(starter_scrap_count,1,8)
	var slots:=starters+clampi(open_water_stock_count,8,160)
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
		var pool:=material_pool(i<starters and not лише_вантаж)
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
