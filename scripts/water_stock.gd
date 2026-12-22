extends RefCounted
## Water stock belongs to the bay, not to a cast. All motion is in world pixels.
## Rows are stable site IDs. Selling an item never creates a new one.
enum Stage { EMPTY, ARRIVING, LOOSE, TOWED, FALLING, SETTLED, IN_CURRENT }
const SNAPSHOT_VERSION := 1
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

var game
var sites: Array[Site] = []
var progress := 0.0
var serial := 0
var elapsed := 0.0
var active := false

func bind(owner_game, saved: Dictionary) -> void:
	game = owner_game
	for i in range(game.tuning.spawn_kinds.size()):
		var site := Site.new()
		site.anchor = _target(i, 0, false)
		site.origin = site.anchor
		if i in game.tuning.initial_debris_sites:
			site.stage = Stage.LOOSE
		sites.append(site)
	active = true
	if not saved.is_empty() and not _restore(saved):
		push_warning("Water layout changed or its snapshot was invalid; dock inventory was not reset.")

func _target(index: int, generation: int, vary: bool) -> Vector2:
	var offset: Vector2 = game.berth_offset(index)
	var x: float = game.tuning.spawn_x[index]+offset.x
	var z: float = game.tuning.suspended_depth[index]
	if vary:
		# Deterministic jitter: friends on distinct save files need no per-frame RNG.
		var a := GOLDEN_PHASE * (generation + 3 * index)
		x += sin(a) * game.tuning.spawn_scatter
		if z > 0:
			z += cos(a * 1.79) * game.tuning.spawn_scatter * .45
	x = clampf(x, game.tuning.left_water_limit, game.MAP.x-game.tuning.right_edge_padding)
	var y: float = game.SURFACE+z if z > 0 else game._bed(x) - game.tuning.height_above_bed[index]
	return Vector2(x, clampf(y+offset.y, game.SURFACE + WORLD_MARGIN, game._cargo_ceiling(x)))

func _bounded(p: Vector2) -> Vector2:
	var x := clampf(p.x, game.tuning.left_water_limit, game.MAP.x-game.tuning.right_edge_padding)
	return Vector2(x, clampf(p.y, game.SURFACE + WORLD_MARGIN, game._cargo_ceiling(x)))

func _bobbing(i: int) -> Vector2:
	if game.tuning.suspended_depth[i] <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(elapsed*.81+i), sin(elapsed*1.17+i))*BOB_SIZE

func position(i: int) -> Vector2:
	var s: Site = sites[i]
	if s.stage == Stage.ARRIVING:
		var u := clampf(s.age/s.duration, 0, 1)
		var target := s.anchor + _bobbing(i)
		var flow := Vector2(2.1*sin(PI*u + float(i))*sin(PI*u), 0)
		return _bounded(s.origin.lerp(target, smoothstep(0, 1, u)) + flow)
	if s.stage in [Stage.FALLING,Stage.IN_CURRENT]:
		var t := clampf(s.age/s.duration, 0, 1)
		# Ease into and out of the silt without jumping when the diver returns to the dock.
		var sway := Vector2(sin(t*TAU+i)*sin(t*PI)*2.2, 0)
		var target := s.anchor + (_bobbing(i) if s.stage==Stage.IN_CURRENT else Vector2.ZERO)
		return _bounded(s.origin.lerp(target, smoothstep(0, 1, t))+sway)
	if s.stage == Stage.LOOSE:
		return _bounded(s.anchor + _bobbing(i))
	return s.anchor

func visibility(i: int) -> float:
	var site := sites[i]
	if site.stage == Stage.EMPTY or site.stage == Stage.TOWED:
		return 0.0
	if site.stage == Stage.ARRIVING:
		return smoothstep(0, 1, site.age/site.duration)
	return 1.0

func available(i: int) -> bool:
	return sites[i].stage in [Stage.LOOSE, Stage.SETTLED, Stage.IN_CURRENT]

func take(i: int) -> bool:
	if not available(i):
		return false
	sites[i].stage = Stage.TOWED
	return true

func land(i: int) -> bool:
	if sites[i].stage != Stage.TOWED:
		return false
	sites[i].stage = Stage.EMPTY
	return true

func release(i: int, source: Vector2) -> void:
	var site := sites[i]
	if site.stage != Stage.TOWED:
		return
	site.stage = Stage.FALLING
	site.origin = _bounded(source)
	var landing_x := clampf(source.x + sin(i*GOLDEN_PHASE)*DROP_SIDE_PX, game.tuning.left_water_limit, game.MAP.x-game.tuning.right_edge_padding)
	site.anchor = Vector2(landing_x, game._cargo_ceiling(landing_x))
	site.age = 0
	site.duration = clampf(site.origin.distance_to(site.anchor)/game.tuning.lost_item_sink_speed, DROP_SECONDS_MIN, DROP_SECONDS_MAX)

func _next_empty() -> int:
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
	# At least every second arrival favors the beginner area when a berth is free.
	var pool := near_dock if not near_dock.is_empty() and serial%2==0 else any_empty
	return pool[(serial*3 + serial/2) % pool.size()]

func _start_arrival(i: int) -> void:
	var s := sites[i]
	serial = (serial+1) % MAX_SERIAL
	s.anchor = _target(i, serial, true)
	var side := -1.0 if (i + serial)%2 else 1.0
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
		if site.stage==Stage.SETTLED and i in game.tuning.shallow_drift_sites:
			site.age=minf(site.age+dt,site.duration)
			if site.age>=site.duration:
				# Loose starter scrap cannot strand a bankrupt player forever.
				# A near-shore upwelling carries the SAME visible object out of the silt.
				site.origin=site.anchor
				site.anchor=_target(i,serial+1,true)
				site.duration=maxf(1.0,site.origin.distance_to(site.anchor)/game.tuning.return_current_speed)
				site.age=0.0
				site.stage=Stage.IN_CURRENT
			continue
		if site.stage not in [Stage.ARRIVING,Stage.FALLING,Stage.IN_CURRENT]:
			continue
		site.age=minf(site.age+dt,site.duration)
		if site.age>=site.duration:
			if site.stage==Stage.FALLING:
				site.stage=Stage.SETTLED
				site.age=0.0
				site.duration=game.tuning.seabed_rest_seconds
			else:
				site.stage=Stage.LOOSE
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
			origin = _bounded(attached)
			anchor = Vector2(origin.x,game._cargo_ceiling(origin.x))
			age = 0
			duration = clampf(origin.distance_to(anchor)/game.tuning.lost_item_sink_speed, DROP_SECONDS_MIN, DROP_SECONDS_MAX)
		rows.append({"stage":stage,"x":anchor.x,"y":anchor.y,"from_x":origin.x,"from_y":origin.y,"age":age,"duration":duration})
	return {"version":SNAPSHOT_VERSION,"sites":rows,"progress":progress,"serial":serial,"elapsed":elapsed}

func _numeric(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _restore(data: Dictionary) -> bool:
	var entries: Variant = data.get("sites")
	if data.get("version")!=SNAPSHOT_VERSION or not entries is Array or entries.size()!=sites.size():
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
		site.stage = int(record.stage)
		if site.stage not in [Stage.EMPTY,Stage.LOOSE,Stage.ARRIVING,Stage.SETTLED,Stage.FALLING,Stage.IN_CURRENT] or float(site.stage)!=float(record.stage):
			return false
		site.anchor = Vector2(record.x,record.y)
		site.origin = Vector2(record.from_x,record.from_y)
		site.age = float(record.age)
		site.duration = float(record.duration)
		if site.anchor.distance_to(_bounded(site.anchor))>.1 or site.origin.distance_to(_bounded(site.origin))>.1 or site.duration<=0 or site.age<0 or site.age>site.duration:
			return false
		restored.append(site)
	sites=restored
	progress = float(data.progress)
	serial = int(data.serial)
	elapsed = float(data.elapsed)
	return true
