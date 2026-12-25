extends SceneTree
## Starter solvability after losing everything; cargo continuity across real terrain.
const DT := 1.0/60.0
const Current = preload("res://scripts/water_stock.gd")
var g
var checks:=0
var wrong:=0
func _initialize() -> void: call_deferred("_run")
func eq(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		wrong+=1
		push_error(label)
func _new() -> void:
	if g: root.remove_child(g);g.free()
	g=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	g.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	g.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	g.save_path=""
	root.add_child(g)
	g.set_process(false)
func advance_until(mode:int) -> bool:
	for j in range(1200):
		if g.mode==mode:return true
		g._step(DT)
	return false
func _run() -> void:
	_new()
	await process_frame
	for j in range(5000):g._step(DT) # Fill every berth; an extra secret spawn cannot rescue the player.
	eq(g.water.sites.all(func(s):return s.stage==Current.Stage.LOOSE), "All water berths physically occupied")
	# Reserve simultaneous losses in a fully occupied bay. The other sites are not available for a substitute.
	var ids: Array[int] = [9,0]
	var kind_before: Array[int] = []
	var finished: Array[int] = [0,0]
	var saw_fall: Array[bool] = [false,false]
	var saw_fade: Array[bool] = [false,false]
	var saw_emerge: Array[bool] = [false,false]
	var was_deeper: Array[bool] = [false,false]
	var clean := true
	var serial_before: int = g.water.serial
	var lost_at: Array[Vector2] = []
	for id in ids:
		kind_before.append(g.tuning.spawn_kinds[id])
		var p: Vector2 = g.water.position(id)
		lost_at.append(p)
		eq(g.water.take(id), "Picked up one real identity")
		g.water.release(id,p)
		g.water.release(id,p) # Repeating a snap is harmless; only TOWED is consumed.
	var previous: Array[Vector2] = [g.water.position(9),g.water.position(0)]
	var last_alpha: Array[float] = [1.,1.]
	var previous_stage: Array[int] = [Current.Stage.FALLING, Current.Stage.FALLING]
	var restored_midfade := false
	for j in range(400):
		g.water.tick(DT,1.0)
		if not restored_midfade and g.water.sites[9].stage == Current.Stage.FADING and g.water.visibility(9) < .65:
			var before_restore: Dictionary = g.water.snapshot()
			var fresh = Current.new()
			fresh.bind(g, JSON.parse_string(JSON.stringify(before_restore)))
			eq(absf(fresh.visibility(9)-g.water.visibility(9))<.0001 and fresh.position(9).distance_to(g.water.position(9))<.001 and fresh.sites[9].losses_replaced==0,"Reload mid-fade resumes progress, position and unpaid replacement")
			g.water=fresh
			restored_midfade=true
		for k in range(ids.size()):
			var id := ids[k]
			var stage: int = g.water.sites[id].stage
			var p: Vector2 = g.water.position(id)
			var alpha: float = g.water.visibility(id)
			clean = clean and p.y <= g._cargo_ceiling(p.x) + .01
			if stage in [Current.Stage.FALLING,Current.Stage.FADING,Current.Stage.ARRIVING]:
				clean = clean and not g.water.available(id)
			if stage == Current.Stage.FALLING:
				saw_fall[k]=true
				was_deeper[k]=was_deeper[k] or p.y>lost_at[k].y+5
			if stage == Current.Stage.FADING:
				saw_fade[k]=saw_fade[k] or (alpha>.08 and alpha<.92)
				clean=clean and alpha<=last_alpha[k]+.001
			if stage == Current.Stage.ARRIVING:
				saw_emerge[k]=saw_emerge[k] or (alpha>.08 and alpha<.92)
				if previous_stage[k] == Current.Stage.FADING:
					clean=clean and alpha==0.0 and last_alpha[k]<.01 and p.distance_to(previous[k])>=g.tuning.loss_relocation
					finished[k]+=1
			if previous[k].distance_to(p)>5:
				clean=clean and alpha==0.0 and last_alpha[k]<.01
			last_alpha[k]=alpha;previous[k]=p;previous_stage[k]=stage
	eq(restored_midfade and clean,"Fall, fade and arrival are continuous, with no visibly displaced frame, ghost pickup or buried item")
	eq(saw_fall.all(func(v):return v) and was_deeper.all(func(v):return v) and saw_fade.all(func(v):return v) and saw_emerge.all(func(v):return v),"Every loss visibly falls, partially fades, and smoothly emerges elsewhere")
	eq(finished==[1,1] and g.water.sites[9].losses_replaced==1 and g.water.sites[0].losses_replaced==1 and g.water.serial==serial_before and g.water.progress==0,"Two losses give exactly two same-site replacements, ordinary spawn clock untouched at capacity")
	eq(g.water.sites.size()==g.tuning.spawn_kinds.size() and g.tuning.spawn_kinds[9]==kind_before[0] and g.tuning.spawn_kinds[0]==kind_before[1] and g.ledger.coins==0 and g.ledger.total_quantity()==0,"No synthetic money, dock stock, duplicated slot or changed material")
	for id in ids:
		eq(g.water.available(id),"Starter replacement fully emerged and collectible")
		g._begin_cast(clampf(g.water.position(id).x, g.tuning.cast_min_x, g.max_cast_x()))
		eq(advance_until(g.DIVING),"Starter cast reaches replacement lane")
		for j in range(340):
			if id in g.carry or g.mode!=g.DIVING:break
			g._step(DT)
		eq(id in g.carry,"Baseline six-second build can hook same material "+str(id))
		g.lifting=true
		eq(advance_until(g.SURFACE_AIM) and g.ledger.inventory[g.tuning.spawn_kinds[id]]>0,"Manual lift succeeds before base timeout")
	g.inventory_ui.set_open(true)
	eq(g.sell_item(4) and g.ledger.coins==2,"Recovered wire still requires explicit, legal sale")
	g.inventory_ui.set_open(false)

	# A vacancy is separate from a reserved loss, even when the ordinary timer ticks on the same frame.
	_new()
	var w=g.water
	w.take(9);w.release(9,w.position(0))
	while w.sites[9].stage!=Current.Stage.FADING:w.tick(DT,0.0)
	w.sites[9].age=w.sites[9].duration-DT/3
	w.progress=1.0-DT/(2.0*g.tuning.spawn_interval)
	w.tick(DT,1.0)
	var entering:=0
	for site in w.sites:
		entering+=int(site.stage==Current.Stage.ARRIVING)
	eq(entering==2 and w.serial==1 and w.sites[9].losses_replaced==1,"Simultaneous ordinary deposit and owed loss are independent events")
	var already: Dictionary=w.snapshot()
	var resumed=Current.new();resumed.bind(g,JSON.parse_string(JSON.stringify(already)))
	resumed.tick(g.tuning.emerge_seconds+.1,0.0)
	eq(resumed.available(9) and resumed.serial==1 and resumed.sites[9].losses_replaced==1,"Reload after replacement began never pays twice")
	# Existing v1 saves used SETTLED=5 and IN_CURRENT=6. Preserve both identities and location.
	var old: Dictionary = w.snapshot()
	old.version=1
	old.sites[0].stage=Current.Stage.SETTLED
	old.sites[9].stage=Current.Stage.IN_CURRENT
	for id in ids:
		old.sites[id].erase("losses_replaced")
		old.sites[id].age=0.0
	var migrated=Current.new();migrated.bind(g,old)
	eq(migrated.sites[0].stage==Current.Stage.FADING and migrated.position(0).distance_to(Vector2(old.sites[0].x,old.sites[0].y))<.01 and migrated.sites[9].stage==Current.Stage.FADING and migrated.position(9).distance_to(Vector2(old.sites[9].from_x,old.sites[9].from_y))<.01,"Old resting/upwelling saves migrate in place instead of jumping or banking")
	_new()
	for id in ["line","time","speed"]:g.ledger.upgrades[id]=g.rules.cap(id)
	g._sync_outfit();g._begin_cast(235);advance_until(g.DIVING)
	var peak:=0.0
	var grounded:=false
	var grounded_frames:=0
	var was_attached:=false
	var relative:=Vector2.ZERO
	for j in range(1250):
		g._step(DT)
		if 9 not in g.carry:continue
		var on_puck:Vector2=g.renderer._attachment(9,g.carry.find(9))-g.hook
		if was_attached:peak=maxf(peak,absf(on_puck.x-relative.x))
		relative=on_puck;was_attached=true
		if absf(g.hook.y-g.floor_for_magnet(g.hook.x))<.15:
			grounded=true
			grounded_frames+=1
			# The newer time cap is 15s, not the old 30s. Capture a genuine
			# grounded haul before the timeout can clear its source/slot.
			if grounded_frames>=60:break
		else:
			grounded_frames=0
	eq(grounded and peak<2.0 and g.mode==g.DIVING and 9 in g.carry,"Actual carried wire tucks into a floor pose without a lateral jump")
	var slot:int=g.carry.find(9)
	if slot<0:
		eq(false,"Contour fixture retains the actual carried identity and attachment anchor")
		quit(1)
		return
	var continuous:=true
	# Exercise slope sign changes at fixed clearance. Attachment may bend; its chosen side stays consistent.
	for clearance:float in [0.0,3.0,9.0,19.0,24.0]:
		var prior:=Vector2.ZERO;var initial:=true
		for x in range(180,780):
			g.hook=Vector2(x,g.floor_for_magnet(x)-clearance)
			var item:Vector2=g.renderer._attachment(9,g.carry.find(9))
			if not initial:continuous=continuous and absf((item-g.hook).x-prior.x)<1
			continuous=continuous and item.y<=g._cargo_ceiling(item.x)+.01
			prior=item-g.hook;initial=false
	eq(continuous,"3000 real contour poses: stable sides, no buried cargo")
	# Imported scene-owned Sprite2D atlas and the carried-image atlas share the
	# visible design at all six materials and four depth bands; hidden RGB is
	# ignored because the texture importer repairs RGB behind alpha-zero edges.
	var native_texture:Texture2D=g.renderer.berth_sprites[0].texture
	var native_pixels:Image=native_texture.get_image()
	if native_pixels.is_compressed():native_pixels.decompress()
	native_pixels.convert(Image.FORMAT_RGBA8)
	var authoritative:Image=g.renderer.atlas
	var match_items:=true
	for y in range(128):
		for x in range(192):
			var src:=authoritative.get_pixel(x,y)
			var dst:=native_pixels.get_pixel(x,y)
			if not is_equal_approx(src.a,dst.a) or (src.a>.001 and not src.is_equal_approx(dst)):
				match_items=false
	eq(match_items,"All 24 imported loose and attached cells have the same visible RGBA art")
	var geometry_safe:=true
	for skin:Image in g.renderer.carried_finds:
		var ink:=skin.get_used_rect()
		var center:=Vector2i(skin.get_size()/2)
		geometry_safe=geometry_safe and ink.position.x-center.x>=-g.CARGO_HALF_WIDTH and ink.end.x-1-center.x<=g.CARGO_HALF_WIDTH and ink.end.y-1-center.y<=g.tuning.floor_clearance
	eq(geometry_safe,"All new carried silhouettes fit existing terrain-clearance geometry")
	print("DRIFT_RECOVERY ",checks-wrong,"/",checks," max relative lateral motion/frame ",peak)
	w=null;resumed=null;migrated=null
	root.remove_child(g);g.free();g=null
	await process_frame
	quit(0 if wrong==0 else 1)
