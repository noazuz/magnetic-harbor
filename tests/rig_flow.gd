extends SceneTree
const TICK := 1.0/60.0
var g
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)
func key(down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.physical_keycode = KEY_SPACE
	e.pressed = down
	root.push_input(e,true)
func tick(sec: float) -> void:
	for i in range(ceili(sec/TICK)): g._step(TICK)
func until(m: int) -> bool:
	for i in range(950):
		if g.mode == m: return true
		g._step(TICK)
	return false
func fresh() -> void:
	if g:
		root.remove_child(g)
		g.free()
	g = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	g.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	g.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	g.save_path = ""
func start(x: float) -> void:
	g._begin_cast(x)
	check(until(g.DIVING), "Actual dive begins")
func _run() -> void:
	fresh()
	var dock := g.get_node("WorldRenderer/Surface/Pier/PulleyAnchor") as Marker2D
	var start_hook := g.get_node("WorldRenderer/Surface/Pier/MagnetHome") as Marker2D
	var berth := g.get_node("WorldRenderer/SalvageSites/Site10") as Marker2D
	var original := dock.position
	dock.position += Vector2(9,-3)
	start_hook.position += Vector2(8,2)
	berth.position += Vector2(11,0)
	check(g.get_node("WorldRenderer/Schools").get_child_count()==6 and g.get_node("GameAudio").get_child_count()==21 and g.get_node_or_null("GameAudio/LineLimitSound") is AudioStreamPlayer and g.get_node_or_null("GameAudio/MenuMusic") is AudioStreamPlayer and g.get_node_or_null("GameAudio/WaterExitSound") is AudioStreamPlayer and g.get_node_or_null("GameAudio/CatchBankedSound") is AudioStreamPlayer,"Packed scene already contains editable schools/audio before _ready")
	root.add_child(g)
	g.set_process(false)
	await process_frame
	check(g.pulley_anchor.is_equal_approx(original+Vector2(9,-3)) and g.home_anchor.is_equal_approx(start_hook.position),"Moved actual rig markers control throw and dock anchors")
	check(absf(g.water.sites[9].anchor.x-g.tuning.spawn_x[9]-11.0)<.01,"Moved berth changes the actual collectible spawn")
	check(g.rig.dock_cable.points[0].distance_to(g.pulley_anchor)<.1,"Rendered line follows the moved winch")
	key(true)
	check(until(g.DIVING) and not g.lifting,"Space held over casting does not auto-haul underwater")
	var first: Vector2 = g.hook
	tick(.3)
	check(g.hook.y>first.y and not g.lifting,"Holding cast key cannot start winch without release")
	key(false);key(true);tick(.2)
	check(g.lifting and g.vel.y<0 and g.mode==g.DIVING,"Hold accelerates upward but remains underwater with timer")
	var before: float = g.dive_left
	var y: float = g.hook.y
	key(false);tick(.06)
	check(not g.lifting and g.vel.y<0 and g.hook.y<y and g.dive_left<before,"Release retains upward momentum and charges time")
	tick(.8)
	check(g.vel.y>0 and g.mode==g.DIVING,"Automatic sinking returns after releasing")
	g._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(not g.lifting and not g.lift_armed,"Focus loss disarms an old hold")
	g._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check(not g.lifting,"Focus return never synthesizes a lift")
	key(true)
	check(g.lifting,"First fresh non-echo Space after focus return wins")
	key(false)
	var instant: Vector2 = g.hook
	key(true);key(false);tick(TICK)
	check(g.mode==g.DIVING and g.hook.distance_to(instant)<2.0,"A tap never teleports or banks cargo")
	g.dive_left=.10
	key(true);tick(.17)
	check(g.mode==g.SNAPPED and g.ledger.total_quantity()==0,"Still submerged on expiry: held winch snaps exactly once")
	key(false);check(until(g.SURFACE_AIM),"Returns cleanly after a failed lift")
	fresh();root.add_child(g);g.set_process(false)
	start(235)
	for i in range(300):
		if 9 in g.carry:break
		g._step(TICK)
	check(9 in g.carry,"Beginner can catch the wire above sediment")
	tick(.5)
	key(true)
	for k in range(600):
		if g.hook.y<g.SURFACE or g.mode!=g.DIVING:break
		g._step(TICK)
	check(g.mode==g.DIVING and g.hook.y<g.SURFACE and g.ledger.total_quantity()==0,"Surfacing does not end the dive or bank a find")
	var budget_at_exit: float=g.dive_left
	tick(.05)
	check(g.dive_left<budget_at_exit,"Clock continues until the actual bank hook")
	check(until(g.SURFACE_AIM) and g.ledger.inventory[4]==1,"Landing banks exactly once and does not auto-cast again")
	key(false)
	check(not g.sell_all_items(),"Sell All cannot run outside inventory")
	var extra: Array[int] = [0,1,3,4]
	g.ledger.land(extra)
	g.inventory_ui.set_open(true)
	var quote: int=g.ledger.all_sale_value(g.tuning.item_prices)
	var old_coins: int=g.ledger.coins
	var old_cues: int=g.sfx.fired.sale
	check(g.sell_all_items() and g.ledger.coins==old_coins+quote and g.ledger.total_quantity()==0,"One action sells every kind at configured prices")
	check(g.sfx.fired.sale==old_cues+1 and not g.sell_all_items() and g.sfx.fired.sale==old_cues+1,"Empty/double transaction does not pay or chime")
	g.inventory_ui.set_open(false)
	start(290)
	for i in range(215):
		g.pressed[KEY_D] = i%60<30
		g.pressed[KEY_A] = i%60>=30
		g._step(TICK)
	check(g.hook.distance_to(g.pulley_anchor)<=g.paid_line_limit()+.01 and g.hook.y<=g.floor_for_magnet(g.hook.x)+.01,"Rapid reversals stay inside cable and seabed")

	for fps in [30.0,60.0,120.0]:
		fresh(); root.add_child(g);g.set_process(false)
		start(235)
		var previous: Vector2=g.hook
		var smooth:=true
		var in_bounds:=true
		var dt: float=1.0/fps
		for i in range(roundi(fps*1.0)):
			g.pressed[KEY_D]=true;g._step(dt)
			smooth=smooth and g.hook.distance_to(previous)<115.0*dt+.5
			previous=g.hook
		g.pressed.clear()
		key(true)
		for i in range(roundi(fps*4.5)):
			if g.mode!=g.DIVING:break
			g._step(dt)
			smooth=smooth and g.hook.distance_to(previous)<140.0*dt+.5
			in_bounds=in_bounds and g.hook.distance_to(g.pulley_anchor)<=g.paid_line_limit()+.03
			previous=g.hook
		check(g.mode==g.SURFACE_AIM and smooth and in_bounds,"Continuous legal ascent under actual held input at "+str(fps)+" Hz")
		key(false)
	fresh();root.add_child(g);g.set_process(false)
	start(235)
	key(true)
	g.hook=g.home_anchor+Vector2(g.rig.physics.bank_contact_radius+.05,0);g.vel=Vector2(-118,0);g.dive_left=.004
	g._step(TICK)
	check(g.mode==g.SURFACE_AIM,"Bank hook physically reached before a deadline inside one tick is safe")
	key(false)
	print("NODE_RIG_FLOW ",checks-failures,"/",checks)
	quit(1 if failures else 0)
