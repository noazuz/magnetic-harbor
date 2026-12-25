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
		push_error("R39 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R39_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()


const Catalog=preload("res://scripts/salvage_catalog.gd")
func stock_counts(stock) -> Vector2i:
	var counts:=Vector2i.ZERO
	for i in range(stock.sites.size()):
		if stock.sites[i].stage==stock.Stage.EMPTY:continue
		if Catalog.is_cargo(stock.kind(i)):counts.y+=1
		else:counts.x+=1
	return counts

func run_checks() -> void:
	check(Catalog.COUNT==16 and Ledger.ITEM_IDS.size()==16,"append-only 16-item catalog")
	check(game.tuning.valid() and game.tuning.item_prices.size()==16,"global editable price table valid")
	check(stock_counts(game.water).y==0,"fresh harbor spawns no new cargo")
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS:fresh.upgrades[id]=game.rules.cap(id)
	fresh.coins=17
	fresh.inventory[0]=3
	fresh.inventory[1]=2
	fresh.water_world=game.water.snapshot()
	check(fresh.commit(),"isolated new version 9 slot")
	# Explicit version-8 disk fixture has the six old string IDs only and
	# unlocked map / boat metadata. Loading must not write or discard them.
	var legacy_data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(fresh.storage_path))
	legacy_data.version=8
	for i in range(6,16):legacy_data.inventory.erase(Ledger.ITEM_IDS[i])
	var legacy_path:=folder.path_join("legacy-v8.json")
	var handle:=FileAccess.open(legacy_path,FileAccess.WRITE)
	handle.store_string(JSON.stringify(legacy_data))
	handle.close()
	var before_text:=FileAccess.get_file_as_string(legacy_path)
	var legacy:=Ledger.new()
	legacy.setup(legacy_path)
	check(not legacy.persistence_blocked and legacy.inventory.size()==16,"v8 six-row save migrated read-only")
	check(legacy.inventory[0]==3 and legacy.inventory[1]==2 and legacy.coins==17,"legacy scrap/coins preserved")
	check(legacy.inventory.slice(6)==[0,0,0,0,0,0,0,0,0,0],"new empty inventory rows initialized")
	check(legacy.boat_offer==Ledger.BoatOffer.OWNED and legacy.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED,"legacy boat and map preserved")
	check(FileAccess.get_file_as_string(legacy_path)==before_text,"setup does not rewrite legacy files")
	check(legacy.commit(),"v8 slot atomically upgrades to v9")
	var saved9:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(legacy_path))
	check(int(saved9.version)==9 and saved9.inventory.size()==16,"v9 persisted all stable string IDs")
	game._enter_saved_run(fresh)
	await sleep(.2)
	var harbor_seed:int=game.water.layout_seed
	var harbor_first:Vector2=game.water.sites[0].anchor
	await open_chart()
	await sail("wreckwater")
	check(game.tuning.valid(),"ocean Inspector tuning valid")
	check(stock_counts(game.water)==Vector2i(3,12),"initial moderate stock exactly three starter + twelve lost cargo")
	check(game.water.snapshot().get("cargo_stock_version")==1,"new cargo stock metadata persisted")
	var cargo_ids:Dictionary={}
	var deep_total:=0.0
	var shallow_total:=0.0
	var navigable:=true
	var native_art:=true
	var min_deep:=INF
	var max_deep:=0.0
	var pick:=-1
	var pick_cast:=0.0
	var pick_score:=INF
	for i in range(game.water.sites.size()):
		if not game.water.available(i):continue
		var p:Vector2=game.water.sites[i].anchor
		var kind:int=game.water.kind(i)
		navigable=navigable and p.distance_to(game.constrain_salvage(p,14.0))<.1 and p.y<game._cargo_ceiling(p.x)
		if Catalog.is_cargo(kind):
			deep_total+=p.y
			min_deep=minf(min_deep,p.y)
			max_deep=maxf(max_deep,p.y)
			cargo_ids[kind]=true
			var sprite:Sprite2D=game.renderer.berth_sprites[i]
			native_art=native_art and sprite.texture.resource_path.ends_with("lost_cargo.png") and is_equal_approx(sprite.region_rect.position.x,float((kind-6)*32))
			# Select a reachable collectible and shortest viable cast approach.
			for cast_x:float in [game.min_cast_x()+4.0,game.max_cast_x()-4.0,clampf(p.x,game.min_cast_x()+4.0,game.max_cast_x()-4.0)]:
				if cast_x>=game.vessel_left_edge-6.0 and cast_x<=game.vessel_right_edge+6.0:continue
				var pay:float=game.pulley_anchor.distance_to(Vector2(cast_x,game.SURFACE))+game.cable_limit
				if p.distance_to(game.pulley_anchor)>pay-10.0:continue
				var score:float=p.y+absf(p.x-cast_x)*.15
				if score<pick_score:
					pick_score=score
					pick=i
					pick_cast=cast_x
		else:shallow_total+=p.y
	check(navigable,"all spawned finds in actual navigable cliff water")
	check(native_art,"new loose sprites use independent correct atlas columns")
	check(game.renderer.carried_finds.size()==64,"16 materials by four carried depth bands")
	check(cargo_ids.size()>=4,"weighted random stock includes varied cargo types")
	check(deep_total/12.0>shallow_total/3.0+150.0,"new cargo weighted much deeper than starter scrap")
	check(min_deep>game.SURFACE+200 and max_deep<game._bed(700)-2300,"deep cargo in reachable abyss upper band, never fake seabed")
	print("R39 DEPTH: top mean=",shallow_total/3.0," cargo min=",min_deep," max=",max_deep," mean=",deep_total/12.0," kinds=",cargo_ids.size())
	await photo("r39-top-scrap.png")
	# Sample the real pre-R39 isolated region snapshot, never a real user save.
	var old_dir:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Magnetic Harbor/Harbor-Detail-r38/tests-native/slots")
	var old_stock:Dictionary={}
	for filename in DirAccess.get_files_at(old_dir):
		if not filename.ends_with(".json"):continue
		var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(old_dir.path_join(filename)))
		if doc is Dictionary and doc.get("water_world") is Dictionary:
			var w:Dictionary=doc.water_world
			if w.get("region")=="wreckwater":old_stock=w
			elif w.get("other_regions") is Dictionary and w.other_regions.get("wreckwater") is Dictionary:old_stock=w.other_regions.wreckwater
	check(not old_stock.is_empty(),"actual isolated R38 water snapshot available")
	if not old_stock.is_empty():
		var migrated=game.WaterStock.new()
		migrated.bind(game,old_stock)
		check(stock_counts(migrated)==Vector2i(3,12),"old wreck water migrates to new composition")
		check(migrated.layout_seed==int(old_stock.layout_seed) and migrated.serial==int(old_stock.serial),"old stock seed and serial preserved")
		var same:=true
		for i in range(migrated.sites.size()):
			same=same and migrated.sites[i].losses_replaced==int(old_stock.sites[i].losses_replaced)
		check(same,"all old site replacement identities retained")
	# Catch and reel real cargo by input integration, not teleporting magnet.
	check(pick>=0,"actual reachable cargo candidate")
	if pick>=0:
		var kind:int=game.water.kind(pick)
		var quantity:int=game.ledger.inventory[kind]
		var old_pos:Vector2=game.water.sites[pick].anchor
		game._begin_cast(pick_cast)
		for i in range(160):
			if game.mode==game.DIVING:break
			game._step(1.0/60.0)
		check(game.mode==game.DIVING,"actual cast entered dive")
		for i in range(1600):
			if game.mode!=game.DIVING or game.dive_left<4.0 or game.carry.has(pick):break
			var target:Vector2=game.water.position(pick)
			game.pressed[KEY_A]=game.hook.x>target.x+3.0
			game.pressed[KEY_D]=game.hook.x<target.x-3.0
			game._step(1.0/60.0)
		check(game.carry.has(pick),"reachable new deep cargo caught by real movement")
		game._clear_steering()
		game._draw_frame()
		await photo("r39-deep-cargo.png")
		game.lifting=true
		for i in range(1600):
			if game.mode==game.SURFACE_AIM:break
			game._step(1.0/60.0)
		check(game.mode==game.SURFACE_AIM and game.ledger.inventory[kind]>quantity,"new cargo physically reeled and banked")
		check(Catalog.is_cargo(game.water.kind(pick)),"immediate replacement stays cargo category")
		check(game.water.sites[pick].anchor.distance_to(old_pos)>10.0,"replacement appears in another random location")
		check(stock_counts(game.water)==Vector2i(3,12),"replacement keeps moderate composition")
	var stored:=Ledger.new()
	stored.setup(game.ledger.storage_path)
	check(stored.total_quantity()==game.ledger.total_quantity() and stored.boat_offer==Ledger.BoatOffer.OWNED,"banked new inventory persists on disk")
	game._enter_saved_run(stored)
	await sleep(.2)
	check(game.current_region_id=="wreckwater" and stock_counts(game.water)==Vector2i(3,12),"saved new ocean stock reloads")
	await open_chart()
	await sail("harbor")
	check(stock_counts(game.water).y==0 and game.water.layout_seed==harbor_seed and game.water.sites[0].anchor.distance_to(harbor_first)<.1,"original harbor stock unchanged")
	var cargo_subset:Array[int]=[]
	for i in range(6,16):cargo_subset.append(i)
	var old_qty:int=game.ledger.inventory[0]
	var coins_before:int=game.ledger.coins
	var quote:int=game.ledger.category_sale_value(game.sale_prices(),cargo_subset)
	check(quote>0,"new deep cargo has real upgrade-adjusted sale quote")
	check(game.ledger.sell_category(game.sale_prices(),cargo_subset)==quote,"cargo sold through atomic category transaction")
	check(game.ledger.coins==coins_before+quote and game.ledger.inventory[0]==old_qty,"cargo sale preserves old scrap")
	var duplicate_ids:Array[int]=[6,6]
	check(game.ledger.category_sale_value(game.sale_prices(),duplicate_ids)==0,"duplicate ID category rejected")
	print("R39 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
