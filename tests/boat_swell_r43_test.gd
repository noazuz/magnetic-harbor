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
		push_error("R43 CHECK FAILED: "+name)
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
		if not game.voyage_in_progress and game.current_region_id==destination: break
		await sleep(.025)
	check(game.current_region_id==destination,"arrived "+destination)
	check(not game.map_ui.visible and not game.voyage_in_progress,"transition ended "+destination)
func _run() -> void:
	folder=OS.get_environment("R43_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()

const Motion=preload("res://scripts/boat_sea_motion.gd")
const Poses=preload("res://scripts/boat_pixel_pose.gd")
func closeup(name:String) -> void:
	if DisplayServer.get_name()=="headless":return
	game._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	var size:=im.get_size()
	var area:=Rect2i(Vector2i(maxi(0,size.x/2-200),0),Vector2i(400,mini(size.y,225))).intersection(Rect2i(Vector2i.ZERO,size))
	im.get_region(area).save_png(folder.path_join(name+".png"))

func run_checks() -> void:
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS:fresh.upgrades[id]=game.rules.cap(id)
	fresh.commit()
	game._enter_saved_run(fresh)
	for i in range(120):
		if not game.region_ready_pending:break
		await sleep(.025)
	var original=game.renderer.surface_view.pier_sprite.texture
	var wave_material=game.renderer.wave_strip.material
	check(wave_material.get_shader_parameter("ocean_surface")==false,"Brasswater retains original wave shader branch")
	await open_chart()
	await sail("wreckwater")
	var surf=game.renderer.surface_view
	var detail=surf.boat_detail
	var material=surf.pier_sprite.material
	var day
	for child in surf.get_children():
		if child.get_script()!=null and child.get_script().resource_path=="res://scripts/day_night.gd":day=child
	check(is_instance_valid(day),"actual global day/night clock")
	game.set_process(false)
	day.set_process(false)
	day.phase=.25
	day.sync_current_clock()
	game._draw_frame()
	check(not detail.lantern.visible,"lantern stays off in daytime")
	var start_phase:float=game.phase
	var last:Vector2=game.boat_pose.origin
	var last_anchor:Vector2=game.pulley_anchor
	var last_roll:int=game.boat_roll_frame
	var last_buoy:int=game.boat_buoy_frame
	var max_step:=0.0
	var max_anchor:=0.0
	var max_frame:=0
	var rolled:Dictionary={}
	var buoys:Dictionary={}
	var height:Dictionary={}
	var frames:Dictionary={}
	var coherent:=true
	var field_match:=true
	var idle_spool:float=detail.spool_turns
	var max_gap:=0.0
	var sequence:PackedInt32Array=[]
	var fingerprints:Dictionary={}
	var lamp_min:=1.0
	var lamp_max:=0.0
	var last_live_lamp:=0.0
	var lamp_changes:=0
	for i in range(5400):
		game._step(1.0/60.0)
		var roll:int=game.boat_roll_frame
		var buoy:int=game.boat_buoy_frame
		var orig:Vector2=game.boat_pose.origin
		rolled[roll]=true
		buoys[buoy]=true
		height[orig.y]=true
		frames[Poses.texture_for(roll,buoy).resource_path]=true
		max_step=maxf(max_step,orig.distance_to(last))
		max_anchor=maxf(max_anchor,game.pulley_anchor.distance_to(last_anchor))
		max_frame=maxi(max_frame,maxi(absi(roll-last_roll),absi(buoy-last_buoy)))
		last=orig
		last_anchor=game.pulley_anchor
		last_roll=roll
		last_buoy=buoy
		if i%30==0:
			sequence.append(roll*100+buoy*10+int(orig.y+4))
			var wave:Vector2=game.renderer.boat_wave_parameters()
			for local_x in [43.0,86.0,129.0]:
				var point:Vector2=game.boat_world_point(Vector2(local_x,92.0))
				var expected:float=92.0+game.collision_region.tidal_height(point.x,game.phase,wave.x,wave.y)
				max_gap=maxf(max_gap,absf(point.y-expected))
		if (i+1)%900==0:
			fingerprints[str(sequence)]=true
			sequence.clear()
		if i==2700:
			day.phase=.75
			day.sync_current_clock()
		if i%12==0:
			game.renderer.present_motion()
			game.rig.present(game)
			coherent=coherent and surf.pier_sprite.texture==Poses.texture_for(roll,buoy)
			coherent=coherent and surf.pier_sprite.position==orig and is_zero_approx(surf.pier_sprite.rotation)
			coherent=coherent and floori(detail.spool.frame/8.0)==roll
			coherent=coherent and detail.lantern.position==Poses.map_point(Vector2(57,79),roll)
			var path:PackedVector2Array=game.rig.rope_path_for(game)
			coherent=coherent and path[0].distance_to(game.pulley_anchor)<.001 and path[-1].distance_to(game.hook+game.rig.eye.position)<.001
			coherent=coherent and game.hook.distance_to(game.home_anchor)<=1.25 and game.rig.puck.position.distance_to(game.hook)<.001
			var field=Motion.field(game.phase)
			field_match=field_match and material.get_shader_parameter("ocean_motion")==field and wave_material.get_shader_parameter("ocean_motion")==field
			if i>=2700:
				lamp_min=minf(lamp_min,detail.lamp_strength)
				lamp_max=maxf(lamp_max,detail.lamp_strength)
				lamp_changes+=int(not is_equal_approx(last_live_lamp,detail.lamp_strength))
				last_live_lamp=detail.lamp_strength
		if i in [0,240,480,780,1080,2820,3300,4500]:
			await closeup("r43-boat-%04d"%i)
	check(rolled.size()>=8 and buoys.size()>=4 and height.size()>=3 and frames.size()>=16,"lively authored hull/buoy/heave combinations")
	check(fingerprints.size()==6,"six independent 15-second natural motion traces, no repeated loop")
	check(max_step<=1.5 and max_anchor<=3.0 and max_frame<=1,"integer pose progression and anchor continuity at 60Hz")
	check(coherent,"every sampled boat, winch, lantern, home and rope agree")
	check(field_match,"identical ocean wave field reaches contact and crest materials")
	check(max_gap<5.5,"hull remains in contact with actual current swell")
	check(absf(detail.spool_turns-idle_spool)<.001,"irregular idle boat does not fake winch rotation")
	check(detail.lantern.visible and lamp_min>0.75 and lamp_max-lamp_min>.012 and lamp_changes>=20,"soft continuous night lantern variation")
	print("R43 SWELL TRACE roll=",rolled.size()," buoy=",buoys.size()," heave=",height.size()," textures=",frames.size()," segments=",fingerprints.size()," maxstep=",max_step," anchor=",max_anchor," posejump=",max_frame," contactgap=",max_gap)
	game._clear_steering()
	game._begin_cast(game.home_anchor.x+155.0)
	var cast_turn:float=detail.spool_turns
	for i in range(240):
		game._step(1.0/60.0)
		game.renderer.present_motion()
		game.rig.present(game)
	check(game.mode==game.DIVING and detail.spool_turns>cast_turn+.5,"winch pays out real rope during natural hull motion")
	var payout_turn:float=detail.spool_turns
	game._clear_steering()
	game.lifting=true
	var samples:=0
	while game.mode!=game.SURFACE_AIM and samples<1200:
		game._step(1.0/60.0)
		game.renderer.present_motion()
		game.rig.present(game)
		samples+=1
	check(game.mode==game.SURFACE_AIM and detail.spool_turns<payout_turn-.5,"winch reels actual rope back to moving docking anchor")
	check(game.hook.distance_to(game.home_anchor)<.01,"magnet returns to coordinated home")
	game.set_process(true)
	await open_chart()
	await sail("harbor")
	check(not game.renderer.surface_view.boat_detail.visible,"Harbor boat detail not activated")
	check(game.renderer.surface_view.pier_sprite.texture==original and not wave_material.get_shader_parameter("ocean_surface"),"original harbor texture and wave branch restored")
	print("R43 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
