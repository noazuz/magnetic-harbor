@tool
extends Node2D
## The editor and gameplay use the same terrain, palette and shoreline data.
const Region = preload("res://scripts/voyage_region.gd")
const CROP_PADDING := Vector2i(24, 24)
@export var region: Region = preload("res://balance/wreckwater.tres")
@export var texture: Texture2D
var prepared_region: Region
const FAR_MASK = preload("res://art/scene/wreckwater-far-mask-r56.png")
const FAR_LANDSCAPE = preload("res://art/scene/wreckwater-far-landscape-r56.png")
const FAR_LIFE = preload("res://art/scene/wreckwater-far-life-r56.png")

var _water_viewport: SubViewport
var _terrain: Sprite2D
var _composite: Sprite2D
var _crop := Rect2()
var _view_size := Vector2i.ZERO

func _ready() -> void:
	if Engine.is_editor_hint():
		configure(region)

func _draw() -> void:
	if Engine.is_editor_hint() and texture != null:
		draw_texture(texture, Vector2.ZERO)

func configure(profile: Region, rebuild: bool = false) -> void:
	if profile == null or (prepared_region == profile and not rebuild):
		return
	region = profile
	prepared_region = profile
	texture = profile.вода
	if Engine.is_editor_hint():
		queue_redraw()
	elif _terrain != null:
		_terrain.texture = texture
	var extent := profile.розмір_океану
	var contours := Image.create(1, extent.y, false, Image.FORMAT_RGF)
	for y in range(extent.y):
		contours.set_pixel(0, y, Color(profile.cliff_at(y, true), profile.cliff_at(y, false), 0.0))
	var floor_map := Image.create(extent.x, 1, false, Image.FORMAT_RF)
	for x in range(extent.x):
		floor_map.set_pixel(x, 0, Color(float(profile.floor_height(x)), 0.0, 0.0))
	var contour_texture := ImageTexture.create_from_image(contours)
	var floor_texture := ImageTexture.create_from_image(floor_map)
	material.set_shader_parameter("contours", contour_texture)
	material.set_shader_parameter("floor_map", floor_texture)
	material.set_shader_parameter("world_size", Vector2(extent))
	material.set_shader_parameter("far_mask", FAR_MASK)
	material.set_shader_parameter("far_landscape", FAR_LANDSCAPE)
	material.set_shader_parameter("far_life", FAR_LIFE)
	for landmark in $"Landmarks".get_children():
		var ink: ShaderMaterial = landmark.material.duplicate()
		ink.set_shader_parameter("contours", contour_texture)
		ink.set_shader_parameter("floor_map", floor_texture)
		ink.set_shader_parameter("world_size", Vector2(extent))
		ink.set_shader_parameter("origin", landmark.position)
		landmark.material = ink

func present(time: float, camera: Vector2, view_size: Vector2 = Vector2(704, 396)) -> void:
	material.set_shader_parameter("elapsed", time)
	material.set_shader_parameter("camera_position", camera)
	if not Engine.is_editor_hint():
		if _water_viewport == null:
			_create_water_pass()
		_view_size = Vector2i(view_size)
		_render_crop(camera)
	var view := Rect2(camera, view_size).grow(32.0)
	for landmark in $"Landmarks".get_children():
		var area: Rect2 = landmark.bounds
		area.position += landmark.position
		landmark.visible = view.intersects(area)

func _create_water_pass() -> void:
	_water_viewport = SubViewport.new()
	_water_viewport.disable_3d = true
	_water_viewport.transparent_bg = true
	_water_viewport.gui_disable_input = true
	_water_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_water_viewport)

	_terrain = Sprite2D.new()
	_terrain.centered = false
	_terrain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain.texture = texture
	_terrain.material = material
	_water_viewport.add_child(_terrain)

	_composite = Sprite2D.new()
	_composite.centered = false
	_composite.texture = _water_viewport.get_texture()
	add_child(_composite)
	move_child(_composite, 0)

func _render_crop(camera: Vector2) -> void:
	# Run the terrain shader once per art pixel at the water update rate.
	# The main canvas still scrolls smoothly between these updates.
	var size := _view_size + CROP_PADDING * 2
	if _water_viewport.size != size:
		_water_viewport.size = size
	var origin := camera.round() - Vector2(CROP_PADDING)
	_crop = Rect2(origin, Vector2(size))
	_terrain.position = -origin
	_composite.position = origin
	_water_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func cover_camera(camera: Vector2) -> void:
	# A jump or a fast return can outrun the padding between water frames.
	if _water_viewport != null and not _crop.encloses(Rect2(camera, Vector2(_view_size))):
		_render_crop(camera)
