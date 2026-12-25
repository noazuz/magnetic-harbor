extends Node2D
## A separate scenic depth plane. Nothing here belongs to the magnet, loot or physics.
const State = preload("res://scripts/dive_state.gd")
const Crabs = preload("res://scripts/ambient_crabs.gd")
# Crab textures are small cached patches, but the height follows terrain relief.
# Full protected span covers both the locally capped patrol and outreach of feet.
const PATCH_HALF_WIDTH := 32
const PATCH_WIDTH := PATCH_HALF_WIDTH * 2
const PATCH_MIN_HEIGHT := 30
const PATCH_ABOVE_TERRAIN := 12
const PATCH_BELOW_TERRAIN := 3
const OCCLUSION_STEP := 4
# The shore chart includes a few rock/coral pixels above its actual collision roof.
const FRONT_ROCK_CLEARANCE := 19.0
# This is the profile painted by tools/distant_shelf_art.py, not the collision floor.
const BANK_DEPTH := 77.0
const RELIEF_LONG := Vector3(15.0, 0.014, 9.0)
const RELIEF_SHORT := Vector3(5.0, 0.054, 9.0)

@export_group("Далекий морський план")
## Одиниця — рух разом з ближнім дном; менше значення відсуває цей план вдалину.
@export var частка_руху_камери := Vector2(0.84, 0.90)
## Абсциса старого човна на далекій мілині, не на ігровому дні.
@export_range(24.0,936.0,1.0,"suffix:пкс") var місце_човна: float = 540.0
@export_range(0.0, 1.0, 0.025) var виразність_далеких_коралів: float = 0.83
@export var мешканці_мілини: Crabs = Crabs.new()
## Маленька декоративна анімація не потребує оновлення зі швидкістю троса або камери.
@export_range(5.0, 24.0, 1.0,"suffix:кадр/с") var частота_крабів: float = 12.0

@onready var plane: Node2D = $План
@onready var ridge: Sprite2D = $План/Мілина
@onready var hull: Sprite2D = $План/СтарийЧовен
@onready var crab_nodes: Array[Sprite2D] = [$План/КрабБУкритті, $План/КрабБіляКаменя]
@onready var near_ground: MeshInstance2D = $ПереднійКрай
var _world: State
var _buffers: Array[Image] = []
var _textures: Array[ImageTexture] = []
var _patch_origins: Array[Vector2i] = []
var _patch_centers: Array[int] = []
var _last_frame := -1
var _last_time:float=-1.0
var _local_clock:Dictionary={}

func bind(state: State, chart: Texture2D) -> void:
	_world = state
	near_ground.texture = chart
	_build_occluder()
	_buffers.clear()
	_textures.clear()
	_patch_origins.clear()
	_patch_centers.clear()
	_last_frame = -1
	_last_time=-1.0
	_local_clock.clear()
	for i in range(crab_nodes.size()):
		var center: float = (Crabs.ROUTES[i].x + Crabs.ROUTES[i].y) * 0.5
		if мешканці_мілини != null:
			center = мешканці_мілини.patrol_center_x(i)
		_ensure_patch(i, center)
	ridge.self_modulate.a = clampf(виразність_далеких_коралів, 0.0, 1.0)
	# The sprite's bottom centre rests on the distant ridge at any authored texture size.
	hull.position = Vector2(roundf(місце_човна)-floorf(hull.texture.get_width()*0.5),
		roundf(floor_at(місце_човна)) - hull.texture.get_height()+1.0)
	place_camera(Vector2.ZERO)
	animate(0.0)

func _floor_pixel(x: int) -> float:
	var sx := clampi(x, 0, State.MAP.x-1)
	var ripple := RELIEF_LONG.x * sin(sx*RELIEF_LONG.y+RELIEF_LONG.z) + RELIEF_SHORT.x * sin(sx*RELIEF_SHORT.y+RELIEF_SHORT.z)
	return float(_world._bed(sx)) - BANK_DEPTH + roundf(ripple)

func floor_at(x: float) -> float:
	var left := floori(x)
	return lerpf(_floor_pixel(left), _floor_pixel(left+1), x - left)

func place_camera(world_camera: Vector2) -> void:
	if _world != null:
		# Root already follows the full camera. Counter only a small fraction for this plane.
		plane.position = world_camera * (Vector2.ONE - частка_руху_камери.clamp(Vector2.ZERO, Vector2.ONE))

## Size the transparent patch from the *actual* local ridge relief. A steep
## shelf no longer clips a crab at either endpoint. Cache until the authored
## habitat centre changes; normal animation only clears/updates two tiny images.
func _ensure_patch(index: int, center: float) -> void:
	var center_pixel := roundi(center)
	if index < _patch_centers.size() and _patch_centers[index] == center_pixel:
		return
	var left := center_pixel - PATCH_HALF_WIDTH
	var shallowest := INF
	var deepest := -INF
	for x in range(left, left + PATCH_WIDTH):
		var height := floor_at(float(x))
		shallowest = minf(shallowest, height)
		deepest = maxf(deepest, height)
	var origin := Vector2i(left, floori(shallowest) - PATCH_ABOVE_TERRAIN)
	var patch_height := maxi(PATCH_MIN_HEIGHT, ceili(deepest) - origin.y + PATCH_BELOW_TERRAIN + 1)
	var image := Image.create_empty(PATCH_WIDTH, patch_height, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(image)
	if index < _buffers.size():
		_buffers[index] = image
		_textures[index] = texture
		_patch_origins[index] = origin
		_patch_centers[index] = center_pixel
	else:
		_buffers.append(image)
		_textures.append(texture)
		_patch_origins.append(origin)
		_patch_centers.append(center_pixel)
	crab_nodes[index].texture = texture
	crab_nodes[index].position = Vector2(origin)

func animate(time: float) -> void:
	if _world == null:
		return
	var frame_id := floori(time * maxf(1.0, частота_крабів))
	if frame_id == _last_frame:
		return
	_last_frame = frame_id
	var dt:=clampf(time-_last_time,0.0,.22) if _last_time>=0.0 else 0.0
	_last_time=time
	var view := Rect2(_world.camera_offset, Vector2(State.VIEW)).grow(42.0)
	for i in range(crab_nodes.size()):
		var crab := crab_nodes[i]
		var enabled := мешканці_мілини != null and мешканці_мілини.показувати_крабів and i < мешканці_мілини.кількість_крабів
		crab.visible = enabled
		if not enabled:
			continue
		var center := мешканці_мілини.patrol_center_x(i)
		_ensure_patch(i, center)
		var origin := _patch_origins[i]
		crab.position = Vector2(origin)
		if not view.intersects(Rect2(plane.position + crab.position, Vector2(_buffers[i].get_size()))):
			crab.visible = false
			continue
		_buffers[i].fill(Color.TRANSPARENT)
		var local_time:=float(_local_clock.get(i,0.0))+dt
		_local_clock[i]=local_time
		мешканці_мілини.paint_one(_buffers[i], i, local_time, floor_at, origin)
		_textures[i].update(_buffers[i])

func _build_occluder() -> void:
	# One static textured mesh restores near rocks and sediment above the distant silhouettes.
	# The native physics contour and original chart texture stay untouched.
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for x in range(0, State.MAP.x+1, OCCLUSION_STEP):
		var top := float(_world._bed(mini(x,State.MAP.x-1))) - FRONT_ROCK_CLEARANCE
		var first := vertices.size()
		vertices.append(Vector3(x, top, 0))
		vertices.append(Vector3(x, State.MAP.y, 0))
		uvs.append(Vector2(x, top) / Vector2(State.MAP))
		uvs.append(Vector2(x, State.MAP.y) / Vector2(State.MAP))
		if first >= 2:
			indices.append_array(PackedInt32Array([first-2,first-1,first, first,first-1,first+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	near_ground.mesh = geometry
