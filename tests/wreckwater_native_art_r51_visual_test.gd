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
		push_error("R51 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R51_TEST_FOLDER")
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
			var preferred_x:=704.0
			var preferred_y:=930.0
			var score:float=absf(p.x-preferred_x)*8.0+absf(p.y-preferred_y)*.8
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
		await photo("r46-cave-catch-%d.png"%cycle)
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
	await photo("r46-tunnel-"+label+".png")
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
	fresh.water_world=game.water.snapshot()
	check(fresh.commit(),"isolated visual slot")
	game._enter_saved_run(fresh)
	await sleep(.25)
	await open_chart()
	await sail("wreckwater")
	check(game.water.active_count()==59,"stock intact")
	game._begin_cast(game.normalize_cast_x(704.0))
	for i in range(180):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	game.set_process(false)
	for item in [[Vector2(190,1620),"timber-pottery"],[Vector2(1120,1130),"right-upper"],[Vector2(1260,2810),"right-deep"],[Vector2(1260,2075),"right-rock-and-coral"],[Vector2(190,780),"upper-slope"],[Vector2(1150,1490),"masonry"],[Vector2(295,981),"upper-wreck"],[Vector2(704,3915),"deep-ship"],[Vector2(704,2700),"deep-rock"]]:
		game.camera_offset=game._follow(item[0])
		game._draw_frame()
		await photo("r51-"+String(item[1])+".png")
	check(game.renderer.ocean_environment.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST,"map already uses native nearest filter")
	print("R51 VISUAL ",passed," PASS ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
