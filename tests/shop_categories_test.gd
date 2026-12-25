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
	check(game.dialogue.visible and not game.shop_ui.open_button.visible,"Tutorial still gates shop")
	tap(KEY_ALT)
	click(game.debug_menu.coins_button)
	click(game.debug_menu.skip_button)
	check(game.tutorial_stage()==Progress.Stage.COMPLETE and game.shop_ui.open_button.visible,"Actual tutorial completion unlocks shop")
	game.sfx.set_levels(0.0,.4)
	game.sfx.set_muted(false)
	var shop=game.shop_ui
	var open_count:int=game.sfx.fired.shop_open
	click(shop.open_button)
	await create_timer(.25).timeout
	check(shop.is_open and game.sfx.fired.shop_open==open_count+1,"Real opener gives exactly one existing sound")
	chooser_layout()
	await capture("shop-chooser")
	var coins:int=game.ledger.coins
	check(not game.buy_upgrade("line") and game.ledger.coins==coins,"Direct purchase forbidden on chooser")
	var card=shop.chooser_buttons[0]
	var hit_box:Rect2=card.get_global_rect()
	var clicks:int=game.sfx.fired.shop_click
	mouse(card,true)
	for i in range(15):
		if card.visual.scale.x<.96 and card.visual.position.y>.9:break
		await process_frame
	check(card.visual.scale.x<.96 and card.visual.position.y>.9,"Actual pressed art depresses and shifts "+str(card.visual.scale)+" "+str(card.visual.position))
	check(card.get_global_rect()==hit_box,"Interactive hitbox unchanged by animation")
	check(game.sfx.fired.shop_click==clicks,"Holding a button does not emit an accepted sound early")
	await capture("shop-card-pressed")
	mouse(card,false)
	check(shop.transition_busy and game.sfx.fired.shop_click==clicks+1,"Release accepts exactly one navigation sound")
	check(game.sfx.voices.shop_click.playing and is_equal_approx(game.sfx.voices.shop_click.volume_linear,game.sfx.base_volume.shop_click*.4),"Actual audio voice started at configured effects level")
	click(shop.chooser_buttons[1])
	check(game.sfx.fired.shop_click==clicks+1 and game.ledger.coins==coins,"Rapid second click safely ignored")
	await create_timer(.14).timeout
	check(shop.category==shop.Category.EQUIPMENT and shop.transition_busy,"Real category animation after button recoil")
	await await_transition()
	check(not shop.transition_busy and shop.category==shop.Category.EQUIPMENT,"Selected equipment page settles")
	category_layout([0,1,2,3,6])
	check(shop.back_button.visible and shop.back_button.icon!=null and shop.back_button.text.is_empty() and not shop.panel.has_node("Обладнання") and not shop.panel.has_node("Економіка"),"Product page has only icon Back")
	await capture("shop-equipment")
	var gear=shop.row_buttons[6]
	hit_box=gear.get_global_rect()
	var purchase_count:int=game.sfx.fired.purchase
	mouse(gear,true)
	for i in range(15):
		if gear.visual.scale.x<.96 and gear.visual.position.y>.9:break
		await process_frame
	check(gear.visual.scale.x<.96 and gear.visual.position.y>.9 and gear.get_global_rect()==hit_box,"Buy has real stable mechanical press "+str(gear.visual.scale)+" "+str(gear.visual.position))
	await capture("shop-buy-pressed")
	mouse(gear,false)
	check(game.ledger.upgrade_level("reel")==1 and game.ledger.coins==coins-game.rules.price("reel",0),"Release buys once")
	check(game.sfx.fired.purchase==purchase_count+1 and game.sfx.fired.shop_click==clicks+1,"Only accepted purchase cue, no duplicate click cue")
	await create_timer(.22).timeout
	check(gear.visual.scale.distance_to(Vector2.ONE)<.01 and gear.visual.position.length()<.1,"Spring settles exactly")
	var previous:int=game.sfx.fired.shop_click
	shop._request_category(shop.Category.ECONOMY)
	check(game.sfx.fired.shop_click==previous and shop.category==shop.Category.EQUIPMENT,"Direct quick-switch is rejected")
	click(shop.back_button)
	await await_transition()
	chooser_layout()
	click(shop.chooser_buttons[1])
	await await_transition()
	check(shop.category==shop.Category.ECONOMY,"Icon navigation to Economy")
	category_layout([4,5])
	await capture("shop-economy")
	coins=game.ledger.coins
	purchase_count=game.sfx.fired.purchase
	click(shop.row_buttons[4])
	check(game.ledger.upgrade_level("value")==1 and game.ledger.coins==coins-game.rules.price("value",0),"Real economy purchase")
	await create_timer(.22).timeout
	var disabled_button=shop.row_buttons[4]
	mouse(disabled_button,true)
	await create_timer(.10).timeout
	mouse(disabled_button,false)
	check(disabled_button.disabled and disabled_button.visual.scale==Vector2.ONE and game.sfx.fired.purchase==purchase_count+1,"Disabled MAX gives no depression or new sound")
	previous=game.sfx.fired.shop_click
	tap(KEY_ESCAPE)
	await await_transition()
	check(shop.is_open and game.sfx.fired.shop_click==previous+1,"Escape navigates back instead of closing products")
	chooser_layout()
	shop.chooser_buttons[0].grab_focus()
	tap(KEY_RIGHT)
	check(root.gui_get_focus_owner()==shop.chooser_buttons[1],"Keyboard focus switches to category card")
	tap(KEY_ENTER)
	await await_transition()
	check(shop.category==shop.Category.ECONOMY,"Keyboard accept opens icon category")
	click(shop.back_button)
	await await_transition()
	chooser_layout()
	tap(KEY_ESCAPE)
	check(not shop.is_open,"Escape closes chooser")
	tap(KEY_U)
	await create_timer(.25).timeout
	chooser_layout()
	click(shop.chooser_buttons[0])
	click(shop.close_button)
	check(not shop.is_open,"Close while transitioning cancels pending page")
	tap(KEY_U)
	await await_transition()
	chooser_layout()
	if DisplayServer.get_name()!="headless":
		root.mode=Window.MODE_WINDOWED
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await create_timer(.25).timeout
		root.size=Vector2i(800,600)
		DisplayServer.window_set_size(Vector2i(800,600))
		await create_timer(.35).timeout
		await RenderingServer.frame_post_draw
		check(DisplayServer.window_get_size()==Vector2i(800,600) and root.get_texture().get_image().get_size()==Vector2i(800,450),"Actual window 800x600 with 16:9 content")
		chooser_layout()
		await capture("shop-chooser-small")
		click(shop.chooser_buttons[0])
		await await_transition()
		category_layout([0,1,2,3,6])
		await capture("shop-equipment-small")
		click(shop.back_button)
		await await_transition()
		click(shop.chooser_buttons[1])
		await await_transition()
		category_layout([4,5])
		await capture("shop-economy-small")
		coins=game.ledger.coins
		click(shop.row_buttons[5])
		check(game.ledger.coins==coins-game.rules.price("spawn",0) and game.ledger.upgrade_level("spawn")==1,"Small window economy purchase")
	check(disk(0).upgrade_level("reel")==1 and disk(0).upgrade_level("value")==1,"Existing slot transactions unaffected")
	print("SHOP_MOTION ",checks-fails,"/",checks)
	quit(1 if fails else 0)
