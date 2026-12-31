extends ColorRect
## Puts the lens of the pearl scene over the picture, under menus and covers.

func show_through(crossing, game, travelled: float) -> void:
	show()
	var glass: Dictionary = crossing.lens()
	var frame := get_viewport_rect().size
	var aspect := frame.x / maxf(1.0, frame.y)
	var zoom: float = glass.zoom
	var roll: float = glass.roll
	# A rolled frame must not look past the edge of the picture.
	var reach := Vector2(cos(roll) * aspect + absf(sin(roll)), absf(sin(roll)) * aspect + cos(roll)) * .5
	zoom = maxf(zoom, maxf(reach.x * 2.0 / aspect, reach.y * 2.0) * 1.002)
	var half := Vector2(reach.x / aspect, reach.y) / zoom
	var focus: Vector2 = game._screen_point(glass.focus) / frame
	var paint := material as ShaderMaterial
	var middle := Vector2(.5, .5).lerp(focus, .75).clamp(half, Vector2.ONE - half)
	paint.set_shader_parameter("middle", middle)
	# Where the hull and the pearl stand on the finished frame.
	for item: Array in [["hull", crossing.hull_middle()], ["pearl", game.expedition.pearl_at() if game.plunging else crossing.hull_middle()]]:
		var seen: Vector2 = (game._screen_point(item[1]) / frame - middle) * Vector2(aspect, 1.0) * zoom
		paint.set_shader_parameter(item[0], seen.rotated(roll * -1.0))
	paint.set_shader_parameter("zoom", zoom)
	paint.set_shader_parameter("aspect", aspect)
	paint.set_shader_parameter("way", crossing.direction())
	paint.set_shader_parameter("travelled", travelled)
	for key: String in ["roll", "bars", "blur", "rush", "split", "flash", "vignette", "streaks", "dark"]:
		paint.set_shader_parameter(key, glass[key])
