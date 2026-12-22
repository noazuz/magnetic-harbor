extends SceneTree
## Long world-time regression. Never touches a production save.
const Renderer = preload("res://scripts/harbor_renderer.gd")
const State = preload("res://scripts/dive_state.gd")
const SurfaceView = preload("res://scripts/surface_view.gd")
const Chart = preload("res://art/brasswater.png")
const Atlas = preload("res://art/salvage.png")
const SAMPLE_SECONDS := .1
const RUN_SECONDS := 310.0
const MAX_DELTA := 5.5
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _offscreen(x: float) -> bool:
	return x < -10.0 or x > State.MAP.x+10.0

func _run() -> void:
	var state := State.new()
	var renderer := preload("res://scenes/bay.tscn").instantiate() as Renderer
	root.add_child(renderer)
	renderer.world_state = state
	var art: Image = Chart.duplicate()
	state.floor_points.resize(State.MAP.x)
	for x in range(State.MAP.x):
		var p:=art.get_pixel(x,State.MAP.y+Renderer.OCCLUDER_ROWS)
		state.floor_points[x]=p.r8+p.g8*256
	renderer.atlas = Atlas.duplicate()
	var surface := renderer.surface_view
	await process_frame
	var wraps := 0
	for group in range(Renderer.SCHOOL_COUNT):
		var path_ok := true
		var in_water := true
		var moves := false
		var turns := false
		for member in range(Renderer.FISH_GROUP_MEMBERS[group]):
			var previous: Dictionary=renderer._fish_pose(group,member,0.0)
			var first: Vector2=previous.position
			for k in range(1,ceili(RUN_SECONDS/SAMPLE_SECONDS)+1):
				var pose: Dictionary=renderer._fish_pose(group,member,k*SAMPLE_SECONDS)
				var current: Vector2=pose.position
				var old: Vector2=previous.position
				var jump:=current.distance_to(old)
				if jump>MAX_DELTA:
					if group<Renderer.FISH_TRANSIT_GROUPS and _offscreen(current.x) and _offscreen(old.x):
						wraps+=1
					else:
						path_ok=false
				var bx:=clampi(roundi(current.x),0,State.MAP.x-1)
				if current.y<State.SURFACE+15.0 or current.y>state.floor_points[bx]-10.0:
					in_water=false
				if pose.right!=previous.right:
					turns=true
				if absf(current.x-first.x)>90:
					moves=true
				previous=pose
		expect(path_ok,"School %d has bounded motion and only completely off-map wraps"%group)
		expect(in_water,"School %d remains in water during all maneuvers"%group)
		expect(moves,"School %d travels across locations"%group)
		if group>=Renderer.FISH_TRANSIT_GROUPS:
			expect(turns,"Resident school %d naturally reverses direction"%group)
			var start:=renderer._local_school_center(group,-(group-Renderer.FISH_TRANSIT_GROUPS)*14.75)
			var dwell:=renderer._local_school_center(group,Renderer.LOCAL_LINGER_SECONDS*.85-(group-Renderer.FISH_TRANSIT_GROUPS)*14.75)
			var travel:=renderer._local_school_center(group,Renderer.LOCAL_LINGER_SECONDS+Renderer.LOCAL_TRAVEL_SECONDS-(group-Renderer.FISH_TRANSIT_GROUPS)*14.75)
			expect(dwell.distance_to(start)<.01 and travel.distance_to(start)>100,"Resident school %d lingers before relocating"%group)
	expect(wraps>10,"Long run explicitly exercised transit wraps")
	var previous_bird:=surface._bird_x(0,0.0)
	var bird_safe:=true
	var bird_wraps:=0
	for k in range(1,ceili(RUN_SECONDS/SAMPLE_SECONDS)+1):
		var bird:=surface._bird_x(0,k*SAMPLE_SECONDS)
		if absf(bird-previous_bird)>1.0:
			bird_wraps+=1
			if not ((bird< -3.0 or bird>State.MAP.x+3.0) and (previous_bird< -3.0 or previous_bird>State.MAP.x+3.0)):
				bird_safe=false
		previous_bird=bird
	expect(bird_safe and bird_wraps>0,"Bird wrap occurs outside entire screen")
	expect(is_zero_approx(renderer._vent_opacity(0.0)) and is_zero_approx(renderer._vent_opacity(1.0)) and renderer._vent_opacity(.5)>.99,"Bubble lifetime invisibly restarts")
	var frame:=art.get_region(Rect2i(0,0,State.MAP.x,State.MAP.y))
	state.phase=14.5
	for school in renderer.schools.get_children():
		renderer.school_fish.append(school.get_children())
	renderer._present_fish()
	var member := renderer.schools.get_child(0).get_child(0) as Sprite2D
	expect(member.texture != null and member.position == renderer._fish_center(0,0,14.5).round(),"Actual authored Sprite2D tracks the simulated fish")
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		surface.present(14.5,Vector2i.ZERO)
		surface.paint(frame)
		expect(frame.save_png(args[0])==OK,"Actual rendered frame written")
	print("LIFE CONTINUITY ",checks-failures.size(),"/",checks," | offscreen fish wraps=",wraps)
	renderer.free()
	state.free()
	quit(0 if failures.is_empty() else 1)
