extends RefCounted
## Exact RGBA actor stamps on a sparse world grid.
## Every presentation clears and uploads only occupied 64×64 tiles in the
## visible crop. Reused Sprite2Ds inherit the existing effects layer/camera.
const TILE_SIDE := 64
const TILE_SIZE := Vector2i(TILE_SIDE,TILE_SIDE)
const FREE_RESERVE := 8

class Tile extends RefCounted:
	var image: Image
	var texture: ImageTexture
	var sprite: Sprite2D

var _host: Sprite2D
var _bounds := Rect2i()
var _clip := Rect2i()
var _active: Dictionary = {}
var _free: Array[Tile] = []
var _serial := 0

func bind(host: Sprite2D, world_size: Vector2i) -> void:
	_host = host
	_bounds = Rect2i(Vector2i.ZERO,world_size)
	_clip = _bounds
	_host.texture = null

func get_width() -> int:
	return _bounds.size.x

func get_height() -> int:
	return _bounds.size.y

func get_size() -> Vector2i:
	return _bounds.size

func begin(origin: Vector2i, view_size: Vector2i) -> void:
	# The previous full-world buffer was cleared on every presentation. Hiding
	# each former tile and clearing only as reused produces the same result.
	for key in _active:
		var old: Tile = _active[key]
		old.sprite.hide()
		_free.append(old)
	_active.clear()
	_clip = _bounds.intersection(Rect2i(origin,view_size))

func _tile_key(p: Vector2i) -> Vector2i:
	return Vector2i(floori(float(p.x)/TILE_SIDE),floori(float(p.y)/TILE_SIDE))

func _tile_origin(key: Vector2i) -> Vector2i:
	return key*TILE_SIDE

func _acquire(key: Vector2i) -> Tile:
	if _active.has(key):
		return _active[key]
	var tile: Tile
	if not _free.is_empty():
		tile = _free.pop_back()
	else:
		tile = Tile.new()
		tile.image = Image.create_empty(TILE_SIDE,TILE_SIDE,false,Image.FORMAT_RGBA8)
		tile.sprite = Sprite2D.new()
		_serial += 1
		tile.sprite.name = "ЕфектАкторів_%d" % _serial
		tile.sprite.centered = false
		tile.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tile.sprite.hide()
		_host.add_child(tile.sprite)
	tile.image.fill(Color.TRANSPARENT)
	_active[key] = tile
	return tile

func set_pixelv(p: Vector2i, tint: Color) -> void:
	if not _clip.has_point(p):
		return
	var key := _tile_key(p)
	if tint.a == 0.0 and not _active.has(key):
		return
	var tile := _acquire(key)
	tile.image.set_pixelv(p-_tile_origin(key),tint)

func get_pixelv(p: Vector2i) -> Color:
	if not _clip.has_point(p):
		return Color.TRANSPARENT
	var key := _tile_key(p)
	if not _active.has(key):
		return Color.TRANSPARENT
	var tile: Tile = _active[key]
	return tile.image.get_pixelv(p-_tile_origin(key))

func fill_rect(rect: Rect2i, tint: Color) -> void:
	var clipped := _clip.intersection(rect)
	if not clipped.has_area():
		return
	var first := _tile_key(clipped.position)
	var last := _tile_key(clipped.end-Vector2i.ONE)
	for ty in range(first.y,last.y+1):
		for tx in range(first.x,last.x+1):
			var key := Vector2i(tx,ty)
			if tint.a == 0.0 and not _active.has(key):
				continue
			var origin := _tile_origin(key)
			var piece := clipped.intersection(Rect2i(origin,TILE_SIZE))
			var tile := _acquire(key)
			tile.image.fill_rect(Rect2i(piece.position-origin,piece.size),tint)

func blend_rect(source: Image, source_rect: Rect2i, destination: Vector2i) -> void:
	# Keep Image.blend_rect's exact compositing. Split only its source and
	# destination rectangles where an occupied tile boundary is crossed.
	var valid_source := source_rect.intersection(Rect2i(Vector2i.ZERO,source.get_size()))
	if not valid_source.has_area():
		return
	var valid_destination := destination + valid_source.position-source_rect.position
	var clipped := _clip.intersection(Rect2i(valid_destination,valid_source.size))
	if not clipped.has_area():
		return
	var first := _tile_key(clipped.position)
	var last := _tile_key(clipped.end-Vector2i.ONE)
	for ty in range(first.y,last.y+1):
		for tx in range(first.x,last.x+1):
			var key := Vector2i(tx,ty)
			var origin := _tile_origin(key)
			var piece := clipped.intersection(Rect2i(origin,TILE_SIZE))
			var source_piece := Rect2i(valid_source.position+piece.position-valid_destination,piece.size)
			var tile := _acquire(key)
			tile.image.blend_rect(source,source_piece,piece.position-origin)

func present(crop_origin: Vector2i) -> void:
	for key in _active:
		var tile: Tile = _active[key]
		if tile.texture == null:
			tile.texture = ImageTexture.create_from_image(tile.image)
			tile.sprite.texture = tile.texture
		else:
			tile.texture.update(tile.image)
		# Existing parent already has the old crop origin position. Keeping
		# child position relative to it yields exactly the original world pixel.
		tile.sprite.position = Vector2(_tile_origin(key)-crop_origin)
		tile.sprite.show()
	# Keep a modest reserve for the next sparse frame, not every world tile
	# touched over the whole play session.
	while _free.size()>FREE_RESERVE:
		var retired: Tile = _free.pop_back()
		retired.sprite.queue_free()
