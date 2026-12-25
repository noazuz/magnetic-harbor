extends SceneTree
## Simulate the real dock input contract without reading/writing an actual save.
var g
var total := 0
var errors := 0
func _initialize() -> void: call_deferred("_run")
func verify(result: bool, message: String) -> void:
	total += 1
	if not result:
		errors += 1
		push_error(message)
func fresh() -> void:
	if g: g.free()
	g=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	for voice in g.find_children("*","AudioStreamPlayer",true,false): voice.stream=null
	g.save_path=""
	root.add_child(g)
	g.set_process(false)
	# Exercise both editor choices without ever altering a player's Resource.
	g.tuning = g.tuning.duplicate(true)
	g.tuning.плавність_мітки_закидання = 19.0
func _run() -> void:
	for fraction: float in [0.12,0.48,0.89]:
		fresh()
		await process_frame
		var x: float=lerpf(g.tuning.cast_min_x,g.max_cast_x(),fraction)
		for depth: float in [0.0,0.35,0.80]:
			var world=Vector2(x,lerpf(g.SURFACE,g._bed(x)-1.0,depth))
			verify(g._can_aim_at(g._screen_point(world)),"Whole visible water column is aimable")
		var point: Vector2=g._screen_point(Vector2(x,g.SURFACE+67))
		var before: float=g.aim_marker_x
		g._pointer_motion(point)
		verify(is_equal_approx(g.surface_x,x) and is_equal_approx(g.aim_marker_x,before),"Pointer projects X exactly without teleporting the displayed marker")
		g._step(1.0/60.0)
		verify(absf(g.aim_marker_x-x)<absf(before-x) and absf(g.aim_marker_x-before)<absf(x-before),"Visible marker approaches rather than stepping instantly")
		g._step(.5)
		verify(absf(g.aim_marker_x-x)<.15,"Marker settles on selected surface coordinate")
		for invalid in [Vector2(x,g.SURFACE-12), Vector2(x,g._bed(x)+1), Vector2(g.tuning.left_water_limit-1,g.SURFACE+25)]:
			g._pointer_button(g._screen_point(invalid),true)
			verify(g.mode==g.SURFACE_AIM and is_equal_approx(g.surface_x,x),"Sky, sediment and dry-side boundaries cannot steal selection or cast")
		verify(not g._can_aim_at(Vector2(-1,-1)),"Letterbox/outside ignored")
		for panel in [g.inventory_ui,g.shop_ui]:
			panel.set_open(true,false)
			var blocked: Vector2=g._screen_point(Vector2(x+1,g.SURFACE+33))
			g._pointer_button(blocked,true)
			verify(g.mode==g.SURFACE_AIM and is_equal_approx(g.surface_x,x),"Open dock panel owns its input")
			panel.set_open(false,false)
		g._pointer_button(point,true)
		verify(g.mode==g.CASTING and g.entry.is_equal_approx(Vector2(x,g.SURFACE)),"Click casts at projected waterline, never at cursor depth")
		for frames in range(500):
			if g.mode==g.DIVING: break
			g._step(1.0/60.0)
		verify(g.mode==g.DIVING,"Projected cast enters play")
		g._pointer_button(g._screen_point(g.hook+Vector2(20,30)),true)
		verify(g.mouse_held and g.mouse_fresh,"Underwater pointer still controls horizontal steering")
	# Valid water beyond either end snaps to the nearest legal cast target.
	for side in [-1,1]:
		fresh()
		await process_frame
		var edge: float = g.tuning.cast_min_x if side < 0 else g.max_cast_x()
		var outside_x: float = edge-3.0 if side < 0 else edge+45.0
		var outside: Vector2 = g._screen_point(Vector2(outside_x,g.SURFACE+35.0))
		verify(g._can_aim_at(outside),"Water outside spool range still accepts aim")
		g._pointer_motion(outside)
		verify(is_equal_approx(g.surface_x,edge),"Aim clamps to nearest legal edge")
		g.shop_ui.set_open(true,false)
		g._pointer_button(outside,true)
		verify(g.mode==g.SURFACE_AIM,"Shop blocks out-of-range water click")
		g.shop_ui.set_open(false,false)
		g._pointer_button(outside,true)
		verify(g.mode==g.CASTING and is_equal_approx(g.entry.x,edge),"Click beyond spool range casts exactly at edge")
	fresh()
	g.tuning.плавність_мітки_закидання = 0.0
	var target_x: float = g.max_cast_x() - 2.0
	g._pointer_motion(g._screen_point(Vector2(target_x, g.SURFACE+22.0)))
	g._step(1.0/60.0)
	verify(g.tuning.valid() and is_equal_approx(g.aim_marker_x,target_x),"Zero smoothing remains a valid tunable immediate marker")
	# Saves moved from the dock toolbar to Pause > Load. Test its real input route.
	g.open_menu(true)
	g.title_menu._open_saves()
	verify(g.save_ui.is_open and g.title_menu.resuming,"Pause opens the save panel")
	var old_x: float = g.surface_x
	for fraction: float in [0.12,0.48,0.89]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		var x: float = lerpf(g.tuning.cast_min_x,g.max_cast_x(),fraction)
		event.position = g._screen_point(Vector2(x,g.SURFACE+33))
		g._unhandled_input(event)
		verify(g.mode==g.SURFACE_AIM and is_equal_approx(g.surface_x,old_x),"The open save panel cannot cast through to the water")
	g.free()
	print("PROJECTED_CAST %d/%d"%[total-errors,total])
	quit(0 if errors==0 else 1)
