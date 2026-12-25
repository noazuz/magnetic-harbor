extends SceneTree
const TutorialHelper := preload("res://tests/tutorial_test_helpers.gd")
const TutorialProgress := preload("res://scripts/tutorial_progress.gd")
var game
var menu
var checks:=0
var failures:=0
var out:=""
const STYLE_PATH:="res://scripts/copper_nine_patch.gd"

func _initialize()->void:call_deferred("_run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _prepare(node:Node)->void:
	if node.get_script()!=null and node.get_script().resource_path=="res://scripts/harbor.gd":
		node.save_path=""

func settle()->void:
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5).timeout

func move(p:Vector2)->void:
	var e:=InputEventMouseMotion.new()
	e.position=root.get_final_transform()*p
	e.global_position=e.position
	root.push_input(e,false)

func click(control:Control)->void:
	var p:=control.get_global_rect().get_center()
	move(p)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=root.get_final_transform()*p
		e.global_position=e.position
		e.pressed=down
		root.push_input(e,false)

func key(k:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k
		e.physical_keycode=k
		e.pressed=down
		root.push_input(e,true)

func shot(label:String)->void:
	if DisplayServer.get_name()=="headless" or out.is_empty():return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join("copper-"+label+".png"))==OK,"Native screenshot "+label)

func copper(style:StyleBox)->bool:
	return style!=null and style.get_script()!=null and style.get_script().resource_path==STYLE_PATH and style.artwork!=null and style.artwork.get_width()>=96

func check_button(b:Button)->void:
	for state in ["normal","hover","pressed","disabled","focus"]:
		check(copper(b.get_theme_stylebox(state)),"Copper state "+state+" at "+str(b.get_path()))
	check(b.get_combined_minimum_size().x<=b.size.x+1.0 and b.get_combined_minimum_size().y<=b.size.y+1.0,"Button minimum fits "+str(b.get_path()))

func check_panel(node:Control)->void:
	check(copper(node.get_theme_stylebox("panel")),"Copper panel "+str(node.get_path()))

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	root.child_entered_tree.connect(_prepare)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game=current_scene
	menu=game.title_menu
	await create_timer(menu.tuning.intro_seconds+.3).timeout
	check(game.save_path=="" and menu.visible,"Actual app entry, no real save")
	for b in [menu.start,menu.get_node("ГоловнийЕкран/Налаштування"),menu.get_node("ГоловнийЕкран/Вихід")]:check_button(b)
	await shot("title")
	var settings_button:Control=menu.get_node("ГоловнийЕкран/Налаштування")
	move(settings_button.get_global_rect().get_center())
	await create_timer(.2).timeout
	await shot("title-hover")
	click(settings_button)
	await settle()
	check(menu.preferences.visible,"Actual settings button")
	check_panel(menu.preferences)
	check_button(menu.preferences.fullscreen)
	await shot("settings")
	key(KEY_ESCAPE)
	await settle()
	click(menu.get_node("ГоловнийЕкран/Вихід"))
	await settle()
	check(menu.exit_prompt.visible,"Exit confirmation opens")
	check_panel(menu.exit_prompt)
	await shot("exit-confirm")
	key(KEY_ESCAPE)
	await settle()
	var slot=game.slots.new_slot(0)
	slot.tutorial_progress=TutorialProgress.completed()
	slot.coins=42
	var cargo:Array[int]=[0,0,1,2,3,4,5]
	slot.land(cargo)
	click(menu.start)
	await settle()
	check(menu.voyages.visible and menu.slot_buttons.size()==3,"Three slot cards")
	check_panel(menu.voyages)
	for b in menu.slot_buttons:check_button(b)
	await shot("slots")
	click(menu.slot_buttons[0])
	await settle()
	check(not game.dialogue.visible and game.dialogue.theme.resource_path=="res://scenes/ui/dock_theme.tres","Completed voyage and original dialogue theme")
	game._open_dialogue()
	await shot("dialogue-unchanged")
	check(await TutorialHelper.complete(game.dialogue,self),"Mandatory dialogue preview completes without a skip")
	check(not game.dialogue.visible and game.ledger.coins==42 and game.ledger.total_quantity()==7,"Game entry kept real in-memory stock")
	await shot("hud")
	for dock in [game.shop_ui,game.inventory_ui]:
		check_button(dock.open_button)
		click(dock.open_button)
		await create_timer(dock.open_seconds+.2).timeout
		check(dock.is_open,"Click opens panel")
		check_panel(dock.panel)
		check_button(dock.close_button)
		for b in dock.row_buttons:check_button(b)
		check(copper(dock.closing_leaf.get_theme_stylebox("panel")),"Closing animation uses new frame")
		var label:="shop" if dock==game.shop_ui else "inventory"
		await shot(label)
		move(dock.row_buttons[0].get_global_rect().get_center())
		await create_timer(.15).timeout
		await shot(label+"-hover")
		var coins_before:int=game.ledger.coins
		click(dock.row_buttons[0])
		check(game.ledger.coins!=coins_before,"Existing buy/sell button action works")
		click(dock.close_button)
		await create_timer(dock.open_seconds+.1).timeout
		check(not dock.is_open,"Click closes panel")
	key(KEY_ESCAPE)
	await settle()
	check(menu.pause_panel.visible and menu.resuming,"Pause menu")
	check_panel(menu.pause_panel)
	await shot("pause")
	click(menu.get_node("Пауза/Завантажити"))
	await settle()
	check(game.save_ui.is_open,"Pause load opens save panel")
	check_panel(game.save_ui.panel)
	for b in game.save_ui.row_buttons:check_button(b)
	await shot("save-panel")
	click(game.save_ui.slot_buttons[0]["delete"])
	await settle()
	check(game.save_ui.confirm_open,"Delete confirmation opens without deleting in-memory slot")
	await shot("save-confirm")
	click(game.save_ui.confirm_cancel)
	check(not game.save_ui.confirm_open,"Cancel preserves save")
	game.save_ui.set_open(false)
	await settle()
	click(menu.get_node("Пауза/Відновити"))
	await settle()
	check(game.is_processing() and not menu.visible,"Resume intact")
	# Native underwater HUD: every instrument uses the same copper skin,
	# while its timer/cargo values and original item icons remain live.
	game.set_process(false)
	game._begin_cast(game.max_cast_x())
	for i in range(300):
		game._step(1.0/60.0)
		if game.mode==game.DIVING:break
	game._draw_frame()
	check(game.mode==game.DIVING and game.hud.cargo.visible and game.hud.timer_block.visible,"Actual underwater instruments shown")
	check(game.hud.cargo.get_node("Тло").texture.resource_path.ends_with("hud_bag.svg") and game.hud.timer_block.get_node("Тло").texture.resource_path.ends_with("hud_watch.svg"),"Cargo and timer use high-res copper plates")
	await shot("underwater-hud")
	game._finish(false)
	game.set_process(true)
	# Representative smaller window with the same high resolution source.
	if DisplayServer.get_name()!="headless":
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(960,540)
		await process_frame
		await process_frame
		game.inventory_ui.set_open(true)
		await create_timer(game.inventory_ui.open_seconds+.2).timeout
		check(root.get_visible_rect().size.x>0 and game.inventory_ui.is_open,"Small-window inventory")
		await shot("inventory-960")
		game.inventory_ui.set_open(false)
		root.size=Vector2i(800,600)
		await process_frame
		await process_frame
		game.shop_ui.set_open(true)
		await create_timer(game.shop_ui.open_seconds+.2).timeout
		await shot("shop-800")
		game.shop_ui.set_open(false)
	print("COPPER_UI ",checks-failures,"/",checks)
	quit(1 if failures else 0)
