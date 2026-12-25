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
		push_error("R44 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R44_TEST_FOLDER")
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

func audit_visible(stock,label:String) -> void:
	var valid:=true
	var separate:=true
	for iteration in range(10):
		stock.tick(.05,1.0)
		var previous:Array[Rect2]=[]
		for i in range(stock.sites.size()):
			if stock.visibility(i)<=.001:continue
			var p:Vector2=stock.position(i)
			var half:Vector2=game.collision_region.loot_half_size(stock.kind(i))
			var radius:=maxf(half.x,half.y)
			valid=valid and p.distance_to(game.constrain_salvage(p,radius))<.05 and game.collision_region.decor_clear(p,half)
			var rect:=Rect2(p-half,half*2.0)
			for other in previous:
				if rect.intersects(other):separate=false
			previous.append(rect)
	check(valid,label+" actual sprite bounds in water and outside every decor footprint")
	check(separate,label+" no overlapping visible stock across moving frames")

func actual_cargo_cycle(cycle:int) -> void:
	var pick:=-1
	var shallowest:=INF
	for i in range(game.water.sites.size()):
		if game.water.available(i) and Catalog.is_cargo(game.water.kind(i)):
			var p:Vector2=game.water.position(i)
			var preferred_x:=300.0 if cycle==1 else (1140.0 if cycle==2 else 704.0)
			var preferred_y:=1170.0 if cycle==1 else (1630.0 if cycle==2 else 1350.0)
			var score:float=absf(p.x-preferred_x)*3.0+absf(p.y-preferred_y)*.8
			if score<shallowest:shallowest=score;pick=i
	check(pick>=0,"cycle "+str(cycle)+" has actual new cargo")
	if pick<0:return
	var target:Vector2=game.water.position(pick)
	game._begin_cast(game.normalize_cast_x(704.0))
	for i in range(180):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	check(game.mode==game.DIVING,"cycle "+str(cycle)+" actual cast entered dive")
	for i in range(6500):
		if game.mode!=game.DIVING or game.carry.has(pick):break
		target=game.water.position(pick)
		var approach:float=minf(target.y-110.0,1430.0) if target.y>1450.0 and target.x>850.0 else target.y-350.0
		if target.x<470.0 and target.y<1400.0:approach=minf(target.y-130.0,960.0)
		var route_x:float=804.0 if target.x>850.0 and target.y>1450.0 else (590.0 if target.x<470.0 and target.y<1400.0 else 704.0)
		var tx:float=lerpf(route_x,target.x,clampf((game.hook.y-approach)/maxf(60.0,minf(170.0,target.y-approach-20.0)),0.0,1.0))
		game.pressed[KEY_A]=game.hook.x>tx+3.0
		game.pressed[KEY_D]=game.hook.x<tx-3.0
		game.lifting=game.hook.y>target.y+8.0
		if game.lifting or game.hook.y>approach-35.0:Input.action_release("sink_fast")
		else:Input.action_press("sink_fast")
		game._step(1.0/60.0)
	Input.action_release("sink_fast")
	game._clear_steering()
	var captured:Array[int]=[]
	var original:Dictionary={}
	for i in game.carry:
		if Catalog.is_cargo(game.water.kind(i)):
			captured.append(i)
			original[i]={"kind":game.water.kind(i),"pos":game.water.sites[i].anchor,"replacement":game.water.sites[i].losses_replaced,"before":game.ledger.inventory[game.water.kind(i)]}
	print("CYCLE ",cycle," target=",target," hook=",game.hook," captured=",captured)
	check(not captured.is_empty(),"cycle "+str(cycle)+" actual deep cargo collected with runtime debug range")
	if cycle<=2:
		game.set_process(false)
		game._draw_frame()
		audit_tether("cargo catch %d"%cycle)
		await photo("r44-cave-catch-%d.png"%cycle)
		game.set_process(true)
	game.lifting=true
	for i in range(3000):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,"cycle "+str(cycle)+" actual physical reel returned to boat")
	for i in captured:
		var old:Dictionary=original[i]
		check(game.ledger.inventory[int(old.kind)]>int(old.before),"cycle "+str(cycle)+" real banked inventory credit")
		check(game.water.available(i) and game.water.visibility(i)>.99,"cycle "+str(cycle)+" replacement immediately fully visible and collectible at bank")
		check(game.water.sites[i].anchor.distance_to(old.pos)>20.0,"cycle "+str(cycle)+" new randomized location in mixed pool")
		check(game.water.sites[i].losses_replaced==int(old.replacement)+1,"cycle "+str(cycle)+" same stable slot incremented exactly once")
	check(stock_counts(game.water).x+stock_counts(game.water).y==59,"cycle "+str(cycle)+" exact one-for-one stock retained")
	audit_visible(game.water,"cycle "+str(cycle))

## Native visual batches paint world cells relative to the clipped camera.
## Both actual galleries clip or route the cosmetic tether around solids
## while the physical endpoints and current paid radius remain unchanged.
func audit_tether(label:String) -> void:
	var rig=game.rig
	var clip:Rect2i=rig._last_clip
	var legal:=true
	var count:=0
	var batch:PackedVector2Array=rig._wet_batch
	for i in range(0,batch.size(),2):
		var y:=floori(batch[i].y)+clip.position.y
		var x0:=roundi(batch[i].x)+clip.position.x
		var x1:=roundi(batch[i+1].x)+clip.position.x-1
		if y<int(game.SURFACE):continue
		var left:=roundi(game.collision_region.cliff_at(float(y),true))
		var right:=roundi(game.collision_region.cliff_at(float(y),false))
		for x in range(x0,x1+1):
			count+=1
			legal=legal and x>left and x<right and y<game.collision_region.floor_height(float(x))
	check(legal and count>0,label+" visible tether cells avoid solid rock and floor")
	var path:PackedVector2Array=rig.rope_path_for(game)
	check(path.size()>1 and path[-1].distance_to(game.hook+rig.eye_attachment_offset())<.1,label+" original physical rope endpoint unchanged")

func tunnel_probe(side:int,target_x:float,approach:float,low_y:float,high_y:float,label:String) -> void:
	game._begin_cast(game.normalize_cast_x(704.0))
	for i in range(180):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	var reached:=false
	var legal:=true
	for i in range(8500):
		if game.mode!=game.DIVING:break
		var target:float=704.0+float(side)*100.0 if game.hook.y<approach else target_x
		game.pressed[KEY_A]=game.hook.x>target+3.0
		game.pressed[KEY_D]=game.hook.x<target-3.0
		if game.hook.y<approach-80.0:Input.action_press("sink_fast")
		else:Input.action_release("sink_fast")
		game.lifting=false
		game._step(1.0/60.0)
		if i%20==0:
			var span:Vector2=game.ocean_water_span(game.hook.y,game.tuning.puck_radius)
			legal=legal and game.hook.x>=span.x-.3 and game.hook.x<=span.y+.3
		if absf(game.hook.x-target_x)<18.0 and game.hook.y>=low_y and game.hook.y<=high_y:
			reached=true
			break
		if game.hook.y>high_y+100.0:break
	Input.action_release("sink_fast")
	game._clear_steering()
	print("GALLERY ",label," hook=",game.hook," target=",target_x)
	check(reached and legal,label+" actual lateral traversal without passing through rock")
	game.set_process(false)
	game._draw_frame()
	audit_tether(label)
	await photo("r44-tunnel-"+label+".png")
	game.set_process(true)
	game.lifting=true
	for i in range(3400):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,label+" reel through gallery ceiling back to boat")

func run_checks() -> void:
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for id in game.rules.IDS:fresh.upgrades[id]=game.rules.cap(id)
	fresh.coins=17
	fresh.inventory[6]=2
	fresh.inventory[13]=1
	fresh.water_world=game.water.snapshot()
	check(fresh.commit(),"isolated fixture, existing banked cargo")
	game._enter_saved_run(fresh)
	await sleep(.25)
	await open_chart()
	await sail("wreckwater")
	check(stock_counts(game.water).x+stock_counts(game.water).y==59,"initial 59 mixed stock")
	var profile=game.collision_region
	var path:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Magnetic Harbor/Harbor-Scenery-r44/cave-layout-final.json")
	var manifest:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(manifest is Dictionary and profile.decor_footprints.size()>18,"actual art/scenery footprints")
	var support:=true
	var rects:Array[Rect2]=[]
	var overlaps:=false
	if manifest is Dictionary:
		for foot in manifest.supports:
			for y in range(int(foot[3]),int(foot[3])+4):
				var cliff:float=profile.cliff_at(float(y),int(foot[0])==1)
				for x in range(int(foot[1]),int(foot[2])+1):
					support=support and (float(x)<=cliff+.51 if int(foot[0])==1 else float(x)>=cliff-.51)
		for r in manifest.decor:
			var box:=Rect2(r[0],r[1],r[2],r[3])
			for other in rects:
				if box.intersects(other):overlaps=true
			rects.append(box)
	check(support,"solid full plant/crab/kelp bases at every authored foot pixel")
	check(not overlaps,"no reserved scenery overlaps")
	check(not profile.has_method("air_clear"),"dry alcove restrictions removed entirely")
	check(manifest.landmarks.size()==4,"four distinct grounded deeper landmarks")
	var bearings:=true
	for landmark in manifest.landmarks:
		for foot in landmark.bearing:
			var cliff:float=profile.cliff_at(float(foot[2]),int(foot[0])==1)
			bearings=bearings and int(foot[3])>=int(foot[2])-1 and (float(foot[1])<=cliff+.51 if int(foot[0])==1 else float(foot[1])>=cliff-.51)
	check(bearings,"actual full bearing columns on rock")
	var passage:=true
	var min_width:=INF
	var max_width:=0.0
	for y in range(300,4050,5):
		var span:Vector2=profile.water_span(float(y),20.0)
		passage=passage and span.x<704.0 and span.y>704.0
		min_width=minf(min_width,span.y-span.x)
		max_width=maxf(max_width,span.y-span.x)
	check(passage and max_width-min_width>450.0,"large galleries linked by safe central shaft")
	var extensions:=[profile.cliff_at(603.0,true)-profile.cliff_at(728.0,true),
		profile.cliff_at(1020.0,true)-profile.cliff_at(1173.0,true),
		profile.cliff_at(1596.0,false)-profile.cliff_at(1401.0,false),
		profile.cliff_at(2170.0,true)-profile.cliff_at(2285.0,true),
		profile.cliff_at(3052.0,false)-profile.cliff_at(2770.0,false)]
	for lateral in extensions:check(float(lateral)>190.0,"genuine horizontal gallery extension")
	check(game.renderer.ocean_life.fish_states.size()==36 and game.renderer.ocean_life.jelly_states.size()==15,"persistent deep life added")
	check(profile.loot_half_extents.size()==16,"actual sprite half-size registry")
	audit_visible(game.water,"fresh")
	# Sample actual previous R40 isolated snapshot, read only. Migration
	# keeps all active material counts and previously earned inventory.
	var old_dir:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Magnetic Harbor/Harbor-Caves-r43/native-final/slots")
	var old_stock:Dictionary={}
	for filename in DirAccess.get_files_at(old_dir):
		if not filename.ends_with(".json"):continue
		var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(old_dir.path_join(filename)))
		if doc is Dictionary and doc.get("water_world") is Dictionary:
			var ws:Dictionary=doc.water_world
			if ws.get("region")=="wreckwater":old_stock=ws
			elif ws.get("other_regions") is Dictionary and ws.other_regions.get("wreckwater") is Dictionary:old_stock=ws.other_regions.wreckwater
	check(not old_stock.is_empty() and int(old_stock.get("cargo_stock_version",0))==5,"actual isolated previous R43 snapshot")
	if not old_stock.is_empty():
		var migrated=game.WaterStock.new()
		migrated.bind(game,old_stock)
		var same:=true
		for i in range(old_stock.sites.size()):
			var row:Dictionary=old_stock.sites[i]
			var site=migrated.sites[i]
			if int(row.stage)==migrated.Stage.EMPTY:continue
			same=same and site.material_kind==int(row.kind) and site.stage==int(row.stage) and site.losses_replaced==int(row.losses_replaced)
		check(same and stock_counts(migrated).x+stock_counts(migrated).y==59,"legacy active materials retained and new slots filled")
		audit_visible(migrated,"migrated")
	check(game.ledger.inventory[6]==2 and game.ledger.inventory[13]==1,"existing banked cargo retained")
	# Normal max dive visual evidence: debug flags still false.
	game._begin_cast(game.max_cast_x()-8.0)
	for i in range(180):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	for i in range(1700):
		if game.mode!=game.DIVING or game.dive_left<2.0:break
		game.pressed[KEY_A]=game.hook.x>game.pulley_anchor.x+25.0
		game.pressed[KEY_D]=game.hook.x<game.pulley_anchor.x-25.0
		game._step(1.0/60.0)
	check(game.mode==game.DIVING and game.hook.y>300.0,"actual ordinary maximum dive")
	game._draw_frame()
	await photo("r44-maximum-dive.png")
	game.set_process(false)
	var cam:Vector2=game.camera_offset
	game.camera_offset=game._follow(Vector2(1100,1665))
	game._draw_frame()
	await photo("r44-right-gallery-inspection.png")
	game.camera_offset=game._follow(Vector2(270,1260))
	game._draw_frame()
	await photo("r44-upper-gallery-inspection.png")
	game.camera_offset=game._follow(Vector2(300,2380))
	game._draw_frame()
	await photo("r44-mid-depth-ruins-inspection.png")
	game.camera_offset=game._follow(Vector2(1160,3115))
	game._draw_frame()
	await photo("r44-deep-gallery-inspection.png")
	game.camera_offset=cam
	game.set_process(true)
	game._clear_steering()
	if game.mode==game.DIVING:game._snap()
	for i in range(240):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,"ordinary dive ended")
	# Exercise new runtime debug range only in isolated fixture. Actual game
	# stepping, movement, pickup, winch and bank - no magnet teleport.
	game.debug_unlimited_line=true
	game.debug_unlimited_time=true
	if OS.get_environment("R44_FLOOR_ONLY")!="1":
		await tunnel_probe(-1,250.0,970.0,1070.0,1350.0,"left")
		await tunnel_probe(1,1150.0,1435.0,1510.0,1780.0,"right")
	for i in range(1,1 if OS.get_environment("R44_FLOOR_ONLY")=="1" else (3 if OS.get_environment("R44_VISUAL_FINAL")=="1" else 4)):
		await actual_cargo_cycle(i)
	# Real physical descent along the connected central shaft to true bed.
	game._begin_cast(game.normalize_cast_x(704.0))
	for i in range(180):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	Input.action_press("sink_fast")
	for i in range(9000):
		if game.mode!=game.DIVING:break
		game.pressed[KEY_A]=game.hook.x>707.0
		game.pressed[KEY_D]=game.hook.x<701.0
		game._step(1.0/60.0)
		if game.hook.y>=game.floor_for_magnet(game.hook.x)-.5:break
	Input.action_release("sink_fast")
	game._clear_steering()
	check(game.hook.y>4050.0 and game.hook.y>=game.floor_for_magnet(game.hook.x)-.6,"physical dive to exact true cave floor")
	print("CAVE FLOOR ",game.hook," VS ",game.floor_for_magnet(game.hook.x))
	game.set_process(false)
	game._draw_frame()
	audit_tether("true floor")
	await photo("r44-cave-floor.png")
	game.set_process(true)
	game.lifting=true
	for i in range(3400):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,"physical reel from deepest cavern to boat")
	game.debug_unlimited_line=false
	game.debug_unlimited_time=false
	var saved:=Ledger.new()
	saved.setup(game.ledger.storage_path)
	check(not saved.persistence_blocked and saved.inventory==game.ledger.inventory,"real banked cargo persisted")
	game._enter_saved_run(saved)
	await sleep(.25)
	check(game.current_region_id=="wreckwater" and stock_counts(game.water).x+stock_counts(game.water).y==59,"stock reload intact after repeated bank")
	check(not game.debug_unlimited_line and not game.debug_unlimited_time,"debug flags not persisted")
	await open_chart()
	await sail("harbor")
	check(stock_counts(game.water).y==0 and game.ledger.inventory==saved.inventory,"Harbor unchanged and cargo retained")
	print("R44 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
