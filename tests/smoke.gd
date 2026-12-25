extends SceneTree
## Real game entry, synthetic viewport input, in-memory save. Run --headless --script res://tests/smoke.gd.
const TICK:=1.0/60.0
var game
var checks:=0
var failures:Array[String]=[]
func _initialize()->void:call_deferred("_run")
func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures.append(label)
		push_error(label)
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	root.push_input(e,true)
func tap(code:Key)->void:key(code,true);key(code,false)
func mouse(p:Vector2,down:bool)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=p;e.global_position=p;e.pressed=down
	root.push_input(e,true)
func motion(p:Vector2)->void:
	var e:=InputEventMouseMotion.new()
	e.position=p;e.global_position=p
	root.push_input(e,true)
func click(p:Vector2)->void:motion(p);mouse(p,true);mouse(p,false)
func advance(seconds:float)->void:
	for tick in range(ceili(seconds/TICK)):game._step(TICK)
func until(mode:int,limit:=600)->bool:
	for tick in range(limit):
		if game.mode==mode:return true
		game._step(TICK)
	return game.mode==mode
func start_dive(x:float)->void:
	click(game._screen_point(Vector2(x,game.SURFACE)))
	expect(game.mode==game.CASTING,"Click at open waterline begins cast (x=%s)"%x)
	expect(until(game.DIVING) and game.dive_left==game.dive_budget,"Controls enabled only after arrival, full timer")
func wait_catch(spawn:int)->bool:
	for tick in range(1750):
		if spawn in game.carry:return true
		if game.mode!=game.DIVING:break
		game._step(TICK)
	return false
func finish_dive()->void:
	key(KEY_SPACE,true)
	expect(game.mode==game.DIVING and game.lifting,"Held Space drives winch, not instant return")
	expect(until(game.SURFACE_AIM),"Returned to dock without deadlock")
	key(KEY_SPACE,false)
func new_game()->void:
	if game:
		root.remove_child(game)
		game.free()
	game=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	game.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	game.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	game.save_path=""
	# Exhaustively test all ten debris sites in stable stock. Time-based renewal
	# is covered by shop_flow and water_stock tests, not this geometry fixture.
	game.tuning=game.tuning.duplicate(true)
	game.tuning.initial_debris_sites=PackedInt32Array(range(game.tuning.spawn_kinds.size()))
	game.tuning.spawn_interval=600.0
	root.add_child(game)
	game.set_process(false)
	# Full-outfit fixture preserves deep-seabed/camera/ten-spot coverage. Fresh paid progression is exercised by shop_flow.gd.
	for upgrade in ["line", "time", "speed"]:
		game.ledger.upgrades[upgrade] = {"line":8, "time":8, "speed":7}[upgrade] # Historic outfit fixture keeps deep-map regression coverage
	game._sync_outfit()
func run_same_x(input_key:Key,dy:float)->Dictionary:
	new_game()
	start_dive(400)
	var start:Vector2=game.hook
	if input_key!=KEY_NONE:key(input_key,true)
	if dy!=0:
		var at:Vector2=game._screen_point(game.hook)
		mouse(at+Vector2(0,dy),true)
		motion(at+Vector2(0,dy))
	advance(.16)
	var slow:float=game.vel.y
	advance(1.8)
	if input_key!=KEY_NONE:key(input_key,false)
	if dy!=0:mouse(Vector2(350,140),false)
	return {"start":start,"end":game.hook,"speed":slow,"cruise":game.vel.y}
func _run()->void:
	root.size=Vector2i(640,360)
	new_game()
	await process_frame
	expect(game.mode==game.SURFACE_AIM and game.tuning.valid(),"Tuning and configured main scene initialize")
	expect(game.ledger.coins==0 and game.ledger.total_quantity()==0,"Fresh memory inventory")
	expect(game.renderer.frame.get_size()==game.MAP and is_equal_approx(game.renderer.scale.x,game.WORLD_SCALE) and game.renderer.chart.get_size()==game.MAP,"World dimensions and slight optical zoom preserved")
	expect(game.renderer.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST and game.hud.texture_filter==CanvasItem.TEXTURE_FILTER_LINEAR,"Crisp sea and native AA text")
	expect(game.renderer.surface_view.pier.get_width()==154 and game.renderer.surface_view.pier.get_height()>game._bed(129),"Coast matches seabed pixel density")
	expect(ProjectSettings.get_setting("display/window/size/mode")==Window.MODE_FULLSCREEN and ProjectSettings.get_setting("display/window/stretch/mode")=="canvas_items","Fullscreen, scaled native input")
	expect(game._window_request(Window.MODE_WINDOWED,KEY_F11)==Window.MODE_FULLSCREEN and game._window_request(Window.MODE_FULLSCREEN,KEY_ESCAPE)==Window.MODE_WINDOWED,"Window toggles")
	var region:=Rect2i(155,118,440,137)
	var before:Image=game.renderer.frame.duplicate()
	game._step(3.3);game._draw_frame()
	expect(before.get_region(region).get_data()!=game.renderer.frame.get_region(region).get_data(),"Sea and fish continue animating")
	expect(before.get_region(Rect2i(13,49,14,6)).get_data()==game.renderer.frame.get_region(Rect2i(13,49,14,6)).get_data(),"Clouds cannot paint over cabin roof")
	click(game._screen_point(Vector2(300,game._bed(300)+4)))
	click(game._screen_point(Vector2(90,92)))
	click(game._screen_point(Vector2(395,61)))
	expect(game.mode==game.SURFACE_AIM,"Sediment, pier and sky reject casts")
	tap(KEY_I)
	expect(game.inventory_ui.is_open,"I opens the dock inventory")
	click(game._screen_point(Vector2(210,92)))
	expect(game.mode==game.SURFACE_AIM and game.inventory_ui.is_open,"Panel consumes click over underlying waterline")
	tap(KEY_ESCAPE)
	expect(not game.inventory_ui.is_open,"Escape closes inventory without starting cast")
	expect(not game.sell_item(0),"Cannot sell from outside inventory")
	click(game._screen_point(Vector2(296,game.SURFACE)))
	game._step(.075)
	expect(game.hook.y<game.HOME.y and game.dive_left==30,"Cast windup")
	expect(until(game.DESCENDING) and game.splash_time>.6 and game.sfx.fired.water_entry==1,"Single splash on entry")
	game._step(.45)
	expect(game.camera_offset.y>12 and game.camera_offset.y<95 and game.dive_left==30,"Eased transition, descent not charged")
	expect(until(game.DIVING) and game.camera_offset.y>=97,"Camera reaches steering view")
	expect(game._world_point(game._screen_point(game.hook)).distance_to(game.hook)<.001,"Round-trip physical geometry")
	tap(KEY_I)
	expect(not game.inventory_ui.is_open,"No cargo sale mid-dive")
	var base:=run_same_x(KEY_NONE,0)
	expect(base.end.y>base.start.y+25 and base.speed>0 and base.speed<base.cruise,"Hands-off sink eases into steady descent")
	# S deliberate boost has its own focused sink_boost.gd fixture.
	for vertical in [KEY_W,KEY_UP,KEY_DOWN]:
		var trial:=run_same_x(vertical,0)
		expect(trial.end.distance_to(base.end)<.002,"Vertical input cannot change trajectory: "+str(vertical))
	for offset in [-45.0,110.0]:
		var trial:=run_same_x(KEY_NONE,offset)
		expect(trial.end.distance_to(base.end)<.002,"Pointer Y cannot affect sink or steer: "+str(offset))
	var at:Vector2=game.hook
	key(KEY_D,true);advance(.5);key(KEY_D,false)
	expect(game.hook.x>at.x+35 and game.hook.y>at.y,"D steers right while sink continues")
	var right:=Vector2(617,130)
	mouse(right,true);key(KEY_A,true);advance(.60);key(KEY_A,false)
	expect(game.vel.x<0 and not game.mouse_fresh and game._steering_axis()==0,"Keyboard wins; stale pointer cannot take over")
	motion(right)
	expect(game._steering_axis()>0,"Fresh mouse movement can take back horizontal steering")
	mouse(right,false)
	at=game.hook
	motion(Vector2(120,144));mouse(Vector2(120,144),true);advance(.42);mouse(Vector2(120,144),false)
	expect(game.hook.x<at.x-12,"Held mouse steers to left")
	game._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	expect(not game.mouse_held and game.pressed.is_empty(),"Focus loss clears input")
	new_game()
	start_dive(298)
	expect(wait_catch(0),"Rusty nails collected without vertical control")
	expect(game.ledger.inventory[0]==0 and game.ledger.coins==0 and game.sfx.fired.sale==0,"Underwater haul not yet stored or monetized")
	var picked:int=game.sfx.fired.pickup
	advance(.25)
	expect(game.sfx.fired.pickup==picked,"No duplicate sound on contact")
	click(Vector2(589,334))
	expect(game.mode==game.DIVING and not game.lifting,"Former Reel area cannot recall")
	key(KEY_SPACE,true)
	expect(until(game.SURFACE_AIM) and game.ledger.inventory[0]==1 and game.ledger.coins==0,"Landing adds exactly one unit, zero coins")
	expect(game.sfx.fired.sale==0 and game.stock_pop_left>0 and game.wallet_gain==0 and game.sfx.fired.reel==1,"Landing stock feedback is distinct from selling a coin")
	key(KEY_SPACE,false)
	start_dive(544)
	expect(wait_catch(4),"Tangled wire collected")
	game._step(game.dive_left+.01)
	expect(game.mode==game.SNAPPED and game.dive_left==0 and game.sfx.fired.snap==1,"Long frame charges timer and snaps once")
	tap(KEY_SPACE)
	expect(game.mode==game.SNAPPED and 4 not in game.carry and game.water.sites[4].stage==game.water.Stage.FALLING,"Cannot save released catch with recall spam")
	expect(until(game.SURFACE_AIM) and game.ledger.total_quantity()==1 and game.ledger.inventory[0]==1 and game.ledger.coins==0,"Snap preserves dock stock and money")
	for spawn in [1,2,3,4,5,6,7,8,9]:
		var kind:int=game.tuning.spawn_kinds[spawn]
		var quantity:int=game.ledger.inventory[kind]
		# The snapped wire has moved, never teleport it to its old suspended position.
		for tick in range(1500):
			if game.water.available(spawn):break
			game._step(TICK)
		expect(game.water.available(spawn),"Expected debris remains available at site "+str(spawn))
		start_dive(game.water.position(spawn).x)
		expect(wait_catch(spawn),"Default drift reaches configured junk spot "+str(spawn))
		if spawn==3:
			advance(2)
			var floor_y:float=game.floor_for_magnet(game.hook.x)
			var first_y:float=game.hook.y
			advance(1)
			expect(absf(game.hook.y-floor_y)<.2 and absf(first_y-game.hook.y)<.2,"Settles without jitter on floor")
			var cargo:Vector2=game.renderer._attachment(spawn,0)
			expect(cargo.y<=game._cargo_ceiling(cargo.x)+.001,"Attached junk does not clip into sediment")
			key(KEY_D,true);advance(.3);key(KEY_D,false)
			expect(game.hook.y>=floor_y-.2 and game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+.01,"Lateral steering cannot lift magnet/escape cable")
		finish_dive()
		expect(game.ledger.inventory[kind]>=quantity+1 and game.ledger.coins==0,"Each landing changes stock, not wallet")
	expect(game.ledger.total_quantity()==10 and game.ledger.inventory[0]==2 and game.ledger.inventory[2]==2,"Same type from different pickups stacks")
	var serial:int=game.water.serial
	for spawn in range(game.water.sites.size()):
		expect(game.water.sites[spawn].stage==game.water.Stage.EMPTY,"Each hauled site remains empty until water renewal: "+str(spawn))
	var saved_stock:Array=game.ledger.inventory.duplicate()
	start_dive(400)
	expect(game.water.serial==serial and game.ledger.inventory==saved_stock,"New cast cannot instantly restock collected debris or change inventory")
	expect(game.water.sites[0].stage==game.water.Stage.EMPTY,"No cast-triggered regeneration")
	game.dive_left=.025
	key(KEY_SPACE,true);advance(.2)
	expect(game.mode==game.SNAPPED,"Deadline applies even while hauling")
	key(KEY_SPACE,false)
	until(game.SURFACE_AIM)
	tap(KEY_I)
	await process_frame
	expect(game.inventory_ui.row_buttons.size()==game.tuning.item_names.size(),"One sell row per resource")
	var sale_pos:Vector2=game.inventory_ui.row_buttons[0].get_global_rect().get_center()
	click(sale_pos)
	expect(game.ledger.inventory[0]==1 and game.ledger.coins==1 and game.sfx.fired.sale==1,"Real row click sells one nail at its configured price")
	expect(game.ledger.inventory[1]==saved_stock[1] and game.wallet_gain==1,"Other rows unchanged; wallet animation from actual sale only")
	advance(.8)
	expect(game.wallet_shown()==game.ledger.coins,"Coin interpolation settles to correct total")
	click(sale_pos);click(sale_pos)
	expect(game.ledger.inventory[0]==0 and game.ledger.coins==2 and game.inventory_ui.row_buttons[0].disabled and game.sfx.fired.sale==2,"Depleted row disables; repeated click cannot oversell")
	expect(not game.sell_item(-1) and not game.sell_item(6),"Reject invalid material")
	tap(KEY_ESCAPE)
	start_dive(300);game.dive_left=0;tap(KEY_SPACE);advance(TICK)
	expect(game.mode==game.SNAPPED and game.ledger.coins==2 and game.ledger.total_quantity()==8,"Exact deadline preserves sales and remaining inventory")
	until(game.SURFACE_AIM)
	for id in game.sfx.IDS:
		var voice:AudioStreamPlayer=game.sfx.voices[id]
		expect(voice.stream!=null and voice.stream.get_length()>.015 and not voice.stream.get("loop") and (game.sfx.fired[id]>0 if id not in ["purchase","shop_open","save_open","save_done","load_done","new_done","delete_done"] else game.sfx.fired[id]==0),"Real event-only one-shot "+id)
	tap(KEY_M);game.sfx.cue("pickup")
	expect(game.sfx.muted and not game.sfx.voices.pickup.playing,"M mutes game only")
	tap(KEY_M);game.sfx.cue("pickup")
	expect(not game.sfx.muted and game.sfx.voices.pickup.playing,"Unmute restores sounds")
	var original_tuning = game.tuning
	for prop in ["entry_seconds","dock_lift_seconds","credit_seconds","full_steer_distance"]:
		var invalid = original_tuning.duplicate(true)
		invalid.set(prop,0.0)
		expect(not invalid.valid(),"Zero denominator rejected: "+prop)
	var invalid = original_tuning.duplicate(true)
	invalid.cast_windup_fraction=1.0
	expect(not invalid.valid(),"Invalid cast ratio rejected")
	var fallback=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	fallback.tuning=invalid
	fallback.save_path=""
	root.add_child(fallback)
	expect(fallback.tuning.valid() and fallback.tuning.entry_seconds>0,"Invalid tuning falls back safely without modifying owner asset")
	root.remove_child(fallback)
	fallback.free()
	print("SCRAP_LOOP ",checks-failures.size(),"/",checks," checks passed")
	quit(0 if failures.is_empty() else 1)
