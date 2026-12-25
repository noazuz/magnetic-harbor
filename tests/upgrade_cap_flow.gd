extends SceneTree
## True pointer press/release through the scene viewport; no mock purchase calls.
var game
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(text)

func pointer(p: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = p
	event.global_position = p
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)

func _run() -> void:
	root.size = Vector2i(640,360)
	game = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	game.save_path = "" # Never write real game data.
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game.ledger.coins = 10000
	game.shop_ui.set_open(true)
	await create_timer(.25).timeout
	var gear_ids: Array[String] = ["line","time","speed","capacity","value","spawn"]
	for row in gear_ids.size():
		var id := gear_ids[row]
		var cap: int = game.rules.cap(id)
		expect(cap == (1 if id in ["spawn","value"] else 6), "Correct configured ceiling for "+id)
		game.shop_ui._select_category(game.shop_ui.Category.ECONOMY if row in [4,5] else game.shop_ui.Category.EQUIPMENT,false)
		var button: Button = game.shop_ui.row_buttons[row]
		for level in range(cap):
			var price: int = game.rules.price(id,level)
			var money: int = game.ledger.coins
			var cues: int = game.sfx.fired.purchase
			var pos := button.get_global_rect().get_center()
			pointer(pos,true)
			await create_timer(.07).timeout # Holding cannot buy repeated levels.
			pointer(pos,false)
			await process_frame
			expect(game.ledger.upgrade_level(id)==level+1 and game.ledger.coins==money-price and game.sfx.fired.purchase==cues+1, "Single actual button press purchases one level: "+id)
		expect(button.disabled and button.text=="MAX", "At limit row displays disabled MAX: "+id)
		var balance: int = game.ledger.coins
		var cue_count: int = game.sfx.fired.purchase
		for n in range(8):
			var pos := button.get_global_rect().get_center()
			pointer(pos,true)
			pointer(pos,false)
		await process_frame
		expect(game.ledger.coins==balance and game.ledger.upgrade_level(id)==cap and game.sfx.fired.purchase==cue_count, "Rapid physical clicks at MAX cannot spend: "+id)
	# Simulate a loaded older outfit; all old effects remain available.
	game.ledger.upgrades = {"line":8,"time":8,"speed":7,"value":1,"spawn":6,"capacity":8}
	game._sync_outfit()
	game.shop_ui.refresh()
	expect(game.cable_limit==520.0 and game.dive_budget==30.0 and game.steering_speed==170.0 and game.capacity_limit==9 and is_equal_approx(game.spawn_rate,11.390625),"Previously earned high-level effects still used by director")
	for row in gear_ids.size():
		expect(game.shop_ui.row_buttons[row].disabled and game.shop_ui.row_buttons[row].text=="MAX","Grandfathered high-level row stays disabled MAX: "+gear_ids[row])
	print("UPGRADE_CAP_FLOW ",checks-failures,"/",checks)
	quit(1 if failures else 0)
