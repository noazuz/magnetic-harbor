extends SceneTree
## Integration check: three fresh scene instances > same unique test save. Never opens the player's real ledger.
const PREFIX := "user://mh-scrap-flow-test-"
const FIXED_DT := 1.0 / 60.0
var game
var path: String
var checks := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)

func restart() -> void:
	if game:
		root.remove_child(game)
		game.free()
	game = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	game.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	game.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	game.save_path = path
	root.add_child(game)
	game.set_process(false)

func _run() -> void:
	path = PREFIX + str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec()) + ".json"
	assert(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"))
	restart()
	await process_frame
	expect(not FileAccess.file_exists(path), "Opening a clean scene performs no save")
	game._begin_cast(298)
	for step in range(1100):
		game._step(FIXED_DT)
		if 0 in game.carry:
			break
	expect(game.carry.has(0) and not FileAccess.file_exists(path), "In-flight catch does not persist")
	game.lifting=true
	for step in range(500):
		game._step(FIXED_DT)
		if game.mode == game.SURFACE_AIM:
			break
	expect(game.ledger.inventory[0] == 1 and game.ledger.coins == 0 and FileAccess.file_exists(path), "Landing writes one item but zero coins")
	restart()
	expect(game.ledger.inventory[0] == 1 and game.wallet_shown() == 0, "Fresh scene restored the dock catch")
	game.inventory_ui.set_open(true)
	expect(game.sell_item(0) and game.ledger.coins == game.tuning.item_prices[0], "Loaded catch can be explicitly sold")
	restart()
	expect(game.ledger.inventory[0] == 0 and game.wallet_shown() == game.tuning.item_prices[0], "Sale survives second restart, with no sale sound replay")
	expect(game.sfx.fired.sale == 0 and game.sfx.fired.pickup == 0, "Loading is silent")
	for suffix in ["", ".bak"]:
		var own_test_path: String = path + suffix
		if own_test_path.begins_with(PREFIX) and FileAccess.file_exists(own_test_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(own_test_path))
	print("SCRAP_PERSISTENCE_SCENE ", checks - failed, "/", checks, " checks passed")
	quit(0 if failed == 0 else 1)
