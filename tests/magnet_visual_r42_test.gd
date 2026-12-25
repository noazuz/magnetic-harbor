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
		push_error("R42 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R42_TEST_FOLDER")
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
	var values:=PackedVector2Array()
	var poses:=PackedInt32Array()
	var modes:=PackedInt32Array()
	var used:Dictionary={}
	game._begin_cast(game.home_anchor.x+155.0)
	check(game.mode==game.CASTING,"actual cast "+game.current_region_id)
	var path_ok:=true
	var aligned:=true
	var frame_jumps:=0
	var last_frame:int=game.rig.sprite.frame
	var max_jump:=0.0
	var mask_ok:=true
	var anchor_ok:=true
	var start:Vector2=game.hook
	for i in range(230):
		game._step(1.0/60.0)
		if game.mode==game.DIVING:
			game.pressed[KEY_A]=i%90<45
			game.pressed[KEY_D]=i%90>=45
		game.renderer.present_motion()
		game.rig.present(game)
		var path:PackedVector2Array=game.rig.rope_path_for(game)
		if game.is_ocean_region():
			var cap:Vector2=game.rig.painted_eye_cap(game.hook,game.rig.sprite.frame)
			var rendered:PackedVector2Array=game.rig._wet_points_cached if cap.y>game.SURFACE else game.rig._dry_points
			anchor_ok=anchor_ok and not rendered.is_empty() and rendered[-1]==cap
			mask_ok=mask_ok and cover_clean()
		path_ok=path_ok and path[0].distance_to(game.pulley_anchor)<.01 and path[-1].distance_to(game.hook+game.rig.eye.position)<.01
		var pos:Vector2=game.rig.puck.position+game.rig.sprite.position
		aligned=aligned and pos.distance_to(pos.round())<.01 and game.rig.puck.position.distance_to(game.hook)<.001
		max_jump=maxf(max_jump,start.distance_to(game.hook))
		start=game.hook
		values.append(game.hook-game.home_anchor)
		poses.append(game.rig.sprite.frame)
		used[game.rig.sprite.frame]=true
		modes.append(game.mode)
		frame_jumps=maxi(frame_jumps,absi(game.rig.sprite.frame-last_frame))
		last_frame=game.rig.sprite.frame
		if i in [35,90,165]:
			game._draw_frame()
			await closeup("r42-"+game.current_region_id+"-magnet-"+str(i))
	check(path_ok,"continuous physical rope eye "+game.current_region_id)
	if game.is_ocean_region():
		check(anchor_ok,"visual rope ends on painted top bolt every sampled frame")
		check(mask_ok,"no rendered rope pixel crosses hull or hollow painted eye")
	check(aligned,"pixel-aligned visible sprite preserves exact physical hook "+game.current_region_id)
	check(max_jump<15.0,"no physical jumps "+game.current_region_id)
	check(game.mode==game.DIVING,"actual descent "+game.current_region_id)
	check(used.size()>=7 and game.rig.sprite.hframes==19,"actual intermediate poses on "+game.current_region_id)
	print("R42 POSE TRACE ",game.current_region_id,": distinct=",used.size()," max pose jump=",frame_jumps)
	game._clear_steering()
	game.lifting=true
	var turn_count:=0
	while game.mode!=game.SURFACE_AIM and turn_count<1500:
		game._step(1.0/60.0)
		game.renderer.present_motion()
		game.rig.present(game)
		turn_count+=1
	check(game.mode==game.SURFACE_AIM,"actual reel docks "+game.current_region_id)
	check(game.rig.puck.position.distance_to(game.home_anchor)<2.0,"physical home "+game.current_region_id)
	game._draw_frame()
	await photo("r42-"+game.current_region_id+"-dock.png")
	game.set_process(true)
	return {"positions":values,"poses":poses,"modes":modes,"reel_frames":turn_count}


func cover_clean() -> bool:
	var rig=game.rig
	var origin:Vector2i=rig._last_clip.position
	for batch:PackedVector2Array in [rig._dry_batch, rig._wet_batch]:
		for j in range(0,batch.size(),2):
			var first:=batch[j]+Vector2(origin)
			var last:=batch[j+1]+Vector2(origin)
			var y:=floori(first.y)
			for span:Vector3i in rig._last_magnet_cover:
				if span.x==y and floori(first.x)<=span.z and ceili(last.x)-1>=span.y:
					return false
	return true

func closeup(name:String) -> void:
	if DisplayServer.get_name()=="headless":return
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	im.save_png(folder.path_join(name+".png"))
	var center:Vector2=root.get_final_transform()*game.rig.sprite.get_global_transform_with_canvas().origin
	var r:=Rect2i(Vector2i(center.round())-Vector2i(26,32),Vector2i(100,100)).intersection(Rect2i(Vector2i.ZERO,im.get_size()))
	if r.has_area():
		var crop:=im.get_region(r)
		crop.resize(crop.get_width()*3,crop.get_height()*3,Image.INTERPOLATE_NEAREST)
		crop.save_png(folder.path_join(name+"-close.png"))

func palette_parity() -> void:
	var harbor:Image=load("res://art/magnet-rig-smooth-r41.png").get_image()
	var copper:Image=load("res://art/wreckwater-magnet-rig-smooth-r41.png").get_image()
	var original:Image=load("res://art/wreckwater-magnet-rig.png").get_image()
	for im in [harbor,copper,original]:
		if im.is_compressed():im.decompress()
	check(harbor.get_size()==copper.get_size() and copper.get_size()==Vector2i(456,26),"same 19 logical pose geometry")
	var same_alpha:=true
	var changed:=false
	var anchor_ok:=true
	var original_exact:=true
	var colors:Dictionary={}
	for y in range(26):
		for x in range(456):
			var a:=harbor.get_pixel(x,y)
			var c:=copper.get_pixel(x,y)
			same_alpha=same_alpha and a.a==c.a
			if a.a>0:
				colors[c]=true
				changed=changed or a!=c
	for pose in range(19):
		var local:Vector2i=Vector2i(game.rig.painted_eye_cap(Vector2.ZERO,pose)-game.rig.PUCK_OFFSET)
		anchor_ok=anchor_ok and copper.get_pixel(pose*24+local.x,local.y).a==1
		for y in range(local.y):
			for x in range(24):
				anchor_ok=anchor_ok and copper.get_pixel(pose*24+x,y).a==0
	# Original authored seven sea poses, including the neutral, must retain
	# all visible source RGBA pixels in the 19-frame padded atlas.
	for pose in range(7):
		for y in range(24):
			for x in range(22):
				var a:=original.get_pixel(pose*22+x,y)
				var c:=copper.get_pixel(pose*3*24+1+x,1+y)
				original_exact=original_exact and a.a==c.a and (a.a==0.0 or a==c)
	check(same_alpha and colors.size()==197 and changed,"original richly textured copper differs from first-location palette")
	check(original_exact,"all seven original copper frames and neutral retain exact visible RGBA")
	check(FileAccess.get_sha256("res://art/wreckwater-magnet-rig-smooth-r41.png")=="3c912d6c3d3254324565fb4d81da340bfe074a406b3bc9f80d811605ad61f5a6","exact pre-R42 ship atlas bytes restored")
	check(FileAccess.get_sha256("res://art/magnet-rig-smooth-r41.png")=="fa8ba13287c7bc6c0bf9e2d0141cc7b0d5feb607e23ea726479084e6a0b445a5","first-location atlas unchanged")
	check(anchor_ok,"every endpoint hits highest opaque original painted eye cap")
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
	palette_parity()
	check(game.rig.sprite.texture.resource_path=="res://art/magnet-rig-smooth-r41.png","original harbor remains byte-identical texture")
	var harbor_samples:=model_samples()
	var first:Dictionary=await actual_motion()
	await open_chart()
	await sail("wreckwater")
	check(game.rig.sprite.texture.resource_path=="res://art/wreckwater-magnet-rig-smooth-r41.png","copper only on ocean boat")
	var ocean_samples:=model_samples()
	check(harbor_samples==ocean_samples,"exact same physical motion response both ports")
	var second:Dictionary=await actual_motion()
	var modes:=0
	var poses:=0
	var worst:=0.0
	for i in range(first.positions.size()):
		if first.modes[i]==second.modes[i]:modes+=1
		if first.poses[i]==second.poses[i]:poses+=1
		worst=maxf(worst,first.positions[i].distance_to(second.positions[i]))
	check(modes>=222 and poses>=185 and worst<16.0,"actual free-water motion parity and poses")
	print("R42 TRACE modes=",modes,"/230 poses=",poses,"/230 max local difference=",worst)
	await open_chart()
	await sail("harbor")
	check(game.rig.sprite.texture.resource_path=="res://art/magnet-rig-smooth-r41.png","original harbor restored after voyage")
	print("R42 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
