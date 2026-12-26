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
		push_error("R57 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R57_TEST_FOLDER")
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
		await photo("r57-cave-catch-%d.png"%cycle)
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
	await photo("r57-tunnel-"+label+".png")
	game.set_process(true)
	game.lifting=true
	for i in range(3400):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,label+" reel through gallery ceiling back to boat")



func alcove_probe(target:Vector2, approach:float, label:String) -> void:
	game._begin_cast(game.normalize_cast_x(704.0))
	for i in range(180):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	var reached:=false
	var legal:=true
	for i in range(5200):
		if game.mode!=game.DIVING:break
		var x:float=704.0 if game.hook.y<approach else target.x
		game.pressed[KEY_A]=game.hook.x>x+3.0
		game.pressed[KEY_D]=game.hook.x<x-3.0
		game.lifting=game.hook.y>target.y+16.0
		if game.hook.y<approach-50.0:Input.action_press("sink_fast")
		else:Input.action_release("sink_fast")
		game._step(1.0/60.0)
		if i%20==0:
			var span:Vector2=game.ocean_water_span(game.hook.y,game.tuning.puck_radius)
			legal=legal and game.hook.x>=span.x-.3 and game.hook.x<=span.y+.3
		if absf(game.hook.x-target.x)<22.0 and absf(game.hook.y-target.y)<55.0:
			reached=true
			break
	Input.action_release("sink_fast")
	game._clear_steering()
	print("R57 GALLERY ",label," hook=",game.hook," target=",target)
	check(reached and legal,label+" actual lateral traverse through real alcove")
	game.set_process(false)
	game._draw_frame()
	audit_tether(label)
	await photo("r57-alcove-"+label+".png")
	game.set_process(true)
	game.lifting=true
	for i in range(3400):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,label+" actual reel back to boat")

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
	var renderer=game.renderer
	var harbor=renderer.brasswater_location
	var ocean=renderer.wreckwater_location
	var harbor_surface=harbor.surface_view
	var ocean_surface=ocean.surface_view
	var harbor_clock:float=harbor.clock_phase()
	check(harbor.scene_file_path=="res://scenes/locations/brasswater.tscn" and ocean.scene_file_path=="res://scenes/locations/wreckwater.tscn","two independent authored PackedScene instances")
	check(harbor_surface!=ocean_surface and harbor.wave_strip!=ocean.wave_strip,"own independent surface and wave nodes")
	check(renderer.active_location==harbor and harbor.visible and not ocean.visible and ocean.process_mode==Node.PROCESS_MODE_DISABLED,"inactive ocean disabled and hidden")
	check(renderer.surface_view==harbor_surface and harbor.is_ancestor_of(renderer.water_sprite),"active real Brasswater nodes")
	check(harbor.is_ancestor_of(renderer.schools) and harbor.is_ancestor_of(renderer.distant_shelf) and ocean.is_ancestor_of(renderer.ocean_life) and ocean.is_ancestor_of(renderer.ocean_environment),"each region owns only its own geography/fauna")
	check(renderer.is_ancestor_of(game.rig) and not harbor.is_ancestor_of(game.rig) and not ocean.is_ancestor_of(game.rig),"one shared player rig, not duplicate")
	game._draw_frame()
	await photo("r57-harbor-surface.png")
	await open_chart()
	await sail("wreckwater")
	check(renderer.active_location==ocean and ocean.visible and not harbor.visible and harbor.process_mode==Node.PROCESS_MODE_DISABLED,"only Wreckwater active after real map voyage")
	check(renderer.surface_view==ocean_surface and ocean.is_ancestor_of(renderer.water_sprite) and renderer.wave_strip==ocean.wave_strip,"play uses exact editable Wreckwater scene nodes")
	check(absf(ocean.clock_phase()-harbor_clock)<.03,"celestial clock transfers, no reset")
	var frozen:float=harbor.clock_phase()
	await sleep(.12)
	check(is_equal_approx(harbor.clock_phase(),frozen),"inactive harbor clock does not process")
	check(game.water.active_count()==59,"all-water stock remains 59")
	var starters:=0
	for i in range(game.water.sites.size()):
		if game.water._is_starter(i) and game.water.available(i) and not Catalog.is_cargo(game.water.kind(i)):starters+=1
	check(starters==3,"three starter scraps survive")
	var profile=game.collision_region
	var path:="C:/Users/user/Documents/Magnetic Harbor/Harbor-Map-r46/map-layout.json"
	var manifest:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(manifest is Dictionary and manifest.source_size==[1024.0,1536.0],"actual approved 1024x1536 source")
	check(profile.decor_footprints.size()==99,"exact approved source prop exclusions")
	check(profile.left_cliff.size()==manifest.left.size() and profile.right_cliff.size()==manifest.right.size(),"authoritative near-rock collision knots")
	var contours:=true
	for i in range(profile.left_cliff.size()):
		contours=contours and profile.left_cliff[i]==Vector2(manifest.left[i][0],manifest.left[i][1])
	for i in range(profile.right_cliff.size()):
		contours=contours and profile.right_cliff[i]==Vector2(manifest.right[i][0],manifest.right[i][1])
	check(contours,"every visual contour matches exact measured source profile")
	var passage:=true
	for y in range(180,4100,6):
		var span:Vector2=profile.water_span(float(y),20.0)
		passage=passage and span.x<704.0 and span.y>704.0
	check(passage,"full deep central route remains open")
	check(profile.floor_height(704)>4120 and profile.floor_height(704)<4140,"approved deep ship seated on true actual floor")
	var crabs:=true
	for p in profile.crab_sites:
		for x in range(roundi(p.x)-16,roundi(p.x)+17):
			crabs=crabs and (float(x)<=profile.cliff_at(p.y,true)+.6 or float(x)>=profile.cliff_at(p.y,false)-.6 or p.y>=float(profile.floor_height(x))-.6)
	check(crabs and profile.crab_sites.size()==3 and profile.kelp_sites.is_empty(),"only three supported live crab sites, no old kelp stamps")
	var env=game.renderer.ocean_environment
	check(env.texture!=null and env.texture.get_width()==1408 and env.texture.get_height()==4450,"approved actual texture in gameplay")
	check(env.get_node("Landmarks").get_child_count()==0 and not env.get_node("RockDetails").visible,"all previous 20 and generic overlay removed")
	var preview_resource:PackedScene=load("res://scenes/editor/wreckwater_preview.tscn")
	var preview:=preview_resource.instantiate()
	var editor_sites:Node=preview.find_child("Landmarks",true,false)
	check(is_instance_valid(editor_sites) and editor_sites.get_child_count()==0,"same new map scene in editable preview")
	preview.free()
	check(game.renderer.ocean_life.fish_states.size()==36 and game.renderer.ocean_life.jelly_states.size()==15,"all existing live swimmer states retained")
	audit_visible(game.water,"fresh")
	var old_dir:="C:/Users/user/Documents/Magnetic Harbor/Harbor-RedrawnMap-r54/native-final/slots"
	var old_stock:Dictionary={}
	for filename in DirAccess.get_files_at(old_dir):
		if not filename.ends_with(".json"):continue
		var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(old_dir.path_join(filename)))
		if doc is Dictionary and doc.get("water_world") is Dictionary:
			var ws:Dictionary=doc.water_world
			if ws.get("region")=="wreckwater":old_stock=ws
			elif ws.get("other_regions") is Dictionary and ws.other_regions.get("wreckwater") is Dictionary:old_stock=ws.other_regions.wreckwater
	check(not old_stock.is_empty() and int(old_stock.get("cargo_stock_version",0))==13,"actual R54 isolated snapshot")
	if not old_stock.is_empty():
		var migrated=game.WaterStock.new()
		migrated.bind(game,old_stock)
		var same:=true
		var valid_kept:=true
		var moved:=0
		for i in range(old_stock.sites.size()):
			var row:Dictionary=old_stock.sites[i]
			var site=migrated.sites[i]
			if int(row.stage)==migrated.Stage.EMPTY:continue
			same=same and site.material_kind==int(row.kind) and site.stage==int(row.stage) and site.losses_replaced==int(row.losses_replaced)
			var prior:=Vector2(row.x,row.y)
			if site.anchor.distance_to(prior)>.1:
				moved+=1
				if migrated._ocean_spawn_clear(i,prior) and not migrated._ocean_loot_overlap(i,prior):valid_kept=false
		check(same and migrated.active_count()==59,"R54 active materials/stages/counters retained")
		check(valid_kept,"valid non-overlapping old positions retained")
		print("R57 MIGRATION moved ",moved," of ",migrated.active_count())
		audit_visible(migrated,"migrated")
	# Force an old v13 loose item's anchor into a *expanded* rooted growth footprint, in
	# legal water. Migration must relocate it without changing material/stage.
	if not old_stock.is_empty():
		var forced:Dictionary=old_stock.duplicate(true)
		var index:=-1
		for i in range(3,forced.sites.size()):
			if int(forced.sites[i].stage)==game.water.Stage.LOOSE:
				index=i
				break
		check(index>=0,"forced migration fixture has loose item")
		if index>=0:
			var row:Dictionary=forced.sites[index]
			var half:Vector2=profile.loot_half_size(int(row.kind))
			var spawn_half:Vector2=half+Vector2(8.0+game.tuning.arrival_drift,4.0+game.tuning.arrival_drift*.67)
			var old_bounds:Array[Rect2]=[]
			for k in range(36):
				var raw:Vector4=profile.decor_footprints[k]
				old_bounds.append(Rect2(raw.x,raw.y,raw.z,raw.w))
			var q:=Vector2.INF
			for k in range(36,profile.decor_footprints.size()):
				var raw:Vector4=profile.decor_footprints[k]
				for y in range(floori(raw.y-spawn_half.y),ceili(raw.y+raw.w+spawn_half.y)+1):
					for x in range(floori(raw.x-spawn_half.x),ceili(raw.x+raw.z+spawn_half.x)+1):
						var candidate:=Vector2(x,y)
						if profile.decor_clear(candidate,spawn_half):continue
						var rect:=Rect2(candidate-spawn_half,spawn_half*2.0)
						var previously_clear:=true
						for old in old_bounds:
							if rect.intersects(old):previously_clear=false;break
						if not previously_clear:continue
						if candidate.distance_to(game.constrain_salvage(candidate,maxf(spawn_half.x,spawn_half.y)))>.01:continue
						if candidate.distance_to(game.water._bounded(candidate))>.01 or candidate.y>game._cargo_ceiling(candidate.x)-2.0-spawn_half.y:continue
						q=candidate
						break
					if q!=Vector2.INF:break
				if q!=Vector2.INF:break
			check(q!=Vector2.INF,"new rooted moss/grass clearance inside valid previously clear water")
			if q==Vector2.INF:
				q=Vector2(505,1005)
			print("R57 forced valid-water growth overlap ",q)
			row.x=q.x
			row.y=q.y
			row.from_x=q.x
			row.from_y=q.y
			var forced_migrate=game.WaterStock.new()
			forced_migrate.bind(game,forced)
			var replacement=forced_migrate.sites[index]
			check(replacement.anchor.distance_to(q)>1 and replacement.material_kind==int(row.kind) and replacement.stage==int(row.stage) and forced_migrate.active_count()==59,"v14 relocates only invalid old prop overlap without loss")
	check(game.ledger.inventory[6]==2 and game.ledger.inventory[13]==1,"earned cargo retained")
	game._draw_frame()
	await photo("r57-surface.png")
	# Ordinary actual cast before using runtime debug range.
	game._begin_cast(game.normalize_cast_x(704.0))
	for i in range(180):
		if game.mode==game.DIVING:break
		game._step(1.0/60.0)
	for i in range(900):
		if game.mode!=game.DIVING or game.dive_left<3:break
		game._step(1.0/60.0)
	check(game.mode==game.DIVING and game.hook.y>250.0,"ordinary initial dive")
	game._draw_frame()
	await photo("r57-ordinary-dive.png")
	# Inspection-only camera views from actual game, not static image preview.
	game.set_process(false)
	var cam:Vector2=game.camera_offset
	for item in [[Vector2(295,981),"upper-wreck"],[Vector2(230,1190),"left-gallery-new"],[Vector2(190,2200),"left-rock-native"],[Vector2(1260,2075),"right-slope-native"],[Vector2(1260,2810),"right-deep-native"],[Vector2(190,3070),"left-deep-native"],[Vector2(170,3880),"new-pilings"],[Vector2(1260,3860),"new-foundation"],[Vector2(1120,1130),"right-remains-upper"],[Vector2(1150,1490),"right-remains-lower"],[Vector2(190,1620),"left-timber-pottery"],[Vector2(704,3915),"deep-wreck"]]:
		game.camera_offset=game._follow(item[0])
		game._draw_frame()
		await photo("r57-"+String(item[1])+".png")
	# Inspect the actual far layers at the same fixed camera. Only the shader
	# time changes between motion captures; foreground actors are untouched.
	var far_env=game.renderer.ocean_environment
	var mat: ShaderMaterial=far_env.material
	check(mat.get_shader_parameter("far_mask")!=null and mat.get_shader_parameter("far_landscape")!=null and mat.get_shader_parameter("far_life")!=null,"all three authored far textures bound")
	for item in [[Vector2(1070,360),"far-upper"],[Vector2(900,1040),"far-mid"],[Vector2(1100,1810),"far-ruins"],[Vector2(705,3000),"far-deep"]]:
		game.camera_offset=game._follow(item[0])
		game._draw_frame()
		await photo("r57-"+String(item[1])+".png")
	game.camera_offset=game._follow(Vector2(700,1780))
	game._draw_frame()
	var t0:float=game.phase
	far_env.present(t0,Vector2(game.camera_offset),Vector2(game.VIEW))
	await photo("r57-far-motion-t0.png")
	far_env.present(t0+12.0,Vector2(game.camera_offset),Vector2(game.VIEW))
	await photo("r57-far-motion-t12.png")
	far_env.present(t0,Vector2(game.camera_offset),Vector2(game.VIEW))
	game.camera_offset=cam
	game.set_process(true)
	game._clear_steering()
	if game.mode==game.DIVING:game._snap()
	for i in range(240):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,"ordinary dive ended")
	game.debug_unlimited_line=true
	game.debug_unlimited_time=true
	await alcove_probe(Vector2(230,1120),1072.0,"left-upper")
	await alcove_probe(Vector2(1260,1320),1195.0,"right")
	await alcove_probe(Vector2(245,2050),1730.0,"left-lower")
	await actual_cargo_cycle(1)
	# Actual physical floor route, no hook teleport.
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
	check(game.hook.y>4050.0 and game.hook.y>=game.floor_for_magnet(game.hook.x)-.6,"actual approved map floor")
	print("R57 FLOOR ",game.hook," vs ",game.floor_for_magnet(game.hook.x))
	game.set_process(false)
	game._draw_frame()
	audit_tether("true floor")
	await photo("r57-floor.png")
	game.set_process(true)
	game.lifting=true
	for i in range(4000):
		if game.mode==game.SURFACE_AIM:break
		game._step(1.0/60.0)
	check(game.mode==game.SURFACE_AIM,"actual reel back from deepest ship")
	game.debug_unlimited_line=false
	game.debug_unlimited_time=false
	var saved:=Ledger.new()
	saved.setup(game.ledger.storage_path)
	check(not saved.persistence_blocked and saved.inventory==game.ledger.inventory,"real banked cargo persisted")
	game._enter_saved_run(saved)
	await sleep(.25)
	check(game.current_region_id=="wreckwater" and game.water.active_count()==59,"new stock reload intact")
	await open_chart()
	await sail("harbor")
	check(stock_counts(game.water).y==0 and game.ledger.inventory==saved.inventory,"Harbor unchanged and banked cargo retained")
	check(game.renderer.active_location==harbor and game.renderer.surface_view==harbor_surface and not ocean.visible and ocean.process_mode==Node.PROCESS_MODE_DISABLED,"return reuses original scene and disables ocean")
	check(absf(harbor.clock_phase()-ocean.clock_phase())<.03,"day-night remains continuous on return")
	game._draw_frame()
	await photo("r57-harbor-return.png")
	print("R57 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
