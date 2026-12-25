extends SceneTree
## End to end through the game's actual title/slot, real input, transactions,
## and a private disk-save directory. Never uses an existing player's profile.
const Progress := preload("res://scripts/tutorial_progress.gd")
const Ledger := preload("res://scripts/catch_ledger.gd")
const DT := 1.0/60.0
var game
var menu
var checks := 0
var failures := 0
var out := ""
var directory := "user://tutorial-private-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]

func _initialize()->void:call_deferred("_run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _prepare(node:Node)->void:
	if node.get_script()!=null and node.get_script().resource_path=="res://scripts/harbor.gd":
		node.save_path=""
		node.slot_directory_override=directory

func click(control:Control)->void:
	click_point(control.get_global_rect().get_center())

func click_point(p:Vector2)->void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=root.get_final_transform()*p
		e.global_position=e.position
		e.pressed=down
		root.push_input(e,false)

func key_event(k:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	root.push_input(e,true)

func key(k:Key)->void:
	key_event(k,true)
	key_event(k,false)

func settle()->void:
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5).timeout

func capture(label:String)->void:
	if out.is_empty() or DisplayServer.get_name()=="headless":return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join("tutorial-"+label+".png"))==OK,"Screenshot "+label)

func open_title()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game=current_scene
	menu=game.title_menu
	game.sfx.set_muted(true)
	await create_timer(menu.tuning.intro_seconds+.3).timeout

func choose(index:int)->void:
	click(menu.start)
	await settle()
	click(menu.slot_buttons[index])
	await settle()

func ready_page()->void:
	var d=game.dialogue
	# Mute is a normal game preference, so the logical page can be exercised
	# at deterministic simulation speed without waiting for an audio device.
	d.set_process(false)
	for i in range(600):
		if d.can_advance():break
		d._process(.05)
		if i%50==0:await process_frame
	check(d.can_advance() and d.revealed==d.dialogue_text.length() and not d.voice.playing,"Full text, speech and Continue animation complete")
	check(d.message.get_content_height()<=d.message.size.y+1.0,"Page fits dialogue text area")
	d.set_process(true)

func finish_dialogue(label:String)->void:
	check(game.dialogue.visible,"Expected "+label+" dialogue")
	var watchdog:=0
	while game.dialogue.visible and watchdog<20:
		var page:int=game.dialogue.current_page
		await ready_page()
		if watchdog==0:await capture(label)
		click(game.dialogue.continue_button)
		await process_frame
		if game.dialogue.visible:
			check(game.dialogue.current_page==page+1,"Continue advances exactly one page")
		watchdog+=1
	check(not game.dialogue.visible,"Completed mandatory "+label+" dialogue")

func disk()->Ledger:
	var l:=Ledger.new()
	l.setup(directory.path_join("slot_1.json"))
	return l

func fish()->bool:
	# Direct cast toward a real accessible starter object; then actually hold
	# Space until the game reaches shore contact and banks it.
	game.set_process(false)
	var best:=-1
	var depth:=INF
	for i in game.tuning.shallow_drift_sites:
		if game.water.available(i):
			var pos:Vector2=game.water.position(i)
			if pos.y<depth:
				depth=pos.y
				best=i
	if best<0:
		for j in range(600):
			game.water.tick(DT,1.0)
		for i in game.tuning.shallow_drift_sites:
			if game.water.available(i):
				best=i
				break
	if best<0:return false
	var x:float=clampf(game.water.position(best).x,game.tuning.cast_min_x,game.max_cast_x())
	var before:int=game.ledger.total_quantity()
	click_point(game._screen_point(Vector2(x,game.SURFACE+10)))
	for i in range(300):
		game._step(DT)
		if game.mode==game.DIVING:break
	if game.mode!=game.DIVING:return false
	for i in range(300):
		if game.mode!=game.DIVING or not game.carry.is_empty():break
		var dx:float=game.water.position(best).x-game.hook.x
		game.pressed[KEY_A]=dx<-6.0
		game.pressed[KEY_D]=dx>6.0
		game._step(DT)
	game.pressed.clear()
	if game.carry.is_empty():return false
	key_event(KEY_SPACE,true)
	for i in range(500):
		game._step(DT)
		if game.mode!=game.DIVING:break
	key_event(KEY_SPACE,false)
	var success:bool=game.mode==game.SURFACE_AIM and game.ledger.total_quantity()==before+1
	if not game.dialogue.visible:game.set_process(true)
	await process_frame
	if not game.dialogue.visible:
		game.camera_offset=Vector2.ZERO
		game._draw_frame()
	return success

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	root.child_entered_tree.connect(_prepare)
	await open_title()
	await choose(0)
	check(game.dialogue.visible and game.tutorial_stage()==Progress.Stage.INTRO,"New slot begins story")
	check(not game.inventory_ui.open_button.visible and not game.shop_ui.open_button.visible,"Inventory and shop hidden before training")
	var first:int=game.dialogue.current_page
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	key(KEY_I)
	key(KEY_U)
	game.inventory_ui.set_open(true)
	game.shop_ui.set_open(true)
	game._begin_cast(game.surface_x)
	check(game.dialogue.visible and game.dialogue.current_page==first and not game.inventory_ui.is_open and not game.shop_ui.is_open and game.mode==game.SURFACE_AIM,"Cannot skip intro, open panels, or cast")
	await capture("story-typing")
	await ready_page()
	await capture("story-continue")
	click(game.dialogue.continue_button)
	await process_frame
	check(game.dialogue.current_page==1 and disk().tutorial_progress.page==1,"Completed page persisted atomically")
	var held:=InputEventKey.new()
	held.keycode=KEY_ENTER
	held.physical_keycode=KEY_ENTER
	held.pressed=true
	held.echo=true
	for repeat in range(4):root.push_input(held,true)
	key(KEY_ENTER)
	check(game.dialogue.current_page==1 and game.dialogue.typing,"Held/repeated Enter cannot advance another page")
	# Simulate closing the session during page two, then select same real slot.
	await open_title()
	await choose(0)
	check(game.dialogue.visible and game.dialogue.current_page==1,"Interrupted story resumes at persisted page")
	await finish_dialogue("story-resumed")
	check(game.tutorial_stage()==Progress.Stage.CATCH and game.hud.tutorial_plate.visible and game.hud.tutorial_plate.size.x<268.0,"After story, compact catch objective")
	check(not game.inventory_ui.open_button.visible and not game.shop_ui.open_button.visible,"Store controls remain locked during practice")
	key(KEY_I)
	key(KEY_U)
	check(not game.inventory_ui.is_open and not game.shop_ui.is_open,"Hotkeys cannot bypass hidden buttons")
	await capture("catch-objective")
	for i in range(game.tutorial_tuning.catch_target()):
		check(await fish(),"Actual banked starter find "+str(i+1))
		check(int(disk().tutorial_progress.banked)==i+1,"Banked count persisted with inventory transaction")
		if i+1<game.tutorial_tuning.catch_target():
			check(not game.dialogue.visible and game.tutorial_stage()==Progress.Stage.CATCH,"Only full catch quota advances")
			await capture("first-catch")
			await open_title()
			await choose(0)
			check(not game.dialogue.visible and game.tutorial_stage()==Progress.Stage.CATCH and int(game.ledger.tutorial_progress.banked)==i+1 and game.ledger.total_quantity()==i+1,"Restart during catch stage preserves completed catch exactly once")
	check(game.dialogue.visible and game.tutorial_stage()==Progress.Stage.INVENTORY_INTRO,"Required banked finds open sale instruction")
	await finish_dialogue("inventory-instruction")
	check(game.tutorial_stage()==Progress.Stage.SELL and game.inventory_ui.open_button.visible and not game.shop_ui.open_button.visible,"Only inventory unlocks after instruction")
	key(KEY_U)
	check(not game.shop_ui.is_open,"Shop still gated")
	key(KEY_I)
	await create_timer(game.inventory_ui.open_seconds+.15).timeout
	check(game.inventory_ui.is_open and not game.hud.tutorial_plate.visible,"Actual I opens inventory; objective hidden behind the panel")
	await capture("inventory-unlocked")
	var first_kind:=-1
	for i in range(game.ledger.inventory.size()):
		if game.ledger.inventory[i]>0:
			first_kind=i
			break
	check(first_kind>=0,"Actual collected stock is present")
	if first_kind<0:quit(1);return
	click(game.inventory_ui.row_buttons[first_kind])
	await process_frame
	check(game.dialogue.visible and game.tutorial_stage()==Progress.Stage.SHOP_INTRO and disk().tutorial_progress.sold==1 and game.ledger.coins>0,"Actual sale advances once, atomically persisted")
	await finish_dialogue("shop-instruction")
	check(game.tutorial_stage()==Progress.Stage.BUY and game.shop_ui.open_button.visible and game.inventory_ui.open_button.visible,"Shop unlocks after instruction")
	key(KEY_U)
	await create_timer(game.shop_ui.open_seconds+.15).timeout
	check(not game.hud.tutorial_plate.visible,"Objective does not peek behind shop panel")
	await capture("shop-unlocked")
	var cost:int=game.rules.price("line",game.ledger.upgrade_level("line"))
	check(game.ledger.coins<cost,"One real starter sale deliberately leaves insufficient coins")
	click(game.shop_ui.chooser_buttons[0])
	await create_timer(game.shop_ui.затримка_після_кліку+game.shop_ui.час_переходу+.10).timeout
	check(game.shop_ui.category==game.shop_ui.Category.EQUIPMENT,"Deliberate gear choice exposes first upgrade")
	check(not game.buy_upgrade("line") and game.tutorial_stage()==Progress.Stage.BUY,"Insufficient funds do not skip upgrade or charge")
	game.shop_ui.set_open(false)
	key(KEY_I)
	await process_frame
	game.sell_all_items()
	game.inventory_ui.set_open(false)
	var attempts:=0
	while game.ledger.coins<cost and attempts<5:
		check(await fish(),"Catch extra scrap when funds are low")
		key(KEY_I)
		await process_frame
		check(game.sell_all_items(),"Real sale earns missing coins")
		game.inventory_ui.set_open(false)
		attempts+=1
	check(game.ledger.coins>=cost,"Normal catch/sell loop can afford first upgrade")
	key(KEY_U)
	await create_timer(game.shop_ui.open_seconds+.15).timeout
	click(game.shop_ui.chooser_buttons[0])
	await create_timer(game.shop_ui.затримка_після_кліку+game.shop_ui.час_переходу+.10).timeout
	click(game.shop_ui.row_buttons[0])
	await process_frame
	check(game.dialogue.visible and game.tutorial_stage()==Progress.Stage.FAREWELL and disk().tutorial_progress.bought==1 and game.ledger.upgrade_level("line")==1,"Actual purchase opens departure dialogue")
	await finish_dialogue("farewell")
	check(game.tutorial_stage()==Progress.Stage.COMPLETE and disk().tutorial_progress.stage==Progress.Stage.COMPLETE and not game.hud.tutorial_plate.visible,"Finished tutorial persisted and objective disappears")
	await capture("free-play")
	key(KEY_ESCAPE)
	await settle()
	click(menu.get_node("Пауза/Відновити"))
	await settle()
	check(not game.dialogue.visible and game.tutorial_stage()==Progress.Stage.COMPLETE,"Pause/resume does not replay tutorial")
	await open_title()
	await choose(0)
	check(not game.dialogue.visible and game.tutorial_stage()==Progress.Stage.COMPLETE and game.ledger.upgrade_level("line")==1,"Restart preserves completed tutorial and purchased gear")
	# Version 5 legacy record with real progress but without tutorial metadata.
	var old:=Ledger.new()
	old.coins=27
	old.inventory[0]=3
	var payload:Dictionary=JSON.parse_string(old._encode())
	payload.version=5
	payload.upgrades.erase("reel")
	payload.erase("treasure_recovered")
	payload.erase("tutorial_progress")
	var file:=FileAccess.open(directory.path_join("slot_2.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	await open_title()
	await choose(1)
	check(not game.dialogue.visible and game.tutorial_stage()==Progress.Stage.COMPLETE and game.ledger.coins==27 and game.ledger.inventory[0]==3,"Legacy v5 slot migrates complete and preserves progress")
	check(game.inventory_ui.open_button.visible and game.shop_ui.open_button.visible,"Legacy players have immediate controls")
	# New voyage selected through pause while the old voyage is underwater.
	# It must start at the dock and show the mandatory opening, not inherit
	# the old dive state or receive old cargo.
	game.set_process(false)
	game._begin_cast(game.max_cast_x())
	for j in range(300):
		game._step(DT)
		if game.mode==game.DIVING:break
	check(game.mode==game.DIVING,"Pause-route test begins during an actual dive")
	key(KEY_ESCAPE)
	await settle()
	click(menu.get_node("Пауза/Завантажити"))
	await settle()
	check(game.save_ui.is_open,"Pause load panel available during dive")
	click(game.save_ui.slot_buttons[2]["new"])
	await settle()
	if game.save_ui.confirm_open:
		click(game.save_ui.confirm_proceed)
		await settle()
	check(game.slots.active_slot==2 and game.mode==game.SURFACE_AIM and game.ledger.total_quantity()==0,"New slot resets old dive and has no old cargo")
	game.save_ui.set_open(false)
	await settle()
	click(menu.get_node("Пауза/Відновити"))
	await settle()
	check(game.dialogue.visible and game.tutorial_stage()==Progress.Stage.INTRO and game.dialogue.current_page==0,"New slot via pause cannot bypass mandatory story")
	print("TUTORIAL_FLOW ",checks-failures,"/",checks)
	quit(1 if failures else 0)
