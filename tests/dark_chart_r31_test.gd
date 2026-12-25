extends SceneTree
## Isolated disk slot + actual title and keyboard/GUI input flow.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://r31-chart-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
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
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.25).timeout
	click(menu.slot_buttons[slot])
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.25).timeout

func disk(slot: int) -> Ledger:
	var data := Ledger.new()
	data.setup(directory.path_join("slot_%d.json" % (slot + 1)))
	return data

const DT := 1.0/60.0
var out := ""

func capture(name: String) -> void:
	if out.is_empty() or DisplayServer.get_name()=="headless":return
	game._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(name+".png"))==OK,"Screenshot "+name)

func mouse_button(logical:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=root.get_final_transform()*logical
	e.global_position=e.position
	e.pressed=down
	root.push_input(e,false)

func mouse_motion(logical:Vector2) -> void:
	var e:=InputEventMouseMotion.new()
	e.position=root.get_final_transform()*logical
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(e,false)



func check_chart() -> void:
	check(game.map_ui.visible and game.map_ui.close_button.is_visible_in_tree(),"Actual dark chart open with close control")
	check(game.map_ui.find_children("*","Label",true,false).is_empty(),"No chart headings, legends or labels")
	check(game.map_ui.close_button.tooltip_text.is_empty(),"No chart hover label")

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	await title()
	await choose(0)
	tap(KEY_ALT)
	click(game.debug_menu.skip_button)
	await create_timer(.35).timeout
	check(game.tutorial_stage()==Progress.Stage.COMPLETE,"Private slot fixture ready")
	var empty:Array[int]=[]
	game.ledger.land(empty,true)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.OPEN_CHEST)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.MAP_UNLOCKED)
	game._sync_outfit()
	game._draw_frame()
	check(game.map_button.visible and game.map_button.size==Vector2(44,44),"R30 compact right map intact")
	click(game.map_button)
	await create_timer(.65).timeout
	check_chart()
	await capture("dark-chart-normal")
	click(game.map_ui.close_button)
	await create_timer(.6).timeout
	check(not game.map_ui.visible and game.map_button.visible,"Native close returns to same harbor")
	if DisplayServer.get_name()!="headless":
		root.mode=Window.MODE_WINDOWED
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await create_timer(.2).timeout
		root.size=Vector2i(800,600)
		DisplayServer.window_set_size(Vector2i(800,600))
		await create_timer(.35).timeout
		check(DisplayServer.window_get_size()==Vector2i(800,600),"Actual small client size")
	click(game.map_button)
	await create_timer(.65).timeout
	check_chart()
	await capture("dark-chart-small")
	click(game.map_ui.close_button)
	await create_timer(.6).timeout
	check(not game.map_ui.visible and game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED,"Read-only map never changes quest or travels")
	print("R31_DARK_CHART ",checks-fails,"/",checks)
	quit(1 if fails else 0)
