extends SceneTree
## Full scene and real physics. Only the reload check uses disk, at a unique private test path.
const DT := 1.0/60.0
const WIRE := 9
const WIRE_KIND := 4
const Store = preload("res://scripts/water_stock.gd")
var g
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func scene(path: String = "") -> void:
	if g:
		root.remove_child(g)
		g.free()
	g = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	g.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	g.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	g.save_path = path
	root.add_child(g)
	g.set_process(false)

func tick(seconds: float) -> void:
	for j in range(roundi(seconds/DT)):
		g._step(DT)

func until(mode: int) -> bool:
	for j in range(1500):
		if g.mode == mode:
			return true
		g._step(DT)
	return false

func dive_wire() -> bool:
	if not g.water.available(WIRE):
		return false
	g._begin_cast(g.water.position(WIRE).x)
	if not until(g.DIVING):
		return false
	for j in range(350):
		if WIRE in g.carry:
			return true
		g._step(DT)
	return false

func land_sell_wire() -> bool:
	if not dive_wire():
		return false
	g.lifting=true
	if not until(g.SURFACE_AIM):
		return false
	g.inventory_ui.set_open(true)
	var sold: bool = g.sell_item(WIRE_KIND)
	g.inventory_ui.set_open(false)
	return sold

func wait_for_wire() -> bool:
	for j in range(1800):
		if g.water.available(WIRE):
			return true
		# Real elapsed simulation time, not an artificial refill API.
		g._step(.10)
	return false

func _run() -> void:
	scene()
	await process_frame
	expect(is_equal_approx(g.tuning.sink_speed,26.0*1.12) and is_equal_approx(g.tuning.spawn_interval,12.25), "Published balance: modest faster sink, 12.25-second base cadence")
	expect(g.water.sites.size()==g.tuning.spawn_kinds.size(), "Finite site capacity")
	var occupied := 0
	for i in range(g.water.sites.size()):
		occupied += int(g.water.available(i))
	expect(occupied==g.tuning.initial_debris_sites.size() and occupied<g.water.sites.size(), "Fresh bay is seeded, not filled")
	var initial: Dictionary = g.water.snapshot()
	for j in range(12):
		g._begin_cast(235)
		g._finish(true)
	expect(g.water.snapshot()==initial and g.ledger.total_quantity()==0, "Repeated casting cannot create/refresh/remove items or award stock")
	tick(g.tuning.spawn_interval-1.0)
	expect(g.water.serial==0 and g.water.progress>.90, "No early deposit")
	var occupied_id := 0
	var steady_anchor: Vector2 = g.water.sites[occupied_id].anchor
	tick(1.05)
	var arriving := -1
	for i in range(g.water.sites.size()):
		if g.water.sites[i].stage == Store.Stage.ARRIVING:
			arriving=i
	expect(g.water.serial==1 and arriving>=0, "World generates on clock while no magnet is cast")
	if arriving>=0:
		var alpha: float = g.water.visibility(arriving)
		var p: Vector2 = g.water.position(arriving)
		expect(alpha<.04 and not g.water.available(arriving), "Starts near-transparent and uncollectible; no instant pop or invisible pickup")
		tick(.65)
		expect(g.water.visibility(arriving)>alpha and g.water.visibility(arriving)<1 and g.water.position(arriving).distance_to(p)<16, "Continuous reveal with current drift")
		tick(.90)
		expect(g.water.visibility(arriving)==1 and g.water.available(arriving), "Fully visible, now collectible")
	expect(g.water.sites[occupied_id].anchor==steady_anchor, "Existing item retains its physical berth while another arrives")
	g.shop_ui.set_open(true)
	var before: int = g.water.serial
	tick(15)
	expect(g.water.serial>before and g.shop_ui.is_open, "The bay keeps generating while dock shop is open")
	g.shop_ui.set_open(false)
	tick(190)
	occupied=0
	for i in range(g.water.sites.size()):
		occupied+=int(g.water.available(i))
	var full_serial: int = g.water.serial
	tick(42)
	expect(occupied==g.water.sites.size() and g.water.serial==full_serial and g.water.progress==0, "Full bay caps density and banks no timer debt")

	scene()
	expect(dive_wire(), "Actual ordinary wire reachable from new save")
	var tow_position: Vector2 = g.renderer._attachment(WIRE, g.carry.find(WIRE))
	g._snap()
	expect(g.water.sites[WIRE].stage==Store.Stage.FALLING and g.water.position(WIRE).distance_to(tow_position)<1, "Line break releases actual cargo at its physical tow position")
	var emitted := false
	var saw_fade := false
	var safe := true
	for j in range(900):
		var prior_p: Vector2 = g.water.position(WIRE)
		var prior_alpha: float = g.water.visibility(WIRE)
		g._step(DT)
		var here: Vector2 = g.water.position(WIRE)
		var alpha: float = g.water.visibility(WIRE)
		if here.distance_to(prior_p) > 6.0:
			safe = safe and prior_alpha < .01 and alpha == 0.0
			emitted = true
		if g.water.sites[WIRE].stage == Store.Stage.FADING and alpha > .1 and alpha < .9:
			saw_fade = true
		safe = safe and here.y <= g._cargo_ceiling(here.x) + .01
	expect(safe and saw_fade and emitted and g.water.available(WIRE) and g.ledger.total_quantity()==0, "Snapped wire sinks, fades out, then returns elsewhere without visible teleport or bank")
	var counter: int = g.water.sites[WIRE].losses_replaced
	g._begin_cast(235)
	expect(counter==1 and g.water.sites[WIRE].losses_replaced==counter,"Recasting cannot duplicate a loss replacement")

	scene()
	# Simulate the actual starter economy until the 50-coin rate upgrade is earned.
	for sale in range(25):
		if not wait_for_wire() or not land_sell_wire():
			expect(false,"Starter economy blocked on earning run " + str(sale))
			break
	expect(g.ledger.coins==50 and g.ledger.total_quantity()==0,"Can earn rate upgrade by fishing/selling, without seed money")
	g.shop_ui.set_open(true)
	g.shop_ui._select_category(g.shop_ui.Category.ECONOMY,false)
	var carry_progress: float = g.water.progress
	expect(g.buy_upgrade("spawn") and g.ledger.coins==0 and g.ledger.upgrade_level("spawn")==1, "Real dock purchase costs 50 and persists one level")
	expect(is_equal_approx(g.water.progress,carry_progress) and g.spawn_rate==1.5,"Upgrade speeds future time by ×1.5, preserving current progress")
	expect(g.rules.price("spawn",1)==0 and g.rules.price("spawn",2)==0 and g.rules.cap("spawn")==1,"More Scrap is MAX after its one purchase")
	for key in ["line","time","speed"]:
		expect(g.rules.price(key,1)==4 and g.rules.price(key,2)==8 and g.rules.price(key,3)==14 and g.rules.price(key,6)==0 and g.rules.cap(key)==6, "Other gear now uses ×1.89: " + key)
	var until_next: float =(1-g.water.progress)*g.tuning.spawn_interval/1.5
	var sequence: int =g.water.serial
	if until_next>.15:
		tick(until_next-.12)
		expect(g.water.serial==sequence, "Upgraded timer not premature")
	tick(.17)
	expect(g.water.serial==sequence+1,"Actual upgraded interval matches base divided by 1.5")
	g.shop_ui.set_open(false)

	var path := "user://mh-current-test-" + str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec()) + ".json"
	scene(path)
	expect(land_sell_wire(), "First real landing/sale committed in temporary save")
	tick(1.5)
	var cursor: float =g.water.progress
	scene(path)
	expect(not g.water.available(WIRE) and g.ledger.coins==2 and absf(g.water.progress-cursor)<.001,"Restart preserves absent site, clock and money; cannot reroll resources")
	expect(wait_for_wire(),"Saved world continues to replenish")
	root.remove_child(g)
	g.free()
	g=null
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(path+suffix)
	print("DRIFT_WORLD ",checks-failures.size(),"/",checks," checks passed")
	quit(0 if failures.is_empty() else 1)
