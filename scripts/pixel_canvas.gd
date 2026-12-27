extends RefCounted
## Immediate pixel marks on the world grid, drawn natively by the GPU.
## Every begin() starts an empty layer. Marks are world-space texels, so they
## land on the same art pixels as the former CPU image, but nothing is cleared,
## copied or uploaded: a frame costs only the marks it actually contains.
var _item: RID
var _bounds := Rect2i()
var _clip := Rect2i()

func bind(host: Sprite2D, world_size: Vector2i) -> void:
	_bounds = Rect2i(Vector2i.ZERO,world_size)
	_clip = _bounds
	host.texture = null
	host.position = Vector2.ZERO
	if not _item.is_valid():
		_item = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_default_texture_filter(_item,RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	RenderingServer.canvas_item_set_parent(_item,host.get_canvas_item())
	RenderingServer.canvas_item_clear(_item)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _item.is_valid():
		RenderingServer.free_rid(_item)

func get_width() -> int:
	return _bounds.size.x

func get_height() -> int:
	return _bounds.size.y

func begin(origin: Vector2i, view_size: Vector2i) -> void:
	_clip = _bounds.intersection(Rect2i(origin,view_size))
	RenderingServer.canvas_item_clear(_item)

func set_pixelv(p: Vector2i, tint: Color) -> void:
	if tint.a > 0.0 and _clip.has_point(p):
		RenderingServer.canvas_item_add_rect(_item,Rect2(p,Vector2.ONE),tint)

func fill_rect(rect: Rect2i, tint: Color) -> void:
	var clipped := _clip.intersection(rect)
	if tint.a > 0.0 and clipped.has_area():
		RenderingServer.canvas_item_add_rect(_item,Rect2(clipped),tint)

## One cell of a prepared sheet, optionally fading as a whole.
func stamp(sheet: Texture2D, source: Rect2i, at: Vector2i, opacity: float = 1.0) -> void:
	if opacity > 0.0 and _clip.intersects(Rect2i(at,source.size)):
		RenderingServer.canvas_item_add_texture_rect_region(_item,Rect2(at,source.size),sheet.get_rid(),Rect2(source),Color(1,1,1,opacity))
