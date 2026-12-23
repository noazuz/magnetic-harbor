extends RefCounted
## Water stock belongs to the bay, not to a cast. All motion is in world pixels.
## Rows are stable site IDs. Selling an item never creates a new one.
enum Stage { EMPTY, ARRIVING, LOOSE, TOWED, FALLING, SETTLED, IN_CURRENT, FADING }
const SNAPSHOT_VERSION := 2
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
	return game.течія_знахідок.offset(i,game.tuning.spawn_kinds[i],elapsed,game.tuning.suspended_depth[i]>0.0)

func position(i: int) -> Vector2:
	var s: Site = sites[i]
	if s.stage == Stage.ARRIVING:
		var u := clampf(s.age/s.duration, 0, 1)
		var target := s.anchor + _bobbing(i)
		var flow := Vector2(2.1*sin(PI*u + float(i))*sin(PI*u), 0)
		return _bounded(s.origin.lerp(target, smoothstep(0, 1, u)) + flow)
	if s.stage in [Stage.FALLING, Stage.FADING]:
		var t := clampf(s.age/s.duration, 0, 1)
		# Ease into and out of the silt without jumping when the diver returns to the dock.
		var sway := Vector2(sin(t*TAU+i)*sin(t*PI)*2.2, 0)
		var target := s.anchor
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

func land(i: int) -> bool:
	if sites[i].stage != Stage.TOWED:
		return false
	sites[i].stage = Stage.EMPTY
	return true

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
	var home := _target(i, s.losses_replaced, true)
	var beginner: bool = i in game.tuning.shallow_drift_sites
	var cable: float = game.rules.effective("line", 0) if beginner else game.cable_limit
	var budget: float = game.rules.effective("time", 0) if beginner else game.dive_budget
	var cast_min: float = game.tuning.cast_min_x
	var cast_max: float = clampf(game.pulley_anchor.x + cable * game.tuning.cast_reach_per_line_pixel, cast_min, game.VIEW.x - game.CAST_RIGHT_MARGIN)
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
	# Reuse the same reserved site/material. This is not an ordinary timed deposit:
	# neither its serial, progress, nor the number of allocated sites is changed.
	var destination := _replacement_anchor(i, s.anchor)
	_animate_arrival(i, destination, s.losses_replaced)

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
	serial = (serial+1) % MAX_SERIAL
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
		rows.append({"stage":stage,"x":anchor.x,"y":anchor.y,"from_x":origin.x,"from_y":origin.y,"age":age,"duration":duration,"losses_replaced":s.losses_replaced})
	return {"version":SNAPSHOT_VERSION,"sites":rows,"progress":progress,"serial":serial,"elapsed":elapsed}

func _numeric(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _restore(data: Dictionary) -> bool:
	var entries: Variant = data.get("sites")
	var version: Variant = data.get("version")
	# JSON parses integral values as float; Array.has compares numeric types strictly.
	if not _numeric(version) or float(version) not in [float(LEGACY_DRIFT_VERSION), float(SNAPSHOT_VERSION)]:
		return false
	if not entries is Array or entries.size()!=sites.size():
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
	sites=restored
	progress = float(data.progress)
	serial = int(data.serial)
	elapsed = float(data.elapsed)
	return true
