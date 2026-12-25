extends SceneTree
## Isolated disk slot + actual title and keyboard/GUI input flow.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://treasure-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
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


func check_destination() -> void:
	var button:Button=game.map_button
	var rect:=button.get_global_rect()
	check(rect.end.x>=630.0 and rect.end.x<=640.0 and rect.end.y<=360.0 and rect.end.y>=350.0,"Anchored lower right 6/8 logical margins")
	check(rect.position.x>game.DESIGN.x*.8 and rect.position.y>game.DESIGN.y*.8 and rect.size==Vector2(44,44),"Map button is compact and safe at right bottom")
	check(button.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST and button.get_theme_constant("icon_max_width")==36,"Crisp nearest icon")
	var target:Vector2=button.get_global_transform_with_canvas()* (button.size*.5)
	check(game.reveal_ui._target.distance_to(target)<.05,"Bottle actually aims at hidden right-hand map button")

func seed_opening() -> void:
	# Real title/slot and ledger APIs, fixture skips prior already-tested tutorial and dives.
	tap(KEY_ALT)
	click(game.debug_menu.skip_button)
	await create_timer(.28).timeout
	check(game.tutorial_stage()==Progress.Stage.COMPLETE,"Private slot tutorial skipped through actual dev button")
	var empty_ids:Array[int]=[]
	game.ledger.land(empty_ids,true)
	check(game.ledger.advance_treasure_quest(Ledger.TreasureQuest.OPEN_CHEST),"Fixture stage saved by real ledger")
	game._sync_outfit()
	game._tutorial_check()
	check(game.reveal_ui.visible and not game.map_button.visible,"Real quest controller opens unopened chest")
	check_destination()
	await create_timer(.35).timeout

func finish_opening_styled(label:String) -> void:
	var lid:Control=game.reveal_ui.get_node("Панель/Сцена/Кришка")
	var grip:Vector2=lid.get_global_transform_with_canvas()*Vector2(lid.size.x*.5,lid.size.y*.33)
	mouse_button(grip,true)
	mouse_motion(grip-Vector2(0,65))
	mouse_button(grip-Vector2(0,65),false)
	check(game.reveal_ui.state>=2,"Real mouse drag accepted")
	for i in range(250):
		if game.reveal_ui.can_continue():break
		await create_timer(.025).timeout
	check(game.reveal_ui.can_continue(),"Manual Continue is ready after rise")
	await capture("bottle-flight-"+label)
	click(game.reveal_ui.continue_button)
	await create_timer(2.0).timeout
	check(not game.reveal_ui.visible and game.map_button.visible and game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED,"Bottle arrival unlocks exactly the new map button")
	await create_timer(.35).timeout
	await capture("right-map-button-"+label)
	var rect:Rect2=game.map_button.get_global_rect()
	check(rect.end.x>630 and rect.position.x>590-1 and rect.end.y<=360,"Visible button remains on the right")
	click(game.map_button)
	await create_timer(.65).timeout
	check(game.map_ui.visible,"Native right map button click opens chart")
	await capture("ink-chart-"+label)
	click(game.map_ui.close_button)
	await create_timer(.65).timeout
	check(not game.map_ui.visible and game.map_button.visible,"Chart back closes and retains same control")

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	await title()
	await choose(0)
	await seed_opening()
	await finish_opening_styled("normal")
	await title()
	await choose(1)
	if DisplayServer.get_name()!="headless":
		root.mode=Window.MODE_WINDOWED
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await create_timer(.25).timeout
		root.size=Vector2i(800,600)
		DisplayServer.window_set_size(Vector2i(800,600))
		await create_timer(.4).timeout
		check(DisplayServer.window_get_size()==Vector2i(800,600),"Actual 800x600 client")
	await seed_opening()
	await finish_opening_styled("small")
	print("MAP_RELOCATION ",checks-fails,"/",checks)
	quit(1 if fails else 0)
