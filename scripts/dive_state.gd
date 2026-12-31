extends Node2D
## Shared, typed world state. The renderer reads it; harbor.gd advances it.
## Pixel/atlas geometry is fixed by the original artwork, not game balance.
const WaterStock = preload("res://scripts/water_stock.gd")
const Tuning = preload("res://scripts/harbor_tuning.gd")
const UpgradeRules = preload("res://scripts/upgrade_rules.gd")
const TreasureTuning = preload("res://scripts/treasure_tuning.gd")
const VIEW := Vector2i(704, 396)
const DESIGN := Vector2i(640, 360)
const WORLD_SCALE := float(DESIGN.x)/VIEW.x
const MAP := Vector2i(960, 620)
const SURFACE := 92.0
const PULLEY := Vector2i(143, 64)
const HOME := Vector2(143, 81)
const CAST_RIGHT_MARGIN := 8.0
const CAST_DEFAULT_X := 298.0
const DEPTH_BAND_PX := 108.0
const DEPTH_BANDS := 4
## Значення за замовчуванням збігаються з артом; у грі координати беруться з маркерів Причалу.
var pulley_anchor := Vector2(PULLEY)
var home_anchor := HOME
const REGION_HARBOR := "harbor"
const REGION_WRECK := "wreckwater"
const REGION_OPEN := "opensea"
## Beyond the pearl. A working id: name and look of the place are still open.
const REGION_FAR := "farsea"
const OceanProfile = preload("res://scripts/voyage_region.gd")
var collision_region: OceanProfile
var current_region_id: String = REGION_HARBOR
var world_dimensions := MAP
var vessel_left_edge := 0.0
var vessel_right_edge := 0.0
# Displacement from the authored center berth; independent of swell heave.
var boat_travel_x := 0.0
var boat_travel_velocity := 0.0
func world_extent() -> Vector2i:
	return world_dimensions
func surface_camera_offset() -> Vector2:
	return Vector2(clampf(float(world_dimensions.x-VIEW.x)*.5+boat_travel_x,0.0,maxf(0.0,float(world_dimensions.x-VIEW.x))),-sky_room()) if is_ocean_region() else Vector2.ZERO
## Extra sky above the boat, in pixels: the camera rests that much higher.
func sky_room() -> float:
	return collision_region.небо_над_човном if is_ocean_region() and collision_region!=null else 0.0
## The crane stands at the stern: right of the hull until the boat turns round.
func crane_side() -> float:
	return -1.0 if home_anchor.x<(vessel_left_edge+vessel_right_edge)*.5 else 1.0
func default_cast_x() -> float:
	return home_anchor.x+110.0*crane_side() if is_ocean_region() else CAST_DEFAULT_X
func min_cast_x_for(cable: float) -> float:
	if not is_ocean_region(): return tuning.cast_min_x
	return maxf(surface_camera_offset().x+CAST_RIGHT_MARGIN,pulley_anchor.x-cable*tuning.cast_reach_per_line_pixel)
func max_cast_x_for(cable: float) -> float:
	return clampf(pulley_anchor.x+cable*tuning.cast_reach_per_line_pixel,min_cast_x_for(cable),surface_camera_offset().x+VIEW.x-CAST_RIGHT_MARGIN)
func min_cast_x() -> float:
	return min_cast_x_for(available_cast_cable())
func normalize_cast_x(x: float) -> float:
	var target:=clampf(x,min_cast_x(),max_cast_x())
	# A surface entry cannot intersect the wooden hull. The magnet is free
	# to swim under it and can be cast into real water on either side.
	if is_ocean_region() and target>=vessel_left_edge-5.0 and target<=vessel_right_edge+5.0:
		var left:=vessel_left_edge-6.0
		var right:=vessel_right_edge+6.0
		target=left if absf(target-left)<absf(target-right) and left>=min_cast_x() else right
	return clampf(target,min_cast_x(),max_cast_x())

func is_ocean_region() -> bool:
	return current_region_id in [REGION_WRECK,REGION_OPEN,REGION_FAR]

## Wreckwater alone: Ironjaw, falling wrecks and the parts of the compass.
func is_wreck_region() -> bool:
	return current_region_id==REGION_WRECK

## No land in sight: its own weather and its own hunters.
func is_open_sea() -> bool:
	return current_region_id in [REGION_OPEN,REGION_FAR]

func is_far_sea() -> bool:
	return current_region_id==REGION_FAR

## Waters with predators, expedition gear, dive events and a lantern.
func is_hunting_region() -> bool:
	return current_region_id in [REGION_WRECK,REGION_OPEN,REGION_FAR]

var lifting := false
var cargo_attachment_offset := Vector2(0,10)
const CARGO_HALF_WIDTH := 9.0
# RETURNING is a reserved historical mode value; direct shore reeling never enters it.
enum {SURFACE_AIM, CASTING, DESCENDING, DIVING, RETURNING, SNAPPED}
const SalvageDrift = preload("res://scripts/salvage_drift.gd")
@export_group("Оформлення знахідок")
@export var течія_знахідок: SalvageDrift = SalvageDrift.new()
@export_group("Баланс гри")
## Ресурс налаштувань руху, закидання, течії, знахідок та цін.
@export var налаштування_гавані: Tuning = preload("res://balance/harbor_tuning.tres")
## Ресурс вартості та ефектів покращень магазину.
@export var правила_покращень: UpgradeRules = preload("res://balance/upgrade_rules.tres")
@export_group("")
# Preserve the typed English API used by the director and existing test fixtures.
var tuning: Tuning:
	get: return налаштування_гавані
	set(value): налаштування_гавані = value
var rules: UpgradeRules:
	get: return правила_покращень
	set(value): правила_покращень = value
# Session-only flags; all real upgrade values remain unchanged.
var debug_unlimited_time := false
var debug_unlimited_line := false
func debug_time_enabled() -> bool:
	return OS.is_debug_build() and debug_unlimited_time

func debug_line_enabled() -> bool:
	return OS.is_debug_build() and debug_unlimited_line

func debug_world_line_limit() -> float:
	# A generous finite corner-to-corner radius never alters terrain collisions.
	var reach_x:=maxf(absf(pulley_anchor.x),absf(float(world_dimensions.x)-pulley_anchor.x))
	var reach_y:=maxf(absf(pulley_anchor.y),absf(float(world_dimensions.y)-pulley_anchor.y))
	return Vector2(reach_x,reach_y).length()+32.0

func available_cast_cable() -> float:
	return maxf(cable_limit,debug_world_line_limit()) if debug_line_enabled() else cable_limit

var cable_limit: float
var dive_budget: float
var steering_speed: float
var reel_multiplier: float = 1.0
@export var налаштування_скрині: TreasureTuning = preload("res://balance/treasure.tres")
var treasure_recovered := false
var treasure_attached := false
var treasure_attach_time := -100.0
var treasure_banked_at := -100.0
const TREASURE_HALF_WIDTH := 14.0
const TREASURE_HALF_HEIGHT := 11.0
## Dock-synchronized maximum cargo for the next dive.
var capacity_limit: int = 1
var mode: int = SURFACE_AIM
var hook := HOME
var vel := Vector2.ZERO
var camera_offset := Vector2.ZERO
# The target is authoritative for clicks; the copper marker eases independently.
var surface_x := CAST_DEFAULT_X
var aim_marker_x := CAST_DEFAULT_X
var entry := Vector2(CAST_DEFAULT_X, SURFACE)
var phase := 0.0  # Continuous animation time.
var clock := 0.0  # Time since entering the active phase.
var dive_left := 0.0
var floor_points := PackedInt32Array()
var abort_from := Vector2.ZERO
var tilt := 0.0
var trail: Array[Vector2] = []
## Live bends of the line made by Wreckwater predators (see line_hunters.gd).
var line_grips: Array[Dictionary] = []
## These are per-tide SPAWN indices, not resource kinds or permanent inventory counts.
var carry: Array[int] = []
## Unique Wreckwater valuables on the magnet; see scripts/expedition.gd.
var special_cargo: Array = []
## Expedition.Kind.PEARL. The pearl clings by itself and takes no place.
const PEARL := 10
## The hull is being dragged under and stays in the picture down there.
var plunging := false

func pearl_on_magnet() -> bool:
	for item in special_cargo:
		if item.kind==PEARL: return true
	return false

var water := WaterStock.new()
var spawn_rate := 1.0
var caught_from: Dictionary = {}
var caught_at: Dictionary = {}
var splash_time := 0.0
var splash_pos := Vector2.ZERO
var pickup_time := 0.0
var pickup_pos := Vector2.ZERO

func _bed(x: float) -> int:
	return floor_points[clampi(roundi(x), 0, world_dimensions.x-1)]

func floor_for_magnet(x: float) -> float:
	var radius := tuning.puck_radius
	if collision_region != null:
		return minf(collision_region.floor_clearance(x, radius), float(_bed(x)) - tuning.floor_clearance)
	return mini(_bed(x), mini(_bed(x-radius), _bed(x+radius)))-tuning.floor_clearance

func _cargo_ceiling(x: float) -> float:
	return mini(_bed(x), mini(_bed(x-CARGO_HALF_WIDTH), _bed(x+CARGO_HALF_WIDTH)))-tuning.floor_clearance

## All rock response and visual salvage placement share this exact contour.
func ocean_water_span(y:float,radius:float) -> Vector2:
	if collision_region==null: return Vector2(tuning.left_water_limit,world_dimensions.x-tuning.right_edge_padding)
	var span:=collision_region.water_span(y,radius)
	return Vector2(maxf(span.x,tuning.left_water_limit),minf(span.y,world_dimensions.x-tuning.right_edge_padding))

## Columns that are open for this whole depth range (never wider than the truth).
func open_water_columns(top:float,bottom:float) -> Vector2:
	var span:=collision_region.open_columns(top,bottom)
	return Vector2(maxf(span.x,tuning.left_water_limit),minf(span.y,world_dimensions.x-tuning.right_edge_padding))

const CaveLine = preload("res://scripts/cave_line.gd")
## The line's way through the passages of a mountain, where there are any.
var cave_line := CaveLine.new()

## Inside a mountain, where neither its bed nor its cliffs mean anything.
func in_labyrinth(point: Vector2, radius: float = 0.0) -> bool:
	return cave_line.labyrinth!=null and cave_line.labyrinth.holds(point,radius)

func constrain_salvage(point: Vector2, radius: float = 12.0) -> Vector2:
	if collision_region == null:
		return point
	# Whatever is dragged through a passage belongs to that passage.
	if cave_line.labyrinth!=null and cave_line.labyrinth.near(point) and cave_line.labyrinth.room(point)>-20.0 and not collision_region.contains_water(point,0.0):
		return cave_line.labyrinth.project(point,radius)
	var result := point
	if collision_region.above_floor(point, radius):
		# Clear of the bed: only the walls can act, and one projection is final.
		var walls := ocean_water_span(point.y, radius)
		return Vector2(clampf(point.x, walls.x, walls.y), point.y)
	# Alternate bottom and wall projections at the sloping junction.
	for iteration in range(3):
		var previous := result
		if not collision_region.above_floor(result, radius):
			result.y = minf(result.y, collision_region.floor_clearance(result.x, radius))
		var span := ocean_water_span(result.y, radius)
		result.x = clampf(result.x, span.x, span.y)
		if result == previous:
			break
	return result

func treasure_anchor() -> Vector2:
	var x := clampf(налаштування_скрині.координата_скрині,tuning.left_water_limit+TREASURE_HALF_WIDTH,world_dimensions.x-tuning.right_edge_padding-TREASURE_HALF_WIDTH)
	# Contact is determined by the opaque foot of each sprite column, not
	# its transparent padded rectangle. The authored local shelf follows
	# the complete base at the stock x (tools/treasure_shelf.py). Keep it upright.
	return Vector2(x,_treasure_floor(x)-налаштування_скрині.проміжок_над_дном)

const TREASURE_BOTTOM_PROFILE := [19,19,20,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,22,21,21,20,20,19,18]
func _treasure_floor(x: float) -> float:
	var center := float(world_dimensions.y)
	for i in TREASURE_BOTTOM_PROFILE.size():
		# PNG x=2..30, y=0..23, centered around (16,12).
		center=minf(center,float(_bed(x+float(i-14)))-float(TREASURE_BOTTOM_PROFILE[i]-11))
	return center

func treasure_pose() -> Vector2:
	var anchor := treasure_anchor()
	if treasure_recovered:
		var t:=clampf((phase-treasure_banked_at)/налаштування_скрині.час_посадки,0.0,1.0)
		var dock:=home_anchor+Vector2(-25,-10)
		return treasure_landing_from.lerp(dock,smoothstep(0.0,1.0,t))+Vector2.UP*sin(PI*t)*12.0
	if not treasure_attached:
		return anchor
	var target := hook+Vector2.DOWN*налаштування_скрині.відступ_вантажу
	target.x+=sin(phase*3.4)*налаштування_скрині.бічне_гойдання-clampf(vel.x*.025,-4.0,4.0)
	var fraction:=smoothstep(0.0,налаштування_скрині.час_підчеплення,phase-treasure_attach_time)
	var pose:=anchor.lerp(target,fraction)
	if pose.y>=SURFACE:
		pose.y=minf(pose.y,_treasure_floor(pose.x)-2.0)
	return pose

var treasure_landing_from := Vector2.ZERO
func treasure_rotation() -> float:
	if not treasure_attached: return 0.0
	var fraction:=smoothstep(0.0,налаштування_скрині.час_підчеплення,phase-treasure_attach_time)
	var pose:=treasure_pose()
	var relief:=smoothstep(2.0,9.0,_treasure_floor(pose.x)-pose.y) if pose.y>=SURFACE else 1.0
	return deg_to_rad(sin(phase*3.4)*налаштування_скрині.кут_гойдання-clampf(vel.x*.035,-5.0,5.0))*fraction*relief


func cargo_count() -> int:
	return carry.size()+special_cargo.size()-int(pearl_on_magnet())+int(treasure_attached)

func _depth_band(y: float) -> int:
	return clampi(floori((y-SURFACE)/DEPTH_BAND_PX), 0, DEPTH_BANDS-1)

func _item_pos(spawn: int) -> Vector2:
	return water.position(spawn)

func _world_point(screen: Vector2) -> Vector2:
	return screen/WORLD_SCALE+camera_offset

func _screen_point(world: Vector2) -> Vector2:
	return (world-camera_offset)*WORLD_SCALE

func max_cast_x() -> float:
	# The cast target pays out the approach plus the working depth; the crane stays the only anchor.
	return max_cast_x_for(available_cast_cable())

## One continuous physical radius, including the selected cast approach.
## The line upgrade increases available payout; no fictitious horizontal plane.
func normal_paid_line_limit() -> float:
	return maxf(1.0,pulley_anchor.distance_to(entry)+cable_limit)

func paid_line_limit() -> float:
	var normal:=normal_paid_line_limit()
	return maxf(normal,debug_world_line_limit()) if debug_line_enabled() else normal

enum DescentLimit { NONE, SEABED, LINE_DEPTH, TETHER }

## The sole depth constraint supplied by the line is the radial circle.
## Terrain and actual shoreline remain independent physical boundaries.
func tether_depth_at(x: float) -> float:
	var dx := x-pulley_anchor.x
	var limit := paid_line_limit()
	return pulley_anchor.y+sqrt(maxf(0.0,limit*limit-dx*dx))

func downward_ceiling_at(x: float) -> float:
	return minf(floor_for_magnet(x),tether_depth_at(x))

## Distinguish an actual depth upgrade limit from sediment and diagonal tension.
func descent_limit_reason() -> DescentLimit:
	if mode!=DIVING or lifting or hook.y<SURFACE:
		return DescentLimit.NONE
	var floor_y := INF if cave_line.active() else floor_for_magnet(hook.x)
	var rope_y := tether_depth_at(hook.x)
	if floor_y<=rope_y+0.5 and hook.y>=floor_y-0.5:
		return DescentLimit.SEABED
	if hook.distance_to(pulley_anchor)>=paid_line_limit()-0.6:
		return DescentLimit.TETHER
	return DescentLimit.NONE

func _surface_valid(screen: Vector2) -> bool:
	if not Rect2(Vector2.ZERO,Vector2(DESIGN)).has_point(screen) or floor_points.is_empty():
		return false
	var point := _world_point(screen)
	# The cursor may be farther along valid water than the working spool.
	# Input later clamps the cast target; sky, land and letterbox remain invalid.
	if point.x < tuning.left_water_limit or point.x > world_dimensions.x-tuning.right_edge_padding: return false
	# Roundoff near an exact waterline is not sky; sediment starts at _bed(x).
	return (point.y >= SURFACE or is_equal_approx(point.y,SURFACE)) and point.y < _bed(point.x)

func berth_offset(_index: int) -> Vector2:
	return Vector2.ZERO
