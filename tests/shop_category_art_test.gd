extends SceneTree
## Isolated disk slot + actual title and keyboard/GUI input flow.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://shop-categories-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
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
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5).timeout
	click(menu.slot_buttons[slot])
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5).timeout

func disk(slot: int) -> Ledger:
	var data := Ledger.new()
	data.setup(directory.path_join("slot_%d.json" % (slot + 1)))
	return data

var out := ""

func capture(name:String)->void:
	if out.is_empty() or DisplayServer.get_name()=="headless":return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(name+".png"))==OK,"Screenshot "+name)

func category_layout(expected:Array)->void:
	var shop=game.shop_ui
	var panel_rect:Rect2=shop.panel.get_global_rect()
	var found:Array[int]=[]
	var last_bottom:=0.0
	for index in expected:
		var row:Panel=shop.category_rows[index]
		var rect:=row.get_global_rect()
		check(row.is_visible_in_tree(),"Expected visible row "+str(index))
		check(panel_rect.encloses(rect),"Full row fits panel "+str(index))
		check(last_bottom==0.0 or rect.position.y-last_bottom>=5.99,"Breathing room between rows")
		last_bottom=rect.end.y
		for child in row.get_children():
			if child is Control:
				check(rect.encloses(child.get_global_rect()),"Child fits authored row "+str(index)+" "+str(child.name)+" "+str(rect)+" / "+str(child.get_global_rect()))
			if child is Label:
				check(child.get_minimum_size().x<=child.size.x+.05 and child.get_minimum_size().y<=child.size.y+.05,"Text not clipped "+str(index)+" "+str(child.name))
		check(shop.row_buttons[index].get_minimum_size().x<=shop.row_buttons[index].size.x+.05,"Price fits")
	for index in range(shop.category_rows.size()):
		if shop.category_rows[index].is_visible_in_tree():found.append(index)
	check(found.size()==expected.size() and expected.all(func(i):return i in found),"No duplicate/other-category rows")
	check(shop.feedback_label.get_global_rect().position.y>=last_bottom+5.0,"Receipt separate from final row")
	check(panel_rect.encloses(shop.feedback_label.get_global_rect()),"Receipt remains inside frame")
	check(panel_rect.encloses(shop.back_button.get_global_rect()),"Back button fits frame")

func mouse(control:Control,down:bool)->void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=root.get_final_transform()*control.get_global_rect().get_center()
	event.global_position=event.position
	event.pressed=down
	root.push_input(event,false)

func await_transition()->void:
	await create_timer(game.shop_ui.затримка_після_кліку+game.shop_ui.час_переходу+.13).timeout

func chooser_layout()->void:
	var shop=game.shop_ui
	check(shop.category==shop.Category.CHOOSER,"Category chooser is initial page")
	check(shop.chooser_buttons.all(func(button):return button.is_visible_in_tree() and button.text.is_empty() and button.icon!=null and not button.tooltip_text.is_empty()),"Two icon-only accessible category cards")
	check(shop.category_rows.all(func(row):return not row.is_visible_in_tree()),"No products appear before deliberate choice")
	check(not shop.back_button.visible,"No product navigation on chooser")
	for button in shop.chooser_buttons:
		check(shop.panel.get_global_rect().encloses(button.get_global_rect()),"Large card inside panel")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	root.child_entered_tree.connect(_prepare)
	await title()
	await choose(0)
	tap(KEY_ALT)
	click(game.debug_menu.skip_button)
	var shop=game.shop_ui
	click(shop.open_button)
	await create_timer(.22).timeout
	chooser_layout()
	for button in shop.chooser_buttons:
		check(button.icon.get_width()>=128 and button.icon.get_height()>=128,"Original high-resolution category emblem imported")
		check(button.visual.icon==button.icon,"Mechanical visual uses the authored original emblem")
	await capture("shop-chooser-art")
	click(shop.chooser_buttons[0])
	await await_transition()
	check(shop.category==shop.Category.EQUIPMENT,"Art card opens intended category")
	await capture("shop-equipment-art")
	click(shop.back_button)
	await await_transition()
	click(shop.chooser_buttons[1])
	await await_transition()
	check(shop.category==shop.Category.ECONOMY,"Art icon navigates to economy")
	await capture("shop-economy-art")
	root.mode=Window.MODE_WINDOWED
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	await create_timer(.25).timeout
	root.size=Vector2i(800,600)
	DisplayServer.window_set_size(Vector2i(800,600))
	await create_timer(.35).timeout
	await RenderingServer.frame_post_draw
	check(DisplayServer.window_get_size()==Vector2i(800,600) and root.get_texture().get_image().get_size()==Vector2i(800,450),"Actual small window")
	await capture("shop-economy-art-small")
	click(shop.back_button)
	await await_transition()
	chooser_layout()
	await capture("shop-chooser-art-small")
	print("SHOP_CATEGORY_ART ",checks-fails,"/",checks)
	quit(1 if fails else 0)
