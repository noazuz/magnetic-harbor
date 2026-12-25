extends SceneTree
const Stock := preload("res://scripts/water_stock.gd")
var checks := 0
var failures := 0
var game

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func in_bottom(p: Vector2) -> bool:
	var left: float = lerpf(game.tuning.left_water_limit,game.MAP.x-game.tuning.right_edge_padding,game.tuning.bottom_right_start_fraction)
	return p.x>=left and game._cargo_ceiling(p.x)-p.y<=game.tuning.bottom_band_depth+3.0

func _run() -> void:
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.tuning=game.tuning.duplicate()
	var normal := Stock.new()
	normal.bind(game,{})
	var snapshot: Dictionary=normal.snapshot()
	var copy := Stock.new()
	copy.bind(game,snapshot)
	check(copy.snapshot()==snapshot,"Existing stock round trips byte-for-byte without teleporting")
	for quota in [1,2,4,6]:
		game.tuning.starter_quota=quota
		var w := Stock.new()
		w.bind(game,{})
		var starters := 0
		for i in game.tuning.shallow_drift_sites:
			if w.available(i): starters+=1
		check(starters==quota and w.active_count()==13,"Editable fresh-game starter quota")
	game.tuning.starter_quota=4
	var counts := {}
	for weight in [0.0,0.95,1.0]:
		game.tuning.bottom_right_spawn_weight=weight
		var w := Stock.new()
		w.bind(game,{})
		var total := 0
		var near_bottom := 0
		var distinct := {}
		for g in range(96):
			var i := 18
			var pos: Vector2=w._random_anchor(i,g)
			check(pos.x>=game.tuning.left_water_limit and pos.x<=game.MAP.x-game.tuning.right_edge_padding and pos.y>=game.SURFACE+15 and pos.y<=game._cargo_ceiling(pos.x),"Legal sample in actual terrain")
			check(pos==w._random_anchor(i,g),"Stable save seed produces deterministic location within one generation")
			if in_bottom(pos): near_bottom+=1
			total+=1
			distinct[pos.round()]=true
		check(distinct.size()>=80,"No fixed grid or recycled coordinates")
		counts[weight]=near_bottom
		print("POLICY weight ",weight," -> ",near_bottom,"/",total)
	check(counts[0.0]<counts[0.95] and counts[0.95]>=80 and counts[1.0]>=90,"Editable weight meaningfully changes distribution")
	game.tuning.bottom_right_spawn_weight=.95
	var stock := Stock.new()
	stock.bind(game,{})
	var bottom_replacements := 0
	var losses := 0
	for generation in range(60):
		var i := 18
		stock.sites[i].losses_replaced=generation+1
		var target: Vector2=stock._random_anchor(i,generation)
		var replacement: Vector2=stock._replacement_anchor(i,target)
		check(target.distance_to(replacement)>=game.tuning.loss_relocation,"Loss replacement truly relocates")
		if in_bottom(replacement):bottom_replacements+=1
		losses+=1
	check(bottom_replacements>=48,"Loss replacements retain right-seabed weighting")
	print("REPLACEMENTS ",bottom_replacements,"/",losses)
	root.remove_child(game)
	game.free()
	game=null
	print("WEIGHTED_STOCK ",checks-failures,"/",checks)
	quit(1 if failures else 0)
