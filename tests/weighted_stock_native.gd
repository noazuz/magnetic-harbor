extends SceneTree
const TutorialHelper := preload("res://tests/tutorial_test_helpers.gd")
const Stock := preload("res://scripts/water_stock.gd")
const DT := 1.0/60.0
var game
var menu
var checks := 0
var failures := 0
var out := ""

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _prepare(node: Node) -> void:
	if node.get_script()!=null and node.get_script().resource_path=="res://scripts/harbor.gd":
		node.save_path=""

func _click(p: Vector2) -> void:
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=root.get_final_transform()*p
		e.global_position=e.position
		e.pressed=down
		root.push_input(e,false)

func capture(label: String) -> void:
	if DisplayServer.get_name()=="headless" or out.is_empty():
		return
	game._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(label+".png"))==OK,"Native screenshot "+label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	# Actual main scene entry with no production save path.
	root.child_entered_tree.connect(_prepare)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game=current_scene
	menu=game.title_menu
	check(game.save_path=="" and menu.visible,"Actual title entry initialized isolated save")
	await create_timer(menu.tuning.intro_seconds+.25).timeout
	_click(menu.start.get_global_rect().get_center())
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5).timeout
	_click(menu.slot_buttons[0].get_global_rect().get_center())
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5).timeout
	check(game.dialogue.visible,"New slot opens unchanged Pasha dialogue")
	check(await TutorialHelper.complete(game.dialogue,self),"Mandatory tutorial opening fully completed")
	check(not game.dialogue.visible and not menu.visible and game.is_processing(),"Dialogue closes and active bay resumes")
	game.set_process(false)
	check(game.water.active_count()==13,"Starter stock count unchanged")
	await capture("weighted-starter")
	var original_camera: Vector2=game.camera_offset
	game.camera_offset=Vector2(game.MAP.x-game.VIEW.x,game.MAP.y-game.VIEW.y)
	await capture("weighted-deep-right")
	game.camera_offset=original_camera
	# A real upgraded cast to existing weighted deep/right loot, not seeded loot
	# or bypassed rope constraints. Isolated profile just provides maximum gear.
	for id in ["line","time","speed"]:
		game.ledger.upgrades[id]=game.rules.cap(id)
	game._sync_outfit()
	var target_id := -1
	var score := INF
	for i in range(game.water.sites.size()):
		if not game.water.available(i) or i in game.tuning.shallow_drift_sites:
			continue
		var pos: Vector2=game.water.position(i)
		var right_zone: float=lerpf(game.tuning.left_water_limit,game.MAP.x-game.tuning.right_edge_padding,game.tuning.bottom_right_start_fraction)
		if pos.x<right_zone or game._cargo_ceiling(pos.x)-pos.y>game.tuning.bottom_band_depth+4:
			continue
		var dist: float=absf(pos.x-game.max_cast_x())+.1*(pos.y-game.SURFACE)
		if dist<score:
			score=dist
			target_id=i
	check(target_id>=0,"Real right-seabed stock exists in this native game")
	if target_id>=0:
		var pos: Vector2=game.water.position(target_id)
		game._begin_cast(clampf(pos.x,game.tuning.cast_min_x,game.max_cast_x()))
		for t in range(300):
			game._step(DT)
			if game.mode==game.DIVING:break
		check(game.mode==game.DIVING,"Actual cast reached diving")
		for t in range(1500):
			if game.mode!=game.DIVING or not game.carry.is_empty():break
			pos=game.water.position(target_id)
			var dx: float=pos.x-game.hook.x
			game.pressed[KEY_D]=dx>5.0
			game.pressed[KEY_A]=dx<-5.0
			game._step(DT)
		game.pressed.clear()
		check(game.mode==game.DIVING and not game.carry.is_empty(),"Upgraded magnet reaches weighted underwater cargo with real motion")
		if not game.carry.is_empty() and game.mode==game.DIVING:
			await capture("weighted-deep-catch")
			game.lifting=true
			for t in range(1500):
				game._step(DT)
				if game.mode!=game.DIVING:break
			check(game.mode==game.SURFACE_AIM and game.ledger.total_quantity()>0 and game.dive_left>0,"Real cargo banks before timer")
			await capture("weighted-banked")
	print("WEIGHTED_NATIVE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
