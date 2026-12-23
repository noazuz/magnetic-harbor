extends SceneTree
## Verifies visible pixels against the pre-cache painter at multiple phases and camera edges.
const Renderer = preload("res://scripts/harbor_renderer.gd")
const State = preload("res://scripts/dive_state.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _reference(renderer: Renderer, im: Image) -> void:
	for i in range(renderer.кількість_водоростей):
		var x := 8+i*37+(i%3)*3
		var y := renderer.world_state._bed(x)+2
		var height := 12+(i*11)%22
		for blade in range(2):
			var prev := Vector2i(x+blade*2, y)
			for j in range(1, 7):
				var q := j/6.0
				var dx := (blade*2-1)*q*5+sin(q*4.4+renderer.world_state.phase*1.3+i*.62+blade)*q*(3.5+i%3)
				var v := Vector2i(x+blade*2+roundi(dx), y-roundi(q*(height-blade*4)))
				var base := Color("#447777") if i%3 else Color("#4c807a")
				renderer._pixel_line(im, prev+Vector2i(1, 0), v+Vector2i(1, 0), base)
				renderer._pixel_line(im, prev, v, Color("#68968a") if (j+blade)%3 == 0 else Color("#56877f"))
				if j in [2, 4]:
					renderer._pixel_line(im, v, v+Vector2i(3 if blade else -3, -3), base)
				prev = v

func _run() -> void:
	var renderer := Renderer.new()
	var state := State.new()
	renderer.world_state = state
	state.floor_points.resize(State.MAP.x)
	# Deliberately sloped synthetic floor: tests both image edges and moving cache.
	for x in range(State.MAP.x):
		state.floor_points[x] = 402 + roundi(sin(x*.022)*70.0)
	var actual := Image.create(State.MAP.x, State.MAP.y, false, Image.FORMAT_RGBA8)
	var reference := Image.create(State.MAP.x, State.MAP.y, false, Image.FORMAT_RGBA8)
	var limit := State.MAP-State.VIEW
	for t: float in [0.0,.025,.05,.1,.7,1.0,2.0,4.0,8.0,14.0,20.0]:
		state.phase = t
		for origin: Vector2i in [Vector2i.ZERO, Vector2i(1,limit.y-1),Vector2i(limit.x/2,limit.y/2),limit-Vector2i.ONE,limit,Vector2i.ZERO]:
			state.camera_offset = Vector2(origin)
			var tint := Color(0.17,0.29,0.33,0.45) if checks%2 else Color.TRANSPARENT
			actual.fill(tint)
			reference.fill(tint)
			renderer._draw_kelp(actual)
			_reference(renderer, reference)
			var crop := Rect2i(origin,State.VIEW)
			checks += 1
			if actual.get_region(crop).get_data() != reference.get_region(crop).get_data():
				failures += 1
				push_error("Different visible kelp pixels at phase %s, camera %s"%[t,origin])
	renderer.free()
	state.free()
	print("KELP_PIXEL_PARITY %d/%d"%[checks-failures,checks])
	quit(1 if failures else 0)
