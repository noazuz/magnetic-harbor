extends SceneTree
## Statistical and persistence checks for the R32 uniform-area sampler.
## No actual user save or GPU rendering.
const Stock := preload("res://scripts/water_stock.gd")
const RAW_SAMPLES := 1800
const FRESH_LAYOUTS := 64
const GRID := 96
const BINS := 3
var game
var checks := 0
var failures := 0
var left: float
var right: float
var top: float
var bottom: float
var cast_min: float
var cast_max: float
var cable_radius: float
var time_depth: float

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

## The real ledger writes JSON at normal precision. Preserve exact discrete
## state and every float32 coordinate; only elapsed/age/progress/duration
## are double-precision accumulated time and may round at the last digit.
func _same_wire_snapshot(a: Dictionary, b: Dictionary) -> bool:
	for key in ["version", "layout_seed", "serial"]:
		if a.get(key) != b.get(key):
			push_warning("Wire snapshot changed exact header: "+key)
			return false
	for key in ["elapsed", "progress"]:
		if absf(float(a.get(key))-float(b.get(key))) > 1e-9:
			push_warning("Wire snapshot timing mismatch: "+key)
			return false
	var rows_a: Array = a.sites
	var rows_b: Array = b.sites
	if rows_a.size() != rows_b.size():
		return false
	for i in range(rows_a.size()):
		for key in ["stage", "kind", "losses_replaced", "x", "y", "from_x", "from_y"]:
			if rows_a[i].get(key) != rows_b[i].get(key):
				push_warning("Wire snapshot changed exact site %d field %s: %s vs %s" % [i,key,rows_a[i].get(key),rows_b[i].get(key)])
				return false
		for key in ["age", "duration"]:
			if absf(float(rows_a[i].get(key))-float(rows_b[i].get(key))) > 1e-9:
				push_warning("Wire snapshot timing mismatch: site %d %s" % [i,key])
				return false
	return true

func _bounds(beginner: bool) -> void:
	var cable: float = game.rules.effective("line", 0 if beginner else game.rules.cap("line"))
	var budget: float = game.rules.effective("time", 0 if beginner else game.rules.cap("time"))
	cast_min = game.tuning.cast_min_x
	cast_max = clampf(game.pulley_anchor.x + cable*game.tuning.cast_reach_per_line_pixel,cast_min,game.VIEW.x-game.CAST_RIGHT_MARGIN)
	left = cast_min if beginner else game.tuning.left_water_limit
	right = cast_max if beginner else minf(game.MAP.x-game.tuning.right_edge_padding,cast_max+cable*game.tuning.spawn_right_reach_fraction)
	top = game.SURFACE + Stock.WORLD_MARGIN + Stock.PLACEMENT_MARGIN
	cable_radius = cable*game.tuning.spawn_line_fraction
	time_depth = game.tuning.descend_entry_depth + game.tuning.sink_speed*budget*game.tuning.spawn_time_fraction
	bottom = minf(float(game.MAP.y),game.SURFACE+minf(cable_radius,time_depth))

func _legal(point: Vector2, beginner: bool) -> bool:
	if point.x<left or point.x>right or point.y<top or point.y>bottom:
		return false
	var dx := absf(point.x-clampf(point.x,cast_min,cast_max))
	var max_y: float = minf(game._cargo_ceiling(point.x)-Stock.PLACEMENT_MARGIN,game.SURFACE+minf(sqrt(maxf(0.0,cable_radius*cable_radius-dx*dx)),time_depth))
	var min_y: float = minf(max_y,maxf(top,game.SURFACE+game.tuning.descend_entry_depth*game.tuning.starter_depth_fraction)) if beginner else top
	return point.y>=min_y and point.y<=max_y and max_y>=top

func _bin(point: Vector2) -> int:
	var bx := clampi(floori((point.x-left)/(right-left)*BINS),0,BINS-1)
	var by := clampi(floori((point.y-top)/(bottom-top)*BINS),0,BINS-1)
	return by*BINS+bx

func _bottom_right(point: Vector2) -> bool:
	var start: float = lerpf(game.tuning.left_water_limit,game.MAP.x-game.tuning.right_edge_padding,game.tuning.bottom_right_start_fraction)
	return point.x>=start and game._cargo_ceiling(point.x)-point.y<=game.tuning.bottom_band_depth+Stock.PLACEMENT_MARGIN

func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	check(game.tuning.valid() and game.tuning.random_spawn_positions and game.tuning.bottom_right_spawn_weight==0.0,"Default unbiased random policy")
	check(game.tuning.starter_quota==4 and game.tuning.spawn_capacity==19,"Only spawn distribution changed")
	var broad_id := -1
	for i in range(game.tuning.spawn_kinds.size()):
		if i not in game.tuning.shallow_drift_sites:
			broad_id = i
			break
	check(broad_id>=0,"Broad stable site")
	# Independent area grid: legal positions, not equal probability per column.
	_bounds(false)
	var expected := PackedInt32Array()
	var observed := PackedInt32Array()
	expected.resize(BINS*BINS)
	observed.resize(BINS*BINS)
	var legal_area := 0
	for x in range(GRID):
		for y in range(GRID):
			var point := Vector2(lerpf(left,right,(x+.5)/GRID),lerpf(top,bottom,(y+.5)/GRID))
			if _legal(point,false):
				expected[_bin(point)] += 1
				legal_area += 1
	var raw := Stock.new()
	raw.game = game
	var unique := {}
	var raw_bottom := 0
	for seed in range(1,RAW_SAMPLES+1):
		raw.layout_seed = seed
		var point: Vector2 = raw._random_anchor(broad_id,seed%17)
		check(_legal(point,false),"Raw seeded legal sample %d"%seed)
		observed[_bin(point)] += 1
		if _bottom_right(point):
			raw_bottom += 1
		unique[Vector2i(roundi(point.x),roundi(point.y))]=true
	var distance := 0.0
	for i in range(expected.size()):
		var target_fraction := float(expected[i])/legal_area
		var actual_fraction := float(observed[i])/RAW_SAMPLES
		distance += absf(target_fraction-actual_fraction)
		check(absf(target_fraction-actual_fraction)<.05,"Area-proportional bin %d expected %.3f observed %.3f"%[i,target_fraction,actual_fraction])
	check(distance*.5<.12,"Distribution matches independent legal-area grid")
	check(unique.size()>RAW_SAMPLES*.95 and raw_bottom<RAW_SAMPLES*.55,"Broad random locations, no bottom-only cluster")
	print("UNIFORM_RAW bins=",observed," expected_grid=",expected," bottom=",raw_bottom,"/",RAW_SAMPLES," variation=",distance*.5)
	# Actual fresh bay layouts preserve four reachable starters, finite cap,
	# spacing, and sample all legal depth/horizontal areas over many saves.
	var broad_count := 0
	var bottom_count := 0
	var x_bands := {}
	var y_bands := {}
	var closest := INF
	var separation: float = game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	for round in range(FRESH_LAYOUTS):
		var water := Stock.new()
		water.bind(game,{})
		var occupied: Array[Vector2] = []
		var starters := 0
		var broad := 0
		for i in range(water.sites.size()):
			if not water.available(i):
				continue
			var point: Vector2 = water.sites[i].anchor
			var beginner: bool = i in game.tuning.shallow_drift_sites
			_bounds(beginner)
			check(_legal(point,beginner),"Fresh legal anchor %d/%d"%[round,i])
			for other in occupied:
				closest=minf(closest,point.distance_to(other))
				check(point.distance_to(other)>=separation-.01,"Fresh minimum spacing")
			occupied.append(point)
			if beginner:
				starters+=1
			else:
				broad+=1
				broad_count+=1
				x_bands[_bin(point)%BINS]=true
				y_bands[_bin(point)/BINS]=true
				if _bottom_right(point):
					bottom_count+=1
		check(starters==4 and broad==9 and water.active_count()==13,"Four approachable starters and nine broad per fresh bay")
	check(bottom_count<.55*broad_count and x_bands.size()==3 and y_bands.size()>=3,"Fresh layouts across the bay with no dominant bottom-right zone")
	print("UNIFORM_FRESH bottom=",bottom_count,"/",broad_count," layouts=",FRESH_LAYOUTS," nearest=",closest)
	# A pre-existing bottom-heavy save must NOT move. New replacement uses the
	# new policy and its persisted generation/material RNG is deterministic.
	game.tuning.bottom_right_spawn_weight=1.0
	var old := Stock.new()
	old.bind(game,{})
	var saved: Dictionary = old.snapshot()
	game.tuning.bottom_right_spawn_weight=0.0
	var restored := Stock.new()
	restored.bind(game,JSON.parse_string(JSON.stringify(saved)))
	check(restored.snapshot()==saved,"Older clustered snapshot positions/types/seed unchanged")
	var banked_id := -1
	for i in range(restored.sites.size()):
		if restored.available(i) and i not in game.tuning.shallow_drift_sites:
			banked_id=i
			break
	check(banked_id>=0,"Existing broad item chosen for real replacement")
	var kinds := {}
	var replacements := {}
	var replacements_bottom := 0
	for j in range(48):
		var anchor: Vector2 = restored.sites[banked_id].anchor
		var count: int = restored.active_count()
		check(restored.take(banked_id) and restored.land(banked_id),"Actual instant bank replacement")
		var site=restored.sites[banked_id]
		check(site.stage==Stock.Stage.ARRIVING and restored.active_count()==count,"Bank replacement reserved same identity immediately")
		_bounds(false)
		check(_legal(site.anchor,false) and site.anchor.distance_to(anchor)>=game.tuning.loss_relocation,"Replacement random/legal/distant")
		kinds[restored.kind(banked_id)]=true
		replacements[Vector2i(roundi(site.anchor.x),roundi(site.anchor.y))]=true
		if _bottom_right(site.anchor):
			replacements_bottom+=1
		var snap: Dictionary=restored.snapshot()
		var copy := Stock.new()
		copy.bind(game,JSON.parse_string(JSON.stringify(snap)))
		check(_same_wire_snapshot(copy.snapshot(),snap),"V4 exact positions, material, RNG and timing within wire precision")
		restored.tick(game.tuning.emerge_seconds+.01,0.0)
		copy.tick(game.tuning.emerge_seconds+.01,0.0)
		check(_same_wire_snapshot(restored.snapshot(),copy.snapshot()),"Reload retains identical arrival and wire-precision timing")
	check(kinds.size()>=4 and replacements.size()>=45 and replacements_bottom<30,"Repeated banking preserves weighted type randomization and broad position")
	# Optional explicit bias still works as a designer knob, not as default.
	game.tuning.bottom_right_spawn_weight=1.0
	_bounds(false)
	var optional_count:=0
	for seed in range(1,100):
		raw.layout_seed=seed
		if _bottom_right(raw._random_anchor(broad_id,2)):
			optional_count+=1
	check(optional_count>80,"Optional configured seabed bias retained")
	game.tuning.bottom_right_spawn_weight=0.0
	print("R32_RANDOM ",checks-failures,"/",checks," failures=",failures," replacements=",replacements.size()," kinds=",kinds.size()," optional_bias=",optional_count,"/99")
	root.remove_child(game)
	game.free()
	quit(0 if failures==0 else 1)
