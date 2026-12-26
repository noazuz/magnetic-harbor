@tool
extends Sprite2D
## The editor and gameplay use the same terrain, palette and shoreline data.
const Region = preload("res://scripts/voyage_region.gd")
@export var region: Region = preload("res://balance/wreckwater.tres")
var prepared_region: Region
const FAR_MASK = preload("res://art/scene/wreckwater-far-mask-r56.png")
const FAR_LANDSCAPE = preload("res://art/scene/wreckwater-far-landscape-r56.png")
const FAR_LIFE = preload("res://art/scene/wreckwater-far-life-r56.png")

func _ready() -> void:
	if Engine.is_editor_hint():
		configure(region)

func configure(profile: Region, rebuild: bool = false) -> void:
	if profile == null or (prepared_region == profile and not rebuild):
		return
	region = profile
	prepared_region = profile
	texture = profile.вода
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
	var view := Rect2(camera, view_size).grow(32.0)
	for landmark in $"Landmarks".get_children():
		var area: Rect2 = landmark.bounds
		area.position += landmark.position
		landmark.visible = view.intersects(area)
