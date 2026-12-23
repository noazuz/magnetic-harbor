extends Node2D
## Shared, typed world state. The renderer reads it; harbor.gd advances it.
## Pixel/atlas geometry is fixed by the original artwork, not game balance.
const WaterStock = preload("res://scripts/water_stock.gd")
const Tuning = preload("res://scripts/harbor_tuning.gd")
const UpgradeRules = preload("res://scripts/upgrade_rules.gd")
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
var lifting := false
var cargo_attachment_offset := Vector2(0,10)
const CARGO_HALF_WIDTH := 9.0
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
var cable_limit: float
var dive_budget: float
var steering_speed: float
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
var return_span := 0.0
var abort_from := Vector2.ZERO
var tilt := 0.0
var trail: Array[Vector2] = []
## These are per-tide SPAWN indices, not resource kinds or permanent inventory counts.
var carry: Array[int] = []
var water := WaterStock.new()
var spawn_rate := 1.0
var caught_from: Dictionary = {}
var caught_at: Dictionary = {}
var splash_time := 0.0
var splash_pos := Vector2.ZERO
var pickup_time := 0.0
var pickup_pos := Vector2.ZERO

func _bed(x: float) -> int:
	return floor_points[clampi(roundi(x), 0, MAP.x-1)]

func floor_for_magnet(x: float) -> float:
	var radius := tuning.puck_radius
	return mini(_bed(x), mini(_bed(x-radius), _bed(x+radius)))-tuning.floor_clearance

func _cargo_ceiling(x: float) -> float:
	return mini(_bed(x), mini(_bed(x-CARGO_HALF_WIDTH), _bed(x+CARGO_HALF_WIDTH)))-tuning.floor_clearance

func _depth_band(y: float) -> int:
	return clampi(floori((y-SURFACE)/DEPTH_BAND_PX), 0, DEPTH_BANDS-1)

func _item_pos(spawn: int) -> Vector2:
	return water.position(spawn)

func _world_point(screen: Vector2) -> Vector2:
	return screen/WORLD_SCALE+camera_offset

func _screen_point(world: Vector2) -> Vector2:
	return (world-camera_offset)*WORLD_SCALE

func max_cast_x() -> float:
	# Dock spool controls throwing range; the water-entry float pays out the working line.
	return clampf(pulley_anchor.x+cable_limit*tuning.cast_reach_per_line_pixel, tuning.cast_min_x, VIEW.x-CAST_RIGHT_MARGIN)

func _surface_valid(screen: Vector2) -> bool:
	if not Rect2(Vector2.ZERO,Vector2(DESIGN)).has_point(screen) or floor_points.is_empty():
		return false
	var point := _world_point(screen)
	if point.x < tuning.cast_min_x or point.x > max_cast_x(): return false
	# Roundoff near an exact waterline is not sky; sediment starts at _bed(x).
	return (point.y >= SURFACE or is_equal_approx(point.y,SURFACE)) and point.y < _bed(point.x)

func berth_offset(_index: int) -> Vector2:
	return Vector2.ZERO
