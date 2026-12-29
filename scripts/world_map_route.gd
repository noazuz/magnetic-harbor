@tool
extends Control
## Авторські вузли позначають маршрут; їхні anchors редагуються у сцені.

@export_group("Гравійований маршрут")
@export_range(0.5, 3.0, 0.1) var route_width: float = 1.1
@export_range(1.0, 12.0, 0.5) var dash_length: float = 3.5
@export_range(1.0, 12.0, 0.5) var gap_length: float = 3.5
@export var route_color: Color = Color(0.99, 0.89, 0.71, 1.0)
@export var ink_shadow: Color = Color(0.10, 0.14, 0.17, 0.95)
@export_range(1.0, 6.0, 0.25) var point_radius: float = 2.8
@export_range(3.0, 10.0, 0.25) var treasure_size: float = 5.0
## Знак кривизни визначає сторону, величина — частку довжини відрізка.
@export var leg_bends: PackedFloat32Array = PackedFloat32Array([0.12, -0.12, 0.11, -0.12, 0.09])

var current_index: int = 0
func set_current_index(index: int) -> void:
	current_index=index
	queue_redraw()

func _ready() -> void:
	resized.connect(queue_redraw)
	for child in get_children():
		if child is Control:
			child.item_rect_changed.connect(queue_redraw)
			child.visibility_changed.connect(queue_redraw)
	queue_redraw()

func _draw() -> void:
	var points: Array[Vector2] = []
	var markers: Array[Control] = []
	for child in get_children():
		if child is Control and child.is_in_group("world_map_point"):
			var marker: Control = child
			points.append(marker.position + marker.size * 0.5)
			markers.append(marker)
	for index in range(1, points.size()):
		_draw_leg(points[index - 1], points[index], index - 1)
	for index in points.size():
		if not markers[index].visible:
			continue
		var center: Vector2 = points[index]
		if index == points.size() - 1:
			_draw_x(center)
		else:
			_draw_stop(center, index == current_index)

func _draw_leg(from: Vector2, to: Vector2, leg_index: int) -> void:
	var distance: float = from.distance_to(to)
	if distance < 1.0:
		return
	var direction: Vector2 = (to - from) / distance
	var normal := Vector2(-direction.y, direction.x)
	var factor: float = leg_bends[leg_index] if leg_index < leg_bends.size() else 0.0
	var bend: float = clampf(factor, -0.3, 0.3) * distance
	var arc_length: float = distance * (1.0 + absf(factor) * 0.25)
	var interval: float = dash_length + gap_length
	var count: int = maxi(1, roundi(arc_length / maxf(1.0, interval)))
	var dash_fraction: float = dash_length / maxf(1.0, interval)
	for dash_index in count:
		var t0: float = float(dash_index) / float(count)
		var t1: float = minf(1.0, t0 + dash_fraction / float(count))
		var start: Vector2 = from.lerp(to, t0) + normal * sin(PI * t0) * bend
		var finish: Vector2 = from.lerp(to, t1) + normal * sin(PI * t1) * bend
		draw_line(start, finish, ink_shadow, route_width + 1.4, true)
		draw_line(start, finish, route_color, route_width, true)

func _draw_stop(center: Vector2, current: bool) -> void:
	var radius: float = point_radius + (1.4 if current else 0.0)
	draw_circle(center, radius + 0.8, ink_shadow, true, -1.0, true)
	draw_arc(center, radius, 0.0, TAU, 24, route_color, 1.15, true)
	if current:
		draw_circle(center, 1.25, route_color, true, -1.0, true)

func _draw_x(center: Vector2) -> void:
	var a := Vector2(treasure_size, treasure_size)
	var b := Vector2(treasure_size, -treasure_size)
	draw_line(center - a, center + a, ink_shadow, 3.6, true)
	draw_line(center - b, center + b, ink_shadow, 3.6, true)
	draw_line(center - a, center + a, route_color, 2.1, true)
	draw_line(center - b, center + b, route_color, 2.1, true)
