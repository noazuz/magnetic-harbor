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
		push_error("R41 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R41_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()
const PixelPose=preload("res://scripts/boat_pixel_pose.gd")
var day

func clock_at(value:float) -> void:
	day.set_process(false)
	day.phase=value
	day.sync_current_clock()
	game._draw_frame()

func check_ready(destination:String,value:float) -> void:
	var surf=game.renderer.surface_view
	check(game.renderer.region_ready(destination),destination+" renderer ready before gameplay")
	check(game.last_ready_region==destination,destination+" actual readiness recorded")
	check(game.last_ready_gpu_frames>=2 or DisplayServer.get_name()=="headless",destination+" two actual native frames")
	check(is_equal_approx(day.phase,value) and is_equal_approx(day.presented_phase,value),"global clock preserved "+str(value))
	check(day.presented_ocean==(destination=="wreckwater"),"sky uses new region")
	check(surf.cloud_sprite.texture!=null and surf.air_sprite.texture!=null,"weather refreshed")
	check(game.rig.sprite.texture.resource_path==("res://art/wreckwater-magnet-rig-smooth-r41.png" if destination=="wreckwater" else "res://art/magnet-rig-smooth-r41.png"),"magnet immediately correct")
	check(game.camera_offset.distance_to(game.surface_camera_offset())<.5,"fresh camera")
	check(game.dock_controls_available(),"input unlocked only after ready")
	if destination=="wreckwater":
		check(surf.shore_sprite.texture.resource_path.ends_with("wreckwater_horizon.png"),"actual island loaded")
		check(surf.boat_detail.active and surf.boat_detail.visible,"boat details ready")
		check(surf.boat_detail.lantern.visible==(value>.55 and value<.95),"correct lamp phase")
	else:
		check(surf.shore_sprite.self_modulate==Color.WHITE,"harbor shore restored tint")
		check(not surf.boat_detail.visible,"no boat in harbor")

func travel_checked(destination:String,value:float) -> void:
	await open_chart()
	var button:=map_button_for(destination)
	check(is_instance_valid(button) and not button.disabled,"real pin "+destination)
	var before:int=game.renderer.region_draw_serial
	var started:=Time.get_ticks_msec()
	await click(button)
	for i in range(100):
		if game.voyage_in_progress:break
		await sleep(.01)
	check(game.voyage_in_progress,"transition actually active")
	check(not game.dock_controls_available(),"dock blocked during transition")
	game._begin_cast(game.default_cast_x())
	game.shop_ui.set_open(true,false)
	check(game.mode==game.SURFACE_AIM and not game.shop_ui.is_open,"cannot cast or open shop while covered")
	for i in range(280):
		if not game.voyage_in_progress and game.current_region_id==destination:break
		await sleep(.025)
	check(game.current_region_id==destination and not game.voyage_in_progress,"completed voyage "+destination)
	check(Time.get_ticks_msec()-started>=650,"minimum real title hold")
	check(game.renderer.region_draw_serial>=before+2,"fresh destination frames")
	check(game.ledger.water_world.get("region")==destination or destination=="harbor","checkpoint region coherent")
	check_ready(destination,value)

func pixel_motion() -> void:
	var surf=game.renderer.surface_view
	var detail=surf.boat_detail
	game.set_process(false)
	day.set_process(false)
	var palette:=Image.new()
	var source:Image=load("res://art/scene/wreckwater_boat.png").get_image()
	var neutral:Image=PixelPose.texture_for(PixelPose.NEUTRAL_ROLL,PixelPose.NEUTRAL_BUOY).get_image()
	if source.is_compressed():source.decompress()
	if neutral.is_compressed():neutral.decompress()
	check(source.get_data()==neutral.get_data(),"neutral source artwork exact")
	check(PixelPose.FRAMES.size()==55,"55 authored hull-buoy pose combinations")
	var textures:Dictionary={}
	for tex in PixelPose.FRAMES:
		textures[tex.resource_path]=true
	check(textures.size()>=35,"unique native pixel textures deduplicated")
	var roll_seen:Dictionary={}
	var buoy_seen:Dictionary={}
	var integer_motion:=true
	var coherent:=true
	var no_jumps:=true
	var anchored:=true
	var stable_turns:float=detail.spool_turns
	var old_pos:Vector2=surf.pier_sprite.position
	var old_roll:int=game.boat_roll_frame
	var old_buoy:int=game.boat_buoy_frame
	var old_tex:Texture2D=surf.pier_sprite.texture
	for i in range(560):
		game._step(1.0/60.0)
		game.renderer.present_motion()
		game.rig.present(game)
		var roll:int=game.boat_roll_frame
		var buoy:int=game.boat_buoy_frame
		var pos:Vector2=surf.pier_sprite.position
		var tex:Texture2D=surf.pier_sprite.texture
		roll_seen[roll]=true
		buoy_seen[buoy]=true
		integer_motion=integer_motion and pos==pos.round() and is_zero_approx(surf.pier_sprite.rotation)
		coherent=coherent and tex==PixelPose.texture_for(roll,buoy) and detail.spool.frame/8==roll and detail.lantern.position==PixelPose.map_point(Vector2(57,79),roll)
		if roll==old_roll and buoy==old_buoy:coherent=coherent and tex==old_tex
		no_jumps=no_jumps and absi(roll-old_roll)<=1 and absi(buoy-old_buoy)<=1 and pos.distance_to(old_pos)<=1.5
		anchored=anchored and game.pulley_anchor.distance_to(pos+PixelPose.map_point(Vector2(143,64),roll))<.01 and game.home_anchor.distance_to(pos+PixelPose.map_point(Vector2(143,81),roll))<.01
		var path:PackedVector2Array=game.rig.rope_path_for(game)
		anchored=anchored and path[0].distance_to(game.pulley_anchor)<.01
		old_pos=pos;old_roll=roll;old_buoy=buoy;old_tex=tex
		if i in [70,230,420]:
			game._draw_frame()
			await photo("r41-boat-pose-"+str(i)+".png")
	check(integer_motion,"integer native sprite motion, zero runtime rotation")
	check(coherent,"same frame texture, spool and lamp always mapped together")
	check(no_jumps,"adjacent frames and heave are locally coherent")
	check(anchored,"actual pulley/home/rope endpoint stays attached on every pose")
	check(roll_seen.size()>=5 and buoy_seen.size()>=4,"wave hull and secondary buoy actually animate")
	check(is_equal_approx(stable_turns,detail.spool_turns),"idle spool does not fake turning")
	print("R41 POSES: roll=",roll_seen.keys()," buoy=",buoy_seen.keys())
	game.set_process(true)


func endpoint_parity() -> void:
	var old_harbor:Image=load("res://art/magnet-rig.png").get_image()
	var old_copper:Image=load("res://art/wreckwater-magnet-rig.png").get_image()
	var smooth_harbor:Image=load("res://art/magnet-rig-smooth-r41.png").get_image()
	var smooth_copper:Image=load("res://art/wreckwater-magnet-rig-smooth-r41.png").get_image()
	for im in [old_harbor,old_copper,smooth_harbor,smooth_copper]:
		if im.is_compressed():im.decompress()
	check(smooth_harbor.get_size()==Vector2i(19*24,26) and smooth_copper.get_size()==smooth_harbor.get_size(),"19 exact native frame cells")
	var endpoints:=true
	var identical_alpha:=true
	for i in range(7):
		for pair in [[old_harbor,smooth_harbor],[old_copper,smooth_copper]]:
			var original:Image=pair[0]
			var padded:Image=pair[1]
			for y in range(24):
				for x in range(22):
					var a:Color=original.get_pixel(i*22+x,y)
					var b:Color=padded.get_pixel(i*3*24+1+x,1+y)
					endpoints=endpoints and is_equal_approx(a.a,b.a) and (a.a==0.0 or a==b)
	for y in range(26):
		for x in range(19*24):
			identical_alpha=identical_alpha and is_equal_approx(smooth_harbor.get_pixel(x,y).a,smooth_copper.get_pixel(x,y).a)
	check(endpoints,"all original 7 endpoint pixels preserved for both skins")
	check(identical_alpha,"both skins have identical 19-frame physical pose silhouettes")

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
	var start:Vector2=game.hook
	for i in range(230):
		game._step(1.0/60.0)
		if game.mode==game.DIVING:
			game.pressed[KEY_A]=i%90<45
			game.pressed[KEY_D]=i%90>=45
		game.renderer.present_motion()
		game.rig.present(game)
		var path:PackedVector2Array=game.rig.rope_path_for(game)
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
			await photo("r41-"+game.current_region_id+"-magnet-"+str(i)+".png")
	check(path_ok,"continuous physical rope eye "+game.current_region_id)
	check(aligned,"pixel-aligned visible sprite preserves exact physical hook "+game.current_region_id)
	check(max_jump<15.0,"no physical jumps "+game.current_region_id)
	check(game.mode==game.DIVING,"actual descent "+game.current_region_id)
	check(used.size()>=7 and game.rig.sprite.hframes==19,"actual intermediate poses on "+game.current_region_id)
	print("R41 POSE TRACE ",game.current_region_id,": distinct=",used.size()," max pose jump=",frame_jumps)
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
	await photo("r41-"+game.current_region_id+"-dock.png")
	game.set_process(true)
	return {"positions":values,"poses":poses,"modes":modes,"reel_frames":turn_count}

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
	for child in game.renderer.surface_view.get_children():
		if child.get_script()!=null and child.get_script().resource_path=="res://scripts/day_night.gd":day=child
	check(is_instance_valid(day),"actual global clock")
	clock_at(.25)
	endpoint_parity()
	check(game.rig.sprite.texture.resource_path=="res://art/magnet-rig-smooth-r41.png","old harbor skin retained")
	var harbor_samples:=model_samples()
	var first:Dictionary=await actual_motion()
	await travel_checked("wreckwater",.25)
	var ocean_samples:=model_samples()
	check(harbor_samples==ocean_samples,"identical configured physical velocity responses both locations")
	await pixel_motion()
	clock_at(.75)
	await photo("r41-boat-night.png")
	var second:Dictionary=await actual_motion()
	var same_mode:=0
	var same_pose:=0
	var worst:=0.0
	for i in range(first.positions.size()):
		if first.modes[i]==second.modes[i]:same_mode+=1
		if first.poses[i]==second.poses[i]:same_pose+=1
		worst=maxf(worst,first.positions[i].distance_to(second.positions[i]))
	print("R41 MOTION PARITY: same modes=",same_mode," same pose=",same_pose,"/230 max translated path deviation=",worst," reel=",first.reel_frames,"/",second.reel_frames)
	check(same_mode>=222,"same actual phase timing")
	check(same_pose>=185,"same higher resolution tilt timing")
	check(worst<16.0 and absi(first.reel_frames-second.reel_frames)<18,"same free-water motion and reel")
	await travel_checked("harbor",.75)
	check(game.rig.sprite.texture.resource_path=="res://art/magnet-rig-smooth-r41.png","old harbor skin restored")
	print("R41 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
