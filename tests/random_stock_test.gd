extends SceneTree
## Exercise the published random layout and economy, not the historical fixture.
const DT := 1.0/60.0
const Stock := preload("res://scripts/water_stock.gd")
var game
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func wait_mode(target: int, limit := 800) -> bool:
	for step in range(limit):
		if game.mode == target:
			return true
		game._step(DT)
	return false

func catch_one() -> bool:
	var best := -1
	var depth: float = INF
	for i in game.tuning.shallow_drift_sites:
		if game.water.available(i) and game.water.position(i).y < depth:
			best = i
			depth = game.water.position(i).y
	if best < 0:
		return false
	var x: float = clampf(game.water.position(best).x, game.tuning.cast_min_x, game.max_cast_x())
	game._begin_cast(x)
	if not wait_mode(game.DIVING):
		return false
	for j in range(350):
		if not game.carry.is_empty() or game.mode != game.DIVING:
			break
		game._step(DT)
	if game.carry.is_empty():
		return false
	game.lifting = true
	return wait_mode(game.SURFACE_AIM) and game.ledger.total_quantity()>0

func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	check(game.tuning.valid() and game.tuning.random_spawn_positions, "Live project has random stock enabled")
	check(game.water.sites.size()==22 and game.tuning.initial_debris_sites.size()==13 and game.water.active_limit()==19, "22 stable IDs with 13 initial and 19 active maximum")
	game._draw_frame()
	check(game.renderer.berths.get_child_count()==22 and game.renderer.berth_sprites.size()==22,"All 22 stock IDs have real authored visual nodes")
	var visible_count := 0
	for i in range(game.water.sites.size()):
		var sprite: Sprite2D = game.renderer.berth_sprites[i]
		check(sprite.visible == game.water.available(i),"Initial visual visibility matches real collection identity")
		if sprite.visible:
			visible_count += 1
			check(sprite.global_position.distance_to(game.renderer.to_global(game.water.position(i)))<.05,"Visible stock shares the actual collectible position")
	check(visible_count==13,"All 13 initial finds are visibly represented")

	check(game.tuning.spawn_interval==8.0 and game.sfx.voices.pickup.volume_db==-9.0, "New stock cadence and 5 dB louder pickup")
	for id in ["line","time","speed","capacity","value","spawn"]:
		var prior := 0
		for lv in range(game.rules.cap(id)):
			var price: int = game.rules.price(id,lv)
			check(price>0 and price>=prior, "Monotonic purchase prices: "+id)
			prior=price
	check(game.rules.price("line",0)==3 and game.rules.price("time",0)==4 and game.rules.price("speed",0)==3 and game.rules.price("capacity",0)==7 and game.rules.price("value",0)==40 and game.rules.price("spawn",0)==28, "Published new initial price tiers")
	var far_right := false
	var deep := false
	var near_top := false
	var different := false
	var first_layout: Array = []
	var active_bottom := 0
	var active_broad := 0
	var majority_seeds := 0
	var initial_samples := 0
	var spawn_right_start: float = lerpf(game.tuning.left_water_limit,game.MAP.x-game.tuning.right_edge_padding,game.tuning.bottom_right_start_fraction)
	for seed_round in range(48):
		var w=Stock.new()
		w.bind(game, {})
		var shallow_kinds := {}
		var active_starters := 0
		var bottom_this_seed := 0
		var broad_this_seed := 0
		for i in range(w.sites.size()):
			var pos: Vector2 = w.sites[i].anchor
			check(pos.x>=game.tuning.left_water_limit and pos.x<=game.MAP.x-game.tuning.right_edge_padding and pos.y>=game.SURFACE+15 and pos.y<=game._cargo_ceiling(pos.x), "Legal wet spawn")
			if w.available(i):
				initial_samples += 1
				if i in game.tuning.shallow_drift_sites:
					active_starters += 1
				else:
					active_broad += 1
					broad_this_seed += 1
					if pos.x>=spawn_right_start and game._cargo_ceiling(pos.x)-pos.y<=game.tuning.bottom_band_depth+3.0:
						active_bottom += 1
						bottom_this_seed += 1
			if i in game.tuning.shallow_drift_sites:
				shallow_kinds[game.tuning.spawn_kinds[i]]=true
				check(pos.x>=game.tuning.cast_min_x and pos.x<=game.max_cast_x() and pos.y-game.SURFACE<=game.tuning.descend_entry_depth+game.tuning.sink_speed*game.dive_budget*.46+.01, "Starter shallow reachable lane")
			else:
				far_right = far_right or pos.x>800
				deep = deep or pos.y>400
				near_top = near_top or pos.y<game.SURFACE+45
			if seed_round==0:
				first_layout.append(pos)
			else:
				different = different or first_layout[i].distance_to(pos)>45
		check(shallow_kinds.size()==6, "Every material has a starter-accessible identity")
		check(active_starters==4 and broad_this_seed==9, "Four active starter items and nine broad initial slots")
		if bottom_this_seed>=7:
			majority_seeds += 1
	check(far_right and deep and near_top and different, "Random layouts cover shallow/deep/right and vary")
	check(float(active_bottom)/active_broad<.55, "No dominant right-bottom cluster across independent layouts")
	print("BROAD distribution ",active_bottom,"/",active_broad," non-starter initial pieces, majority in ",majority_seeds,"/48 bays; total ",initial_samples)
	var snapshot: Dictionary = game.water.snapshot()
	var restored=Stock.new()
	restored.bind(game, JSON.parse_string(JSON.stringify(snapshot)))
	check(restored.snapshot()==snapshot, "Saved layout and random seed round-trip without reroll")
	var legacy: Dictionary = snapshot.duplicate(true)
	legacy.version=2
	legacy.erase("layout_seed")
	legacy.sites=legacy.sites.slice(0,10)
	for i in range(legacy.sites.size()):
		legacy.sites[i].stage=Stock.Stage.EMPTY if i%2 else Stock.Stage.LOOSE
	var expanded=Stock.new()
	expanded.bind(game,legacy)
	check(expanded.sites.size()==22 and expanded.snapshot().sites.slice(0,10)==legacy.sites, "Legacy ten sites expand without changing existing stock or state")
	for i in range(3):
		check(catch_one(), "Actual starter catch and held ascent")
		game.inventory_ui.set_open(true)
		check(game.sell_all_items(), "Actual sale of earned cargo")
		game.inventory_ui.set_open(false)
	game.shop_ui.set_open(true)
	game.shop_ui._select_category(game.shop_ui.Category.EQUIPMENT,false)
	var before: int = game.ledger.coins
	check(before>=game.rules.price("line",0) and game.buy_upgrade("line") and game.ledger.coins==before-game.rules.price("line",0), "Starter can afford first gear improvement without seeded wallet")
	game.shop_ui.set_open(false)
	# With no active dive, replenish every slot on real elapsed simulation.
	game.water.tick(1.0, 1.0)
	for step in range(220):
		game.water.tick(1.0,1.0)
	check(game.water.active_count()==19 and game.water.sites.filter(func(site): return site.stage==Stock.Stage.LOOSE).size()==19, "Finite bay replenishes only 19 active objects")
	var starters_now := 0
	for id in game.tuning.shallow_drift_sites:
		if game.water.available(id):
			starters_now += 1
	check(starters_now>=game.tuning.starter_quota and starters_now<=game.tuning.starter_quota+1, "Refill reserves starter quota without flooding shallow water")
	game._draw_frame()
	check(game.renderer.berth_sprites.filter(func(sprite): return sprite.visible).size()==19,"All 19 active physical objects remain visible")

	var serial: int=game.water.serial
	game.water.tick(120.0,1.0)
	check(game.water.serial==serial and game.water.progress==0.0, "Full stock cannot accumulate hidden arrivals")
	# Existing 22-item snapshot is grandfathered; catches reduce it without
	# deleting saved identities or creating new deposits above the lower cap.
	var over: Dictionary = game.water.snapshot()
	for row in over.sites:
		row.stage=Stock.Stage.LOOSE
	var grandfathered=Stock.new()
	grandfathered.bind(game,over)
	check(grandfathered.active_count()==22,"Old full snapshot keeps all 22 identities")
	for id in [0,1,2]:
		grandfathered.take(id)
		grandfathered.land(id)
		grandfathered.tick(40.0,1.0)
	check(grandfathered.active_count()==19 and grandfathered.serial==over.serial,"Old stock passively declines through catches to the new cap")
	grandfathered=null
	# A broad vacancy can be refilled at a different identity while the same
	# saved random sequence chooses an identical arrival in a restored copy.
	var site_id := -1
	var wide := false
	var vertical := false
	for generation in range(12):
		site_id=-1
		for i in range(game.water.sites.size()):
			if game.water.available(i) and not i in game.tuning.shallow_drift_sites:
				site_id=i
				break
		check(site_id>=0 and game.water.take(site_id) and game.water.land(site_id), "Reserve and remove one broad identity")
		var next_snapshot: Dictionary=game.water.snapshot()
		var copy=Stock.new()
		copy.bind(game,JSON.parse_string(JSON.stringify(next_snapshot)))
		game.water.tick(game.tuning.spawn_interval+.01,1.0)
		copy.tick(game.tuning.spawn_interval+.01,1.0)
		var arriving := -1
		for i in range(game.water.sites.size()):
			if game.water.sites[i].stage==Stock.Stage.ARRIVING:
				arriving=i
				break
		check(arriving>=0,"Ordinary timer refills a real vacancy")
		if arriving<0: continue
		var pos: Vector2=game.water.sites[arriving].anchor
		check(copy.sites[arriving].stage==Stock.Stage.ARRIVING and pos==copy.sites[arriving].anchor,"Arrival uses saved random sequence")
		wide=wide or absf(pos.x-next_snapshot.sites[arriving].x)>110
		vertical=vertical or absf(pos.y-next_snapshot.sites[arriving].y)>30
		game.water.tick(game.tuning.emerge_seconds+.01,1.0)
		check(game.water.available(arriving) and game.water.visibility(arriving)==1.0, "Refilled identity becomes collectible")
		site_id=arriving
	check(wide and vertical, "Ordinary respawns vary horizontally and vertically")
	var lost_position: Vector2=game.water.position(site_id)
	var before_loss_serial: int=game.water.serial
	var before_loss_stock: int=game.ledger.total_quantity()
	check(game.water.take(site_id), "Take real identity for a simulated line break")
	game.water.release(site_id,lost_position)
	for tick in range(700):
		game.water.tick(DT,1.0)
		if game.water.available(site_id):
			break
	check(game.water.available(site_id) and game.water.sites[site_id].losses_replaced==1 and game.water.sites[site_id].anchor.distance_to(lost_position)>game.tuning.loss_relocation, "Lost loot fades and returns at another random water location")
	check(game.water.serial==before_loss_serial and game.ledger.total_quantity()==before_loss_stock and game.water.sites.size()==22, "Loss replacement neither pays nor manufactures extra stock")
	# Production motion: several seconds of fluid, material-specific offset,
	# and one authoritative visible/collectible coordinate throughout.
	var motion_id := -1
	for i in range(game.water.sites.size()):
		if game.water.available(i) and game.tuning.spawn_kinds[i]==2:
			motion_id=i
			break
	check(motion_id>=0,"A light can is present for drift check")
	if motion_id>=0:
		var first: Vector2=game.water.position(motion_id)
		var previous: Vector2=first
		var excursion: float=0.0
		var jump: float=0.0
		var tilt_min: float=INF
		var tilt_max: float=-INF
		for frame in range(420):
			game.water.tick(DT,0.0)
			var pos: Vector2=game.water.position(motion_id)
			excursion=maxf(excursion,pos.distance_to(first))
			jump=maxf(jump,pos.distance_to(previous))
			previous=pos
			if frame%30==0:
				game._draw_frame()
				var sprite: Sprite2D=game.renderer.berth_sprites[motion_id]
				tilt_min=minf(tilt_min,sprite.rotation)
				tilt_max=maxf(tilt_max,sprite.rotation)
				check(sprite.global_position.distance_to(game.renderer.to_global(pos))<.05,"Moving art and physical pickup align")
		check(excursion>3.0 and jump<.65 and rad_to_deg(tilt_max-tilt_min)>5.0,"Perceptible smooth bobbing and varied rotation without jumps")
	print("RANDOM_STOCK ",checks-failures,"/",checks," checks passed")
	restored = null
	expanded = null
	root.remove_child(game)
	game.free()
	game = null
	quit(1 if failures else 0)
