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
		push_error("R37 CHECK FAILED: "+name)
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
	folder=OS.get_environment("R37_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()
func cliff_checks() -> void:
	# These contacts exercise the real controller solver, including the
	# radius-aware shape and radial payout at each actual contact.
	game.set_process(false)
	var migrated_snapshot:Dictionary=game.water.snapshot()
	migrated_snapshot.geography_version=2
	migrated_snapshot.sites[0].x=120.0
	migrated_snapshot.sites[0].y=560.0
	migrated_snapshot.sites[0].from_x=120.0
	migrated_snapshot.sites[0].from_y=560.0
	var migrated=game.WaterStock.new()
	migrated.bind(game,migrated_snapshot)
	check(migrated.layout_seed==int(migrated_snapshot.layout_seed),"R35 migration retains identity")
	check(migrated.kind(0)==int(migrated_snapshot.sites[0].kind),"R35 material retained")
	check(migrated.sites[0].anchor.x>400.0,"old embedded salvage moved into open water")
	for side in [-1,1]:
		for y in [345.0,470.0,550.0,642.0]:
			game.mode=game.DIVING
			game.entry=Vector2(game.min_cast_x() if side<0 else game.max_cast_x(),game.SURFACE)
			game.dive_left=game.dive_budget
			game.lifting=false
			var span:Vector2=game.ocean_water_span(y,game.tuning.puck_radius)
			game.hook=Vector2(span.x+1.0 if side<0 else span.y-1.0,y)
			var before:Vector2=game.hook
			game.vel=Vector2(side*88.0,55.0)
			var candidate:Vector2=game.hook+game.vel*.12
			game.hook=game._bound(candidate)
			var usable:Vector2=game.ocean_water_span(game.hook.y,game.tuning.puck_radius)
			check(game.hook.x>=usable.x-.1 and game.hook.x<=usable.y+.1,"cliff contact "+str(side)+" at "+str(y))
			check(game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+.5,"contact respects rope "+str(side)+" "+str(y))
			check(game.hook.distance_to(before)>.12,"contact glides rather than pins "+str(side)+" "+str(y))
			if y==550.0:
				game.camera_offset=game._follow(game.hook)
				game._draw_frame()
				await photo("r37-cliff-left.png" if side<0 else "r37-cliff-right.png")
			game.lifting=true
			var target:Vector2=(game.home_anchor-game.hook).normalized()*120.0
			game.vel=target
			var p:Vector2=game._bound(game.hook+target*.12)
			check(p.distance_to(game.home_anchor)<game.hook.distance_to(game.home_anchor),"reel frees from cliff "+str(side)+" "+str(y))
	for i in range(game.water.sites.size()):
		var site=game.water.sites[i]
		check(site.anchor.distance_to(game.constrain_salvage(site.anchor,12.0))<.1,"spawn navigable "+str(i))
	game._reset_surface_for_travel()
	game.set_process(true)

func ocean_polish_checks() -> void:
	game.set_process(false)
	var life=game.renderer.ocean_life
	if life.fish_states.is_empty():life._seed_swimmers()
	check(life.fish_states.size()==24,"stable 24 fish identities")
	check(life.jelly_states.size()==9,"stable 9 jelly identities")
	var species:Dictionary={}
	for f in life.fish_states:species[int(f.species)]=true
	check(species.size()==3,"three visibly distinct fish species")
	var max_step:=0.0
	var safe:=true
	var consistent:=true
	var turns:=0
	var varying:=false
	var speeds:Dictionary={}
	for k in range(1500):
		var previous:Array=life.fish_states.duplicate(true)
		var old_jellies:Array=life.jelly_states.duplicate(true)
		life.advance_swimmers(.05)
		for i in range(life.fish_states.size()):
			var p:Vector2=life.fish_states[i].p
			var before:Vector2=previous[i].p
			var v:Vector2=life.fish_states[i].v
			var motion:=p-before
			max_step=maxf(max_step,motion.length())
			safe=safe and p.distance_to(game.constrain_salvage(p,15.0))<.1
			if absf(motion.x)>.025:consistent=consistent and signf(motion.x)==signf(v.x)
			if signf(v.x)!=signf(float(previous[i].v.x)):turns+=1
			if k%60==0:speeds[roundi(v.length())]=true
			if int(life.fish_states[i].id)!=i:consistent=false
		for i in range(life.jelly_states.size()):
			var p:Vector2=life.jelly_states[i].p
			var before:Vector2=old_jellies[i].p
			max_step=maxf(max_step,p.distance_to(before))
			safe=safe and p.distance_to(game.constrain_salvage(p,16.0))<.1
			if int(life.jelly_states[i].id)!=i:consistent=false
	check(max_step<4.0,"75 seconds: no fish or jelly position teleport")
	check(consistent,"all identities and forward velocity consistent")
	check(safe,"creatures stay in navigable water")
	check(turns>5,"fish turn naturally over time")
	check(speeds.size()>10,"varied independent swimming speed")
	print("R37 MOTION: max per .05s=",max_step," turns=",turns," varied speeds=",speeds.size())
	var cycle
	for node in game.renderer.surface_view.get_children():
		if node.has_method("_move_celestial"):cycle=node;break
	check(is_instance_valid(cycle),"actual gameplay sky cycle")
	if is_instance_valid(cycle):
		cycle.set_process(false)
		var shore:Sprite2D=game.renderer.surface_view.shore_sprite
		var im:Image=shore.texture.get_image()
		check(shore.get_index()>cycle.get_index(),"shore is drawn after sun/moon/stars")
		check(im.get_pixel(700,92).a>.99 and im.get_pixel(700,92).r<.7,"opaque muted waterline, no pale stripe")
		check(cycle.stars.texture.resource_path.ends_with("gameplay-stars-r37.png"),"gameplay-specific stable soft star atlas")
		check(cycle.stars.material is ShaderMaterial,"subtle independent continuous star twinkle")
		cycle.phase=.48
		cycle._present()
		game._draw_frame()
		await photo("r37-sunset-island.png")
		cycle.phase=.75
		cycle._present()
		game._draw_frame()
		await photo("r37-night.png")
		cycle.phase=.25
		cycle._present()
		game._draw_frame()
		await photo("r37-day-island.png")
		cycle.set_process(true)
	game.set_process(true)
	
func run_checks() -> void:
	check(game.current_region_id=="harbor","new session harbor")
	check(not game.map_button.visible,"new session cannot sail")
	var fresh: Ledger=game.slots.new_slot(0)
	check(fresh!=null,"test slot created")
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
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
	await photo("r37-chart-harbor.png")
	await sail("wreckwater")
	check(game.water.layout_seed!=harbor_seed,"independent region seed")
	check(game._bed(520)!=harbor_floor,"new authored seabed collision")
	check(not game.renderer.distant_shelf.visible,"old harbor shelf hidden")
	check(game.renderer.surface_view.shore_sprite.texture.resource_path.ends_with("wreckwater_horizon.png"),"one distant horizon art instead of harbor")
	check(game.world_extent()==Vector2i(1408,4450),"real larger ocean dimensions")
	check(game.floor_points.size()==1408 and Array(game.floor_points).min()>=3550,"actual deep physical seabed")
	var max_payout: float=maxf(absf(game.max_cast_x()-game.pulley_anchor.x),absf(game.min_cast_x()-game.pulley_anchor.x))+game.cable_limit+40.0
	check(float(Array(game.floor_points).min())-game.pulley_anchor.y>max_payout*3.0,"fully upgraded rope cannot reach actual floor")
	var pivot_x:float=float(game.world_extent().x)*.5-game.collision_region.boat_x_offset()
	var center:float=(game.renderer.surface_view.pier_sprite.transform*Vector2(pivot_x,92.0)).x-game.camera_offset.x
	var expected:float=float(game.VIEW.x)*.5+game.collision_region.sway_offset(game.phase)
	check(absf(center-expected)<=.55,"transformed hull pivot centered with specified wave sway")
	check(game.pulley_anchor.distance_to(game.renderer.surface_view.pier_sprite.transform*Vector2(143,64))<.02,"rendered winch anchor follows actual rotated vessel")
	check(game.min_cast_x()<game.vessel_left_edge and game.max_cast_x()>game.vessel_right_edge,"casts allowed on both sides")
	check(game.renderer.ocean_life.visible and not game.renderer.display.visible,"sparse native ocean atmosphere; no huge CPU buffer")
	check(game.renderer.wave_strip.size.x==1408.0,"waves span entire wide world")
	check(game.water.snapshot().get("geography_version")==3,"new geography format")
	check(not game.renderer.treasure_sprite.visible,"unique chest not repeated")
	check(game.ledger.coins==17 and game.ledger.inventory[0]==2,"inventory and money preserved")
	check(game.ledger.upgrade_level("line")==game.rules.cap("line"),"upgrades preserved")
	check(game.water.active_count()>=game.tuning.starter_quota,"local stock exists")
	check(game._region_snapshots.has("harbor"),"old stock retained")
	var water_seed: int=game.water.layout_seed
	check(game.water.snapshot().get("region")=="wreckwater","active region stored in snapshot")
	await photo("r37-wreckwater.png")
	await ocean_polish_checks()
	await cliff_checks()

	# Cast through actual director and advance to dive, then place the magnet on
	# one reachable existing fixture to test collision pickup and physical reel.
	var picked: int=-1
	for i in range(game.water.sites.size()):
		if game.water.available(i) and game.water.position(i).x<=game.max_cast_x() and absf(game.water.position(i).x-game.home_anchor.x)<230:
			picked=i
			break
	check(picked>=0,"reachable local find")
	if picked>=0:
		var p: Vector2=game.water.position(picked)
		var material: int=game.water.kind(picked)
		var before: int=game.ledger.inventory[material]
		game._begin_cast(clampf(p.x,game.min_cast_x(),game.max_cast_x()))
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
	# Native left and right cast; inspect the physical limit in the expanded sea.
	game._begin_cast(game.min_cast_x()+8.0)
	check(game.mode==game.CASTING and game.entry.x<game.vessel_left_edge,"actual left-side cast")
	for i in range(150):
		if game.mode==game.DIVING: break
		game._step(1.0/60.0)
	if game.mode==game.DIVING: game._snap()
	for i in range(190):
		if game.mode==game.SURFACE_AIM: break
		game._step(1.0/60.0)
	game._begin_cast(game.max_cast_x()-8.0)
	check(game.mode==game.CASTING and game.entry.x>game.vessel_right_edge,"actual right-side cast")
	for i in range(160):
		if game.mode==game.DIVING: break
		game._step(1.0/60.0)
	for i in range(1700):
		if game.mode!=game.DIVING or game.dive_left<2.0: break
		game.pressed[KEY_A]=game.hook.x>game.pulley_anchor.x+25.0
		game.pressed[KEY_D]=game.hook.x<game.pulley_anchor.x-25.0
		game._step(1.0/60.0)
	check(game.mode==game.DIVING and game.hook.y>300.0,"actual upgraded deep descent")
	check(game._bed(game.hook.x)-game.hook.y>2400.0,"abyss stays far below reachable magnet")
	check(game.camera_offset.y>100.0 and game.camera_offset.y+game.VIEW.y<game.world_extent().y,"deep camera inside artwork")
	check(game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+1.0,"real tether still obeyed")
	print("R37 DEPTH: magnet=",game.hook.y," bed=",game._bed(game.hook.x)," rope=",game.paid_line_limit())
	game._draw_frame()
	await photo("r37-maximum-dive.png")
	game._clear_steering()
	if game.mode==game.DIVING: game._snap()
	for i in range(200):
		if game.mode==game.SURFACE_AIM: break
		game._step(1.0/60.0)
	# Read exclusively the previous isolated R34 test's disk fixture.
	var old_dir:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Magnetic Harbor/Harbor-Wreckwater-r34/tests-native2/slots")
	var old_stock: Dictionary={}
	for file_name in DirAccess.get_files_at(old_dir):
		if not file_name.ends_with(".json"): continue
		var value: Variant=JSON.parse_string(FileAccess.get_file_as_string(old_dir.path_join(file_name)))
		if value is Dictionary and value.get("water_world") is Dictionary:
			var ws: Dictionary=value.water_world
			if ws.get("region")=="wreckwater": old_stock=ws
			elif ws.get("other_regions") is Dictionary and ws.other_regions.get("wreckwater") is Dictionary: old_stock=ws.other_regions.wreckwater
	check(not old_stock.is_empty(),"actual R34 isolated saved wreck fixture located")
	if not old_stock.is_empty():
		var migrated=game.WaterStock.new()
		migrated.bind(game,old_stock)
		check(migrated.layout_seed==int(old_stock.layout_seed),"R34 wreck stock layout identity migrated")
		check(migrated.sites.size()==old_stock.sites.size(),"R34 site count unchanged")
		var same:=true
		for i in range(migrated.sites.size()):
			same=same and migrated.kind(i)==int(old_stock.sites[i].kind) and migrated.sites[i].losses_replaced==int(old_stock.sites[i].losses_replaced)
		check(same,"old materials and replacement counts preserved")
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
	await photo("r37-chart-wreck.png")
	await sail("harbor")
	check(game.water.layout_seed==harbor_seed,"original harbor seed restored")
	check(game.water.sites[0].anchor.distance_to(harbor_first)<0.01,"original harbor find position preserved")
	check(game._bed(520)==harbor_floor,"harbor floor restored")
	var max_jump:=0.0
	var forward:=true
	for group in range(3):
		for k in range(720):
			var t:=float(k)*.25
			var curr:Vector2=game.renderer._fish_center(group,0,t)
			var after:Vector2=game.renderer._fish_center(group,0,t+.25)
			max_jump=maxf(max_jump,curr.distance_to(after))
			var pose:Dictionary=game.renderer._fish_pose(group,0,t)
			var v:float=game.renderer._fish_center(group,0,t+.02).x-game.renderer._fish_center(group,0,t-.02).x
			if absf(v)>.01:forward=forward and bool(pose.right)==(v>0.0)
	check(max_jump<12.0,"Harbor transit schools turn continuously without wrapping")
	check(forward,"Harbor atlas orientation follows actual velocity")
	check(game.renderer.distant_shelf.visible and game.renderer.surface_view.shore_sprite.visible and game.world_extent()==game.MAP and game.camera_offset.x<1.0,"harbor art, size and camera restored")
	check(game._region_snapshots.has("wreckwater"),"wreck stock persisted when returning")
	check(game.ledger.coins==17,"no invented coins on travel")
	await photo("r37-return-harbor.png")
	# Real saves are never used, and a fresh ledger has no travel state.
	var blank:=Ledger.new()
	blank.setup("")
	game._enter_saved_run(blank)
	check(game.current_region_id=="harbor" and game._region_snapshots.is_empty(),"fresh slot clears location metadata")
	check(not game.map_button.visible,"fresh slot chart gated")
	print("R37 RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)

