@tool
extends Resource
## Passages inside a mountain, which one cliff per depth cannot describe: discs
## and the hulls between them. The magnet, its line and the lantern ask here.
## Written by tools/open_sea_labyrinth.mjs together with the rock.
## x, depth and radius of every hall and bend; the first one lies outside.
@export var halls := PackedVector3Array()
## Pairs of halls joined by a passage.
@export var passages := PackedInt32Array()
@export var blind_ends := PackedInt32Array()
## The hall where the passages meet at the bottom.
@export var grotto := 0
## The last passage before it, against whose water the magnet has to swim.
@export var stream := PackedInt32Array()
## Species, hall and number of the fish that live inside.
@export var beasts := PackedVector3Array()
## x, depth and chain length of every mine; below zero it hangs from the roof.
@export var mines := PackedVector3Array()
## Distance to the walls for the light: middle grey on the wall, 4 levels a pixel.
@export var walls: Texture2D
@export var walls_area := Rect2()

const CELL := 64.0
const SPARE := 40.0
var _bounds := Rect2()
var _cells: Dictionary = {}
var _doors: Array[PackedInt32Array] = []
var _lean := PackedFloat32Array()

func _index() -> void:
	_doors.resize(halls.size())
	for i in range(halls.size()): _doors[i] = PackedInt32Array()
	for i in range(count()):
		var a := halls[passages[i * 2]]
		var b := halls[passages[i * 2 + 1]]
		_doors[passages[i * 2]].append(i)
		_doors[passages[i * 2 + 1]].append(i)
		var k := (b.z - a.z) / Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))
		_lean.append(k / sqrt(1.0 - k * k))
		var box := Rect2(a.x - a.z, a.y - a.z, a.z * 2.0, a.z * 2.0).merge(Rect2(b.x - b.z, b.y - b.z, b.z * 2.0, b.z * 2.0)).grow(SPARE)
		_bounds = box if i == 0 else _bounds.merge(box)
		for y in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				var key := Vector2i(x, y)
				if not _cells.has(key): _cells[key] = PackedInt32Array()
				_cells[key].append(i)

func count() -> int:
	return passages.size() >> 1

func near(point: Vector2) -> bool:
	if _doors.is_empty(): _index()
	return _bounds.has_point(point)

func _around(point: Vector2) -> PackedInt32Array:
	if not near(point): return PackedInt32Array()
	return _cells.get(Vector2i((point / CELL).floor()), PackedInt32Array())

func center(hall: int) -> Vector2:
	return Vector2(halls[hall].x, halls[hall].y)

## Foot of the wall's normal on the axis of a passage, and the radius there.
func _foot(passage: int, point: Vector2) -> Vector3:
	var a := halls[passages[passage * 2]]
	var b := halls[passages[passage * 2 + 1]]
	var from := Vector2(a.x, a.y)
	var way := Vector2(b.x, b.y) - from
	var long := way.length()
	way /= long
	var along := (point - from).dot(way)
	var t := clampf(along + absf((point - from).cross(way)) * _lean[passage], 0.0, long)
	return Vector3(a.x + way.x * t, a.y + way.y * t, lerpf(a.z, b.z, t / long))

## How far a point stands from the wall of one passage; negative in the rock.
func room_in(passage: int, point: Vector2) -> float:
	var foot := _foot(passage, point)
	return foot.z - point.distance_to(Vector2(foot.x, foot.y))

## The same for the whole labyrinth.
func room(point: Vector2) -> float:
	var best := -SPARE
	for i in _around(point): best = maxf(best, room_in(i, point))
	return best

func holds(point: Vector2, radius: float) -> bool:
	for i in _around(point):
		if room_in(i, point) >= radius: return true
	return false

var _sheet := PackedByteArray()
var _sheet_wide := 0

## A quick answer from the picture of the walls, good to a pixel or two, for
## fish and light, which ask hundreds of times a frame. Margins up to 30.
func roughly_open(point: Vector2, margin: float = 0.0) -> bool:
	if not walls_area.has_point(point): return false
	if _sheet.is_empty():
		var picture := walls.get_image()
		if picture.is_compressed(): picture.decompress()
		picture.convert(Image.FORMAT_L8)
		_sheet = picture.get_data()
		_sheet_wide = picture.get_width()
	var at := (point - walls_area.position) * _sheet_wide / walls_area.size.x
	var i := int(at.y) * _sheet_wide + int(at.x)
	return i < _sheet.size() and _sheet[i] < 128.0 - margin * 4.0

## The nearest place where a circle fits.
func project(point: Vector2, radius: float) -> Vector2:
	var best := -INF
	var foot := Vector3.ZERO
	for i in _around(point):
		var one := _foot(i, point)
		var gap := one.z - point.distance_to(Vector2(one.x, one.y))
		if gap > best:
			best = gap
			foot = one
	if best == -INF or best >= radius: return point
	var middle := Vector2(foot.x, foot.y)
	return middle + (point - middle).limit_length(maxf(0.0, foot.z - radius - .01))

func inside_hall(hall: int, point: Vector2, margin: float) -> Vector2:
	var middle := center(hall)
	return middle + (point - middle).limit_length(maxf(1.0, halls[hall].z - margin))

func joins(hall: int, point: Vector2, radius: float) -> bool:
	for i in _doors[hall]:
		if room_in(i, point) >= radius: return true
	return false

func passage_between(a: int, b: int) -> int:
	for i in _doors[a]:
		if passages[i * 2] == b or passages[i * 2 + 1] == b: return i
	return -1

## Halls to walk through from one hall until a passage of the last one holds
## the point. Empty when there is no such way.
func way_to(from: int, point: Vector2, radius: float) -> PackedInt32Array:
	if _doors.is_empty(): _index()
	var came := {from: -1}
	var queue := PackedInt32Array([from])
	var at := 0
	while at < queue.size():
		var hall := queue[at]
		at += 1
		if joins(hall, point, radius):
			var way := PackedInt32Array()
			while hall != -1:
				way.append(hall)
				hall = came[hall]
			way.reverse()
			return way
		for i in _doors[hall]:
			var next := passages[i * 2 + 1] if passages[i * 2] == hall else passages[i * 2]
			if came.has(next): continue
			came[next] = hall
			queue.append(next)
	return PackedInt32Array()

## The way from a point to where the lengths were measured from.
func walk_from(point: Vector2, lengths: PackedFloat32Array) -> float:
	var best := INF
	for i in _around(point):
		if room_in(i, point) < 0.0: continue
		for hall in [passages[i * 2], passages[i * 2 + 1]]:
			best = minf(best, lengths[hall] + point.distance_to(center(hall)))
	return best

## Length of the way through the passages from the given hall to each other one.
func walk_lengths(from: int) -> PackedFloat32Array:
	if _doors.is_empty(): _index()
	var far := PackedFloat32Array()
	far.resize(halls.size())
	far.fill(INF)
	far[from] = 0.0
	var queue := PackedInt32Array([from])
	while not queue.is_empty():
		var hall := queue[0]
		queue.remove_at(0)
		for i in _doors[hall]:
			var next := passages[i * 2 + 1] if passages[i * 2] == hall else passages[i * 2]
			var length := far[hall] + center(hall).distance_to(center(next))
			if length < far[next] - .01:
				far[next] = length
				queue.append(next)
	return far
