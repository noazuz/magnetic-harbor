extends SceneTree
## End-to-end progression through the real main scene from a zero-value memory ledger.
const DT := 1.0 / 60.0
const START_WIRE_X := 235.0
const START_WIRE_SPAWN := 9
const WIRE_KIND := 4
const ADJACENT_WATER_X := 300.0
var game
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)

func press_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)

func tap(code: Key) -> void:
	press_key(code, true)
	press_key(code, false)

func click(p: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = p
	move.global_position = p
	root.push_input(move, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = p
		event.global_position = p
		event.pressed = down
		root.push_input(event, true)

func advance(seconds: float) -> void:
	for tick in range(roundi(seconds / DT)):
		game._step(DT)

func until(target: int) -> bool:
	for tick in range(900):
		if game.mode == target:
			return true
		game._step(DT)
	return false

func collect_wire_sell() -> bool:
	if game.mode != game.SURFACE_AIM:
		return false
	if game.shop_ui.is_open:
		tap(KEY_ESCAPE)
	# Do not assume a cast magically renews stock. Time at the dock allows
	# the current to bring a replacement to the stable shallow starter site.
	var max_wait_ticks: int = ceili((game.tuning.spawn_interval * (game.water.sites.size() + 1) + game.tuning.emerge_seconds) / DT)
	for tick in range(max_wait_ticks):
		if game.water.sites[START_WIRE_SPAWN].stage == game.water.Stage.LOOSE:
			break
		game._step(DT)
	if game.water.sites[START_WIRE_SPAWN].stage != game.water.Stage.LOOSE:
		return false
	var wire_x: float = game.water.position(START_WIRE_SPAWN).x
	click(game._screen_point(Vector2(wire_x, game.SURFACE)))
	if not until(game.DIVING):
		return false
	var stock_before: int = game.ledger.total_quantity()
	var money_before: int = game.ledger.coins
	for tick in range(360):
		if START_WIRE_SPAWN in game.carry:
			break
		game._step(DT)
	if START_WIRE_SPAWN not in game.carry:
		return false
	expect(game.dive_left > 2.0, "Starter wire leaves human reaction time for a safe recall")
	press_key(KEY_SPACE,true)
	if not until(game.SURFACE_AIM):
		return false
	press_key(KEY_SPACE,false)
	expect(game.ledger.total_quantity() == stock_before + 1 and game.ledger.coins == money_before, "A safe landing adds one wire but no money")
	tap(KEY_I)
	var sell: Button = game.inventory_ui.row_buttons[WIRE_KIND]
	click(sell.get_global_rect().get_center())
	tap(KEY_ESCAPE)
	return game.ledger.coins == money_before + game.tuning.item_prices[WIRE_KIND] and game.ledger.total_quantity() == stock_before

func buy_from_row(id: String, row: int) -> void:
	if not game.shop_ui.is_open:
		tap(KEY_U)
	var price: int = game.rules.price(id, game.ledger.upgrade_level(id))
	var cash: int = game.ledger.coins
	var previous: int = game.ledger.upgrade_level(id)
	game.shop_ui._select_category(game.shop_ui.Category.ECONOMY if row in [4,5] else game.shop_ui.Category.EQUIPMENT,false)
	click(game.shop_ui.row_buttons[row].get_global_rect().get_center())
	expect(game.ledger.coins == cash - price and game.ledger.upgrade_level(id) == previous + 1, "Real row charges once and raises " + id)
	expect(game.wallet_gain == 0 and game.wallet_to == game.ledger.coins, "Spending never emits positive sale credit")
	advance(1.0)
	expect(game.wallet_shown() == game.ledger.coins, "Wallet settles after debit")
	tap(KEY_ESCAPE)

func _run() -> void:
	root.size = Vector2i(640,360)
	game = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	game.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	game.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	game.save_path = ""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	expect(game.rules.valid() and game.dive_budget == 6.0 and game.cable_limit == 160.0 and game.steering_speed == 86.0, "Fresh save: six seconds, short line, baseline steering")
	expect(game.ledger.coins == 0 and game.ledger.total_quantity() == 0, "Unseeded new player")
	var initial_range: float = game.max_cast_x()
	click(game._screen_point(Vector2(initial_range + 15, game.SURFACE)))
	expect(game.mode == game.CASTING and is_equal_approx(game.entry.x,initial_range), "Short line casts to its nearest edge from farther water")
	game._finish(false)
	tap(KEY_U)
	expect(game.shop_ui.is_open and not game.inventory_ui.is_open, "U opens shop at dock")
	expect(not game.buy_upgrade("speed") and game.sfx.fired.purchase == 0 and game.ledger.coins == 0, "Insufficient coins no debit, level or chime")
	tap(KEY_I)
	expect(game.inventory_ui.is_open and not game.shop_ui.is_open, "I replaces the shop with stockroom")
	tap(KEY_U)
	expect(game.shop_ui.is_open and not game.inventory_ui.is_open, "U replaces the inventory")
	click(game._screen_point(Vector2(235,92)))
	expect(game.mode == game.SURFACE_AIM, "Shop blocks cast")
	tap(KEY_ESCAPE)
	expect(collect_wire_sell(), "Fresh six-second economy earns first purchase with one real outing")
	buy_from_row("speed", 2)
	expect(game.ledger.upgrade_level("speed") == 1 and game.steering_speed == 98 and game.cable_limit == 160, "Speed upgrade affects only horizontal movement")
	expect(collect_wire_sell(), "Shallow common junk renews even after speed-first spending")
	buy_from_row("line", 0)
	expect(game.max_cast_x() > initial_range and game.cable_limit == 205.0, "Longer line expands both cast reach and underwater radius")
	click(game._screen_point(Vector2(initial_range + 15, game.SURFACE)))
	expect(until(game.DIVING) and game.dive_left == 6.0, "Newly unlocked target reachable; only control time counts")
	press_key(KEY_D, true)
	advance(1.5)
	press_key(KEY_D, false)
	expect(game.vel.x > 88.0 and absf(game.hook.distance_to(game.pulley_anchor)) <= game.paid_line_limit() + .05, "Actual underwater movement uses purchased horizontal speed")
	tap(KEY_U)
	expect(not game.shop_ui.is_open and not game.buy_upgrade("line"), "No underwater transactions")
	advance(4.52)
	expect(game.mode == game.SNAPPED and game.dive_left == 0.0, "Unupgraded dive really expires at six")
	expect(until(game.SURFACE_AIM), "Snap returns cleanly")
	expect(collect_wire_sell(), "After snap, continuous water renewal replenishes starter resources")
	buy_from_row("time", 1)
	expect(game.dive_budget == 9.0 and game.sfx.fired.purchase == 3, "Only real upgrades play a chime; time upgraded to nine")
	click(game._screen_point(Vector2(ADJACENT_WATER_X,game.SURFACE)))
	expect(until(game.DIVING) and game.dive_left == 9.0, "Next dive actually starts at upgraded duration")
	advance(6.1)
	expect(game.mode == game.DIVING and game.dive_left > 2.85, "New timer grants real extra control time")
	var depth: float = game.hook.y - game.SURFACE
	expect(depth > 160.0 and depth <= 205.05, "Purchased line enables greater real depth, remains bounded")
	advance(3.0)
	expect(game.mode == game.SNAPPED and game.sfx.fired.snap == 2, "Extended deadline still snaps exactly once")
	expect(game.sfx.voices.purchase.stream.get_length() > .05 and game.sfx.voices.purchase.volume_db < 0, "Purchase uses real quiet, finite one-shot")
	for cue in ["shop_open", "inventory_open", "panel_close"]:
		var voice: AudioStreamPlayer = game.sfx.voices[cue]
		expect(game.sfx.fired[cue] > 0 and voice.stream != null and not voice.stream.get("loop"), "Panel interaction triggers a real one-shot: " + cue)
	print("OUTFITTER_FLOW ", checks-failures.size(), "/", checks, " checks passed")
	quit(0 if failures.is_empty() else 1)
