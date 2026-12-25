extends SceneTree
const State=preload("res://scripts/dive_state.gd")
const Ledger=preload("res://scripts/catch_ledger.gd")
const Tutorial=preload("res://scripts/tutorial_progress.gd")
var g
var passed:=0
var failed:=0
func _initialize():
	call_deferred("run")
func check(cond:bool,label:String):
	if cond:passed+=1
	else:
		failed+=1
		push_error("R44 CAMERA FAIL "+label)
func frame_at(camera:Vector2):
	g.camera_offset=camera
	g.phase+=1.0/30.0
	g._draw_frame()
func cells(runs:Array[Vector3i],clip:Rect2i)->Dictionary:
	var out:Dictionary={}
	for span in runs:
		if span.x<clip.position.y or span.x>=clip.end.y:continue
		for x in range(maxi(span.y,clip.position.x),mini(span.z+1,clip.end.x)):
			out[Vector2i(x,span.x)]=true
	return out
func run():
	var folder=OS.get_environment("R44_PERF_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	g=load("res://scenes/main.tscn").instantiate()
	g.save_path=""
	g.slot_directory_override=folder.path_join("slots")
	root.add_child(g)
	await process_frame
	var l:Ledger=g.slots.new_slot(0)
	l.tutorial_progress=Tutorial.completed()
	l.treasure_recovered=true
	l.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	l.boat_offer=Ledger.BoatOffer.OWNED
	l.commit()
	g._enter_saved_run(l)
	for i in range(120):
		if not g.region_ready_pending:break
		await create_timer(.025).timeout
	g.set_process(false)
	var r=g.renderer
	frame_at(Vector2.ZERO)
	check(r.schools.visible and r.perf_harbor_fish>0,"harbor local fish rendered")
	var harbor_before:Dictionary=r._school_state.duplicate(true)
	for i in range(18):frame_at(Vector2(220,224))
	var frozen:=0
	for key in harbor_before:
		if harbor_before[key]==r._school_state[key]:frozen+=1
	check(frozen>0,"far harbor schools frozen")
	g.map_ui.show()
	await g._travel_to_region("wreckwater")
	g.set_process(false)
	check(g.is_ocean_region(),"real second map entered")
	if not g.is_ocean_region():quit(1);return
	check(not r.schools.visible,"duplicate coastal school hidden in ocean")
	var life=r.ocean_life
	var total:int=life.fish_states.size()+life.jelly_states.size()
	var ocean_stock:int=g.water.sites.size()
	check(ocean_stock>=50,"expanded ocean stock present")
	var stock_before:Dictionary=g.water.snapshot()
	var cams:=[Vector2(352,0),Vector2(352,900),Vector2(352,1600),Vector2(352,2900),Vector2(352,3900)]
	var maximum:=0
	for camera:Vector2 in cams:
		frame_at(camera)
		var old_fish:Array=life.fish_states.duplicate(true)
		var old_jellies:Array=life.jelly_states.duplicate(true)
		var active:Array=life._active_ids.duplicate()
		maximum=maxi(maximum,active.size())
		for j in range(24):
			frame_at(camera)
			if DisplayServer.get_name()!="headless":await process_frame
		var unchanged:=true
		for i in range(old_fish.size()):
			if not active.has(i) and old_fish[i]!=life.fish_states[i]:unchanged=false
		for i in range(old_jellies.size()):
			if not active.has(-i-1) and old_jellies[i]!=life.jelly_states[i]:unchanged=false
		check(unchanged,"far fish and jelly state frozen "+str(camera))
		var visible_ok:=true
		var view:=Rect2(camera,Vector2(State.VIEW))
		for i in range(life.fish_states.size()):
			if view.has_point(life.fish_states[i].p) and not life._active_ids.has(i):visible_ok=false
		for i in range(life.jelly_states.size()):
			if view.has_point(life.jelly_states[i].p) and not life._active_ids.has(-i-1):visible_ok=false
		check(visible_ok,"every on-screen animal active "+str(camera))
		var stock_visible:=true
		for i in range(r.berth_sprites.size()):
			if not r.berth_sprites[i].visible:continue
			if i>=g.water.sites.size() or not view.grow(r.ACTIVE_MARGIN+.1).has_point(g.water.position(i)):stock_visible=false
		check(stock_visible,"only local stock sprites presented "+str(camera))
	check(maximum<total and life._active_ids.is_empty(),"bottom camera has zero swimmer work, total preserved")
	check(not r.surface_view.visible and not r.wave_strip.visible,"bottom sky/boat wave presentation hidden")
	var old:Array=life.fish_states.duplicate(true)
	frame_at(Vector2(352,0))
	var step_ok:=true
	for i in range(old.size()):
		if Vector2(old[i].p).distance_to(life.fish_states[i].p)>1.6:step_ok=false
	check(step_ok,"re-entry resumes local motion without teleport/catch-up")
	check(g.water.snapshot()==stock_before,"camera rendering never changes world stock")
	check(r.berth_sprites.size()>=g.water.sites.size(),"stock visual pool fits actual catalog")
	var max_bob:=0.0
	for j in range(25):
		g.water.tick(.2,1.0)
		for i in range(g.water.sites.size()):
			if g.water.available(i):max_bob=maxf(max_bob,g.water.position(i).distance_to(g.water.sites[i].anchor))
	check(max_bob<=48.0,"loose-anchor broadphase conservatively bounds exact visible position")
	var rng:=RandomNumberGenerator.new()
	rng.seed=443018
	for i in range(100):
		var a:=Vector2(rng.randi_range(-300,1600),rng.randi_range(-100,4450))
		var b:=Vector2(rng.randi_range(-300,1600),rng.randi_range(-100,4450))
		var clip:=Rect2i(Vector2i(rng.randi_range(0,680),rng.randi_range(0,3600)),State.VIEW)
		var pts:=PackedVector2Array([a,b])
		var width:=rng.randi_range(1,4)
		check(cells(g.rig._raster_runs(pts,width),clip)==cells(g.rig._raster_runs_clipped(pts,width,clip),clip),"exact clipped Bresenham visible cells "+str(i))
	g.camera_offset=g.surface_camera_offset()
	g.map_ui.show()
	await g._travel_to_region("harbor")
	g.set_process(false)
	check(not g.is_ocean_region() and r.schools.visible,"return to Brasswater restores its local schools")
	frame_at(Vector2.ZERO)
	var excess_hidden:=true
	for i in range(g.water.sites.size(),r.berth_sprites.size()):
		if r.berth_sprites[i].visible:excess_hidden=false
	check(excess_hidden,"surplus stock visuals hidden when returning")
	print("R44 CAMERA ",passed,"/",passed+failed," max_active=",maximum," total=",total," max_loose_bob=",max_bob," ocean_stock=",ocean_stock," pool=",r.berth_sprites.size())
	quit(0 if failed==0 else 1)
