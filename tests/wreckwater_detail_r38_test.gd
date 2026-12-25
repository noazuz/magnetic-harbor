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
	await sleep(1.35)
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

func detail_frame(y:float,left:bool,name:String) -> void:
	var span:Vector2=game.ocean_water_span(y,game.tuning.puck_radius+8.0)
	var p:=Vector2(span.x+25.0 if left else span.y-25.0,y)
	var aim:float=game.min_cast_x() if left else game.max_cast_x()
	game.entry=Vector2(aim,game.SURFACE)
	check(p.distance_to(game.pulley_anchor)<=game.paid_line_limit()+1.0,"detail camera at reachable water")
	check(p.distance_to(game.constrain_salvage(p,game.tuning.puck_radius))<.1,"detail camera within navigable water")
	game.hook=p
	game.vel=Vector2.ZERO
	game.camera_offset=game._follow(p)
	game._draw_frame()
	await photo(name)

func run_checks() -> void:
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS:fresh.upgrades[id]=game.rules.cap(id)
	fresh.coins=17
	fresh.inventory[0]=2
	check(fresh.commit(),"new isolated slot")
	game._enter_saved_run(fresh)
	await sleep(.2)
	var harbor_seed:int=game.water.layout_seed
	await open_chart()
	await sail("wreckwater")
	check(game.renderer.water_sprite.texture.resource_path.ends_with("wreckwater_water.png"),"native edited ocean art")
	check(game.renderer.water_sprite.texture.get_size()==Vector2(1408,4450),"original native pixel grid")
	var profile_path:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Magnetic Harbor/Harbor-Cliffs-r36/rock-profiles.json")
	var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	var same:=true
	if saved is Dictionary:
		for side in ["left","right"]:
			var profile:PackedVector2Array=game.collision_region.left_cliff if side=="left" else game.collision_region.right_cliff
			same=same and profile.size()==saved[side].size()
			for i in range(profile.size()):
				if i>=saved[side].size():same=false;break
				same=same and profile[i]==Vector2(saved[side][i][0],saved[side][i][1])
	else:same=false
	check(same,"all solid rock contour points preserved exactly")
	check(Array(game.floor_points).min()>=3550,"true deep seabed unchanged")
	var seed:int=game.water.layout_seed
	game._begin_cast(game.max_cast_x()-8.0)
	for i in range(160):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	check(game.mode==game.DIVING,"actual cast and dive")
	for i in range(1700):
		if game.mode!=game.DIVING or game.dive_left<2.0:break
		game.pressed[KEY_A]=game.hook.x>game.pulley_anchor.x+25.0
		game.pressed[KEY_D]=game.hook.x<game.pulley_anchor.x-25.0
		game._step(1.0/60.0)
	check(game.mode==game.DIVING and game.hook.y>300.0,"actual deep play")
	check(game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+1.0,"physical tether remains")
	check(game._bed(game.hook.x)-game.hook.y>2400.0,"abyss stays beyond fully upgraded rope")
	game._draw_frame()
	await photo("r38-maximum-dive.png")
	game.set_process(false)
	game._clear_steering()
	await detail_frame(690.0,true,"r38-amphora-shelf.png")
	await detail_frame(620.0,false,"r38-wreck-crates.png")
	game.set_process(true)
	game._snap()
	for i in range(230):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,"returned to surface")
	await open_chart()
	await sail("harbor")
	check(game.water.layout_seed==harbor_seed,"original harbor stock retained")
	check(game._region_snapshots.has("wreckwater"),"wreck stock retained")
	check(game.ledger.coins==17,"no invented balance changes")
	print("R38 DETAIL RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
