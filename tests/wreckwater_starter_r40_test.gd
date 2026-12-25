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
		push_error("R40 CHECK FAILED: "+name)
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
	for i in range(160):
		if not game.region_ready_pending:break
		await sleep(.025)
	game._refresh_map_button()
	check(game.map_button.visible,"map visible at dock")
	await click(game.map_button)
	await sleep(0.63)
	check(game.map_ui.visible,"map actually opened")
func sail(destination: String) -> void:
	var button:=map_button_for(destination)
	check(is_instance_valid(button) and button.visible and not button.disabled,"destination enabled "+destination)
	await click(button)
	await sleep(1.0)
	for i in range(30):
		if not game.voyage_in_progress:break
		await sleep(.12)
	check(game.current_region_id==destination,"arrived "+destination)
	check(not game.map_ui.visible and not game.voyage_in_progress,"transition ended "+destination)
func _run() -> void:
	folder=OS.get_environment("R40_STARTER_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()



func run_checks() -> void:
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.AVAILABLE
	fresh.coins=100
	fresh.water_world=game.water.snapshot()
	check(fresh.commit(),"isolated basic gear slot")
	check(game.boat_price()==100 and fresh.buy_boat(game.boat_price(),fresh.water_world),"actual atomic boat purchase costs exactly 100")
	check(fresh.coins==0 and fresh.boat_offer==Ledger.BoatOffer.OWNED,"purchase leaves zero coins and grants boat")
	game._enter_saved_run(fresh)
	await sleep(.2)
	check(game.ledger.upgrade_level("line")==0 and game.ledger.upgrade_level("time")==0,"basic gear, no debug upgrades")
	await open_chart()
	await sail("wreckwater")
	var top_count:=0
	for i in range(game.water.sites.size()):
		if game.water.available(i) and game.water.kind(i)<6:
			top_count+=1
			check(game.water.sites[i].anchor.y<game.SURFACE+game.collision_region.starter_depth_limit+1.0,"old Brasswater-category piece near top")
	check(top_count==3,"three starter scrap pieces at zero wallet")
	var earned_items:=0
	var attempts:=0
	var replaced:=false
	while attempts<10 and game.ledger.coins<game.rules.price("line",0):
		attempts+=1
		var pick:=-1
		var preferred:=INF
		var cast_x:=0.0
		for i in range(game.water.sites.size()):
			if not game.water.available(i) or game.water.kind(i)>=6:continue
			var p:Vector2=game.water.position(i)
			var x:float=game.normalize_cast_x(p.x)
			var score:float=absf(p.x-x)+absf(p.y-game.SURFACE-game.tuning.descend_entry_depth)*.7
			if score<preferred:preferred=score;pick=i;cast_x=x
		if pick<0:
			await sleep(.8)
			continue
		var original:Vector2=game.water.sites[pick].anchor
		var before:int=game.ledger.total_quantity()
		game._begin_cast(cast_x)
		for i in range(160):
			if game.mode==game.DIVING:break
			game._step(1.0/60.0)
		for i in range(380):
			if game.mode!=game.DIVING or game.dive_left<2.0 or game.carry.size()>0:break
			var p:Vector2=game.water.position(pick)
			game.pressed[KEY_A]=game.hook.x>p.x+3.0
			game.pressed[KEY_D]=game.hook.x<p.x-3.0
			game.lifting=game.hook.y>p.y+7.0
			game._step(1.0/60.0)
		game._clear_steering()
		if game.mode==game.DIVING:game.lifting=true
		for i in range(500):
			if game.mode==game.SURFACE_AIM:break
			game._step(1.0/60.0)
		var earned:int=game.ledger.total_quantity()-before
		if earned>0:
			earned_items+=earned
			replaced=replaced or (game.water.kind(pick)<6 and game.water.sites[pick].anchor.distance_to(original)>10.0)
			var basics:Array[int]=[0,1,2,3,4,5]
			var value:int=game.ledger.category_sale_value(game.sale_prices(),basics)
			if value>0:game.ledger.sell_category(game.sale_prices(),basics)
		await sleep(.75)
	check(earned_items>0,"actual basic-gear casting/reel banked at least one shallow scrap")
	check(replaced,"immediate replacement stays old category and new location")
	check(game.ledger.coins>=game.rules.price("line",0),"earned first useful line upgrade price from zero coins")
	for i in range(6,16):
		check(game.ledger.inventory[i]==0,"starter route does not grant deep cargo")
	var coins_after:int=game.ledger.coins
	await open_chart()
	await sail("harbor")
	check(game.ledger.coins==coins_after,"free return to harbor, no dead end")
	print("R40 STARTER: ",earned_items," real finds in ",attempts," casts, earned ",coins_after," coins; ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
