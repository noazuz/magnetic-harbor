extends SceneTree
## Isolated disk slot + actual title and keyboard/GUI input flow.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://debug-menu-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var dismiss_count := 0
var advancement_count := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(label)

func _prepare(node: Node) -> void:
	if node.get_script() != null and node.get_script().resource_path == "res://scripts/harbor.gd":
		node.save_path = ""
		node.slot_directory_override = directory

func key_event(code: Key, down: bool, repeat := false, alt_chord := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeat
	event.alt_pressed = alt_chord
	root.push_input(event, true)

func tap(code: Key) -> void:
	key_event(code, true)
	key_event(code, false)

func click(control: Control) -> void:
	var point := root.get_final_transform() * control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, false)

func title() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	menu = game.title_menu
	game.sfx.set_muted(true)
	await create_timer(menu.tuning.intro_seconds + 0.3).timeout

func choose(slot: int) -> void:
	click(menu.start)
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.4).timeout
	click(menu.slot_buttons[slot])
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.4).timeout

func disk(slot: int) -> Ledger:
	var data := Ledger.new()
	data.setup(directory.path_join("slot_%d.json" % (slot + 1)))
	return data

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	await title()
	check(not game.debug_menu.visible, "Debug modal starts hidden")
	tap(KEY_ALT)
	check(not game.debug_menu.visible and not paused, "Alt at the main menu does not activate")
	if not OS.is_debug_build():
		var ledger := Ledger.new()
		ledger.setup("")
		check(not ledger.debug_apply(Ledger.DebugAction.ADD_COINS, UpgradeRules.new(), {}), "Release ledger refuses debug commands")
		check(ledger.coins == 0, "Release balance unchanged")
		_finish()
		return
	await choose(0)
	check(game.dialogue.visible and game.tutorial_stage() == Progress.Stage.INTRO, "Private new slot begins mandatory story")
	game.dialogue.dismissed.connect(func(): dismiss_count += 1)
	game.dialogue.page_advanced.connect(func(_index): advancement_count += 1)
	var first: int = game.dialogue.current_page
	tap(KEY_ESCAPE)
	tap(KEY_ENTER)
	check(game.dialogue.visible and game.dialogue.current_page == first, "Ordinary Esc and early Enter cannot skip")
	for chord in [KEY_TAB, KEY_F4, KEY_A]:
		key_event(KEY_ALT, true)
		key_event(chord, true, false, true)
		key_event(chord, false, false, true)
		key_event(KEY_ALT, false)
		check(not game.debug_menu.visible, "Alt chord does not activate debug: %d" % chord)
	key_event(KEY_ALT, true)
	key_event(KEY_ALT, true, true)
	check(not game.debug_menu.visible, "Held Alt cannot toggle repeatedly")
	key_event(KEY_ALT, false)
	check(game.debug_menu.visible and paused, "Solitary Alt release opens modal during mandatory story")
	var reveal: int = game.dialogue.revealed
	var phase: float = game.phase
	await create_timer(0.25).timeout
	check(game.dialogue.revealed == reveal and is_equal_approx(game.phase, phase) and not game.dialogue.voice.playing, "World, typing and speech freeze together")
	game._step(1.0)
	check(is_equal_approx(game.phase, phase), "Manual world step cannot advance through debug modal")
	tap(KEY_ALT)
	check(not game.debug_menu.visible and not paused, "Second Alt closes and resumes prior scene")
	await create_timer(0.25).timeout
	check(game.dialogue.visible and game.dialogue.current_page == first and game.dialogue.revealed >= reveal, "Closing resumes same dialogue, not a different page")
	check(not game.apply_debug_action(Ledger.DebugAction.ADD_COINS).is_empty() and game.ledger.coins == 0, "Direct action refused when menu closed")
	tap(KEY_ALT)
	check(game.debug_menu.visible and paused, "Reopen debug menu")
	click(game.debug_menu.max_button)
	await create_timer(.28).timeout
	for id in UpgradeRules.IDS:
		check(game.ledger.upgrade_level(id) == game.rules.cap(id), "Max upgrade matches current resource: "+id)
		check(disk(0).upgrade_level(id) == game.rules.cap(id), "Max upgrade persists: "+id)
	check(game.ledger.coins == 0 and game.dialogue.visible and game.tutorial_stage() == Progress.Stage.INTRO, "Maxes for free and does not fake tutorial purchase")
	click(game.debug_menu.coins_button)
	await create_timer(.28).timeout
	check(game.ledger.coins == 100000 and disk(0).coins == 100000, "Wallet set to 100000 and persisted")
	check(game.wallet_shown() == game.ledger.coins, "Immediate HUD wallet refresh")
	click(game.debug_menu.coins_button)
	await create_timer(.28).timeout
	check(game.ledger.coins == 0 and disk(0).coins == 0, "Second explicit click resets to zero")
	click(game.debug_menu.skip_button)
	await create_timer(.35).timeout
	check(not game.debug_menu.visible and not paused and not game.dialogue.visible, "Tutorial skip closes both modals and resumes")
	check(game.tutorial_stage() == Progress.Stage.COMPLETE and disk(0).tutorial_progress.stage == Progress.Stage.COMPLETE, "Completed tutorial persists")
	check(dismiss_count == 0 and advancement_count == 0, "Debug skip does not emit normal advance/dismiss signals")
	check(game.inventory_ui.open_button.visible and game.shop_ui.open_button.visible and game.tutorial_objective().is_empty(), "Free play unlocked after final tutorial state")
	check(game.is_processing() and game.renderer.process_mode == Node.PROCESS_MODE_INHERIT, "World processing restored")
	check(game.slots.slot_info(1).status == "empty", "Other slot untouched")
	await title()
	await choose(0)
	check(game.tutorial_stage() == Progress.Stage.COMPLETE and not game.dialogue.visible, "Reload avoids replay after skip")
	check(game.ledger.coins == 0, "Reload restores zeroed debug wallet")
	for id in UpgradeRules.IDS:
		check(game.ledger.upgrade_level(id) == game.rules.cap(id), "Reload restores upgrade: "+id)
	await title()
	await choose(1)
	check(game.dialogue.visible and game.tutorial_stage() == Progress.Stage.INTRO and game.ledger.coins == 0, "Independent fresh voyage has no cheats")
	for id in UpgradeRules.IDS:
		check(game.ledger.upgrade_level(id) == 0, "Independent fresh voyage upgrade untouched: "+id)
	# External save mutations must never be overridden by a debug action.
	var guarded := Ledger.new()
	var external := directory.path_join("guarded.json")
	guarded.setup(external)
	check(guarded.commit(), "Create extra isolated transaction fixture")
	var file := FileAccess.open(external, FileAccess.WRITE)
	file.store_string("external change")
	file.close()
	check(not guarded.debug_apply(Ledger.DebugAction.ADD_COINS, UpgradeRules.new(), {}), "Stale debug transaction rejected")
	check(guarded.coins == 0 and FileAccess.get_file_as_string(external) == "external change", "Stale transaction rolls back memory, preserves external save")
	_finish()

func _finish() -> void:
	print("DEBUG_MENU: ", checks-fails, "/", checks, " passed; ", fails, " failures")
	quit(0 if fails == 0 else 1)
