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
		push_error("R36 BOAT CHECK FAILED: "+name)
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
	await sleep(1.35)
	check(game.current_region_id==destination,"arrived "+destination)
	check(not game.map_ui.visible and not game.voyage_in_progress,"transition ended "+destination)
func _run() -> void:
	folder=OS.get_environment("R36_BOAT_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()
func run_checks() -> void:
	var fresh: Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS:
		fresh.upgrades[id]=game.rules.cap(id)
	fresh.commit()
	game._enter_saved_run(fresh)
	await sleep(.2)
	var surf=game.renderer.surface_view
	var detail=surf.boat_detail
	check(not detail.active and not detail.visible,"not in harbor")
	check(game.rig.sprite.texture.resource_path=="res://art/magnet-rig.png" and game.rig.spare.texture==game.rig.sprite.texture,"original harbor atlas")
	await photo("r37-harbor-magnet.png")
	await open_chart()
	await sail("wreckwater")
	check(detail.active and detail.visible,"selected boat detail active")
	check(game.rig.sprite.texture.resource_path=="res://art/wreckwater-magnet-rig.png" and game.rig.spare.texture==game.rig.sprite.texture,"boat-only copper atlas")
	game.set_process(false)
	var day
	for child in surf.get_children():
		if child.get_script()!=null and child.get_script().resource_path=="res://scripts/day_night.gd":
			day=child
	check(is_instance_valid(day),"clock connected")
	day.set_process(false)
	day.phase=.25
	day._present()
	game._draw_frame()
	check(not detail.lantern.visible and detail.lamp_strength==0.0,"lantern off in sun")
	var initial_turns:float=detail.spool_turns
	var unique_x:Dictionary={}
	var unique_y:Dictionary={}
	var aligned:=true
	var roll_min:=10.0
	var roll_max:=-10.0
	for i in range(180):
		game._step(1.0/60.0)
		surf.present(game.phase,Vector2i(game.camera_offset))
		var shift:Vector2=surf.pier_sprite.position
		unique_x[shift.x]=true
		unique_y[shift.y]=true
		roll_min=minf(roll_min,surf.pier_sprite.rotation)
		roll_max=maxf(roll_max,surf.pier_sprite.rotation)
		aligned=aligned and game.pulley_anchor.distance_to(surf.pier_sprite.transform*Vector2(143,64))<0.01 and game.home_anchor.distance_to(surf.pier_sprite.transform*Vector2(143,81))<0.01
	check(unique_x.size()>1 and unique_y.size()>1,"boat bobs and sways")
	check(aligned,"rope and home follow native visual anchors")
	check(roll_max-roll_min>0.009 and maxf(absf(roll_min),absf(roll_max))<.035,"smooth modest wave roll")
	check(surf.pier_sprite.material.get_shader_parameter("ocean_hull"),"boat hull actual water contact shader")
	check(is_equal_approx(initial_turns,detail.spool_turns),"winch exactly still at idle")
	game._draw_frame()
	await photo("r36-boat-day.png")
	day.phase=.75
	day._present()
	game._draw_frame()
	check(detail.lantern.visible and detail.lamp_strength>.8,"warm night lantern")
	await photo("r36-boat-night.png")
	var atlas:Image=load("res://art/wreckwater-magnet-rig.png").get_image()
	if atlas.is_compressed(): atlas.decompress()
	check(atlas.get_size()==Vector2i(154,24),"old rig frame grid preserved")
	var eyes:=true
	for frame in range(7):
		eyes=eyes and atlas.get_pixel(frame*22+10,3).a>.5
	check(eyes,"real rope eye visible in all frames")
	var reel_atlas:Image=load("res://art/scene/boat_winch.png").get_image()
	if reel_atlas.is_compressed(): reel_atlas.decompress()
	var hashes:Dictionary={}
	for index in range(8):
		hashes[hash(reel_atlas.get_region(Rect2i(index*14,0,14,11)).get_data())]=true
	check(hashes.size()>=5,"winch atlas has real frame changes")
	game._begin_cast(game.default_cast_x())
	check(game.mode==game.CASTING,"actual cast")
	var seen:Dictionary={}
	for i in range(240):
		game._step(1.0/60.0)
		surf.present(game.phase,Vector2i(game.camera_offset))
		seen[detail.spool.frame]=true
		if game.mode==game.DIVING and game.hook.y>200.0: break
	check(game.mode==game.DIVING,"actual dive")
	check(detail.spool_turns>initial_turns+1.0 and seen.size()>=5,"winch pays out with cable")
	game._draw_frame()
	await photo("r36-boat-cast.png")
	var paid:float=detail.spool_turns
	game.lifting=true
	for i in range(1000):
		game._step(1.0/60.0)
		surf.present(game.phase,Vector2i(game.camera_offset))
		if game.mode==game.SURFACE_AIM:break
	check(game.mode==game.SURFACE_AIM,"actual line recovered")
	check(detail.spool_turns<paid-1.0,"winch reverses while reeling")
	var final_turns:float=detail.spool_turns
	for i in range(40):
		game._step(1.0/60.0)
		surf.present(game.phase,Vector2i(game.camera_offset))
	check(is_equal_approx(final_turns,detail.spool_turns),"winch stops after docking")
	game._draw_frame()
	await photo("r36-boat-reeled.png")
	game.set_process(true)
	var saved_ocean:=Ledger.new()
	saved_ocean.setup(game.ledger.storage_path)
	game._enter_saved_run(saved_ocean)
	await sleep(.2)
	check(game.current_region_id=="wreckwater" and game.rig.sprite.texture.resource_path=="res://art/wreckwater-magnet-rig.png","reloaded sea slot retains boat magnet")
	await open_chart()
	await sail("harbor")
	check(not detail.active and not detail.visible,"boat details never leak into harbor")
	check(game.rig.sprite.texture.resource_path=="res://art/magnet-rig.png","original harbor atlas restored")
	var saved_harbor:=Ledger.new()
	saved_harbor.setup(game.ledger.storage_path)
	game._enter_saved_run(saved_harbor)
	await sleep(.2)
	check(game.current_region_id=="harbor" and game.rig.sprite.texture.resource_path=="res://art/magnet-rig.png","reloaded harbor slot retains original atlas")
	game.set_process(false)
	game._begin_cast(game.default_cast_x())
	for i in range(150):
		game._step(1.0/60.0)
		if game.mode==game.DIVING: break
	game._draw_frame()
	check(game.mode==game.DIVING and game.rig.sprite.texture.resource_path=="res://art/magnet-rig.png","original harbor magnet during dive")
	await photo("r37-harbor-dive.png")
	print("R37 BOAT RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
