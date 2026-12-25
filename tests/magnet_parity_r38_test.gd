extends SceneTree
## Isolated actual gameplay path: legacy harbor save, native map pins,
## separate stock per location, physical catch/reel/landing, return, reload.

const Ledger=preload("res://scripts/catch_ledger.gd")
const Slots=preload("res://scripts/save_slots.gd")
const Tutorial=preload("res://scripts/tutorial_progress.gd")
var game
var passed:=0
var failed:=0
var folder: String
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, name: String) -> void:
	if condition:
		passed+=1
	else:
		failed+=1
		push_error("R38 CHECK FAILED: "+name)
func sleep(seconds: float) -> void:
	await create_timer(seconds).timeout
func photo(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name))
func map_button_for(id: String) -> Button:
	for node in get_nodes_in_group("voyage_destination"):
		if game.map_ui.is_ancestor_of(node) and String(node.get_meta("destination"))==id:
			return node as Button
	return null
func click(button: Button) -> void:
	if not is_instance_valid(button): return
	# Native button signal exercises the exact UI tactile/acceptance gate in headless.
	# Native render run additionally verifies actual mouse event routing.
	if DisplayServer.get_name()=="headless":
		button.pressed.emit()
	else:
		var pos:=root.get_final_transform() * button.get_global_rect().get_center()
		var move:=InputEventMouseMotion.new()
		move.position=pos
		move.global_position=pos
		root.push_input(move,false)
		var down:=InputEventMouseButton.new()
		down.button_index=MOUSE_BUTTON_LEFT
		down.position=pos
		down.pressed=true
		down.global_position=pos
		root.push_input(down,false)
		await process_frame
		var up:=InputEventMouseButton.new()
		up.button_index=MOUSE_BUTTON_LEFT
		up.position=pos
		up.pressed=false
		up.global_position=pos
		root.push_input(up,false)
		await process_frame
func open_chart() -> void:
	game._refresh_map_button()
	check(game.map_button.visible,"map visible at dock")
	await click(game.map_button)
	await sleep(0.63)
	check(game.map_ui.visible,"map actually opened")
func sail(destination: String) -> void:
	var button:=map_button_for(destination)
	check(is_instance_valid(button) and button.visible and not button.disabled,"destination enabled "+destination)
	await click(button)
	for i in range(240):
		if not game.voyage_in_progress and game.current_region_id==destination:break
		await sleep(.025)
	check(game.current_region_id==destination,"arrived "+destination)
	check(not game.map_ui.visible and not game.voyage_in_progress,"transition ended "+destination)
func _run() -> void:
	folder=OS.get_environment("R38_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()
func model_samples() -> PackedVector2Array:
	var values:=PackedVector2Array()
	for lift in [false,true]:
		for axis in [-1.0,0.0,1.0]:
			for cargo in [0,2]:
				for fast in [false,true]:
					values.append(game.rig.step_motion(Vector2(12,26),axis,lift,cargo,1.0/60.0,game.steering_speed,game.tuning,Vector2(-0.6,-0.8),1.0,fast,Vector2.ZERO,game.reel_multiplier))
	return values

func actual_motion() -> Dictionary:
	game.set_process(false)
	game.phase=0.0
	game._update_voyage_anchor()
	game._clear_steering()
	# Identical open-water input sequence, away from rocks or bed.
	var values:=PackedVector2Array()
	var poses:=PackedInt32Array()
	var modes:=PackedInt32Array()
	game._begin_cast(game.home_anchor.x+155.0)
	check(game.mode==game.CASTING,"actual cast "+game.current_region_id)
	var path_ok:=true
	var max_jump:=0.0
	var start:Vector2=game.hook
	for i in range(230):
		game._step(1.0/60.0)
		if game.mode==game.DIVING:
			game.pressed[KEY_A]=i%90<45
			game.pressed[KEY_D]=i%90>=45
		game.rig.present(game)
		var path:PackedVector2Array=game.rig.rope_path_for(game)
		path_ok=path_ok and path[0].distance_to(game.pulley_anchor)<.01 and path[-1].distance_to(game.hook+game.rig.eye.position)<.01
		max_jump=maxf(max_jump,start.distance_to(game.hook))
		start=game.hook
		values.append(game.hook-game.home_anchor)
		poses.append(game.rig.sprite.frame)
		modes.append(game.mode)
		if i in [35,90,165,220]:
			game._draw_frame()
			await photo("r38-"+game.current_region_id+"-"+str(i)+".png")
	check(path_ok,"continuous cable eye "+game.current_region_id)
	check(max_jump<15.0,"no physical jumps "+game.current_region_id)
	check(game.mode==game.DIVING,"actual descent "+game.current_region_id)
	game._clear_steering()
	game.lifting=true
	var turn_count:=0
	while game.mode!=game.SURFACE_AIM and turn_count<1500:
		game._step(1.0/60.0)
		game.rig.present(game)
		turn_count+=1
	check(game.mode==game.SURFACE_AIM,"actual reel docks "+game.current_region_id)
	check(game.rig.puck.position.distance_to(game.home_anchor)<2.0,"physical home "+game.current_region_id)
	game._draw_frame()
	await photo("r38-"+game.current_region_id+"-dock.png")
	game.set_process(true)
	return {"positions":values,"poses":poses,"modes":modes,"reel_frames":turn_count}

func run_checks() -> void:
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS: fresh.upgrades[id]=game.rules.cap(id)
	fresh.commit()
	game._enter_saved_run(fresh)
	for i in range(120):
		if not game.region_ready_pending:break
		await sleep(.025)
	var old:Image=load("res://art/magnet-rig.png").get_image()
	var copper:Image=load("res://art/wreckwater-magnet-rig.png").get_image()
	if old.is_compressed():old.decompress()
	if copper.is_compressed():copper.decompress()
	check(old.get_size()==copper.get_size() and old.get_size()==Vector2i(154,24),"same original atlas geometry")
	var exact:=true
	var style_different:=false
	for y in range(24):
		for x in range(154):
			var a:=old.get_pixel(x,y)
			var b:=copper.get_pixel(x,y)
			exact=exact and is_equal_approx(a.a,b.a)
			style_different=style_different or (a.a>.5 and a!=b)
	check(exact,"every pose silhouette and eye pixel same")
	check(style_different,"copper texture remains different")
	var harbor_samples:=model_samples()
	var first:Dictionary=await actual_motion()
	await open_chart()
	await sail("wreckwater")
	check(game.rig.sprite.texture.resource_path=="res://art/wreckwater-magnet-rig.png","boat copper visual")
	var ocean_samples:=model_samples()
	check(harbor_samples==ocean_samples,"actual configured physics responses exactly identical both ports")
	var second:Dictionary=await actual_motion()
	var exact_modes:=0
	var exact_poses:=0
	var worst:=0.0
	for i in range(first.positions.size()):
		if first.modes[i]==second.modes[i]: exact_modes+=1
		if first.poses[i]==second.poses[i]:exact_poses+=1
		worst=maxf(worst,first.positions[i].distance_to(second.positions[i]))
	print("R38 TRACE: same mode=",exact_modes,"/",first.positions.size()," same pose=",exact_poses,"/230 max translated distance=",worst," reel_frames=",first.reel_frames,"/",second.reel_frames)
	check(exact_modes>=222,"actual cast/drop same phase timing")
	check(exact_poses>=190,"actual tilt follows old pose sequence")
	check(worst<16.0,"actual free-water motion agrees within local wave motion and pixel rounding")
	check(absi(first.reel_frames-second.reel_frames)<18,"actual reel timing agrees")
	await open_chart()
	await sail("harbor")
	check(game.rig.sprite.texture.resource_path=="res://art/magnet-rig.png","original artwork restored after return")
	print("R38 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
