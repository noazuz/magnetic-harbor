extends SceneTree
const State=preload("res://scripts/dive_state.gd")
const Ledger=preload("res://scripts/catch_ledger.gd")
const Tutorial=preload("res://scripts/tutorial_progress.gd")
var g
func _initialize():
	call_deferred("run")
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
		if not g.region_ready_pending: break
		await create_timer(.025).timeout
	g.set_process(false)
	for region in ["harbor","wreckwater"]:
		if region=="wreckwater":
			g.map_ui.show()
			await g._travel_to_region(region)
			if not g.is_ocean_region():
				push_error("NOT OCEAN")
				quit(1)
				return
			g.set_process(false)
		var r=g.renderer
		var points=[Vector2.ZERO,Vector2(200,200)] if region=="harbor" else [g.surface_camera_offset(),Vector2(352,900),Vector2(352,1600),Vector2(352,2900),Vector2(352,3900)]
		for camera in points:
			g.camera_offset=camera
			for i in range(5):
				g.phase+=1.0/30.0
				g._draw_frame()
				await process_frame
			var times: Array[float]=[]
			var render_total:=0.0
			var start:=Time.get_ticks_usec()
			for i in range(36):
				g.phase+=1.0/30.0
				var now:=Time.get_ticks_usec()
				g._draw_frame()
				render_total+=float(Time.get_ticks_usec()-now)
				await process_frame
				var t:=Time.get_ticks_usec()
				times.append(float(t-now)/1000.0)
			times.sort()
			var frames:=36.0/(float(Time.get_ticks_usec()-start)/1000000.0)
			var full_fish:int=r.ocean_life.fish_states.size()+r.ocean_life.jelly_states.size()
			var vis_fish:=0
			var view=Rect2(camera,Vector2(State.VIEW)).grow(32)
			for f in r.ocean_life.fish_states+r.ocean_life.jelly_states:
				if view.has_point(f.p):vis_fish+=1
			var extra:Dictionary=r.ocean_life.get("perf_stats") if r.ocean_life.get("perf_stats") is Dictionary else {}
			print("R44 PERF ",region," ",camera," render_cpu_ms=",render_total/36000.0," frame_p50_ms=",times[18]," throughput=",frames," fish_total=",full_fish," visible=",vis_fish," stats=",extra)
	quit(0)
