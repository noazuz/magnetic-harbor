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
	folder=OS.get_environment("R40_TEST_FOLDER")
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
func absolute_max_depth() -> float:
	# Conservative physical upper bound across EVERY screen-valid cast,
	# not merely one's currently chosen approach. Add pickup clearance.
	var pivot:Vector2=game.pulley_anchor
	var off:float=game.surface_camera_offset().x
	var cable:float=game.rules.effective("line",game.rules.cap("line"))
	var far:float=maxf(pivot.distance_to(Vector2(off+game.CAST_RIGHT_MARGIN,game.SURFACE)),pivot.distance_to(Vector2(off+game.VIEW.x-game.CAST_RIGHT_MARGIN,game.SURFACE)))
	return pivot.y+far+cable+game.tuning.pickup_radius+17.0
func check_deep(stock,lbl:String) -> void:
	var valid:=true
	var unreachable:=true
	var min_y:=INF
	var max_y:=0.0
	var min_x:=INF
	var max_x:=-INF
	var min_distance:=INF
	var deep_count:=0
	var positions:Array[Vector2]=[]
	var limit:=absolute_max_depth()
	for i in range(stock.sites.size()):
		var site=stock.sites[i]
		if site.stage==stock.Stage.EMPTY or not Catalog.is_cargo(stock.kind(i)):continue
		var p:Vector2=site.anchor
		deep_count+=1
		valid=valid and p.distance_to(game.constrain_salvage(p,16.0))<.1 and p.y<game._cargo_ceiling(p.x)
		unreachable=unreachable and p.y>limit
		min_y=minf(min_y,p.y);max_y=maxf(max_y,p.y);min_x=minf(min_x,p.x);max_x=maxf(max_x,p.x)
		for old in positions:min_distance=minf(min_distance,p.distance_to(old))
		positions.append(p)
	check(deep_count==12,lbl+" exactly 12 new cargo")
	check(valid,lbl+" legal cliff clearance and true floor")
	check(unreachable,lbl+" all cargo beyond maximum current physical payout and pickup")
	check(min_distance>20.0,lbl+" objects separated")
	check(max_y-min_y>230.0 and max_x-min_x>100.0,lbl+" independently scattered x/y")
	print("R40 ",lbl," depth min=",min_y," max=",max_y," max-current+clearance=",limit," spread=",max_x-min_x,"x",max_y-min_y," minsep=",min_distance)

func run_checks() -> void:
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS:fresh.upgrades[id]=game.rules.cap(id)
	fresh.coins=17
	fresh.inventory[0]=3
	fresh.inventory[6]=2
	fresh.inventory[13]=1
	fresh.water_world=game.water.snapshot()
	check(fresh.commit(),"isolated fixture with banked cargo")
	game._enter_saved_run(fresh)
	await sleep(.2)
	var harbor_seed:int=game.water.layout_seed
	var harbor_first:Vector2=game.water.sites[0].anchor
	await open_chart()
	await sail("wreckwater")
	check(stock_counts(game.water)==Vector2i(3,12),"moderate three starter + twelve locked cargo")
	check(game.water.snapshot().get("cargo_stock_version")==2,"deep migration metadata persisted")
	check_deep(game.water,"fresh stock")
	check(game.ledger.inventory[6]==2 and game.ledger.inventory[13]==1,"existing banked cargo retained")
	for i in range(game.water.sites.size()):
		if game.water.available(i) and not Catalog.is_cargo(game.water.kind(i)):
			check(game.water.sites[i].anchor.y<game.SURFACE+game.collision_region.starter_depth_limit+1.0,"old starter accessible near surface")
	await photo("r40-surface-scrap.png")
	# Real isolated R39 saved stock: prior reachable cargo repositions once,
	# preserving every original type, active state, count, counters, identity.
	var old_dir:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Magnetic Harbor/Harbor-Cargo-r39/tests-native/slots")
	var old_stock:Dictionary={}
	for filename in DirAccess.get_files_at(old_dir):
		if not filename.ends_with(".json"):continue
		var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(old_dir.path_join(filename)))
		if doc is Dictionary and doc.get("water_world") is Dictionary:
			var ws:Dictionary=doc.water_world
			if ws.get("region")=="wreckwater":old_stock=ws
			elif ws.get("other_regions") is Dictionary and ws.other_regions.get("wreckwater") is Dictionary:old_stock=ws.other_regions.wreckwater
	check(not old_stock.is_empty() and int(old_stock.get("cargo_stock_version",0))==1,"real isolated R39 stock fixture")
	if not old_stock.is_empty():
		var migrated=game.WaterStock.new()
		migrated.bind(game,old_stock)
		check(stock_counts(migrated)==Vector2i(3,12),"migration retains exact stock amounts")
		check(migrated.layout_seed==int(old_stock.layout_seed) and migrated.serial==int(old_stock.serial),"migration retains seed and serial")
		var unchanged:=true
		var moved:=true
		var top_same:=true
		for i in range(migrated.sites.size()):
			var row:Dictionary=old_stock.sites[i]
			var site=migrated.sites[i]
			unchanged=unchanged and site.material_kind==int(row.kind) and site.stage==int(row.stage) and site.losses_replaced==int(row.losses_replaced) and is_equal_approx(site.age,float(row.age)) and is_equal_approx(site.duration,float(row.duration))
			if site.stage!=migrated.Stage.EMPTY:
				if Catalog.is_cargo(site.material_kind):moved=moved and site.anchor.distance_to(Vector2(row.x,row.y))>200.0
				else:top_same=top_same and site.anchor.distance_to(Vector2(row.x,row.y))<.01
		check(unchanged,"migration keeps every old kind/stage/timer/identity counter")
		check(moved and top_same,"only old uncollected tier2 relocated; starter positions unchanged")
		check_deep(migrated,"migrated R39")
		var again=game.WaterStock.new()
		again.bind(game,migrated.snapshot())
		var exact:=true
		for i in range(again.sites.size()):exact=exact and again.sites[i].anchor.distance_to(migrated.sites[i].anchor)<.01
		check(exact,"version 2 reload does not relocate again")
	# Independent fresh random layout and future-tier replacement semantics.
	var independent=game.WaterStock.new()
	independent.bind(game,{})
	check(independent.layout_seed!=game.water.layout_seed,"independent layout seed")
	check_deep(independent,"second random layout")
	var replaced:=false
	for i in range(independent.sites.size()):
		if independent.available(i) and Catalog.is_cargo(independent.kind(i)):
			var old_pos:Vector2=independent.sites[i].anchor
			if independent.take(i) and independent.land(i):
				replaced=Catalog.is_cargo(independent.kind(i)) and independent.sites[i].anchor.distance_to(old_pos)>10.0 and stock_counts(independent)==Vector2i(3,12)
			break
	check(replaced,"future catch replacement immediately new random deep cargo, same amount")
	check_deep(independent,"replacement")
	# Real currently fully-upgraded dive: nothing in the locked tier can
	# be caught; upper art/kelp/fish and physical tether stay visible.
	game._begin_cast(game.max_cast_x()-8.0)
	for i in range(160):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	for i in range(1700):
		if game.mode!=game.DIVING or game.dive_left<2.0:break
		game.pressed[KEY_A]=game.hook.x>game.pulley_anchor.x+25.0
		game.pressed[KEY_D]=game.hook.x<game.pulley_anchor.x-25.0
		game._step(1.0/60.0)
	check(game.mode==game.DIVING and game.hook.y>300.0,"actual fully upgraded maximum dive")
	check(game.hook.y<absolute_max_depth() and game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+1.0,"physical cable obeyed")
	for i in game.carry:
		check(not Catalog.is_cargo(game.water.kind(i)),"no locked cargo caught in current tier")
	game._draw_frame()
	await photo("r40-maximum-dive.png")
	# Diagnostic camera only: examine inaccessible authored canyon and loot
	# placement. Magnet stays at legitimate max reach, never teleported.
	game.set_process(false)
	var saved_cam:Vector2=game.camera_offset
	game.camera_offset=game._follow(Vector2(704,1390))
	game._draw_frame()
	await photo("r40-locked-zone-inspection.png")
	game.camera_offset=saved_cam
	game.set_process(true)
	game._clear_steering()
	if game.mode==game.DIVING:game._snap()
	for i in range(230):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,"return to surface")
	var stock_seed:int=game.water.layout_seed
	await open_chart()
	await sail("harbor")
	check(stock_counts(game.water).y==0 and game.water.layout_seed==harbor_seed and game.water.sites[0].anchor.distance_to(harbor_first)<.1,"Harbor original stock unchanged")
	check(game.ledger.inventory[6]==2 and game.ledger.inventory[13]==1,"banked cargo unchanged after travel")
	await open_chart()
	await sail("wreckwater")
	check(game.water.layout_seed==stock_seed and stock_counts(game.water)==Vector2i(3,12),"new deep stock retained through return")
	check_deep(game.water,"reloaded region")
	print("R40 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
