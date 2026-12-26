extends SceneTree
## Focused QA of the native parallax shelf, not the player's saved game.
const State = preload("res://scripts/dive_state.gd")
const Crabs = preload("res://scripts/ambient_crabs.gd")
var g
var checks := 0
var failures := 0
var output_dir := ""
var native_capture := false
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
func expected_floor(x: int) -> float:
	var local_x := clampi(x, 0, State.MAP.x-1)
	return g._bed(local_x)-77+roundf(15.0*sin(local_x*.014+9.0)+5.0*sin(local_x*.054+9.0))
func _crab_contract(shelf, actor_config: Crabs, index: int) -> void:
	var center := actor_config.patrol_center_x(index)
	var native_actor: Sprite2D = shelf.crab_nodes[index]
	var origin := Vector2i(native_actor.position.round())
	var native_size := Vector2i(native_actor.texture.get_size())
	var patch := Image.create_empty(native_size.x,native_size.y,false,Image.FORMAT_RGBA8)
	var all_terrain := true
	var not_empty := true
	var fits_patch := true
	var planted := 0
	var min_x := INF
	var max_x := -INF
	var stationary_steps := 0
	var longest_idle := 0
	var idle_anchor := INF
	var sample_count := 0
	var widest := 0
	for tick in range(221):
		patch.fill(Color.TRANSPARENT)
		actor_config.paint_one(patch,index,float(tick)*.5,shelf.floor_at,origin)
		var used := patch.get_used_rect()
		if not used.has_area():
			not_empty = false
			continue
		fits_patch = fits_patch and used.position.x>0 and used.position.y>0 and used.end.x<patch.get_width() and used.end.y<patch.get_height()
		widest = maxi(widest, used.size.x)
		var middle := float(origin.x+used.position.x)+used.size.x*.5
		min_x = minf(min_x,middle)
		max_x = maxf(max_x,middle)
		if not is_finite(idle_anchor) or absf(middle-idle_anchor)>2.1:
			idle_anchor=middle
			stationary_steps=1
		else:
			stationary_steps+=1
		longest_idle=maxi(longest_idle,stationary_steps)
		var gap:=INF
		for y in range(used.position.y,used.end.y):
			for x in range(used.position.x,used.end.x):
				if patch.get_pixel(x,y).a<=0.0:
					continue
				var sample_x:=origin.x+x
				var sample_y:=origin.y+y
				var floor_here:float=shelf.floor_at(sample_x)
				all_terrain=all_terrain and sample_y<floor_here
				gap=minf(gap,floor_here-sample_y)
		if gap<=1.1:planted+=1
		sample_count+=1
	print("CRAB ",index," native patch=",native_size," origin=",origin," center=",center," x-extents=",min_x,"..",max_x," max width=",widest," longest idle seconds=",longest_idle*.5," planted=",planted,"/",sample_count)
	check(not_empty,"Crab %d retains visible body in each sample"%index)
	check(all_terrain,"Crab %d never paints into sediment"%index)
	check(fits_patch,"Crab %d patch never clips visible body"%index)
	check(planted>=int(sample_count*.8),"Crab %d maintains contact on real shelf"%index)
	check(max_x-min_x<=25.0,"Crab %d travels only local habitat"%index)
	check(longest_idle>=12,"Crab %d idles for >=6 seconds"%index)
func _click_native(logical: Vector2) -> void:
	var point := root.get_final_transform()*logical
	var motion := InputEventMouseMotion.new()
	motion.position=point
	root.push_input(motion,false)
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position=point
		e.global_position=point
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		root.push_input(e,false)
func _space(down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode=KEY_SPACE
	e.physical_keycode=KEY_SPACE
	e.pressed=down
	root.push_input(e,false)
func _real_catch() -> void:
	g.camera_offset=Vector2.ZERO
	g.renderer.place_camera()
	g.hud.refresh()
	_click_native(g._screen_point(Vector2(235.0,g.SURFACE+85.0)))
	check(g.mode==g.CASTING,"Native projected cast entered")
	for step in range(650):
		g._step(1.0/60.0)
		if 9 in g.carry:
			break
	check(g.mode==g.DIVING and 9 in g.carry,"Actual starter wire caught without seeded stock")
	await _capture("backwater-real-wire-catch")
	_space(true)
	for step in range(650):
		g._step(1.0/60.0)
		if g.mode==g.SURFACE_AIM:
			break
	_space(false)
	check(g.mode==g.SURFACE_AIM and g.ledger.inventory[g.tuning.spawn_kinds[9]]>=1,"Actual catch banked goods, not scenery")
func _capture(label:String) -> void:
	if not native_capture:
		return
	g.renderer.render_frame()
	g.rig.present(g)
	g.hud.refresh()
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im.get_size()!=root.size:
		var padded:=Image.create_empty(root.size.x,root.size.y,false,im.get_format())
		padded.fill(Color.BLACK)
		padded.blit_rect(im,Rect2i(Vector2i.ZERO,im.get_size()),Vector2i(root.get_final_transform().origin.round()))
		im=padded
	check(im.save_png(output_dir.path_join(label+".png"))==OK,"Saved actual framebuffer "+label)
func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	native_capture=DisplayServer.get_name()!="headless" and not args.is_empty()
	if not args.is_empty():output_dir=args[0]
	g=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	g.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	g.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	g.save_path=""
	g.slot_directory_override=args[1] if args.size()>1 else "user://__shelf_test_"+str(Time.get_ticks_usec())
	root.add_child(g)
	g.set_process(false)
	await process_frame
	await process_frame
	var r=g.renderer
	var shelf=r.distant_shelf
	check(is_equal_approx(g.tuning.sink_speed,26.0*1.12),"Configured sink speed increased exactly 12% (29.12)")
	var initial_coins:int=g.ledger.coins
	var initial_inventory=g.ledger.inventory.duplicate()
	var initial_cargo=g.carry.duplicate()
	var initial_stock=g.water.snapshot()
	var roof_ok:=true
	for x in range(State.MAP.x):
		roof_ok=roof_ok and is_equal_approx(shelf.floor_at(x),expected_floor(x))
	check(roof_ok,"960 physical metadata/paint contact columns agree")
	check(is_equal_approx(shelf.floor_at(312),331.0) and is_equal_approx(shelf.floor_at(494),384.0),"Reference contact coordinates exact")
	check(is_equal_approx(shelf.floor_at(312.5),lerpf(expected_floor(312),expected_floor(313),.5)),"Fractional shelf interpolates line")
	var plate:=shelf.ridge.texture.get_image() as Image
	check(plate!=null and plate.get_size()==State.MAP,"Shelf plate has exact world extent")
	if plate!=null:
		if plate.is_compressed():plate.decompress()
		var coverage:=true
		for x in range(0,State.MAP.x,9):
			var y:=roundi(shelf.floor_at(x))
			coverage=coverage and plate.get_pixel(x,y).a>0.05
		check(coverage,"Continuous rendered shelf surface")
	check(shelf.hull.get_parent()==shelf.plane and shelf.crab_nodes.size()==2,"One authored boat plus two crab nodes")
	var hull:Sprite2D=shelf.hull
	var hull_center:=hull.position.x+floorf(hull.texture.get_width()*.5)
	var hull_bottom:=hull.position.y+hull.texture.get_height()-1.0
	check(is_equal_approx(hull_bottom,roundf(shelf.floor_at(hull_center))),"Boat bottom sits exactly on distant floor")
	check(hull_bottom<g._bed(hull_center)-30,"Boat is above real foreground ground, not floating in gameplay space")
	check(shelf.near_ground.get_index()>shelf.plane.get_index() and shelf.near_ground.mesh!=null,"Static near-ground occluder later than scenic plane")
	check(shelf.get_index()<r.berths.get_index() and shelf.get_index()<r.effects.get_index(),"Shelf actors render behind gameplay and effects")
	var verts:PackedVector3Array=shelf.near_ground.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var valid_mesh:=verts.size()>0
	for i in range(0,verts.size(),2):
		var xx:=verts[i].x
		valid_mesh=valid_mesh and is_equal_approx(verts[i].y, float(g._bed(minf(xx, State.MAP.x-1)))-shelf.FRONT_ROCK_CLEARANCE)
	check(valid_mesh,"Occlusion mesh follows true sediment roof including rock clearance")
	var a0:Vector2=hull.position
	var cmax:=Vector2(State.MAP-State.VIEW)
	var configured=shelf.get("частка_руху_камери")
	check(configured is Vector2,"Editable parallax ratio exists")
	var stable_textures:=[]
	for crab in shelf.crab_nodes:
		stable_textures.append(crab.texture.get_instance_id())
	var camera_test_time:=200.0
	for cam in [Vector2.ZERO,Vector2(cmax.x,0),Vector2(0,cmax.y),cmax]:
		g.camera_offset=cam
		r.place_camera()
		var shift:Vector2=shelf.plane.position
		if configured is Vector2:
			check(shift.is_equal_approx(cam*(Vector2.ONE-configured.clamp(Vector2.ZERO,Vector2.ONE))),"Parallax follows exact authored ratio "+str(cam))
		check(r.position.is_equal_approx(-cam*State.WORLD_SCALE),"World camera retains full transform "+str(cam))
		shelf.animate(camera_test_time)
		camera_test_time+=1.0
		for i in range(shelf.crab_nodes.size()):
			check(shelf.crab_nodes[i].texture.get_instance_id()==stable_textures[i],"Local crab %d texture cache reused across camera frames"%i)
		check(shift.x>=-0.001 and shift.x<=cam.x+0.001 and shift.y>=-0.001 and shift.y<=cam.y+0.001,"Parallax stays within configured camera bounds "+str(cam))
		check(hull.position.is_equal_approx(a0),"Hull stable on local plate "+str(cam))
		check(shelf.near_ground.position.is_zero_approx(),"Foreground occluder does not inherit parallax")
	var actor_config:Crabs=shelf.get("мешканці_мілини")
	if actor_config==null:
		for property in shelf.get_property_list():
			var value=shelf.get(property.name)
			if value is Crabs:
				actor_config=value
				break
	check(actor_config!=null,"Native crab resource available")
	if actor_config!=null:
		check(absf(actor_config.patrol_center_x(0)-actor_config.patrol_center_x(1))>=64.0,"Two separate local habitats do not overlap or duplicate")
		for index in range(2):
			_crab_contract(shelf,actor_config,index)
		# Move one habitat across a differently sloped edited route, verify the
		# native patch changes once, then restore the original resource.
		for prop in actor_config.get_property_list():
			var original_routes=actor_config.get(prop.name)
			if original_routes is PackedVector2Array and original_routes.size()>=2:
				var edited:PackedVector2Array=original_routes.duplicate()
				edited[0]=Vector2(300,322)
				actor_config.set(prop.name,edited)
				var old_id:int=shelf.crab_nodes[0].texture.get_instance_id()
				shelf.animate(300.0)
				var new_id:int=shelf.crab_nodes[0].texture.get_instance_id()
				check(new_id!=old_id,"Edited local route rebuilds patch once")
				shelf.animate(301.0)
				check(shelf.crab_nodes[0].texture.get_instance_id()==new_id,"Edited route still reuses texture every frame")
				_crab_contract(shelf,actor_config,0)
				actor_config.set(prop.name,original_routes)
				shelf.animate(302.0)
				break
	var near_coral:=Image.create_empty(State.MAP.x,State.MAP.y,false,Image.FORMAT_RGBA8)
	r._draw_depth_garden(near_coral)
	var foreground_columns:=0
	for x in range(State.MAP.x):
		for y in range(maxi(0,g._bed(x)-40),mini(State.MAP.y,g._bed(x)+3)):
			if near_coral.get_pixel(x,y).a>0.0:
				foreground_columns+=1
				break
	print("Sparse foreground coral columns=",foreground_columns)
	check(foreground_columns<=36,"Foreground coral sparse")
	check(g.ledger.coins==initial_coins and g.ledger.inventory==initial_inventory and g.carry==initial_cargo and g.water.snapshot()==initial_stock,"Scenery camera, paint and crabs cannot alter bank, catch or world stock")
	if native_capture:
		g.camera_offset=Vector2.ZERO
		g.phase=0.1
		await _capture("backwater-dock")
		g.camera_offset=Vector2(minf(cmax.x,170.0),minf(cmax.y,210.0))
		g.phase=31.0
		await _capture("backwater-shelf-and-boat")
		var cycle=r.surface_view.get_node_or_null("DayNightCycle")
		if cycle!=null:
			cycle.phase=.75
			cycle._present()
			await _capture("backwater-shelf-moonlight")
			cycle.phase=.18
			cycle._present()
		await _real_catch()
		g.camera_offset=Vector2.ZERO
		g.phase=0.2
		g.ledger.coins=12
		g.wallet_from=12
		g.wallet_to=12
		for item in range(g.ledger.inventory.size()):
			g.ledger.inventory[item]=item+1
		g.inventory_ui.refresh()
		g.inventory_ui.set_open(true,false)
		await create_timer(.4).timeout
		await _capture("backwater-stock-icons-04")
		g.inventory_ui.set_open(false,false)
	print("DISTANT_SHELF_QA ",checks-failures,"/",checks," checks passed")
	quit(0 if failures==0 else 1)
