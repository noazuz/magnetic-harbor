@tool
extends Node2D
## Read-only design preview, never a source of gameplay spawn positions.
## Live stock is owned exclusively by water_stock.gd and each save slot.
const Region = preload("res://scripts/voyage_region.gd")
const Tuning = preload("res://scripts/harbor_tuning.gd")
const TUNING_PATH = "res://balance/harbor_tuning.tres"
const CHART_PATH = "res://art/brasswater.png"
const SCRAP = preload("res://art/scene/предмети.png")
const CARGO = preload("res://art/lost_cargo.png")
const CHEST = preload("res://art/scene/treasure_chest.png")
const SURFACE_Y := 92.0
const HARBOR_WIDTH := 960
const HARBOR_FLOOR_ROW := 786
const TILE := 32.0
@export var налаштування_локації: Region
@export var показати_зразок_здобичі: bool = true:
	set(value):
		показати_зразок_здобичі = value
		queue_redraw()
@export var зерно_перегляду: int = 4103:
	set(value):
		зерно_перегляду = value
		queue_redraw()

var _tuning: Tuning
var _chart: Image

func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	_tuning = load(TUNING_PATH)
	var art: Resource = load(CHART_PATH)
	if art is Image:
		_chart = art as Image
	elif art is Texture2D:
		_chart = (art as Texture2D).get_image()
	if _chart != null and _chart.is_compressed():
		_chart = _chart.duplicate()
		_chart.decompress()
	if _tuning != null:
		_tuning.changed.connect(queue_redraw)
	if налаштування_локації != null:
		налаштування_локації.changed.connect(queue_redraw)
	queue_redraw()

func _floor(x: float) -> float:
	if _chart == null or _chart.get_height() <= HARBOR_FLOOR_ROW:
		return 500.0
	var pixel := _chart.get_pixel(clampi(roundi(x), 0, _chart.get_width()-1), HARBOR_FLOOR_ROW)
	return float(pixel.r8 + 256*pixel.g8)

func _draw() -> void:
	if not Engine.is_editor_hint() or _tuning == null or not показати_зразок_здобичі:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = зерно_перегляду
	var placed: Array[Vector2] = []
	if налаштування_локації == null:
		var capacity := mini(int(_tuning.spawn_capacity), _tuning.initial_debris_sites.size())
		for i in range(capacity):
			var p := Vector2.ZERO
			for attempt in range(40):
				var x := rng.randf_range(float(_tuning.left_water_limit)+20.0, 318.0 if i < int(_tuning.starter_quota) else HARBOR_WIDTH-34.0)
				var bottom := maxf(SURFACE_Y+30.0, _floor(x)-18.0)
				var depth := rng.randf_range(SURFACE_Y+22.0, minf(bottom, SURFACE_Y+90.0) if i < int(_tuning.starter_quota) else bottom)
				p = Vector2(x,depth)
				if _clear(p,placed): break
			if not _clear(p,placed): continue
			placed.append(p)
			_draw_item(p,rng.randi_range(0,5))
		var chest_settings: Resource = load("res://balance/treasure.tres")
		if chest_settings != null:
			var x := float(chest_settings.get("координата_скрині"))
			var y := minf(_floor(x-9.0),_floor(x+9.0)) - CHEST.get_height()*0.5
			draw_texture(CHEST,Vector2(x-CHEST.get_width()*0.5,y-CHEST.get_height()*0.5))
	else:
		var profile: Region = налаштування_локації
		for i in range(int(profile.starter_scrap_count)+int(profile.open_water_stock_count)):
			var starter:=i<int(profile.starter_scrap_count)
			var p:=Vector2.ZERO
			var kind:int=profile.sample_kind(starter,rng)
			var half:Vector2=profile.loot_half_size(kind)+Vector2(8,6)
			var radius:=maxf(half.x,half.y)
			var full_width:float=float(profile.вода.get_width())
			var full_height:float=float(profile.вода.get_height())
			for attempt in range(140):
				var low:=SURFACE_Y+maxf(24.0,half.y+2.0)
				var high:=SURFACE_Y+profile.starter_depth_limit if starter else full_height-15.0
				var x:=rng.randf_range(full_width*.5-190.0,full_width*.5+190.0) if starter else rng.randf_range(15.0,full_width-15.0)
				var y:=rng.randf_range(low,high)
				var span:=profile.water_span(y,radius)
				var candidate:=Vector2(x,y)
				if x<span.x or x>span.y or y+half.y+12.0>profile.floor_height(x):continue
				if not _clear(candidate,placed) or not profile.decor_clear(candidate,half):continue
				p=candidate
				break
			if p==Vector2.ZERO:continue
			placed.append(p)
			_draw_item(p,kind)

func _clear(p: Vector2, placed: Array[Vector2]) -> bool:
	for other in placed:
		if p.distance_to(other)<34.0: return false
	return true

func _draw_item(p: Vector2, material: int) -> void:
	var band := clampi(floori((p.y-SURFACE_Y)/108.0),0,3)
	var texture := SCRAP if material<6 else CARGO
	var column := material if material<6 else material-6
	draw_texture_rect_region(texture,Rect2(p.round()-Vector2(12,12),Vector2(24,24)),Rect2(column*TILE,band*TILE,TILE,TILE))
