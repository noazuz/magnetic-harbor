extends RefCounted
const Catalog = preload("res://scripts/salvage_catalog.gd")
const Ground = preload("res://scripts/loot_ground_profile.gd")
const Tutorial = preload("res://scripts/tutorial_progress.gd")
const GROUNDED_CHANCE := .10
const SPAWN_COOLDOWN_SECONDS:=30.0
const SPAWN_ZONE_SIZE:=48.0
const SPAWN_ZONE_RADIUS:=48.0
const WATER_DISTRIBUTION_VERSION:=2
const CARGO_STOCK_VERSION:=15
const OCEAN_GEOGRAPHY_VERSION:=8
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
	var grounded := false
	# Hazard-loosened cargo keeps the exact same identity, and its fall ends
	# as a visible loose object rather than the normal snap-loss fade.
	var hazard_drop := false
	var pickup_after := 0.0
	# Currents are fixed in space: re-sample only after the anchor moves.
	var flow_anchor := Vector2.INF
	var flow := 0.0

var game
var sites: Array[Site] = []
var progress := 0.0
var serial := 0
var elapsed := 0.0
var active := false
var layout_seed := 0
const Currents=preload("res://scripts/ocean_currents.gd")
var current_field := Currents.new()
# One transaction remembers every original caught anchor until its final land.
var _landing_sources:Array[Vector2]=[]
# Sparse bounded spatial cells, using active region simulation time only.
var _spawn_cooldowns:Dictionary={}
var _deferred_replacements:Dictionary={}
var _next_cooldown_prune:=0.0
var _ignore_spawn_cooldown:=false
var _building_initial:=false
var _distribution_version:=WATER_DISTRIBUTION_VERSION
var _redistribution_band:=Vector2.ZERO
var _redistribution_columns:=Vector2.ZERO

func _spawn_zone(point:Vector2)->Vector2i:
	return Vector2i(floori(point.x/SPAWN_ZONE_SIZE),floori(point.y/SPAWN_ZONE_SIZE))

func _spawn_allowed(point:Vector2)->bool:
	if point==Vector2.INF:return false
	return _ignore_spawn_cooldown or float(_spawn_cooldowns.get(_spawn_zone(point),0.0))<=elapsed

func _remember_spawn_area(point:Vector2)->void:
	if point==Vector2.INF:return
	var center:=_spawn_zone(point)
	var expiry:=elapsed+SPAWN_COOLDOWN_SECONDS
	# Cover every cell intersecting a real local radius, including across
	# cell borders. Moving one pixel across a grid edge cannot evade it.
	for y in range(center.y-1,center.y+2):
		for x in range(center.x-1,center.x+2):
			var key:=Vector2i(x,y)
			var first:=Vector2(key)*SPAWN_ZONE_SIZE
			var last:=first+Vector2.ONE*SPAWN_ZONE_SIZE
			if point.distance_squared_to(point.clamp(first,last))>SPAWN_ZONE_RADIUS*SPAWN_ZONE_RADIUS:continue
			_spawn_cooldowns[key]=maxf(float(_spawn_cooldowns.get(key,0.0)),expiry)

func _prune_spawn_areas()->void:
	if elapsed<_next_cooldown_prune:return
	_next_cooldown_prune=elapsed+1.0
	for key in _spawn_cooldowns.keys():
		if float(_spawn_cooldowns[key])<=elapsed:_spawn_cooldowns.erase(key)

func _next_spawn_retry()->float:
	var due:=INF
	for expiry in _spawn_cooldowns.values():
		if float(expiry)>elapsed:due=minf(due,float(expiry))
	return elapsed+1.0 if due==INF else due+.001

func _reserved_count()->int:
	return active_count()+_deferred_replacements.size()

func _defer_replacement(i:int,source:Vector2,animate:bool)->void:
	var site:=sites[i]
	site.stage=Stage.EMPTY
	site.grounded=false
	site.origin=site.anchor
	site.age=0.0
	site.duration=1.0
	_deferred_replacements[i]={"source":source,"animate":animate,"retry":_next_spawn_retry()}

func _place_replacement(i:int,source:Vector2,_animate:bool)->bool:
	var destination:=_replacement_anchor(i,source)
	# No blocked-zone or geometrically invalid fallback. The receipt was
	# already earned; reserve the empty stable identity until legal.
	if not _spawn_allowed(destination):
		_defer_replacement(i,source,true)
		return false
	_deferred_replacements.erase(i)
	# Banking is immediate, but a newly placed find always begins its
	# existing reveal. Older pending snapshots may have animate=false;
	# that legacy flag can never bypass the reveal after placement.
	_animate_arrival(i,destination,sites[i].losses_replaced)
	return true

func _retry_deferred_replacements()->void:
	# At most one expensive placement search per simulation step.
	for i in _deferred_replacements.keys():
		var pending:Dictionary=_deferred_replacements[i]
		if elapsed<float(pending.retry):continue
		if active_count()>=active_limit():
			_deferred_replacements.erase(i)
		else:
			_place_replacement(i,pending.source,bool(pending.animate))
		break


func bind(owner_game, saved: Dictionary) -> void:
	game = owner_game
	_landing_sources.clear()
	_spawn_cooldowns.clear()
	_deferred_replacements.clear()
	_ignore_spawn_cooldown=false
	_next_cooldown_prune=0.0
	_distribution_version=WATER_DISTRIBUTION_VERSION
	_redistribution_band=Vector2.ZERO
	_redistribution_columns=Vector2.ZERO
	_building_initial=true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	layout_seed = rng.randi_range(1, MAX_LAYOUT_SEED)
	if _numeric(saved.get("layout_seed")):
		var candidate_seed := int(saved.layout_seed)
		if candidate_seed > 0 and candidate_seed <= MAX_LAYOUT_SEED:
			layout_seed = candidate_seed
	# Uses the same already-persisted independent region seed; Harbor has no field.
	current_field.configure(game.collision_region if game.is_ocean_region() else null,layout_seed,game.world_extent())
	var seeded := 0
	var initial_ids := _initial_sites()
	for i in range(game.tuning.spawn_kinds.size()):
		var site := Site.new()
		site.material_kind = _ocean_kind(i,0) if game.is_ocean_region() else game.tuning.spawn_kinds[i]
		site.anchor = _target(i, 0, false)
		site.origin = site.anchor
		_mark_ground(i,site)
		if i in initial_ids and seeded < game.tuning.spawn_capacity:
			site.stage = Stage.LOOSE
			seeded += 1
		sites.append(site)
	_building_initial=false
	active = true
	if not saved.is_empty():
		if not _restore(_migrate_region_geometry(saved)):
			push_warning("Water layout changed or its snapshot was invalid; dock inventory was not reset.")
		else:
			if game.is_ocean_region() and game.collision_region.лише_вантаж:_retire_scrap()
			if game.is_ocean_region():
				var prior_cargo_version:=int(saved.get("cargo_stock_version",0))
				if prior_cargo_version<CARGO_STOCK_VERSION:
					_ignore_spawn_cooldown=true
					_migrate_decor_clearance()
					_ignore_spawn_cooldown=false
			if _distribution_version<WATER_DISTRIBUTION_VERSION:
				_rebalance_legacy_distribution()
			if game.is_ocean_region():_fill_ocean_capacity()
	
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
	var occupied:=_reserved_count()
	for i in range(sites.size()):
		if occupied>=active_limit():break
		var site:=sites[i]
		if site.stage!=Stage.EMPTY or _deferred_replacements.has(i):continue
		site.material_kind=_ocean_kind(i,site.losses_replaced)
		var destination:=_ocean_anchor(i,site.losses_replaced)
		if not _spawn_allowed(destination):continue
		_animate_arrival(i,destination,site.losses_replaced)
		occupied+=1

## Voyages from before this water was free of harbor scrap: each such item
## becomes cargo in the very same place.
func _retire_scrap() -> void:
	for i in range(sites.size()):
		var site:=sites[i]
		if Catalog.is_cargo(site.material_kind):continue
		site.material_kind=_ocean_kind(i,site.losses_replaced)
		if not site.grounded:continue
		_mark_ground(i,site)
		if not site.grounded:
			site.anchor=_bounded(site.anchor)
			site.origin=site.anchor

func _placement_kind(index:int) -> int:
	return sites[index].material_kind if index<sites.size() else (_ocean_kind(index,0) if game.is_ocean_region() else int(game.tuning.spawn_kinds[index]))

func is_grounded(index:int) -> bool:
	return index>=0 and index<sites.size() and sites[index].grounded

func _mark_ground(index:int,site:Site) -> void:
	site.grounded=game.tuning.random_spawn_positions and not _is_starter(index) and Ground.contact(game,site.material_kind,site.anchor)

## A positive smooth density curve: every eligible depth remains possible.
## Ordinary finds never appear directly under the waterline. Depth scales
## slightly with region size, but does not consume the upper water column.
func _open_water_minimum()->float:
	var depth:float=maxf(0.0,float(game.world_extent().y)-game.SURFACE)
	return game.SURFACE+clampf(depth*.055,72.0,118.0)

func _starter_water_minimum(high:float,vanished:Vector2)->float:
	# Starter gear's real safe return range has priority over visual depth.
	# Upgraded starter replacements can use the ordinary submerged floor.
	var floor:float=game.SURFACE+WORLD_MARGIN+PLACEMENT_MARGIN
	var desired:float=game.SURFACE+maxf(56.0,game.tuning.descend_entry_depth*.70)
	if vanished!=Vector2.INF and game.ledger!=null and game.ledger.upgrade_level("line")>0:
		desired=maxf(desired,_open_water_minimum())
	return clampf(minf(desired,high-14.0),floor,maxf(floor,high))

func _dispersion_radius()->float:
	var size:Vector2=Vector2(game.world_extent())
	return clampf(minf(size.x,size.y)*.20,104.0,245.0)

func _dispersion_weight(point:Vector2,index:int,radius:float)->float:
	# Smooth local occupancy, no fixed grids/shelves or recurring positions.
	# Starter slots are deliberately reserved for earned gear and should
	# not force the general stock to the far/deep end.
	var crowd:=0.0
	for other in range(sites.size()):
		var site:=sites[other]
		var d:float=point.distance_to(site.anchor)
		if d>=radius or other==index or site.stage==Stage.EMPTY or site.stage==Stage.TOWED or _is_starter(other):continue
		crowd+=1.0-d/radius
	return _crowding_weight(crowd)

func _crowding_weight(crowd:float)->float:
	return 1.0/(1.0+crowd*.85)

func _depth_band_for_distribution(point:Vector2,low:float,high:float)->int:
	return clampi(floori((point.y-low)/maxf(1.0,high-low)*3.0),0,2)

func _column_for_distribution(point:Vector2,left:float,right:float)->int:
	return clampi(floori((point.x-left)/maxf(1.0,right-left)*3.0),0,2)

func _move_existing_loose(index:int,band:Vector2=Vector2.ZERO,columns:Vector2=Vector2.ZERO)->bool:
	var site:=sites[index]
	var old:=site.anchor
	_redistribution_band=band
	_redistribution_columns=columns
	var destination:=_random_anchor(index,site.losses_replaced,old)
	_redistribution_band=Vector2.ZERO
	_redistribution_columns=Vector2.ZERO
	if destination==Vector2.INF or not _spawn_allowed(destination):return false
	site.anchor=destination
	site.origin=destination
	_mark_ground(index,site)
	_remember_spawn_area(destination)
	return true

func _rebalance_legacy_distribution()->void:
	# A one-time policy migration moves only visible loose finds needing
	# redistribution; earned stock, kinds, IDs, serials and in-flight
	# objects keep their saved state. Current cooldowns remain authoritative.
	if not game.tuning.random_spawn_positions:
		_distribution_version=WATER_DISTRIBUTION_VERSION
		return
	var low:=_open_water_minimum()
	var high:float=maxf(low+3.0,float(game.world_extent().y)-WORLD_MARGIN)
	var step:float=(high-low)/3.0
	var bands:Array=[[],[],[]]
	var affected:Array[int]=[]
	var starters:Array[int]=[]
	var total:=0
	for i in range(sites.size()):
		var site:=sites[i]
		if site.stage!=Stage.LOOSE:continue
		if _is_starter(i):
			if site.anchor.y<game.SURFACE+45.0 and game.tutorial_stage()==Tutorial.Stage.COMPLETE:starters.append(i)
			continue
		total+=1
		if site.anchor.y<low:
			affected.append(i)
		else:
			bands[_depth_band_for_distribution(site.anchor,low,high)].append(i)
	# Remove only the excess of any oversupplied depth third (usually the
	# old lower wreck band). Prefer moving the most crowded nearby finds.
	var cap:=maxi(2,ceili(float(total)*.44))
	for band in range(3):
		while bands[band].size()>cap:
			var chosen:=-1
			var weight:=INF
			for i in bands[band]:
				var w:=_dispersion_weight(sites[i].anchor,i,_dispersion_radius())
				if w<weight:
					weight=w
					chosen=i
			if chosen<0:break
			bands[band].erase(chosen)
			affected.append(chosen)
	var complete:=true
	for i in affected:
		var least:=0
		for k in range(1,3):
			if bands[k].size()<bands[least].size():least=k
		var target_band:=Vector2(low+float(least)*step,low+float(least+1)*step)
		var moved:=_move_existing_loose(i,target_band)
		if not moved:moved=_move_existing_loose(i)
		if moved:
			bands[_depth_band_for_distribution(sites[i].anchor,low,high)].append(i)
		else:
			complete=false
			bands[_depth_band_for_distribution(sites[i].anchor,low,high)].append(i)
	# A wreck-side cluster can occupy several depth bands while all being
	# in the same horizontal third. Rebalance only an actual excess, and
	# pick random legal water throughout the least-populated side.
	var left:float=game.tuning.left_water_limit
	var right:float=float(game.world_extent().x)-game.tuning.right_edge_padding
	var column_step:float=(right-left)/3.0
	var columns:Array=[[],[],[]]
	for i in range(sites.size()):
		if sites[i].stage==Stage.LOOSE and not _is_starter(i):
			columns[_column_for_distribution(sites[i].anchor,left,right)].append(i)
	var column_cap:=maxi(2,ceili(float(total)*.48))
	for column in range(3):
		while columns[column].size()>column_cap:
			var chosen:=-1
			var weight:=INF
			for i in columns[column]:
				var w:=_dispersion_weight(sites[i].anchor,i,_dispersion_radius())
				if w<weight:
					weight=w
					chosen=i
			if chosen<0:break
			var least:=-1
			for k in range(3):
				if k==column:continue
				if least<0 or columns[k].size()<columns[least].size():least=k
			if least<0:break
			var target:=Vector2(left+float(least)*column_step,left+float(least+1)*column_step)
			var moved:=_move_existing_loose(chosen,Vector2.ZERO,target)
			if not moved:
				var alternate:=3-column-least
				target=Vector2(left+float(alternate)*column_step,left+float(alternate+1)*column_step)
				moved=_move_existing_loose(chosen,Vector2.ZERO,target)
			if not moved:
				complete=false
				break
			columns[column].erase(chosen)
			columns[_column_for_distribution(sites[chosen].anchor,left,right)].append(chosen)
	for i in starters:
		if not _move_existing_loose(i):complete=false
	# If a still-hot area temporarily prevents a legal move, preserve the
	# old visible find and retry policy migration on a later slot reload.
	if complete:_distribution_version=WATER_DISTRIBUTION_VERSION

func _depth_accept(rng:RandomNumberGenerator,y:float,low:float,high:float) -> bool:
	var depth:=clampf((y-low)/maxf(1.0,high-low),0.0,1.0)
	return rng.randf()<.80+.20*depth

## Replacement-only exclusion. Ordinary stock moves a meaningful map
## distance; starter identities keep their established basic-gear reach
## while rotating between sufficiently separated portions of that zone.
func _replacement_gear(id:String,vanished:Vector2)->float:
	# Keep a fresh starter genuinely basic-gear reachable; only replacement
	# can use earned upgrades. Debug line/time are intentionally not used.
	var level:int=0
	if vanished!=Vector2.INF and game.ledger!=null:
		level=game.ledger.upgrade_level(id)
	return game.rules.effective(id,level)

func _replacement_distance(point:Vector2,vanished:Vector2)->float:
	if vanished==Vector2.INF:return INF
	var distance:=point.distance_to(vanished)
	for source in _landing_sources:
		distance=minf(distance,point.distance_to(source))
	return distance

func _remember_landing_sources()->void:
	if not _landing_sources.is_empty():return
	for site in sites:
		if site.stage==Stage.TOWED:
			_landing_sources.append(site.anchor)
			_remember_spawn_area(site.anchor)

func _complete_landing_source_batch()->void:
	for site in sites:
		if site.stage==Stage.TOWED:return
	_landing_sources.clear()

func _replacement_gap(index:int,vanished:Vector2)->float:
	var base:float=game.tuning.loss_relocation+game.tuning.arrival_drift
	if vanished==Vector2.INF:return base
	if _is_starter(index):
		var cable:float=_replacement_gear("line",vanished)
		var width:float=game.max_cast_x_for(cable)-game.min_cast_x_for(cable)
		if game.ledger==null or game.ledger.upgrade_level("line")==0:
			return maxf(base,minf(game.tuning.pickup_radius*6.0,width*.46))
		return maxf(base,minf(maxf(game.tuning.pickup_radius*8.0,width*.35),width*.55))
	var size:Vector2=Vector2(game.world_extent())
	return maxf(base,maxf(size.x*.14,size.y*.12))

func _replacement_depth_target(vanished:Vector2,low:float,high:float)->float:
	if vanished==Vector2.INF:return low
	var depth_range:=maxf(0.0,high-low)
	# The shared underwater minimum already protects the surface.
	# A very shallow source has a small extra downwards preference, and
	# a deep source can refill the upper-middle water rather than forever
	# concentrating all stock around the bottom wreck.
	if vanished.y<=low+depth_range*.18:return low+depth_range*.10
	return low

func _placement_relocation_score(point:Vector2,vanished:Vector2,separation:float,low:float,high:float)->float:
	if vanished==Vector2.INF:return separation
	var distance:=_replacement_distance(point,vanished)
	# The best legal candidate remains available when a designed narrow
	# region cannot satisfy both preferred distance and preferred depth.
	var far_bonus:=minf(distance,separation*1.5)
	var depth_penalty:=maxf(0.0,_replacement_depth_target(vanished,low,high)-point.y)
	return (10000.0 if distance>=separation else 0.0)+far_bonus-depth_penalty*.30

func _ground_anchor(index:int,rng:RandomNumberGenerator,low:float,high:float,vanished:Vector2) -> Vector2:
	var left:float=game.tuning.left_water_limit+12.0
	var right:float=game.world_extent().x-game.tuning.right_edge_padding-12.0
	var desired:float=game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	var separation:float=_replacement_gap(index,vanished)
	var kind:=_placement_kind(index)
	for attempt in range(32):
		var x:=rng.randf_range(left,right)
		var ground_y:=Ground.floor_y(game,kind,x)
		var shelf:bool=game.is_ocean_region() and rng.randf()<.28
		var start:=rng.randf_range(low,maxf(low,minf(high,ground_y)))
		var p:=Ground.settle(game,kind,x,start,shelf)
		if not _spawn_allowed(p) or p.y<low or p.y>high or not Ground.contact(game,kind,p):continue
		if not _depth_accept(rng,p.y,low,high) or rng.randf()>_dispersion_weight(p,index,_dispersion_radius()):continue
		if game.is_ocean_region():
			if not game.collision_region.decor_clear(p,_loot_half(index)) or _ocean_loot_overlap(index,p):continue
		elif game.has_method("treasure_anchor") and not game.treasure_recovered and p.distance_to(game.treasure_anchor())<26.0:continue
		if vanished!=Vector2.INF and (_replacement_distance(p,vanished)<separation or p.y<_replacement_depth_target(vanished,low,high)):continue
		var clearance:=INF
		for other in range(sites.size()):
			if other!=index and sites[other].stage not in [Stage.EMPTY,Stage.TOWED]:
				clearance=minf(clearance,p.distance_to(sites[other].anchor))
		if clearance>=desired:return p
	return Vector2.INF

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
	return point.y<=game._cargo_ceiling(point.x)-PLACEMENT_MARGIN-half.y and game.collision_region.decor_clear(point,half) and point.distance_to(game.constrain_salvage(point,radius))<.01

func _ocean_loot_overlap(index:int,point:Vector2,only:Array[int]=[]) -> bool:
	var half:=_loot_half(index)+Vector2(8.0,4.0)
	var rect:=Rect2(point-half,half*2.0)
	var tallest:float=half.y+game.collision_region.tallest_loot_half()+4.0
	for other in range(sites.size()):
		var site:=sites[other]
		if absf(site.anchor.y-point.y)>tallest or other==index or site.stage==Stage.EMPTY or site.stage==Stage.TOWED:continue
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
		if (not Ground.contact(game,site.material_kind,site.anchor) if site.grounded else not _ocean_spawn_clear(i,site.anchor)) or (not accepted.is_empty() and _ocean_loot_overlap(i,site.anchor,accepted)):
			var prior_delta:=site.origin-site.anchor
			var old_anchor:=site.anchor
			site.anchor=_ocean_anchor(i,site.losses_replaced,old_anchor)
			_mark_ground(i,site)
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
	if not game.is_ocean_region() or int(saved.get("geography_version",1))>=OCEAN_GEOGRAPHY_VERSION:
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
					var mapped_y:float=game.collision_region.remap_legacy_depth(float(row[pair[1]]))
					var p:=_bounded(Vector2(x,mapped_y))
					row[pair[0]]=p.x
					row[pair[1]]=p.y
	result["geography_version"]=OCEAN_GEOGRAPHY_VERSION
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
## legal water area; density rises smoothly with depth. A modest separate
## contact branch chooses random actual submerged ground or shelves.
func _open_water_anchor(index:int,generation:int,vanished:Vector2=Vector2.INF) -> Vector2:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([layout_seed,index,generation,vanished!=Vector2.INF,"uniform_full_water_v6"])
	var half:=_spawn_half(index)
	var low:float=maxf(_open_water_minimum(),game.SURFACE+half.y+2.0)
	var high:float=float(game.world_extent().y)-WORLD_MARGIN
	if _redistribution_band.y>_redistribution_band.x:
		low=maxf(low,_redistribution_band.x)
		high=minf(high,_redistribution_band.y)
	if high<=low:return Vector2.INF
	if _redistribution_band==Vector2.ZERO and _redistribution_columns==Vector2.ZERO and rng.randf()<GROUNDED_CHANCE:
		var grounded:=_ground_anchor(index,rng,low,high,vanished)
		if grounded!=Vector2.INF:return grounded
	var desired:float=game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	var separation:float=_replacement_gap(index,vanished)
	var left:float=game.tuning.left_water_limit
	var right:float=game.world_extent().x-game.tuning.right_edge_padding
	if _redistribution_columns.y>_redistribution_columns.x:
		left=maxf(left,_redistribution_columns.x)
		right=minf(right,_redistribution_columns.y)
	if right<=left:return Vector2.INF
	var best:=Vector2.INF
	var best_score:float=-INF
	# The stock does not move during one search, so list the neighbours once.
	var neighbours:=PackedVector2Array()
	var crowding:=PackedVector2Array()
	for other in range(sites.size()):
		var site:=sites[other]
		if other==index or site.stage==Stage.EMPTY:continue
		neighbours.append(site.anchor)
		if site.stage!=Stage.TOWED and not _is_starter(other):crowding.append(site.anchor)
	var radius:=_dispersion_radius()
	var depth_target:=_replacement_depth_target(vanished,low,high)
	for attempt in range(maxi(256,game.tuning.placement_attempts*4)):
		var p:=Vector2(rng.randf_range(left,right),rng.randf_range(low,high))
		if not _spawn_allowed(p) or not _ocean_spawn_clear(index,p) or _ocean_loot_overlap(index,p):continue
		if not _depth_accept(rng,p.y,low,high):continue
		var clearance:float=INF
		for anchor in neighbours:
			clearance=minf(clearance,p.distance_to(anchor))
		var loss_distance:float=_replacement_distance(p,vanished)
		var crowd:=0.0
		for anchor in crowding:
			var d:float=p.distance_to(anchor)
			if d<radius:crowd+=1.0-d/radius
		var spread:=_crowding_weight(crowd)
		var score:float=minf(clearance,desired)+_placement_relocation_score(p,vanished,separation,low,high)+spread*desired*.45
		if score>best_score:
			best_score=score
			best=p
		if clearance>=desired and loss_distance>=separation and p.y>=depth_target and rng.randf()<=spread:return p
	if best!=Vector2.INF:return best
	# Very restrictive authored profiles: keep a random valid water point
	# within actual water instead of spawning into solid rock.
	for attempt in range(100):
		var y:=rng.randf_range(low,high)
		var span:Vector2=game.ocean_water_span(y,_spawn_radius(index))
		span.x=maxf(span.x,left)
		span.y=minf(span.y,right)
		if span.x>=span.y:continue
		var p:=Vector2(rng.randf_range(span.x,span.y),y)
		if not _spawn_allowed(p) or not _ocean_spawn_clear(index,p) or _ocean_loot_overlap(index,p):continue
		if vanished==Vector2.INF:return p
		var score:=_placement_relocation_score(p,vanished,separation,low,high)
		if score>best_score:
			best_score=score
			best=p
		if _replacement_distance(p,vanished)>=separation and p.y>=_replacement_depth_target(vanished,low,high):return p
	if best!=Vector2.INF:return best
	# Only degenerate user-edited profile reaches this final safe fallback.
	return Vector2.INF if not _building_initial and not _ignore_spawn_cooldown else _bounded(Vector2(float(game.world_extent().x)*.5,low))

## The three old starter scraps retain the proven basic-gear time/rope
## safety and actual reachable cast controls. Cargo is not part of this pool.
func _ocean_anchor(index:int,generation:int,vanished:Vector2=Vector2.INF) -> Vector2:
	if not _is_starter(index):return _open_water_anchor(index,generation,vanished)
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([layout_seed,index,generation,vanished!=Vector2.INF,"ocean_band"])
	var profile=game.collision_region
	var cable:float=_replacement_gear("line",vanished)
	var budget:float=_replacement_gear("time",vanished)
	var steer:float=_replacement_gear("speed",vanished)
	var reel:float=_replacement_gear("reel",vanished)
	var cast_min:float=game.min_cast_x_for(cable)
	var cast_max:float=game.max_cast_x_for(cable)
	var pivot:Vector2=game.pulley_anchor
	var payout:float=cable+maxf(pivot.distance_to(Vector2(cast_min,game.SURFACE)),pivot.distance_to(Vector2(cast_max,game.SURFACE)))
	var lift_speed:float=minf(game.tuning.reel_speed,game.rig.physics.lift_speed)*reel
	var sink_speed:float=game.tuning.sink_speed*(1.0-game.rig.physics.buoyancy_fraction)
	var minimum:float=game.SURFACE+WORLD_MARGIN+PLACEMENT_MARGIN
	var safe_depth:float=minf(game.tuning.descend_entry_depth+sink_speed*budget*profile.starter_time_fraction,payout-24.0)
	var depth_cap:float=profile.starter_depth_limit
	if vanished!=Vector2.INF and game.ledger!=null and (game.ledger.upgrade_level("line")>0 or game.ledger.upgrade_level("time")>0):depth_cap=maxf(depth_cap,safe_depth*.92)
	var high:float=minf(game.SURFACE+safe_depth,game.SURFACE+depth_cap)
	minimum=_starter_water_minimum(high,vanished)
	var low:float=minf(high,maxf(minimum,game.SURFACE+game.tuning.descend_entry_depth*.70))
	var desired:float=game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	var separation:float=_replacement_gap(index,vanished)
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
			if not _spawn_allowed(p) or not _ocean_spawn_clear(index,p) or _ocean_loot_overlap(index,p):continue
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
			var loss_distance:float=_replacement_distance(p,vanished)
			var score:float=minf(clearance,desired)+_placement_relocation_score(p,vanished,separation,band_low,high)
			if score>best_score:
				best_score=score
				best=p
			if clearance>=desired and loss_distance>=separation and p.y>=_replacement_depth_target(vanished,band_low,high):return p
		if best_score>-INF:return best
	return Vector2.INF if not _building_initial and not _ignore_spawn_cooldown else _bounded(Vector2(cast_min,minimum))

## The original harbor's nonstarter stock now also fills its entire
## legally submerged rectangle, not just the reach/bottom-right band.
func _harbor_open_anchor(index:int,generation:int,vanished:Vector2=Vector2.INF) -> Vector2:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([layout_seed,index,generation,vanished!=Vector2.INF,"harbor_full_water"])
	var low:float=_open_water_minimum()
	var left:float=game.tuning.left_water_limit
	var right:float=float(game.world_extent().x)-game.tuning.right_edge_padding
	if _redistribution_columns.y>_redistribution_columns.x:
		left=maxf(left,_redistribution_columns.x)
		right=minf(right,_redistribution_columns.y)
	if right<=left:return Vector2.INF
	var high:float=float(game.world_extent().y)-WORLD_MARGIN
	if _redistribution_band.y>_redistribution_band.x:
		low=maxf(low,_redistribution_band.x)
		high=minf(high,_redistribution_band.y)
	if high<=low:return Vector2.INF
	if _redistribution_band==Vector2.ZERO and _redistribution_columns==Vector2.ZERO and rng.randf()<GROUNDED_CHANCE:
		var grounded:=_ground_anchor(index,rng,low,high,vanished)
		if grounded!=Vector2.INF:return grounded
	var desired:float=game.tuning.pickup_radius*game.tuning.spawn_separation_factor
	var separation:float=_replacement_gap(index,vanished)
	var best:=Vector2.INF
	var best_score:float=-INF
	for i in range(maxi(200,game.tuning.placement_attempts*3)):
		var point:=Vector2(rng.randf_range(left,right),rng.randf_range(low,high))
		if not _spawn_allowed(point) or point.y>game._cargo_ceiling(point.x)-PLACEMENT_MARGIN:continue
		if not _depth_accept(rng,point.y,low,high):continue
		if game.has_method("treasure_anchor") and not game.treasure_recovered and point.distance_to(game.treasure_anchor())<26.0:continue
		var clearance:float=INF
		for j in range(sites.size()):
			if j!=index and sites[j].stage!=Stage.EMPTY and sites[j].stage!=Stage.TOWED:
				clearance=minf(clearance,point.distance_to(sites[j].anchor))
		var distance:float=_replacement_distance(point,vanished)
		if clearance<game.tuning.pickup_radius:continue
		var spread:float=_dispersion_weight(point,index,_dispersion_radius())
		var score:float=minf(clearance,desired)+_placement_relocation_score(point,vanished,separation,low,high)+spread*desired*.45
		if score>best_score:
			best_score=score
			best=point
		if clearance>=desired and distance>=separation and point.y>=_replacement_depth_target(vanished,low,high) and rng.randf()<=spread:return point
	if best!=Vector2.INF:return best
	return Vector2.INF if not _building_initial and not _ignore_spawn_cooldown else _bounded(Vector2(left,low))

func _random_anchor(index: int, generation: int, vanished: Vector2 = Vector2.INF) -> Vector2:
	if game.is_ocean_region():return _ocean_anchor(index,generation,vanished)
	if index not in game.tuning.shallow_drift_sites:return _harbor_open_anchor(index,generation,vanished)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout_seed, index, generation, vanished != Vector2.INF])
	var beginner: bool = index in game.tuning.shallow_drift_sites
	var cable: float = _replacement_gear("line",vanished) if beginner else game.rules.effective("line",game.rules.cap("line"))
	var budget: float = _replacement_gear("time",vanished) if beginner else game.rules.effective("time",game.rules.cap("time"))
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
	minimum=_starter_water_minimum(rectangle_bottom,vanished)
	var prefer_bottom: bool = not beginner and rng.randf() < game.tuning.bottom_right_spawn_weight
	var bottom_start: float = lerpf(game.tuning.left_water_limit,game.world_extent().x-game.tuning.right_edge_padding,game.tuning.bottom_right_start_fraction)
	var desired: float = game.tuning.pickup_radius * game.tuning.spawn_separation_factor
	var separation: float = _replacement_gap(index,vanished)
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
			if not _spawn_allowed(point) or point.y < low or point.y > maximum or maximum < minimum:
				continue
			# Valid points are uniform in the legal area, conditional on the
			# occupied-site exclusion discs and old-location clearance.
			var clearance := INF
			for other in range(sites.size()):
				if other != index and sites[other].stage in [Stage.LOOSE,Stage.ARRIVING]:
					clearance = minf(clearance,point.distance_to(sites[other].anchor))
			var loss_distance: float = _replacement_distance(point,vanished)
			var score := minf(clearance,desired)+_placement_relocation_score(point,vanished,separation,low,maximum)
			if score > best_score:
				best_score = score
				best = point
			if clearance >= desired and loss_distance >= separation and point.y>=_replacement_depth_target(vanished,low,maximum):
				return point
		# Do not force a crowded preferred band when a broad legal point may fit.
	if best_score > -INF:
		return best
	# Only extreme edited geometry can exhaust the legal rectangle. Keep the
	# established bounded fallback rather than creating an out-of-water object.
	return Vector2.INF if not _building_initial and not _ignore_spawn_cooldown else _bounded(Vector2(clampf(cast_min,left,right),minimum))

func _bounded(p: Vector2) -> Vector2:
	var x := clampf(p.x, game.tuning.left_water_limit, game.world_extent().x-game.tuning.right_edge_padding)
	if game.is_ocean_region() and game.in_labyrinth(p): return game.constrain_salvage(p,12.0)
	var bounded:=Vector2(x, clampf(p.y, game.SURFACE + WORLD_MARGIN, game._cargo_ceiling(x)))
	return game.constrain_salvage(bounded,12.0) if game.is_ocean_region() else bounded

func _bobbing(i: int) -> Vector2:
	return game.течія_знахідок.offset(i,kind(i),elapsed,(game.tuning.random_spawn_positions or game.tuning.suspended_depth[i]>0.0))

func position(i: int) -> Vector2:
	var s: Site = sites[i]
	if s.grounded and s.stage in [Stage.LOOSE,Stage.ARRIVING]:return s.anchor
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
	return sites[i].stage == Stage.LOOSE and elapsed>=sites[i].pickup_after

func take(i: int) -> bool:
	if not available(i):
		return false
	sites[i].stage = Stage.TOWED
	sites[i].pickup_after=0.0
	sites[i].hazard_drop=false
	return true

## Read active material, independent of the stable spawn-slot identity.
func kind(i: int) -> int:
	return sites[i].material_kind

func land(i: int) -> bool:
	if sites[i].stage != Stage.TOWED:
		return false
	_remember_landing_sources()
	if game.tuning.random_spawn_positions:
		var site:=sites[i]
		if _reserved_count()>active_limit():
			site.stage=Stage.EMPTY
			_complete_landing_source_batch()
			return true
		var vanished:=site.anchor
		site.losses_replaced=(site.losses_replaced+1)%MAX_SERIAL
		_reroll_material(i)
		_place_replacement(i,vanished,true)
		_complete_landing_source_batch()
		return true
	# New arrival starts in the same reserved slot. Legacy over-cap saves
	# shrink toward the configured stock limit instead of perpetuating it.
	if _reserved_count() > active_limit():
		sites[i].stage = Stage.EMPTY
	else:
		_start_loss_replacement(i)
		_reroll_material(i)
	_complete_landing_source_batch()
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

## Current and predator impacts release an actual object to the surrounding
## water. Keep its reserved slot and material; never invoke the replacement
## or bank transaction. The normal snapped-line loss path is unchanged.
func release_hazard(i:int,source:Vector2,flow:float)->bool:
	if i<0 or i>=sites.size() or sites[i].stage!=Stage.TOWED:return false
	var site:=sites[i]
	site.stage=Stage.FALLING
	site.grounded=false
	site.hazard_drop=true
	site.origin=_bounded(source)
	var lateral:=clampf(flow*.62,-76.0,76.0)+sin(float(i)*GOLDEN_PHASE)*23.0
	var sink:=31.0+float(i%4)*9.0
	var aim:=site.origin+Vector2(lateral,sink)
	var chosen:=_bounded(aim)
	if game.is_ocean_region():
		chosen=_ocean_visible_position(i,chosen)
		for factor:float in [1.0,.72,1.30,.42]:
			var candidate:=_bounded(site.origin+Vector2(lateral*factor,sink*factor))
			if _ocean_spawn_clear(i,candidate) and not _ocean_loot_overlap(i,candidate):
				chosen=candidate
				break
	site.anchor=chosen
	site.age=0.0
	site.duration=clampf(site.origin.distance_to(site.anchor)/56.0,.75,1.45)
	site.pickup_after=elapsed+site.duration+.65
	site.flow_anchor=Vector2.INF
	return true

func _begin_fall(site: Site, i: int, source: Vector2) -> void:
	site.hazard_drop=false
	site.pickup_after=0.0
	site.stage = Stage.FALLING
	site.grounded=false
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
		if not _spawn_allowed(p):continue
		var clearance := INF
		for other in range(sites.size()):
			if other != i and sites[other].stage in [Stage.LOOSE, Stage.ARRIVING]:
				clearance = minf(clearance, p.distance_to(sites[other].anchor))
		var distance := _replacement_distance(p,vanished)
		var score := minf(distance, avoid) + minf(clearance, game.tuning.pickup_radius)
		if score > best_score:
			best_score = score
			best = p
		if distance >= avoid and clearance >= game.tuning.pickup_radius:
			return p
	return best if best_score>-INF else Vector2.INF

func _start_loss_replacement(i: int) -> void:
	var s := sites[i]
	s.losses_replaced = (s.losses_replaced + 1) % MAX_SERIAL
	# Reuse the same reserved site for a landed or lost find. The loss path does not reroll material.
	# neither its serial, progress, nor the number of allocated sites is changed.
	var source:=s.anchor
	_remember_spawn_area(source)
	_place_replacement(i,source,true)

func active_count() -> int:
	var occupied := 0
	for site in sites:
		if site.stage != Stage.EMPTY:
			occupied += 1
	return occupied

func active_limit() -> int:
	return mini(game.tuning.spawn_capacity, sites.size())

func _next_empty() -> int:
	if _reserved_count() >= active_limit():
		return -1
	var any_empty: Array[int] = []
	var near_dock: Array[int] = []
	for i in range(sites.size()):
		if sites[i].stage != Stage.EMPTY or _deferred_replacements.has(i):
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
			if sites[i].stage != Stage.EMPTY or _deferred_replacements.has(i):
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
	var destination:=_target(i,serial,true)
	if _spawn_allowed(destination):_animate_arrival(i,destination,serial)

func _animate_arrival(i: int, destination: Vector2, generation: int) -> void:
	var s := sites[i]
	s.anchor = destination
	_mark_ground(i,s)
	var side := -1.0 if (i + generation)%2 else 1.0
	var drift: float = game.tuning.arrival_drift
	s.origin = s.anchor if s.grounded else _bounded(s.anchor + Vector2(side*drift, -drift*.67))
	s.age = 0
	s.duration = game.tuning.emerge_seconds
	s.stage = Stage.ARRIVING
	_remember_spawn_area(destination)

## Advect loose suspended finds only. Real anchor movement is saved at existing
## normal checkpoints, not new disk writes; terrain and decor remain authoritative.
func _drift_in_current(i:int,dt:float)->void:
	var site:=sites[i]
	if site.stage!=Stage.LOOSE or site.grounded or current_field.zones.is_empty():return
	if site.flow_anchor!=site.anchor:
		site.flow_anchor=site.anchor
		site.flow=current_field.flow_at(site.anchor)
	var flow:=site.flow
	if absf(flow)<.02:return
	var candidate:=site.anchor+Vector2(flow*.82*minf(dt,.1),0.0)
	if _ocean_spawn_clear(i,candidate) and not _ocean_loot_overlap(i,candidate):
		site.anchor=candidate
		site.origin=candidate

func tick(dt: float, rate_multiplier: float) -> void:
	if dt<=0:
		return
	elapsed += dt
	_prune_spawn_areas()
	var has_currents:=not current_field.zones.is_empty()
	for i in range(sites.size()):
		var site := sites[i]
		if site.stage==Stage.LOOSE:
			if has_currents and not site.grounded and (site.flow_anchor!=site.anchor or absf(site.flow)>=.02):
				_drift_in_current(i,dt)
			continue
		if site.stage==Stage.EMPTY or site.stage==Stage.TOWED or site.stage==Stage.SETTLED or site.stage==Stage.IN_CURRENT:
			continue
		site.age = minf(site.age + dt, site.duration)
		if site.age < site.duration:
			continue
		match site.stage:
			Stage.FALLING:
				if site.hazard_drop:
					site.hazard_drop=false
					site.stage=Stage.LOOSE
					site.origin=site.anchor
					site.flow_anchor=Vector2.INF
					if game.is_ocean_region():_mark_ground(i,site)
				else:_begin_fading(site)
			Stage.FADING:
				# The outgoing instance is now fully transparent. Start the distant
				# incoming one at alpha zero on THIS tick, never two visible objects.
				_start_loss_replacement(i)
			Stage.ARRIVING:
				site.stage = Stage.LOOSE
	_retry_deferred_replacements()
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
		rows.append({"stage":stage,"x":anchor.x,"y":anchor.y,"from_x":origin.x,"from_y":origin.y,"age":age,"duration":duration,"losses_replaced":s.losses_replaced,"kind":s.material_kind,"grounded":s.grounded and stage in [Stage.LOOSE,Stage.ARRIVING]}) 
		# Optional in current-format saves; all earlier saves remain valid.
		if s.hazard_drop and stage==Stage.FALLING:rows[-1]["hazard_drop"]=true
		if s.pickup_after>elapsed and stage in [Stage.FALLING,Stage.LOOSE]:
			rows[-1]["pickup_delay"]=clampf(s.pickup_after-elapsed,0.0,3.0)
	var data := {"version":SNAPSHOT_VERSION,"layout_seed":layout_seed,"sites":rows,"progress":progress,"serial":serial,"elapsed":elapsed,"water_distribution_version":_distribution_version}
	var cooldowns:Array=[]
	for key in _spawn_cooldowns:
		var remaining:float=float(_spawn_cooldowns[key])-elapsed
		if remaining>0.0:cooldowns.append([key.x,key.y,minf(remaining,SPAWN_COOLDOWN_SECONDS)])
	var pending:Array=[]
	for i in _deferred_replacements:
		var row:Dictionary=_deferred_replacements[i]
		var source:Vector2=row.source
		pending.append({"i":i,"x":source.x,"y":source.y,"animate":row.animate,"delay":clampf(float(row.retry)-elapsed,0.0,SPAWN_COOLDOWN_SECONDS+1.0)})
	if not cooldowns.is_empty():data["spawn_cooldowns"]=cooldowns
	if not pending.is_empty():data["deferred_replacements"]=pending
	if game.has_method("voyage_snapshot_metadata"):
		data.merge(game.voyage_snapshot_metadata(),true)
	if game.is_ocean_region():
		data["geography_version"]=OCEAN_GEOGRAPHY_VERSION
		data["cargo_stock_version"]=CARGO_STOCK_VERSION
	return data

func _numeric(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _restore_spawn_history(data:Dictionary)->void:
	_spawn_cooldowns.clear()
	_deferred_replacements.clear()
	_next_cooldown_prune=elapsed+1.0
	var extent:Vector2i=game.world_extent()
	var max_cell:=_spawn_zone(Vector2(extent))+Vector2i.ONE
	var rows:Variant=data.get("spawn_cooldowns",[])
	if rows is Array:
		# The bounded geometry grid is the maximum meaningful history.
		for row in rows:
			if not row is Array or row.size()!=3:continue
			if not _numeric(row[0]) or not _numeric(row[1]) or not _numeric(row[2]):continue
			var key:=Vector2i(int(row[0]),int(row[1]))
			if float(key.x)!=float(row[0]) or float(key.y)!=float(row[1]):continue
			if key.x< -1 or key.y< -1 or key.x>max_cell.x or key.y>max_cell.y:continue
			var remaining:=clampf(float(row[2]),0.0,SPAWN_COOLDOWN_SECONDS)
			if remaining>0.0:_spawn_cooldowns[key]=maxf(float(_spawn_cooldowns.get(key,0.0)),elapsed+remaining)
	var deferred:Variant=data.get("deferred_replacements",[])
	if deferred is Array:
		for row in deferred:
			if not row is Dictionary or not _numeric(row.get("i")) or not _numeric(row.get("x")) or not _numeric(row.get("y")) or not _numeric(row.get("delay")):continue
			var i:=int(row.i)
			if float(i)!=float(row.i) or i<0 or i>=sites.size() or sites[i].stage!=Stage.EMPTY:continue
			var source:=Vector2(row.x,row.y)
			if source.x<0.0 or source.x>extent.x or source.y<0.0 or source.y>extent.y:continue
			_deferred_replacements[i]={"source":source,"animate":row.get("animate",false)==true,"retry":elapsed+clampf(float(row.delay),0.0,SPAWN_COOLDOWN_SECONDS+1.0)}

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
		site.grounded=record.get("grounded",false)==true and site.stage in [Stage.LOOSE,Stage.ARRIVING] and Ground.contact(game,site.material_kind,site.anchor)
		var anchor_valid:bool=site.grounded or site.anchor.distance_to(_bounded(site.anchor))<=.1
		var origin_valid:bool=(site.grounded and site.origin.distance_to(site.anchor)<.1) or site.origin.distance_to(_bounded(site.origin))<=.1
		# EMPTY sites have no displayed item. Older random-layout saves may
		# store a ground-contact placeholder without its grounded flag.
		# Normalize only that invisible placeholder rather than rejecting
		# the entire snapshot and resetting all otherwise valid active loot.
		if site.stage==Stage.EMPTY:
			if not anchor_valid:site.anchor=_bounded(site.anchor)
			if not origin_valid:site.origin=site.anchor
			anchor_valid=true
			origin_valid=true
		# Random shelf cells may sit just inside the conservative restore margin.
		# Correct only nearby loose/arriving shelf positions, preserving the item.
		if game.is_ocean_region() and site.stage in [Stage.LOOSE,Stage.ARRIVING]:
			if not anchor_valid and site.anchor.distance_to(_bounded(site.anchor))<=24.0:
				site.anchor=_bounded(site.anchor)
				anchor_valid=true
			if not origin_valid and site.origin.distance_to(_bounded(site.origin))<=24.0:
				site.origin=_bounded(site.origin)
				origin_valid=true
		if not anchor_valid or not origin_valid or site.duration<=0 or site.age<0 or site.age>site.duration:
			return false
		var generation: Variant = record.get("losses_replaced", 0)
		if not _numeric(generation) or float(generation) != float(int(generation)) or int(generation) < 0 or int(generation) >= MAX_SERIAL:
			return false
		site.losses_replaced = int(generation)
		var delay:Variant=record.get("pickup_delay",0.0)
		if not _numeric(delay) or float(delay)<0.0 or float(delay)>3.0:return false
		site.pickup_after=float(data.elapsed)+float(delay)
		site.hazard_drop=record.get("hazard_drop",false)==true and site.stage==Stage.FALLING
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
			_mark_ground(i,sites[i])
			sites[i].origin = sites[i].anchor
	progress = float(data.progress)
	serial = int(data.serial)
	elapsed = float(data.elapsed)
	_distribution_version=int(data.get("water_distribution_version",0)) if _numeric(data.get("water_distribution_version",0)) else 0
	_restore_spawn_history(data)
	return true
