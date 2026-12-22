extends "res://scripts/dive_state.gd"
## Dive director. Input chooses a cast or horizontal steering, never a depth.
## Inventory is committed at landing; only an explicit dock sale awards coins.
const WorldRenderer = preload("res://scripts/harbor_renderer.gd")
const HarborHud = preload("res://scripts/harbor_hud.gd")
const DockInventory = preload("res://scripts/inventory_panel.gd")
const DockShop = preload("res://scripts/upgrade_shop.gd")
const CatchLedger = preload("res://scripts/catch_ledger.gd")
const AudioCues = preload("res://scripts/harbor_sound.gd")
const NORMAL_SAVE := CatchLedger.DEFAULT_PATH
const SIMULATION_HZ := 60.0
const MAX_SUBSTEPS := 64
## Інтервал між зразками сліду магніту.
@export_range(0.02,0.2,0.002,"suffix:с") var період_сліду: float = .048
## Кількість зразків у хвості магніту.
@export_range(2,26,1) var довжина_сліду: int = 11
const SLOPE_TOLERANCE := .075
const CAST_WINDUP := Vector2(-3, -6)
const SURFACE_CAMERA_MARGIN := 6.0
@export_group("Анімація оснащення")
## Висота дуги після виходу магніту з води.
@export_range(8.0,45.0,0.5,"suffix:пкс") var дуга_над_причалом: float = 18.0
## Додаткове падіння магніту під час обриву.
@export_range(0.0,60.0,1.0,"suffix:пкс") var занурення_при_обриві: float = 25.0
## Максимальний видимий нахил корпусу.
@export_range(1.0,40.0,0.5,"suffix:°") var межа_нахилу: float = 20.0
## Реакція нахилу на зміну напрямку.
@export_range(0.5,24.0,0.5) var згладжування_нахилу: float = 7.0
const SALE_EASE_POWER := 2.25

var ledger := CatchLedger.new()
## Tests override with "" before entering the tree; production never loads test saves.
var save_path: String = NORMAL_SAVE
@onready var renderer: WorldRenderer = $Бухта
@onready var rig = $Бухта/Оснащення
@onready var hud: HarborHud = $Інтерфейс/Показники
@onready var inventory_ui: DockInventory = $Інтерфейс/Склад
@onready var shop_ui: DockShop = $Інтерфейс/Крамниця
@onready var sfx: AudioCues = $Звуки
var space_down := false
var lift_armed := true
var pressed: Dictionary = {}
var has_played := false
var mouse_held := false
var mouse_fresh := false
var pointer := Vector2.ZERO
var mouse_in_window := false
var cast_duration := 0.0
var return_from := Vector2.ZERO
var last_safe_cam := Vector2.ZERO
var render_timer := 0.0
var trail_clock := 0.0
var wallet_from := 0
var wallet_to := 0
var wallet_gain := 0
var wallet_age := 0.0
var landed_count := 0
var stock_pop_left := 0.0

func _ready() -> void:
	if tuning == null or not tuning.valid():
		push_warning("Invalid harbor tuning. Using safe defaults for this session; the designer resource was not changed.")
		tuning = Tuning.new()
	if rules == null or not rules.valid():
		push_warning("Invalid outfitter tuning. Using defaults for this session.")
		rules = UpgradeRules.new()
	# World simulation follows editable local markers, not screen coordinates.
	pulley_anchor = renderer.to_local(renderer.get_node("НадВодою/Причал/Блок").global_position)
	home_anchor = renderer.to_local(renderer.get_node("НадВодою/Причал/СтоянкаМагніту").global_position)
	hook = home_anchor
	cargo_attachment_offset = rig.cargo_anchor.position
	ledger.setup(save_path)
	_sync_outfit()
	wallet_from = ledger.coins
	wallet_to = ledger.coins
	wallet_age = tuning.credit_seconds
	renderer.bind(self)
	water.bind(self, ledger.water_world)
	phase = water.elapsed
	hud.bind(self)
	inventory_ui.bind(self)
	shop_ui.bind(self)
	_draw_frame()

func _clear_steering() -> void:
	pressed.clear()
	mouse_held = false
	mouse_fresh = false

func _change_mode(next: int) -> void:
	mode = next
	clock = 0.0
	_clear_steering()
	lifting = false
	lift_armed = not space_down
	inventory_ui.refresh()
	shop_ui.refresh()

func _sync_outfit() -> void:
	# A purchase can only happen at the dock. Cache the authoritative values for the next dive.
	cable_limit = rules.effective("line", ledger.upgrade_level("line"))
	dive_budget = rules.effective("time", ledger.upgrade_level("time"))
	spawn_rate = rules.effective("spawn", ledger.upgrade_level("spawn"))
	steering_speed = rules.effective("speed", ledger.upgrade_level("speed"))
	dive_left = dive_budget
	surface_x = clampf(surface_x, tuning.cast_min_x, max_cast_x())

func _begin_cast(x: float) -> void:
	if mode != SURFACE_AIM or inventory_ui.is_open or shop_ui.is_open or x<tuning.cast_min_x or x>max_cast_x():
		return
	has_played = true
	surface_x = x
	entry = Vector2(x, SURFACE)
	hook = home_anchor
	vel = Vector2.ZERO
	carry.clear()
	caught_at.clear()
	caught_from.clear()
	trail.clear()
	cast_duration = tuning.cast_base_seconds+absf(x-home_anchor.x)*tuning.cast_seconds_per_pixel
	dive_left = dive_budget
	_change_mode(CASTING)

func _exit_tree() -> void:
	# Do not create a file just for opening a fresh scene. Keep an active session
	# or restored bay, including in-flight finds, between real game launches.
	if water.active and not save_path.is_empty() and (has_played or not ledger.water_world.is_empty()):
		ledger.save_water_world(water.snapshot())

func _pointer_motion(p: Vector2) -> void:
	pointer = p
	mouse_in_window = Rect2(Vector2.ZERO, Vector2(DESIGN)).has_point(p)
	if mode == SURFACE_AIM and _surface_valid(p):
		surface_x = _world_point(p).x
	elif mode == DIVING and mouse_held:
		mouse_fresh = true

func _pointer_button(p: Vector2, down: bool) -> void:
	_pointer_motion(p)
	if not down:
		mouse_held = false
		mouse_fresh = false
		return
	if mode == SURFACE_AIM and _surface_valid(p):
		_begin_cast(_world_point(p).x)
	elif mode == DIVING:
		mouse_held = true
		mouse_fresh = true

func _input(event: InputEvent) -> void:
	# Global shortcuts precede focused Control buttons. Never let the close key
	# also toggle fullscreen or begin a cast.
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if key == KEY_ESCAPE and shop_ui.is_open and shop_ui.credits_open:
		shop_ui.close_credits()
	elif key == KEY_ESCAPE and inventory_ui.is_open and inventory_ui.credits_open:
		inventory_ui.close_credits()
	elif key == KEY_U and mode == SURFACE_AIM:
		shop_ui.set_open(not shop_ui.is_open)
	elif key == KEY_ESCAPE and shop_ui.is_open:
		shop_ui.set_open(false)
	elif key == KEY_I and mode == SURFACE_AIM:
		inventory_ui.set_open(not inventory_ui.is_open)
	elif key == KEY_ESCAPE and inventory_ui.is_open:
		inventory_ui.set_open(false)
	elif key == KEY_M:
		sfx.set_muted(not sfx.muted)
	elif key in [KEY_F11, KEY_ESCAPE]:
		_handle_window_key(key)
	else:
		return
	_clear_steering()
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if inventory_ui.is_open or shop_ui.is_open:
		return
	if event is InputEventMouseMotion:
		_pointer_motion(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer_button(event.position, event.pressed)
	elif event is InputEventScreenTouch and event.index == 0:
		_pointer_button(event.position, event.pressed)
	elif event is InputEventScreenDrag and event.index == 0:
		_pointer_motion(event.position)
	elif event is InputEventKey:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key in [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]:
			pressed[key] = event.pressed
			if event.pressed:
				mouse_fresh = false
				if mode == SURFACE_AIM:
					var direction: float = -1.0 if key in [KEY_A, KEY_LEFT] else 1.0
					surface_x = clampf(surface_x+tuning.keyboard_cast_step*direction, tuning.cast_min_x, max_cast_x())
		elif key == KEY_SPACE and not event.echo:
			space_down = event.pressed
			if not space_down:
				lift_armed = true
				lifting = false
			elif mode == SURFACE_AIM:
				_begin_cast(surface_x)
			elif mode == DIVING and lift_armed and not lifting:
				lifting = true
				sfx.cue("reel")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN and not Input.is_physical_key_pressed(KEY_SPACE):
		# The operating system may deliver the release to a different foreground window.
		# A genuinely fresh press is immediately usable again; a still-held key is not.
		lift_armed = true
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_clear_steering()
		space_down = false
		lifting = false
		lift_armed = false

func _steering_axis() -> float:
	var right: bool = pressed.get(KEY_D, false) or pressed.get(KEY_RIGHT, false)
	var left: bool = pressed.get(KEY_A, false) or pressed.get(KEY_LEFT, false)
	if left or right:
		mouse_fresh = false
		return float(int(right)-int(left))
	if mouse_held and mouse_fresh and mouse_in_window:
		var distance := _world_point(pointer).x-hook.x
		var strength := clampf((absf(distance)-tuning.mouse_dead_zone)/tuning.full_steer_distance, 0, 1)
		return signf(distance)*strength
	return 0.0

func _bound(candidate: Vector2) -> Vector2:
	# Keep the existing depth when blocked by rising terrain. Steering across
	# a wall should never produce a free upward ride or teleport through the bank.
	var location := candidate
	# The underwater float is the pivot. Projection onto the circle and removal
	# of outward radial velocity leaves a tangential pendulum motion, not two rigid rails.
	var radial := location-entry
	if radial.length_squared() > cable_limit*cable_limit:
		var normal := radial.normalized()
		location = entry+normal*cable_limit
		vel -= normal*maxf(0.0, vel.dot(normal))
	location.x = clampf(location.x,tuning.left_water_limit,MAP.x-tuning.right_edge_padding)
	if floor_for_magnet(location.x)<hook.y-SLOPE_TOLERANCE:
		location.x = hook.x
	var distance_x := location.x-entry.x
	var cable_depth := sqrt(maxf(0.0, cable_limit*cable_limit-distance_x*distance_x))
	var max_y := minf(floor_for_magnet(location.x), SURFACE+cable_depth)
	location.y = clampf(location.y, SURFACE, max_y)
	return location

func _surface_handoff() -> void:
	# From this point the hook is out of the water; only the short trip to dock is automatic.
	return_from = hook
	return_span = 0.0
	splash_pos = Vector2(hook.x, SURFACE)
	splash_time = tuning.splash_seconds
	vel = Vector2.ZERO
	_change_mode(RETURNING)

func _snap() -> void:
	if mode != DIVING:
		return
	dive_left = 0
	abort_from = hook
	last_safe_cam = camera_offset
	for slot in range(carry.size()):
		water.release(carry[slot], renderer._attachment(carry[slot], slot))
	carry.clear()
	trail.clear()
	sfx.cue("snap")
	_change_mode(SNAPPED)

func _finish(landed: bool) -> void:
	if landed:
		var cargo_types: Array[int] = []
		for spawn in carry:
			if water.land(spawn):
				cargo_types.append(tuning.spawn_kinds[spawn])
		if not cargo_types.is_empty():
			ledger.water_world = water.snapshot()
			ledger.land(cargo_types)
			landed_count = cargo_types.size()
			stock_pop_left = tuning.stock_pop_seconds
	hook = home_anchor
	vel = Vector2.ZERO
	camera_offset = Vector2.ZERO
	carry.clear()
	caught_from.clear()
	caught_at.clear()
	trail.clear()
	_change_mode(SURFACE_AIM)

func sell_item(kind: int) -> bool:
	if mode != SURFACE_AIM or not inventory_ui.is_open or kind<0 or kind >= tuning.item_prices.size():
		return false
	var current_display := wallet_shown()
	var unit_price := tuning.item_prices[kind]
	ledger.water_world = water.snapshot()
	if not ledger.sell_one(kind, unit_price):
		return false
	_record_sale(current_display, unit_price)
	return true

func sell_all_items() -> bool:
	if mode != SURFACE_AIM or not inventory_ui.is_open:
		return false
	var displayed := wallet_shown()
	ledger.water_world = water.snapshot()
	var gained := ledger.sell_all(tuning.item_prices)
	if gained <= 0:
		return false
	_record_sale(displayed, gained)
	return true

func _record_sale(previous: int, gain: int) -> void:
	wallet_from = previous
	wallet_to = ledger.coins
	wallet_gain = gain
	wallet_age = 0.0
	sfx.cue("sale")
	inventory_ui.refresh()
	hud.refresh()

func buy_upgrade(upgrade_id: String) -> bool:
	if mode != SURFACE_AIM or not shop_ui.is_open:
		return false
	var displayed := wallet_shown()
	ledger.water_world = water.snapshot()
	if not ledger.buy(upgrade_id, rules):
		return false
	wallet_from = displayed
	wallet_to = ledger.coins
	wallet_gain = 0  # Spending must never produce the positive sale-credit animation.
	wallet_age = 0.0
	_sync_outfit()
	sfx.cue("purchase")
	shop_ui.refresh()
	hud.refresh()
	return true

func _collect() -> void:
	for spawn in range(tuning.spawn_kinds.size()):
		if not water.available(spawn):
			continue
		var position_world := _item_pos(spawn)
		if hook.distance_to(position_world)>tuning.pickup_radius:
			continue
		if not water.take(spawn):
			continue
		carry.append(spawn)
		caught_from[spawn] = position_world
		caught_at[spawn] = phase
		pickup_pos = position_world
		pickup_time = tuning.pickup_seconds
		sfx.cue("pickup")

func _follow(position_world: Vector2) -> Vector2:
	return Vector2(clampf(position_world.x-VIEW.x*.5, 0, MAP.x-VIEW.x),
		clampf(position_world.y-VIEW.y*tuning.camera_height_fraction, SURFACE+SURFACE_CAMERA_MARGIN, MAP.y-VIEW.y))

func _process(delta: float) -> void:
	_step(delta)
	render_timer += delta
	if render_timer >= 1.0/renderer.частота_малювання:
		render_timer = fmod(render_timer, 1.0/renderer.частота_малювання)
		_draw_frame()

func _draw_frame() -> void:
	renderer.render_frame()
	rig.present(self)
	hud.refresh()

func _step(delta: float) -> void:
	if delta <= 0:
		return
	var steps := clampi(ceili(delta*SIMULATION_HZ), 1, MAX_SUBSTEPS)
	for i in range(steps):
		_advance(delta/steps)

func _advance(dt: float) -> void:
	var previous := hook
	water.tick(dt, spawn_rate)
	phase += dt
	clock += dt
	wallet_age += dt
	stock_pop_left = maxf(0, stock_pop_left-dt)
	splash_time = maxf(0, splash_time-dt)
	pickup_time = maxf(0, pickup_time-dt)
	match mode:
		SURFACE_AIM:
			hook = home_anchor+Vector2(sin(phase*1.48)*1.2, sin(phase*2.2)*.5)
		CASTING:
			_update_cast()
		DESCENDING:
			_update_entry()
		DIVING:
			_update_dive(dt)
		RETURNING:
			_update_return(dt)
		SNAPPED:
			_update_break()
	_update_tow_animation(previous, dt)

func _update_cast() -> void:
	var elapsed := clampf(clock/cast_duration, 0, 1)
	var windup := tuning.cast_windup_fraction
	if elapsed<windup:
		hook = home_anchor+CAST_WINDUP*sin(PI*.5*elapsed/windup)
	else:
		var flight := (elapsed-windup)/(1.0-windup)
		var height := tuning.cast_arc_height+absf(entry.x-home_anchor.x)*tuning.cast_arc_per_pixel
		hook = (home_anchor+CAST_WINDUP).lerp(entry, smoothstep(0, 1, flight))+Vector2.UP*height*sin(PI*flight)
	if elapsed >= 1:
		hook = entry
		splash_pos = entry
		splash_time = tuning.splash_seconds
		sfx.cue("water_entry")
		_change_mode(DESCENDING)

func _update_entry() -> void:
	var progress := clampf(clock/tuning.entry_seconds, 0, 1)
	var entry_depth := minf(tuning.descend_entry_depth, cable_limit)
	var arrival := entry+Vector2.DOWN*minf(entry_depth, floor_for_magnet(entry.x)-SURFACE)
	hook = entry.lerp(arrival, smoothstep(0.0, 1.0, progress))+Vector2.RIGHT*4*sin(progress*PI)
	camera_offset = Vector2.ZERO.lerp(_follow(arrival), smoothstep(0, 1, progress))
	if progress >= 1:
		vel = Vector2.ZERO
		dive_left = dive_budget
		_change_mode(DIVING)

func _update_dive(dt: float) -> void:
	var budget_before := dive_left
	var active_dt := minf(dt, budget_before)
	if active_dt <= 0.0:
		_snap()
		return
	dive_left = maxf(0.0, budget_before-active_dt)
	vel = rig.step_motion(vel, _steering_axis(), lifting, carry.size(), active_dt, steering_speed, tuning)
	var start_y := hook.y
	var proposed := hook+vel*active_dt
	hook = _bound(proposed)
	# Released reels retain a little upward momentum; only a deliberate held winch
	# transfers a catch. Pushing space near timeout cannot stop the running clock.
	var crossing_time := (start_y-SURFACE)/maxf(-vel.y,0.001)
	if lifting and hook.y <= SURFACE+0.001 and vel.y<0.0 and crossing_time < budget_before:
		hook.y = SURFACE
		_surface_handoff()
		return
	if dive_left <= 0.0:
		_snap()
		return
	if absf(proposed.x-hook.x)>.01 and (hook.x<=tuning.left_water_limit+.01 or hook.x>=MAP.x-tuning.right_edge_padding-.01 or is_equal_approx(hook.x,proposed.x-vel.x*active_dt)):
		vel.x = 0
	if absf(proposed.y-hook.y)>.01 and (hook.y>=floor_for_magnet(hook.x)-.01 or hook.y<=SURFACE+.01):
		vel.y = 0
	camera_offset = camera_offset.lerp(_follow(hook), 1-exp(-tuning.camera_follow_response*dt))
	_collect()

func _update_return(dt: float) -> void:
	var air := clampf(clock/tuning.dock_lift_seconds, 0, 1)
	hook = return_from.lerp(home_anchor, smoothstep(0, 1, air))+Vector2.UP*дуга_над_причалом*sin(air*PI)
	camera_offset = camera_offset.lerp(Vector2.ZERO, 1-exp(-tuning.camera_return_response*dt))
	if air >= 1.0:
		_finish(true)

func _update_break() -> void:
	hook = abort_from+Vector2(minf(clock, 1.1)*3, minf(занурення_при_обриві, 14*clock*clock))
	hook.y = minf(hook.y, floor_for_magnet(hook.x))
	camera_offset = last_safe_cam.lerp(Vector2.ZERO, smoothstep(tuning.snap_hold_seconds, tuning.snap_return_seconds, clock))
	if clock >= tuning.snap_return_seconds:
		_finish(false)

func _update_tow_animation(previous: Vector2, dt: float) -> void:
	var lateral_velocity := (hook.x-previous.x)/maxf(dt, .001)
	var lean := clampf(lateral_velocity*.105, -межа_нахилу, межа_нахилу)
	tilt = lerpf(tilt, lean+sin(phase*2.5)*2, 1-exp(-згладжування_нахилу*dt))
	trail_clock += dt
	if trail_clock >= період_сліду:
		trail_clock = 0
		trail.push_front(hook)
		if trail.size()>довжина_сліду:
			trail.pop_back()

func wallet_shown() -> int:
	if wallet_to == wallet_from or wallet_age >= tuning.credit_seconds:
		return wallet_to
	var progress := clampf(wallet_age/tuning.credit_seconds, 0, 1)
	var eased := 1.0-pow(1.0-progress, SALE_EASE_POWER)
	return roundi(lerpf(float(wallet_from), float(wallet_to), eased))

func wallet_gain_pulse() -> float:
	if wallet_gain <= 0 or wallet_age >= tuning.credit_seconds:
		return 0.0
	var progress := wallet_age/tuning.credit_seconds
	return (1.0-progress)*sin(minf(1.0, progress*2.6)*PI*.86)

func _window_request(current: int, key: Key) -> int:
	var full := current == Window.MODE_FULLSCREEN or current == Window.MODE_EXCLUSIVE_FULLSCREEN
	if key == KEY_F11:
		return Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
	if key == KEY_ESCAPE and full:
		return Window.MODE_WINDOWED
	return current

func _handle_window_key(key: Key) -> void:
	if Engine.is_embedded_in_editor() or DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	var requested := _window_request(win.mode, key)
	if requested != win.mode:
		win.mode = requested as Window.Mode

func berth_offset(index: int) -> Vector2:
	if index < 0 or index >= renderer.berths.get_child_count():
		return Vector2.ZERO
	var marker := renderer.berths.get_child(index) as Marker2D
	var base: Vector2 = marker.get_meta("_authored_berth_position",Vector2.ZERO)
	return renderer.to_local(marker.global_position)-base
