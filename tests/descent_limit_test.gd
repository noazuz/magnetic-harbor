extends SceneTree
const TutorialHelper := preload("res://tests/tutorial_test_helpers.gd")
## Actual input through God's InputMap and normal simulation; never touch a real save.
const DT := 1.0/60.0
const State := preload("res://scripts/dive_state.gd")
var game
var checks := 0
var failures := 0
var out := ""

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func key(k:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _prepare(node:Node)->void:
	if node.get_script()!=null and node.get_script().resource_path=="res://scripts/harbor.gd":
		node.save_path=""

func _click(p:Vector2)->void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=root.get_final_transform()*p
		e.global_position=e.position
		e.pressed=down
		root.push_input(e,false)

func capture(label:String)->void:
	if out.is_empty() or DisplayServer.get_name()=="headless":return
	game._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(label+".png"))==OK,"Screenshot "+label)

func cast()->void:
	game._begin_cast(game.max_cast_x())
	for i in range(300):
		game._step(DT)
		if game.mode==game.DIVING:break
	check(game.mode==game.DIVING,"Actual far cast enters dive")

func tick(seconds:float)->void:
	for i in range(roundi(seconds/DT)):
		game._step(DT)
		if game.mode!=game.DIVING:break

func legal()->bool:
	return game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+.05 and game.hook.y<=game.floor_for_magnet(game.hook.x)+.05

func fresh(level:int,steer:bool=false)->void:
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.ledger.upgrades["line"]=level
	game.ledger.upgrades["time"]=game.rules.cap("time")
	if steer:game.ledger.upgrades["speed"]=game.rules.cap("speed")
	game._sync_outfit()

func cleanup()->void:
	key(KEY_S,false)
	key(KEY_D,false)
	key(KEY_A,false)
	if is_instance_valid(game):
		root.remove_child(game)
		game.free()
		game=null

func position_taut() -> bool:
	# Find an unobstructed portion of the actual rope circle in the real map.
	# Select a moderately angled portion with clearance along the inward arc.
	for angle_deg in range(65,15,-1):
		var angle:=deg_to_rad(float(angle_deg))
		var radius:float=game.paid_line_limit()
		var point:Vector2=game.pulley_anchor+Vector2(sin(angle),cos(angle))*radius
		var inward:Vector2=game.pulley_anchor+Vector2(sin(angle-.12),cos(angle-.12))*radius
		if point.x<game.tuning.left_water_limit+20 or point.x>game.MAP.x-game.tuning.right_edge_padding-10 or point.y<game.SURFACE+30:continue
		if game.floor_for_magnet(point.x)<point.y+6 or game.floor_for_magnet(inward.x)<inward.y+6:continue
		game.hook=point
		game.vel=Vector2.ZERO
		game.camera_offset=game._follow(point)
		return true
	return false

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	root.child_entered_tree.connect(_prepare)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game=current_scene
	var menu=game.title_menu
	await create_timer(menu.tuning.intro_seconds+.25).timeout
	_click(menu.start.get_global_rect().get_center())
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5).timeout
	_click(menu.slot_buttons[0].get_global_rect().get_center())
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5).timeout
	check(game.dialogue.visible and game.save_path=="","Actual fresh slot")
	check(await TutorialHelper.complete(game.dialogue,self),"Mandatory tutorial completed")
	game.set_process(false)
	cast()
	var start_y:float=game.hook.y
	key(KEY_S,true)
	tick(2.6)
	check(game.hook.y>start_y+50.0 and legal(),"S descends")
	check(game.hook.y>game.SURFACE+game.cable_limit+1.0,"No false horizontal barrier at old depth plane")
	# Reproduce a precise diagonal constraint without resetting geometry.
	game.dive_left=10.0
	check(position_taut(),"Actual rope arc with clear seabed")
	game.hud.refresh()
	var initial:Vector2=game.hook
	var cue_count:int=game.sfx.fired["line_limit"]
	for i in range(30):
		game._step(DT)
		game.hud.refresh()
		check(legal(),"Physical circle/terrain remains valid")
	check(game.hook.x<initial.x-4.0 and game.hook.y>initial.y+1.0,"Taut magnet moves inward/down instead of freezing")
	check(game.hud.depth_notice.visible and game.hud.depth_notice.text.contains("Upgrade Line"),"Upgrade notice is shown")
	check(game.sfx.fired["line_limit"]==cue_count,"No sound spam while taut")
	var notice_center:Vector2=game.hud.depth_notice.position+game.hud.depth_notice.size*.5
	check(notice_center.distance_to(game._screen_point(game.hook))<65.0,"Warning follows magnet in camera space")
	await capture("pendulum-warning")
	var prior:Vector2=game.hook
	key(KEY_S,false)
	tick(.6)
	check(game.hook.x<prior.x and legal(),"Passive gravity keeps pendulum moving")
	key(KEY_SPACE,true)
	tick(.35)
	game.hud.refresh()
	check(not game.hud.depth_notice.visible and legal(),"Reeling clears warning and respects rope")
	key(KEY_SPACE,false)
	cleanup()
	if DisplayServer.get_name()=="headless":
		for level in range(7):
			await fresh(level,true)
			cast()
			key(KEY_S,true)
			var safe:=true
			for i in range(220):
				game._step(DT)
				safe=safe and legal()
				if game.mode!=game.DIVING:break
			check(safe,"Level %d real descent never pierces terrain or line"%level)
			# At maximum upgrade, full payout may hit map boundary/seabed
			# first. A shorter actual cast still supplies a true taut arc.
			var valid:=position_taut()
			if not valid:
				game.entry=Vector2(game.tuning.cast_min_x,game.SURFACE)
				valid=position_taut()
			check(valid,"Level %d has a physical unobstructed taut position"%level)
			if valid:
				game.dive_left=maxf(5.0,game.dive_left)
				var before:Vector2=game.hook
				for i in range(60):
					game._step(DT)
					safe=safe and legal()
				print("PENDULUM level=",level," inward=",before.x-game.hook.x," descent=",game.hook.y-before.y)
				check(game.hook.x<before.x-2.0 and game.hook.y>before.y and safe,"Level %d gravity tangent remains legal"%level)
			if level==0:
				check(game.pulley_anchor.x+game.paid_line_limit()<lerpf(game.tuning.left_water_limit,game.MAP.x-game.tuning.right_edge_padding,game.tuning.bottom_right_start_fraction),"Starter cannot reach deep right spawn zone")
			cleanup()
	print("PENDULUM ",checks-failures,"/",checks)
	quit(1 if failures else 0)
