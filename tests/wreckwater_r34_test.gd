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
		push_error("R34 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R34_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()
func run_checks() -> void:
	check(game.current_region_id=="harbor","new session harbor")
	check(not game.map_button.visible,"new session cannot sail")
	var fresh: Ledger=game.slots.new_slot(0)
	check(fresh!=null,"test slot created")
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	# The R35 travel gate now requires a purchased boat in this geometry fixture.
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS:
		fresh.upgrades[id]=game.rules.cap(id)
	fresh.coins=17
	fresh.inventory[0]=2
	# Historical R33 water dictionary: no region metadata.
	fresh.water_world=game.water.snapshot()
	check(not fresh.water_world.has("region"),"legacy harbor stock no metadata")
	check(fresh.commit(),"legacy slot checkpoint")
	game._enter_saved_run(fresh)
	await sleep(.2)
	var harbor_seed: int=game.water.layout_seed
	var harbor_first: Vector2=game.water.sites[0].anchor
	var harbor_count: int=game.water.active_count()
	var harbor_floor: int=game._bed(520)
	await open_chart()
	check(get_nodes_in_group("voyage_destination").size()==2,"only harbor and first wreck pin exist")
	check(not map_button_for("harbor").visible,"current harbor not clickable")
	await photo("r34-chart-harbor.png")
	await sail("wreckwater")
	check(game.water.layout_seed!=harbor_seed,"independent region seed")
	check(game._bed(520)!=harbor_floor,"new authored seabed collision")
	check(not game.renderer.distant_shelf.visible,"old harbor shelf hidden")
	check(not game.renderer.surface_view.shore_sprite.visible,"harbor land removed")
	check(not game.renderer.treasure_sprite.visible,"unique chest not repeated")
	check(game.ledger.coins==17 and game.ledger.inventory[0]==2,"inventory and money preserved")
	check(game.ledger.upgrade_level("line")==game.rules.cap("line"),"upgrades preserved")
	check(game.water.active_count()>=game.tuning.starter_quota,"local stock exists")
	check(game._region_snapshots.has("harbor"),"old stock retained")
	var water_seed: int=game.water.layout_seed
	check(game.water.snapshot().get("region")=="wreckwater","active region stored in snapshot")
	await photo("r34-wreckwater.png")
	# Cast through actual director and advance to dive, then place the magnet on
	# one reachable existing fixture to test collision pickup and physical reel.
	var picked: int=-1
	for i in range(game.water.sites.size()):
		if game.water.available(i) and game.water.position(i).x<=game.max_cast_x() and game.water.position(i).x<360:
			picked=i
			break
	check(picked>=0,"reachable local find")
	if picked>=0:
		var p: Vector2=game.water.position(picked)
		var material: int=game.water.kind(picked)
		var before: int=game.ledger.inventory[material]
		game._begin_cast(clampf(p.x,game.tuning.cast_min_x,game.max_cast_x()))
		check(game.mode==game.CASTING,"native cast started")
		for i in range(150):
			if game.mode==game.DIVING: break
			game._step(1.0/60.0)
		check(game.mode==game.DIVING,"entered water")
		game.hook=game.water.position(picked)
		game._collect()
		check(game.carry.has(picked),"actual wreck pickup")
		game.lifting=true
		for i in range(1440):
			if game.mode==game.SURFACE_AIM: break
			game._step(1.0/60.0)
		check(game.mode==game.SURFACE_AIM,"reeled physically to boat")
		check(game.ledger.inventory[material]>before,"cargo credited after landing")
		check(game.water.active_count()>=harbor_count-2,"replacement stock retained")
	# Recreate reading saved slot on disk and then enter it through normal director.
	var stored:=Ledger.new()
	stored.setup(game.ledger.storage_path)
	check(stored.water_world.get("region")=="wreckwater","disk persisted active region")
	check(not stored.persistence_blocked,"save parsed normally")
	game._enter_saved_run(stored)
	await sleep(.2)
	check(game.current_region_id=="wreckwater" and game.water.layout_seed==water_seed,"reloaded sea location")
	await open_chart()
	check(not map_button_for("wreckwater").visible,"current wreck pin hidden")
	await photo("r34-chart-wreck.png")
	await sail("harbor")
	check(game.water.layout_seed==harbor_seed,"original harbor seed restored")
	check(game.water.sites[0].anchor.distance_to(harbor_first)<0.01,"original harbor find position preserved")
	check(game._bed(520)==harbor_floor,"harbor floor restored")
	check(game.renderer.distant_shelf.visible and game.renderer.surface_view.shore_sprite.visible,"harbor art restored")
	check(game._region_snapshots.has("wreckwater"),"wreck stock persisted when returning")
	check(game.ledger.coins==17,"no invented coins on travel")
	await photo("r34-return-harbor.png")
	# Real saves are never used, and a fresh ledger has no travel state.
	var blank:=Ledger.new()
	blank.setup("")
	game._enter_saved_run(blank)
	check(game.current_region_id=="harbor" and game._region_snapshots.is_empty(),"fresh slot clears location metadata")
	check(not game.map_button.visible,"fresh slot chart gated")
	print("R34 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)

