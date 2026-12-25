extends SceneTree
## Actual input, cast, submerged pickup and fully held shore retrieval. A fresh
## profile is always used; optional native screenshots show the changing line.
const DT := 1.0/60.0
var game
var checks:=0
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func verify(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)

func key(down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=KEY_SPACE
	e.physical_keycode=KEY_SPACE
	e.pressed=down
	root.push_input(e,true)

func click(world:Vector2)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=game._screen_point(world)
	e.global_position=e.position
	e.pressed=true
	root.push_input(e,true)
	e.pressed=false
	root.push_input(e,true)

func capture(name:String)->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless": return
	game._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	verify(im.save_png(args[0].path_join(name+".png"))==OK,"Native screenshot "+name)

func _run()->void:
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	var out:=OS.get_cmdline_user_args()
	var site_id: int=-1
	var shallowest: float=INF
	for i in game.tuning.shallow_drift_sites:
		if game.water.available(i) and game.water.position(i).y<shallowest:
			shallowest=game.water.position(i).y
			site_id=i
	verify(site_id>=0,"Actual fresh random bay has starter loot")
	var x: float=clampf(game.water.position(site_id).x,game.tuning.cast_min_x,game.max_cast_x())
	click(Vector2(x,game.SURFACE+25))
	verify(game.mode==game.CASTING and absf(game.entry.x-x)<.1,"Real click enters selected cast")
	for j in range(600):
		game._step(DT)
		if not game.carry.is_empty():break
	verify(game.mode==game.DIVING and game.carry.size()==1,"Beginner collects real cargo before reeling")
	var anchor:Vector2=game.home_anchor
	var first:Vector2=game.hook
	var distance_before:float=first.distance_to(anchor)
	verify(game.rig.get_node_or_null("Entry")==null,"No old float/entry attachment node")
	key(true)
	verify(game.lifting and game.sfx._reel_requested and game.sfx.reel_loop.playing,"Holding Space starts the real winding loop")
	var saw_exit:=false
	var no_float_phase:=true
	var maxstep:=0.0
	var maxcam:=0.0
	var mid:=false
	var exit_before_deposit:=false
	for j in range(500):
		var before: Vector2=game.hook
		var camera: Vector2=game.camera_offset
		game._step(DT)
		game.rig.present(game)
		maxstep=maxf(maxstep,before.distance_to(game.hook))
		maxcam=maxf(maxcam,camera.distance_to(game.camera_offset))
		no_float_phase=no_float_phase and game.mode!=game.RETURNING
		if not mid and game.hook.y>game.SURFACE+12 and game.hook.distance_to(anchor)<distance_before*.85:
			mid=true
			verify(game.rig.dock_cable.points[0].is_equal_approx(game.pulley_anchor),"Rendered rope starts at crane")
			verify(game.rig.underwater_cable.visible and game.rig.underwater_cable.points[-1].distance_to(game.hook+game.rig.eye.position)<.01,"Submerged rope attaches to real magnet eye")
			verify(game.rig.dock_cable.points[-1].is_equal_approx(game.rig.underwater_cable.points[0]),"Dry/wet line join at moving surface crossing")
			await capture("shore-reel-submerged")
		if game.hook.y<game.SURFACE and not saw_exit:
			saw_exit=true
			exit_before_deposit=game.mode==game.DIVING and game.ledger.total_quantity()==0
			await capture("shore-reel-emerging")
		if game.mode!=game.DIVING:break
	verify(mid and saw_exit and exit_before_deposit,"Continuous direct path surfaces before actual bank deposit")
	verify(no_float_phase and maxstep<3.5 and maxcam<8.0,"No float flight, teleport or camera jump")
	verify(game.mode==game.SURFACE_AIM and game.hook.distance_to(anchor)<.01 and game.dive_left>0.0,"Actual bank contact occurs before timer")
	verify(game.ledger.total_quantity()==1 and game.ledger.coins==0 and game.sfx.fired.deposit==1,"Exactly one real catch banked without synthetic coins")
	verify(game.sfx.fired.water_exit==1 and not game.sfx._reel_requested,"Single emergence cue, reel release at dock")
	key(false)
	for step in range(60):
		game._step(DT)
		game.sfx._update_reel(DT)
	verify(game.camera_offset.length()<.2 and not game.sfx.reel_loop.playing,"Camera settles and loop fades at dock")
	await capture("shore-reel-banked")
	game.inventory_ui.set_open(true)
	verify(game.sell_all_items() and game.ledger.total_quantity()==0 and game.ledger.coins>0,"Actual sale after direct landing")
	root.remove_child(game)
	game.free()
	game=null
	print("SHORE_REEL_NATIVE ",checks-failures,"/",checks," max physics step ",maxstep," camera ",maxcam)
	quit(1 if failures else 0)
