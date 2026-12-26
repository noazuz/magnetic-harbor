extends RefCounted
const Catalog = preload("res://scripts/salvage_catalog.gd")
const CARGO_STOCK_VERSION:=14
## Water stock belongs to the bay, not to a cast. All motion is in world pixels.
## Rows are stable site IDs; material is per-site. Banking replaces a find, selling does not.
enum Stage { EMPTY, ARRIVING, LOOSE, TOWED, FALLING, SETTLED, IN_CURRENT, FADING }
const SNAPSHOT_VERSION := 4
const LEGACY_RANDOM_VERSION := 3
const LEGACY_LOSS_VERSION := 2
const ORIGINAL_SITE_COUNT := 10
const MAX_LAYOUT_SEED := 2147483646
const PLACEMENT_MARGIN := 2.0
const LEGACY_DRIFT_VERSION := 1
const MAX_SERIAL := 100000000
const GOLDEN_PHASE := 2.399963
const WORLD_MARGIN := 15.0
const BOB_SIZE := Vector2(1.4, 1.15)
const DROP_SIDE_PX := 5.0
const DROP_SECONDS_MIN := .55
const DROP_SECONDS_MAX := 19.0
const SAVE_FIELDS := ["stage","x","y","from_x","from_y","age","duration"]

class Site:
	var stage: int = Stage.EMPTY
	var anchor := Vector2.ZERO
	var origin := Vector2.ZERO
	var age := 0.0
	var duration := 1.0
	var losses_replaced := 0
	var material_kind := 0

var game
var sites: Array[Site] = []
var progress := 0.0
var serial := 0
var elapsed := 0.0
var active := false
var layout_seed := 0

func bind(owner_game, saved: Dictionary) -> void:
	game = owner_game
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	layout_seed = rng.randi_range(1, MAX_LAYOUT_SEED)
	if _numeric(saved.get("layout_seed")):
		var candidate_seed := int(saved.layout_seed)
		if candidate_seed > 0 and candidate_seed <= MAX_LAYOUT_SEED:
			layout_seed = candidate_seed
	var seeded := 0
	var initial_ids := _initial_sites()
	for i in range(game.tuning.spawn_kinds.size()):
		var site := Site.new()
		site.material_kind = _ocean_kind(i,0) if game.is_ocean_region() else game.tuning.spawn_kinds[i]
		site.anchor = _target(i, 0, false)
		site.origin = site.anchor
		if i in initial_ids and seeded < game.tuning.spawn_capacity:
			site.stage = Stage.LOOSE
			seeded += 1
		sites.append(site)
	active = true
	if not saved.is_empty():
		if not _restore(_migrate_region_geometry(saved)):
			push_warning("Water layout changed or its snapshot was invalid; dock inventory was not reset.")
		elif game.is_ocean_region():
			var prior_cargo_version:=int(saved.get("cargo_stock_version",0))
			if prior_cargo_version<CARGO_STOCK_VERSION:
				_migrate_decor_clearance()
			_fill_ocean_capacity()
	
func _is_starter(index:int) -> bool:
	return index in game.tuning.shallow_drift_sites

func _ocean_kind(index:int,generation:int) -> int:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([layout_seed,index,generation,"all_water_mix"])
	return game.collision_region.sample_kind(_is_starter(index),rng)

## Expanded saves keep all existing material, stage, counters and valid
## coordinates; empty/new slots are filled independently using the new
## unrestricted policy. Never rewrite banked inventory/coins.
func _fill_ocean_capacity() -> void:
	var occupied:=active_count()
	for i in range(sites.size()):
		if occupied>=active_limit():break
		var site:=sites[i]
		if site.stage!=Stage.EMPTY:continue
		site.material_kind=_ocean_kind(i,site.losses_replaced)
		site.anchor=_ocean_anchor(i,site.losses_replaced)
		site.origin=site.anchor
		site.age=1.0
		site.duration=1.0
		site.stage=Stage.LOOSE
		occupied+=1

func _placement_kind(index:int) -> int:
	return sites[index].material_kind if index<sites.size() else _ocean_kind(index,0)

func _loot_half(index:int) -> Vector2:
	return game.collision_region.loot_half_size(_placement_kind(index))

func _spawn_half(index:int) -> Vector2:
	var drift:float=game.tuning.arrival_drift
	return _loot_half(index)+Vector2(8.0+drift,4.0+drift*.67)

func _spawn_radius(index:int) -> float:
	var half:=_spawn_half(index)
	return maxf(half.x,half.y)

func _ocean_spawn_clear(index:int,point:Vector2) -> bool:
	var half:=_spawn_half(index)
	var radius:=maxf(half.x,half.y)
	return point.distance_to(game.constrain_salvage(point,radius))<.01 and point.y<=game._cargo_ceiling(point.x)-PLACEMENT_MARGIN-half.y and game.collision_region.decor_clear(point,half)

func _ocean_loot_overlap(index:int,point:Vector2,only:Array[int]=[]) -> bool:
	var half:=_loot_half(index)+Vector2(8.0,4.0)
	var rect:=Rect2(point-half,half*2.0)
	for other in range(sites.size()):
		if other==index or sites[other].stage==Stage.EMPTY or sites[other].stage==Stage.TOWED:continue
		if not only.is_empty() and other not in only:continue
		var other_half:=_loot_half(other)+Vector2(8.0,4.0)
		if rect.intersects(Rect2(sites[other].anchor-other_half,other_half*2.0)):return true
	return false

## v2 -> v6 only adjusts invalid visual positions after the authored contact
## cleanup. Keep quantity, kind, seed, timer, stage and all earned inventory.
func _migrate_decor_clearance() -> void:
	var accepted:Array[int]=[]
	for i in range(sites.size()):
		var site:=sites[i]
		if site.stage == Stage.EMPTY or site.stage == Stage.TOWED:
			continue
		if not _ocean_spawn_clear(i,site.anchor) or (not accepted.is_empty() and _ocean_loot_overlap(i,site.anchor,accepted)):
			var prior_delta:=site.origin-site.anchor
			var old_anchor:=site.anchor
			site.anchor=_ocean_anchor(i,site.losses_replaced,old_anchor)
			site.origin=site.anchor if site.stage==Stage.LOOSE else _ocean_visible_position(i,site.anchor+prior_delta.limit_length(24.0))
		accepted.append(i)

## Loose/arriving/falling sprite position, not the magnet's collision law.
## Anchor creation reserves the full motion envelope; this final projection
## protects old dropping objects and avoids visual overlap/unseen clipping.
func _ocean_visible_position(index:int,point:Vector2) -> Vector2:
	var bounded:=_bounded(point)
	if not game.is_ocean_region():return bounded
	var half:=_loot_half(index)
	var radius:=maxf(half.x,half.y)
	bounded=game.constrain_salvage(bounded,radius)
	if game.collision_region.decor_clear(bounded,half):return bounded
	var best:=Vector2.INF
	var distance:=INF
	for raw in game.collision_region.decor_footprints:
		var rect:Rect2=game.collision_region.decor_rect(raw)
		if not rect.intersects(Rect2(bounded-half,half*2.0)):continue
		for candidate:Vector2 in [Vector2(rect.position.x-half.x-1.0,bounded.y),Vector2(rect.end.x+half.x+1.0,bounded.y),Vector2(bounded.x,rect.position.y-half.y-1.0),Vector2(bounded.x,rect.end.y+half.y+1.0)]:
			var q:Vector2=game.constrain_salvage(_bounded(candidate),radius)
			if game.collision_region.decor_clear(q,half) and q.distance_to(bounded)<distance:
				best=q
				distance=q.distance_to(bounded)
	if best!=Vector2.INF:return best
	return game.constrain_salvage(_bounded(sites[index].anchor),radius)

func _migrate_region_geometry(saved: Dictionary) -> Dictionary:
	if not game.is_ocean_region() or int(saved.get("geography_version",1))>=7:
		return saved
	var result:=saved.duplicate(true)
	var rows: Variant=result.get("sites",[])
	if rows is Array:
		for row in rows:
			if not row is Dictionary: continue
			for pair in [["x","y"],["from_x","from_y"]]:
				if _numeric(row.get(pair[0])) and _numeric(row.get(pair[1])):
					var x:=float(row[pair[0]])
					if int(saved.get("geography_version",1))<2:
						x=remap(clampf(x,151.0,944.0),151.0,944.0,game.tuning.left_water_limit+12.0,float(game.world_extent().x)-game.tuning.right_edge_padding-12.0)
					var p:=_bounded(Vector2(x,float(row[pair[1]])))
					row[pair[0]]=p.x
					row[pair[1]]=p.y
	result["geography_version"]=7
	return result

func _target(index: int, generation: int, vary: bool) -> Vector2:
	if game.tuning.random_spawn_positions:
		return _random_anchor(index, generation)
	var offset: Vector2 = game.berth_offset(index)
	var x: float = game.tuning.spawn_x[index]+offset.x
	var z: float = game.tuning.suspended_depth[index]
	if vary:
		# Deterministic jitter: friends on distinct save files need no per-frame RNG.
		var a := GOLDEN_PHASE * (generation + 3 * index)
		x += sin(a) * game.tuning.spawn_scatter
		if z > 0:
			z += cos(a * 1.79) * game.tuning.spawn_scatter * .45
	x = clampf(x, game.tuning.left_water_limit, game.world_extent().x-game.tuning.right_edge_padding)
	var y: float = game.SURFACE+z if z > 0 else game._bed(x) - game.tuning.height_above_bed[index]
	return Vector2(x, clampf(y+offset.y, game.SURFACE + WORLD_MARGIN, game._cargo_ceiling(x)))

## Fresh games preserve the configured item count while reserving a few
## starter identities. Old snapshots keep all of their exact positions and IDs.
func _initial_sites() -> Array[int]:
	if game.is_ocean_region():
		var chosen:Array[int]=[]
		var depth_slots:Array[int]=[]
		for i in range(game.tuning.spawn_kinds.size()):
			if _is_starter(i):chosen.append(i)
			else:depth_slots.append(i)
		var rng:=RandomNumberGenerator.new()
		rng.seed=hash([layout_seed,"cargo_slot_order"])
		for i in range(depth_slots.size()-1,0,-1):
			var j:=rng.randi_range(0,i)
			var tmp:=depth_slots[i]
			depth_slots[i]=depth_slots[j]
			depth_slots[j]=tmp
		chosen.append_array(depth_slots.slice(0,maxi(0,game.tuning.spawn_capacity-chosen.size())))
		return chosen
	var ids: Array[int] = []
	for i in game.tuning.initial_debris_sites:
		if i not in ids:
			ids.append(i)
	if not game.tuning.random_spawn_positions:
		return ids
	var count := mini(ids.size(), game.tuning.spawn_capacity)
	var quota := mini(count, mini(game.tuning.starter_quota, game.tuning.shallow_drift_sites.size()))
	var near: Array[int] = []
	var broad: Array[int] = []
	for i in ids:
		if i in game.tuning.shallow_drift_sites:
			near.append(i)
		else:
			broad.append(i)
	for i in range(game.tuning.spawn_kinds.size()):
		if i in ids:
			continue
		if i in game.tuning.shallow_drift_sites:
			near.append(i)
		else:
			broad.append(i)
	var chosen: Array[int] = near.slice(0,quota)
	chosen.append_array(broad.slice(0,count-chosen.size()))
	if chosen.size()<count:
		chosen.append_array(near.slice(quota,quota+count-chosen.size()))
	return chosen

## Sample uniform area, not uniform columns: a rectangular X/Y draw is
## accepted only inside actual navigable water. This avoids both a fixed
## pattern and overweighting the shallow columns near the pier.
## All nonstarter items are sampled independently throughout the full
## legal water area. A first accepted rectangle draw is uniform in area
## conditional on physical, occupied-item and scenic exclusions.
func _open_water_anchor(index:int,generation:int,vanished:Vector2=Vector2.INF) -> Vector2:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([layout_seed,index,generation,vanished!=Vector2.INF,"uniform_full_water_v6"])
	var half:=_spawn_half(index)
	var low:float=game.SURFACE+maxf(WORLD_MARGIN,half.y+2.0)
	var high:float=float(game.world_extent().y)-WORLD_MARGIN
	var desired:float=game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	var separation:float=game.tuning.loss_relocation+game.tuning.arrival_drift
	var left:float=game.tuning.left_water_limit
	var right:float=game.world_extent().x-game.tuning.right_edge_padding
	var best:=Vector2.INF
	var best_score:float=-INF
	for attempt in range(maxi(256,game.tuning.placement_attempts*4)):
		var p:=Vector2(rng.randf_range(left,right),rng.randf_range(low,high))
		if not _ocean_spawn_clear(index,p) or _ocean_loot_overlap(index,p):continue
		var clearance:float=INF
		for other in range(sites.size()):
			if other!=index and sites[other].stage!=Stage.EMPTY:
				clearance=minf(clearance,p.distance_to(sites[other].anchor))
		var loss_distance:float=p.distance_to(vanished) if vanished!=Vector2.INF else INF
		var score:float=minf(clearance,desired)+minf(loss_distance,separation)
		if score>best_score:
			best_score=score
			best=p
		if clearance>=desired and loss_distance>=separation:return p
	if best!=Vector2.INF:return best
	# Very restrictive authored profiles: keep a random valid water point
	# within actual water instead of spawning into solid rock.
	for attempt in range(100):
		var y:=rng.randf_range(low,high)
		var span:Vector2=game.ocean_water_span(y,_spawn_radius(index))
		if span.x>=span.y:continue
		var p:=Vector2(rng.randf_range(span.x,span.y),y)
		if _ocean_spawn_clear(index,p) and not _ocean_loot_overlap(index,p):return p
	# Only degenerate user-edited profile reaches this final safe fallback.
	return _bounded(Vector2(float(game.world_extent().x)*.5,low))

## The three old starter scraps retain the proven basic-gear time/rope
## safety and actual reachable cast controls. Cargo is not part of this pool.
func _ocean_anchor(index:int,generation:int,vanished:Vector2=Vector2.INF) -> Vector2:
	if not _is_starter(index):return _open_water_anchor(index,generation,vanished)
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([layout_seed,index,generation,vanished!=Vector2.INF,"ocean_band"])
	var profile=game.collision_region
	var cable:float=game.rules.effective("line",0)
	var budget:float=game.rules.effective("time",0)
	var steer:float=game.rules.effective("speed",0)
	var reel:float=game.rules.effective("reel",0)
	var cast_min:float=game.min_cast_x_for(cable)
	var cast_max:float=game.max_cast_x_for(cable)
	var pivot:Vector2=game.pulley_anchor
	var payout:float=cable+maxf(pivot.distance_to(Vector2(cast_min,game.SURFACE)),pivot.distance_to(Vector2(cast_max,game.SURFACE)))
	var lift_speed:float=minf(game.tuning.reel_speed,game.rig.physics.lift_speed)*reel
	var sink_speed:float=game.tuning.sink_speed*(1.0-game.rig.physics.buoyancy_fraction)
	var minimum:float=game.SURFACE+WORLD_MARGIN+PLACEMENT_MARGIN
	var safe_depth:float=minf(game.tuning.descend_entry_depth+sink_speed*budget*profile.starter_time_fraction,payout-24.0)
	var high:float=minf(game.SURFACE+safe_depth,game.SURFACE+profile.starter_depth_limit)
	var low:float=minf(high,maxf(minimum,game.SURFACE+game.tuning.descend_entry_depth*.58))
	var desired:float=game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	var separation:float=game.tuning.loss_relocation+game.tuning.arrival_drift
	var best:=Vector2.ZERO
	var best_score:float=-INF
	for pass_index in range(2):
		var band_low:float=low if pass_index==0 else minimum
		if high<band_low:continue
		for attempt in range(game.tuning.placement_attempts*2):
			var y:float=rng.randf_range(band_low,high)
			var span:Vector2=game.ocean_water_span(y,_spawn_radius(index))
			var left:float=maxf(span.x,cast_min)
			var right:float=minf(span.y,cast_max)
			if left>=right:continue
			var p:=Vector2(rng.randf_range(left,right),y)
			if not _ocean_spawn_clear(index,p) or _ocean_loot_overlap(index,p):continue
			var reachable:=false
			for entry_x:float in [cast_min,cast_max,clampf(p.x,cast_min,cast_max)]:
				if entry_x>game.vessel_left_edge-6.0 and entry_x<game.vessel_right_edge+6.0:continue
				var route:float=pivot.distance_to(Vector2(entry_x,game.SURFACE))+cable
				var distance:float=p.distance_to(pivot)
				if distance>route-12.0:continue
				var descend:float=maxf(0.0,p.y-game.SURFACE-game.tuning.descend_entry_depth)/maxf(1.0,sink_speed)
				var lateral:float=absf(p.x-entry_x)/maxf(1.0,steer)
				if maxf(descend,lateral)+distance/maxf(1.0,lift_speed)+1.1<=budget:
					reachable=true
					break
			if not reachable:continue
			var clearance:float=INF
			for other in range(sites.size()):
				if other!=index and sites[other].stage in [Stage.LOOSE,Stage.ARRIVING]:
					clearance=minf(clearance,p.distance_to(sites[other].anchor))
			var loss_distance:float=p.distance_to(vanished) if vanished!=Vector2.INF else INF
			var score:float=minf(clearance,desired)+minf(loss_distance,separation)
			if score>best_score:
				best_score=score
				best=p
			if clearance>=desired and loss_distance>=separation:return p
		if best_score>-INF:return best
	return _bounded(Vector2(cast_min,minimum))

## The original harbor's nonstarter stock now also fills its entire
## legally submerged rectangle, not just the reach/bottom-right band.
func _harbor_open_anchor(index:int,generation:int,vanished:Vector2=Vector2.INF) -> Vector2:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([layout_seed,index,generation,vanished!=Vector2.INF,"harbor_full_water"])
	var low:float=game.SURFACE+WORLD_MARGIN+PLACEMENT_MARGIN
	var left:float=game.tuning.left_water_limit
	var right:float=float(game.world_extent().x)-game.tuning.right_edge_padding
	var high:float=float(game.world_extent().y)-WORLD_MARGIN
	var desired:float=game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	var separation:float=game.tuning.loss_relocation+game.tuning.arrival_drift
	var best:=Vector2.INF
	var best_score:float=-INF
	for i in range(maxi(200,game.tuning.placement_attempts*3)):
		var point:=Vector2(rng.randf_range(left,right),rng.randf_range(low,high))
		if point.y>game._cargo_ceiling(point.x)-PLACEMENT_MARGIN:continue
		if game.has_method("treasure_anchor") and not game.treasure_recovered and point.distance_to(game.treasure_anchor())<26.0:continue
		var clearance:float=INF
		for j in range(sites.size()):
			if j!=index and sites[j].stage!=Stage.EMPTY and sites[j].stage!=Stage.TOWED:
				clearance=minf(clearance,point.distance_to(sites[j].anchor))
		var distance:float=point.distance_to(vanished) if vanished!=Vector2.INF else INF
		if clearance<game.tuning.pickup_radius:continue
		var score:float=minf(clearance,desired)+minf(distance,separation)
		if score>best_score:
			best_score=score
			best=point
		if clearance>=desired and distance>=separation:return point
	if best!=Vector2.INF:return best
	return _bounded(Vector2(left,low))

func _random_anchor(index: int, generation: int, vanished: Vector2 = Vector2.INF) -> Vector2:
	if game.is_ocean_region():return _ocean_anchor(index,generation,vanished)
	if index not in game.tuning.shallow_drift_sites:return _harbor_open_anchor(index,generation,vanished)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout_seed, index, generation, vanished != Vector2.INF])
	var beginner: bool = index in game.tuning.shallow_drift_sites
	var cable: float = game.rules.effective("line", 0 if beginner else game.rules.cap("line"))
	var budget: float = game.rules.effective("time", 0 if beginner else game.rules.cap("time"))
	var cast_min: float = game.min_cast_x_for(cable)
	var cast_max: float = game.max_cast_x_for(cable)
	var left: float = cast_min if beginner else (maxf(game.tuning.left_water_limit,cast_min-cable*game.tuning.spawn_right_reach_fraction) if game.is_ocean_region() else game.tuning.left_water_limit)
	var right: float = cast_max if beginner else minf(game.world_extent().x-game.tuning.right_edge_padding, cast_max + cable*game.tuning.spawn_right_reach_fraction)
	var minimum: float = game.SURFACE + WORLD_MARGIN + PLACEMENT_MARGIN
	var cable_radius: float = cable * game.tuning.spawn_line_fraction
	var time_depth: float = game.tuning.descend_entry_depth + game.tuning.sink_speed * budget * game.tuning.spawn_time_fraction
	# Use a conservative global rectangle for rejection sampling. The true
	# upper/lower limits depend on the cast approach, terrain and starter reach.
	var rectangle_bottom: float = minf(float(game.world_extent().y),game.SURFACE + minf(cable_radius,time_depth))
	var prefer_bottom: bool = not beginner and rng.randf() < game.tuning.bottom_right_spawn_weight
	var bottom_start: float = lerpf(game.tuning.left_water_limit,game.world_extent().x-game.tuning.right_edge_padding,game.tuning.bottom_right_start_fraction)
	var desired: float = game.tuning.pickup_radius * game.tuning.spawn_separation_factor
	var separation: float = game.tuning.loss_relocation + game.tuning.arrival_drift
	var best := Vector2.ZERO
	var best_score := -INF

	# Optional designer bias is off by default. If enabled, choose its region
	# once, then fall back to all legal water when the preferred band is full.
	for region_pass in range(2 if prefer_bottom else 1):
		var bottom_zone: bool = prefer_bottom and region_pass == 0 and bottom_start <= right
		var region_left: float = maxf(left,bottom_start) if bottom_zone else left
		if region_left > right or rectangle_bottom <= minimum:
			continue
		for attempt in range(game.tuning.placement_attempts):
			var point := Vector2(rng.randf_range(region_left,right),rng.randf_range(minimum,rectangle_bottom))
			var dx := absf(point.x-clampf(point.x,cast_min,cast_max))
			var cable_depth: float = sqrt(maxf(0.0,cable_radius*cable_radius-dx*dx))
			var cargo_ceiling: float = game._cargo_ceiling(point.x)-PLACEMENT_MARGIN
			var maximum: float = minf(cargo_ceiling,game.SURFACE+minf(cable_depth,time_depth))
			var low := minimum
			if beginner:
				low = minf(maximum,maxf(minimum,game.SURFACE+game.tuning.descend_entry_depth*game.tuning.starter_depth_fraction))
			elif bottom_zone:
				low = maxf(minimum,cargo_ceiling-game.tuning.bottom_band_depth)
			if game.is_ocean_region() and point.distance_to(game.constrain_salvage(point,14.0))>.1:
				continue
			if point.y < low or point.y > maximum or maximum < minimum:
				continue
			# Valid points are uniform in the legal area, conditional on the
			# occupied-site exclusion discs and old-location clearance.
			var clearance := INF
			for other in range(sites.size()):
				if other != index and sites[other].stage in [Stage.LOOSE,Stage.ARRIVING]:
					clearance = minf(clearance,point.distance_to(sites[other].anchor))
			var loss_distance: float = point.distance_to(vanished) if vanished != Vector2.INF else INF
			var score := minf(clearance,desired)+minf(loss_distance,separation)
			if score > best_score:
				best_score = score
				best = point
			if clearance >= desired and loss_distance >= separation:
				return point
		# Do not force a crowded preferred band when a broad legal point may fit.
	if best_score > -INF:
		return best
	# Only extreme edited geometry can exhaust the legal rectangle. Keep the
	# established bounded fallback rather than creating an out-of-water object.
	return _bounded(Vector2(clampf(cast_min,left,right),minimum))

func _bounded(p: Vector2) -> Vector2:
	var x := clampf(p.x, game.tuning.left_water_limit, game.world_extent().x-game.tuning.right_edge_padding)
	var bounded:=Vector2(x, clampf(p.y, game.SURFACE + WORLD_MARGIN, game._cargo_ceiling(x)))
	return game.constrain_salvage(bounded,12.0) if game.is_ocean_region() else bounded

func _bobbing(i: int) -> Vector2:
	return game.течія_знахідок.offset(i,kind(i),elapsed,(game.tuning.random_spawn_positions or game.tuning.suspended_depth[i]>0.0))

func position(i: int) -> Vector2:
	var s: Site = sites[i]
	if s.stage == Stage.ARRIVING:
		var u := clampf(s.age/s.duration, 0, 1)
		var target := s.anchor + _bobbing(i)
		var flow := Vector2(2.1*sin(PI*u + float(i))*sin(PI*u), 0)
		return _ocean_visible_position(i,s.origin.lerp(target, smoothstep(0, 1, u)) + flow)
	if s.stage in [Stage.FALLING, Stage.FADING]:
		var t := clampf(s.age/s.duration, 0, 1)
		# Ease into and out of the silt without jumping when the diver returns to the dock.
		var sway := Vector2(sin(t*TAU+i)*sin(t*PI)*2.2, 0)
		var target := s.anchor
		return _ocean_visible_position(i,s.origin.lerp(target, smoothstep(0, 1, t))+sway)
	if s.stage == Stage.LOOSE:
		return _ocean_visible_position(i,s.anchor + _bobbing(i))
	return _ocean_visible_position(i,s.anchor) if game.is_ocean_region() else s.anchor

func visibility(i: int) -> float:
	var site := sites[i]
	if site.stage == Stage.EMPTY or site.stage == Stage.TOWED:
		return 0.0
	if site.stage == Stage.ARRIVING:
		return smoothstep(0, 1, site.age/site.duration)
	if site.stage == Stage.FADING:
		return 1.0 - smoothstep(0, 1, site.age/site.duration)
	return 1.0

func available(i: int) -> bool:
	return sites[i].stage == Stage.LOOSE

func take(i: int) -> bool:
	if not available(i):
		return false
	sites[i].stage = Stage.TOWED
	return true

## Read active material, independent of the stable spawn-slot identity.
func kind(i: int) -> int:
	return sites[i].material_kind

func land(i: int) -> bool:
	if sites[i].stage != Stage.TOWED:
		return false
	if game.tuning.random_spawn_positions:
		var site:=sites[i]
		if active_count()>active_limit():
			site.stage=Stage.EMPTY
			return true
		var vanished:=site.anchor
		site.losses_replaced=(site.losses_replaced+1)%MAX_SERIAL
		_reroll_material(i)
		site.anchor=_replacement_anchor(i,vanished)
		site.origin=site.anchor
		site.age=1.0
		site.duration=1.0
		site.stage=Stage.LOOSE
		return true
	# New arrival starts in the same reserved slot. Legacy over-cap saves
	# shrink toward the configured stock limit instead of perpetuating it.
	if active_count() > active_limit():
		sites[i].stage = Stage.EMPTY
	else:
		_start_loss_replacement(i)
		_reroll_material(i)
	return true

func _reroll_material(i: int) -> void:
	if game.is_ocean_region():
		sites[i].material_kind=_ocean_kind(i,sites[i].losses_replaced)
		return
	# The configured pool retains its existing weighted material distribution.
	# Independent deterministic draw from the saved layout and replacement generation.
	var pool: PackedInt32Array = game.tuning.spawn_kinds
	if pool.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout_seed, i, sites[i].losses_replaced, "landed_kind"])
	sites[i].material_kind = pool[rng.randi_range(0, pool.size()-1)]

func release(i: int, source: Vector2) -> void:
	var site := sites[i]
	if site.stage != Stage.TOWED:
		return
	_begin_fall(site, i, source)

func _begin_fall(site: Site, i: int, source: Vector2) -> void:
	site.stage = Stage.FALLING
	site.origin = _bounded(source)
	var drop := Vector2(sin(i * GOLDEN_PHASE) * DROP_SIDE_PX, game.tuning.loss_sink_distance)
	site.anchor = _bounded(site.origin + drop)
	site.age = 0.0
	site.duration = clampf(site.origin.distance_to(site.anchor) / game.tuning.lost_item_sink_speed, DROP_SECONDS_MIN, DROP_SECONDS_MAX)

func _begin_fading(site: Site) -> void:
	site.stage = Stage.FADING
	site.origin = site.anchor
	# The item continues its downward drift as it vanishes, unless the bed stops it.
	site.anchor = _bounded(site.origin + Vector2.DOWN * game.tuning.loss_sink_distance * 0.35)
	site.duration = game.tuning.loss_fade_seconds
	site.age = 0.0

func _replacement_anchor(i: int, vanished: Vector2) -> Vector2:
	var s := sites[i]
	if game.tuning.random_spawn_positions:
		return _random_anchor(i, s.losses_replaced, vanished)
	var home := _target(i, s.losses_replaced, true)
	var beginner: bool = i in game.tuning.shallow_drift_sites
	var cable: float = game.rules.effective("line", 0) if beginner else game.cable_limit
	var budget: float = game.rules.effective("time", 0) if beginner else game.dive_budget
	var cast_min: float = game.min_cast_x_for(cable)
	var cast_max: float = game.max_cast_x_for(cable)
	# A straight cast over the item leaves a real return margin on the starter timer.
	var depth_limit: float = minf(cable * 0.82, game.tuning.descend_entry_depth + game.tuning.sink_speed * budget * 0.46)
	var spread: float = maxf(game.tuning.loss_relocation, game.tuning.arrival_drift * 2.5)
	var avoid: float = spread + game.tuning.arrival_drift
	var first_side := 1.0 if (s.losses_replaced + i) % 2 else -1.0
	var best := Vector2.ZERO
	var best_score := -INF
	# Try the home area first; the farther candidates and cast limits also cover
	# ghosts released at their own berth or at the extreme left/right of the bay.
	for off: float in [0.0, first_side, -first_side, 2.0 * first_side, -2.0 * first_side, 4.0 * first_side, -4.0 * first_side]:
		var x := clampf(home.x + off * spread, cast_min, cast_max)
		var p := _bounded(Vector2(x, minf(home.y, game.SURFACE + depth_limit)))
		var clearance := INF
		for other in range(sites.size()):
			if other != i and sites[other].stage in [Stage.LOOSE, Stage.ARRIVING]:
				clearance = minf(clearance, p.distance_to(sites[other].anchor))
		var distance := p.distance_to(vanished)
		var score := minf(distance, avoid) + minf(clearance, game.tuning.pickup_radius)
		if score > best_score:
			best_score = score
			best = p
		if distance >= avoid and clearance >= game.tuning.pickup_radius:
			return p
	return best

func _start_loss_replacement(i: int) -> void:
	var s := sites[i]
	s.losses_replaced = (s.losses_replaced + 1) % MAX_SERIAL
	# Reuse the same reserved site for a landed or lost find. The loss path does not reroll material.
	# neither its serial, progress, nor the number of allocated sites is changed.
	var destination := _replacement_anchor(i, s.anchor)
	_animate_arrival(i, destination, s.losses_replaced)

func active_count() -> int:
	var occupied := 0
	for site in sites:
		if site.stage != Stage.EMPTY:
			occupied += 1
	return occupied

func active_limit() -> int:
	return mini(game.tuning.spawn_capacity, sites.size())

func _next_empty() -> int:
	if active_count() >= active_limit():
		return -1
	var any_empty: Array[int] = []
	var near_dock: Array[int] = []
	for i in range(sites.size()):
		if sites[i].stage != Stage.EMPTY:
			continue
		any_empty.append(i)
		if i in game.tuning.shallow_drift_sites:
			near_dock.append(i)
	if any_empty.is_empty():
		return -1
	# Starter vacancies are prioritized only until the configured quota
	# is reached; the remaining vacancies sample the whole legal water area.
	var favor_shallow: bool = serial%2==0
	var pool := near_dock if not near_dock.is_empty() and favor_shallow else any_empty
	if game.tuning.random_spawn_positions:
		var starter_occupied := 0
		var deep_empty: Array[int] = []
		for i in game.tuning.shallow_drift_sites:
			if sites[i].stage != Stage.EMPTY:
				starter_occupied += 1
		for i in any_empty:
			if i not in game.tuning.shallow_drift_sites:
				deep_empty.append(i)
		var quota := mini(game.tuning.starter_quota,active_limit())
		if starter_occupied<quota and not near_dock.is_empty():
			pool = near_dock
		elif not deep_empty.is_empty():
			pool = deep_empty
	if game.tuning.random_spawn_positions:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([layout_seed, serial, pool.size()])
		return pool[rng.randi_range(0, pool.size()-1)]
	return pool[(serial*3 + serial/2) % pool.size()]

func _start_arrival(i: int) -> void:
	serial = (serial+1) % MAX_SERIAL
	if game.is_ocean_region():sites[i].material_kind=_ocean_kind(i,serial)
	_animate_arrival(i, _target(i, serial, true), serial)

func _animate_arrival(i: int, destination: Vector2, generation: int) -> void:
	var s := sites[i]
	s.anchor = destination
	var side := -1.0 if (i + generation)%2 else 1.0
	var drift: float = game.tuning.arrival_drift
	s.origin = _bounded(s.anchor + Vector2(side*drift, -drift*.67))
	s.age = 0
	s.duration = game.tuning.emerge_seconds
	s.stage = Stage.ARRIVING

func tick(dt: float, rate_multiplier: float) -> void:
	if dt<=0:
		return
	elapsed += dt
	for i in range(sites.size()):
		var site := sites[i]
		if site.stage not in [Stage.ARRIVING, Stage.FALLING, Stage.FADING]:
			continue
		site.age = minf(site.age + dt, site.duration)
		if site.age < site.duration:
			continue
		match site.stage:
			Stage.FALLING:
				_begin_fading(site)
			Stage.FADING:
				# The outgoing instance is now fully transparent. Start the distant
				# incoming one at alpha zero on THIS tick, never two visible objects.
				_start_loss_replacement(i)
			Stage.ARRIVING:
				site.stage = Stage.LOOSE
	var vacancy := _next_empty()
	if vacancy < 0:
		progress = 0.0 # A full bay doesn't accrue an invisible backlog.
		return
	progress += dt * rate_multiplier / game.tuning.spawn_interval
	if progress >= 1:
		progress = fmod(progress,1.0)
		_start_arrival(vacancy)

func snapshot() -> Dictionary:
	var rows: Array = []
	for i in range(sites.size()):
		var s := sites[i]
		var stage := s.stage
		var anchor := s.anchor
		var origin := s.origin
		var age := s.age
		var duration := s.duration
		# Closing in mid-dive never silently banks cargo. Resume its free fall in the same patch of water.
		if stage == Stage.TOWED:
			stage = Stage.FALLING
			var tow_slot: int = game.carry.find(i)
			var attached: Vector2 = game.renderer._attachment(i, maxi(tow_slot,0)) if tow_slot >= 0 else game.hook
			var falling := Site.new()
			_begin_fall(falling, i, attached)
			origin = falling.origin
			anchor = falling.anchor
			age = 0.0
			duration = falling.duration
		rows.append({"stage":stage,"x":anchor.x,"y":anchor.y,"from_x":origin.x,"from_y":origin.y,"age":age,"duration":duration,"losses_replaced":s.losses_replaced,"kind":s.material_kind})
	var data := {"version":SNAPSHOT_VERSION,"layout_seed":layout_seed,"sites":rows,"progress":progress,"serial":serial,"elapsed":elapsed}
	if game.has_method("voyage_snapshot_metadata"):
		data.merge(game.voyage_snapshot_metadata(),true)
	if game.is_ocean_region():
		data["geography_version"]=7
		data["cargo_stock_version"]=CARGO_STOCK_VERSION
	return data

func _numeric(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _restore(data: Dictionary) -> bool:
	var entries: Variant = data.get("sites")
	var version: Variant = data.get("version")
	# JSON parses integral values as float; Array.has compares numeric types strictly.
	if not _numeric(version) or float(version) not in [float(LEGACY_DRIFT_VERSION), float(LEGACY_LOSS_VERSION), float(LEGACY_RANDOM_VERSION), float(SNAPSHOT_VERSION)]:
		return false
	if not entries is Array:
		return false
	var expands_legacy: bool = int(version) < LEGACY_RANDOM_VERSION and entries.size()==ORIGINAL_SITE_COUNT and sites.size()>ORIGINAL_SITE_COUNT
	var expands_ocean:bool=game.is_ocean_region() and entries.size()>=ORIGINAL_SITE_COUNT and entries.size()<sites.size()
	if entries.size()!=sites.size() and not expands_legacy and not expands_ocean:
		return false
	if int(version)>=LEGACY_RANDOM_VERSION:
		if not _numeric(data.get("layout_seed")) or float(data.layout_seed)!=float(int(data.layout_seed)) or int(data.layout_seed)<=0 or int(data.layout_seed)>MAX_LAYOUT_SEED:
			return false
	for field in ["progress","serial","elapsed"]:
		if not _numeric(data.get(field)):
			return false
	if float(data.progress)<0 or float(data.progress)>=1 or float(data.elapsed)<0 or int(data.serial)<0 or int(data.serial)>=MAX_SERIAL:
		return false
	var restored: Array[Site] = []
	for record in entries:
		if not record is Dictionary:
			return false
		for key in SAVE_FIELDS:
			if not _numeric(record.get(key)):
				return false
		var site := Site.new()
		var material: Variant = record.get("kind") if int(version)==SNAPSHOT_VERSION else game.tuning.spawn_kinds[restored.size()]
		if not _numeric(material) or float(material)!=float(int(material)) or int(material)<0 or int(material)>=game.tuning.item_prices.size():
			return false
		site.material_kind = int(material)
		if not game.is_ocean_region() and Catalog.is_cargo(site.material_kind):return false
		site.stage = int(record.stage)
		if site.stage not in [Stage.EMPTY,Stage.LOOSE,Stage.ARRIVING,Stage.SETTLED,Stage.FALLING,Stage.IN_CURRENT,Stage.FADING] or float(site.stage)!=float(record.stage):
			return false
		site.anchor = Vector2(record.x,record.y)
		site.origin = Vector2(record.from_x,record.from_y)
		site.age = float(record.age)
		site.duration = float(record.duration)
		if site.anchor.distance_to(_bounded(site.anchor))>.1 or site.origin.distance_to(_bounded(site.origin))>.1 or site.duration<=0 or site.age<0 or site.age>site.duration:
			return false
		var generation: Variant = record.get("losses_replaced", 0)
		if not _numeric(generation) or float(generation) != float(int(generation)) or int(generation) < 0 or int(generation) >= MAX_SERIAL:
			return false
		site.losses_replaced = int(generation)
		# Migrate an old resting/ascending object from its saved visible position,
		# never snap it to the old or new berth and never touch docked inventory.
		if site.stage == Stage.SETTLED:
			_begin_fading(site)
		elif site.stage == Stage.IN_CURRENT:
			var i := restored.size()
			var t := clampf(site.age / site.duration, 0, 1)
			var bob := Vector2.ZERO
			if game.tuning.suspended_depth[i] > 0.0:
				bob = Vector2(sin(float(data.elapsed)*.81+i)*1.4, sin(float(data.elapsed)*1.17+i)*1.15)
			var side := Vector2(sin(t*TAU+i)*sin(t*PI)*2.2, 0)
			site.anchor = _bounded(site.origin.lerp(site.anchor + bob, smoothstep(0, 1, t)) + side)
			_begin_fading(site)
		restored.append(site)
	# Legacy ten-slot saves retain every occupied, empty or in-flight identity.
	# Newly introduced sites can appear without changing earned inventory or old rows.
	if expands_legacy or expands_ocean:
		for i in range(restored.size(), sites.size()):
			var extra:=sites[i]
			if expands_ocean:extra.stage=Stage.EMPTY
			restored.append(extra)
	sites=restored
	if expands_legacy and not expands_ocean:
		for i in range(ORIGINAL_SITE_COUNT, sites.size()):
			sites[i].anchor = _target(i, 0, false)
			sites[i].origin = sites[i].anchor
	progress = float(data.progress)
	serial = int(data.serial)
	elapsed = float(data.elapsed)
	return true
