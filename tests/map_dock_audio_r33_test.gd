extends SceneTree
## R33 actual quest modal resume, dock controls, accepted release audio timing.
const Installer := preload("res://scripts/button_feedback.gd")
var feedback: Installer
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://r33-dock-audio-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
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
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.34).timeout
	click(menu.slot_buttons[slot])
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.34).timeout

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

func activation_count()->int:return game.sfx.ui_activations
func playback_count()->int:return game.sfx.ui_playbacks

func accepted(before:int,played:int,label:String)->void:
	check(activation_count()==before+1 and playback_count()==played+1,label+" emits one uniform actual playback")
	check(game.sfx.voices.shop_click.playing,label+" starts the shared voice")

func wait_page()->void:
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5+.25).timeout

func wait_shop()->void:
	await create_timer(game.shop_ui.час_переходу+.24).timeout



var max_sync_usec:int=0
var sync_checked:=0
func wait_pending() -> void:
	for i in range(180):
		if not feedback.has_pending_activation():break
		await process_frame
	check(not feedback.has_pending_activation(),"Accepted visible gate finishes")

func press_now(button:Button,label:String) -> void:
	var before:=activation_count()
	var played:=playback_count()
	check(button.is_visible_in_tree() and not button.disabled,label+" actual visible enabled origin")
	click(button)
	check(feedback.has_pending_activation() and button.is_visible_in_tree(),label+" source remains through recoil")
	check(activation_count()==before+1 and playback_count()==played+1,label+" shared voice starts in acceptance frame, not after transition")
	var dt:int=game.sfx.last_ui_playback_usec-feedback.last_activation_usec
	check(dt>=0 and dt<50000,label+" native visual/audio event difference "+str(dt)+" us")
	max_sync_usec=maxi(max_sync_usec,dt)
	sync_checked+=1
	await wait_pending()
	check(activation_count()==before+1 and playback_count()==played+1,label+" no duplicate completion playback")
	await process_frame

func both_dock(label:String) -> void:
	check(game.inventory_ui.open_button.is_visible_in_tree() and game.shop_ui.open_button.is_visible_in_tree(),label+" both normal dock controls visible")
	check(game.tutorial_allows_panel(game.inventory_ui) and game.tutorial_allows_panel(game.shop_ui),label+" both tutorial permissions correct")

func complete_dialogue_pages() -> void:
	var d=game.dialogue
	d._voice_muted=true
	var guard:=0
	while d.visible and guard<6:
		d.set_process(false)
		for i in range(1200):
			if d.can_advance():break
			d._process(.05)
			if i%25==0: await process_frame
		d.set_process(true)
		await process_frame
		await process_frame
		check(d.can_advance(),"Pasha mandatory page ready")
		await press_now(d.continue_button,"Pasha Continue")
		guard+=1

func mouse_event(logical:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=root.get_final_transform()*logical
	e.global_position=e.position
	e.pressed=down
	root.push_input(e,false)

func mouse_move(logical:Vector2) -> void:
	var e:=InputEventMouseMotion.new()
	e.position=root.get_final_transform()*logical
	e.global_position=e.position
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(e,false)

func reveal_to_map(label:String) -> void:
	check(game.dialogue.visible and game.treasure_dialogue_active,label+" actual treasure narration")
	check(not game.shop_ui.open_button.is_visible_in_tree() and not game.inventory_ui.open_button.is_visible_in_tree(),"Ordinary dock controls correctly hidden during dialogue")
	await complete_dialogue_pages()
	check(game.reveal_ui.visible,"Actual chest modal opened")
	await create_timer(.32).timeout
	var lid:Control=game.reveal_ui.get_node("Панель/Сцена/Кришка")
	var grip:Vector2=lid.get_global_transform_with_canvas()*Vector2(lid.size.x*.5,lid.size.y*.33)
	mouse_event(grip,true)
	mouse_move(grip-Vector2(0,65))
	mouse_event(grip-Vector2(0,65),false)
	for i in range(250):
		if game.reveal_ui.can_continue():break
		await create_timer(.025).timeout
	check(game.reveal_ui.can_continue(),"Bottle actually rises and waits")
	await press_now(game.reveal_ui.continue_button,"Bottle Continue")
	await create_timer(2.0).timeout
	check(game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED and game.map_button.is_visible_in_tree(),label+" map actually unlocks after flight")
	both_dock(label+" immediately after flight")
	await capture("r33-"+label+"-hud")

func _run()->void:
	feedback=root.get_node_or_null("ButtonFeedback") as Installer
	root.child_entered_tree.connect(_prepare)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	await title()
	game.sfx.set_levels(0,.5)
	game.sfx.set_muted(false)
	feedback.set_reduced_motion(false)
	# A cancelled press depresses visually but cannot play accepted click.
	var before:int=activation_count()
	var start_pos:Vector2=menu.start.get_global_rect().get_center()
	mouse_event(start_pos,true)
	mouse_move(Vector2(8,8))
	mouse_event(Vector2(8,8),false)
	check(activation_count()==before and not feedback.has_pending_activation(),"Cancelled outside release is silent")
	await create_timer(.2).timeout
	await press_now(menu.home.get_node("Налаштування"),"Title Settings")
	await wait_page()
	await press_now(menu.preferences.fullscreen,"Fullscreen")
	await create_timer(.25).timeout
	await press_now(menu.preferences.get_node("Назад"),"Settings Back")
	await wait_page()
	await press_now(menu.start,"Title Start")
	await wait_page()
	await press_now(menu.slot_buttons[0],"Actual new slot")
	await wait_page()
	check(game.dialogue.visible and not game.inventory_ui.open_button.visible and not game.shop_ui.open_button.visible,"Ordinary fresh tutorial still gates both")
	tap(KEY_ALT)
	await press_now(game.debug_menu.max_button,"Debug Max")
	await press_now(game.debug_menu.skip_button,"Debug Skip")
	both_dock("After genuine tutorial skip")
	# Bank fixture through real ledger, exactly the post-recovery state of the bug;
	# physical catch was independently verified R32. Actual Pasha/drag/Continue follows.
	var delivered:Array[int]=[0]
	game.ledger.land(delivered,true)
	game._sync_outfit()
	game._tutorial_check()
	await reveal_to_map("first")
	await press_now(game.inventory_ui.open_button,"Inventory HUD")
	await create_timer(.28).timeout
	check(game.inventory_ui.is_open,"Inventory click functional")
	var sold_before:int=game.sfx.fired.sale
	await press_now(game.inventory_ui.row_buttons[0],"Inventory sale")
	check(game.ledger.inventory[0]==0 and game.sfx.fired.sale==sold_before+1,"Real sale records semantic completion exactly once")
	before=activation_count()
	click(game.inventory_ui.row_buttons[0])
	check(activation_count()==before and not feedback.has_pending_activation(),"Disabled sale silent")
	await press_now(game.inventory_ui.close_button,"Inventory Close")
	both_dock("After Inventory")
	tap(KEY_ALT)
	await press_now(game.debug_menu.coins_button,"Debug coins")
	await press_now(game.debug_menu.close_button,"Debug close")
	# Fixture one purchasable line grade; max cheat otherwise disables every row.
	game.ledger.upgrades["line"]=0
	game._sync_outfit()
	await press_now(game.shop_ui.open_button,"Shop HUD")
	await create_timer(.28).timeout
	await press_now(game.shop_ui.chooser_buttons[0],"Shop equipment")
	await wait_shop()
	var purchases:int=game.sfx.fired.purchase
	await press_now(game.shop_ui.row_buttons[0],"Shop buy")
	check(game.ledger.upgrade_level("line")==1 and game.sfx.fired.purchase==purchases+1,"Real purchase semantic result exactly once")
	await press_now(game.shop_ui.back_button,"Shop Back")
	await wait_shop()
	await press_now(game.shop_ui.close_button,"Shop Close")
	both_dock("After Shop")
	tap(KEY_I)
	check(game.inventory_ui.is_open,"I hotkey opens Inventory post-map")
	tap(KEY_I)
	await process_frame
	tap(KEY_U)
	check(game.shop_ui.is_open,"U hotkey opens Shop post-map")
	tap(KEY_U)
	await process_frame
	await process_frame
	check(not game.inventory_ui.is_open and not game.shop_ui.is_open,"Hotkeys close normal dock tools")
	await press_now(game.map_button,"Map open")
	await create_timer(.38).timeout
	check(game.map_ui.visible and not game.inventory_ui.open_button.visible and not game.shop_ui.open_button.visible,"Normal tools hidden only while map modal")
	await press_now(game.map_ui.close_button,"Map close")
	await create_timer(.48).timeout
	both_dock("After Map close")
	tap(KEY_ESCAPE)
	await wait_page()
	await press_now(menu.pause_panel.get_node("Завантажити"),"Pause save panel")
	await create_timer(.28).timeout
	var saves=game.save_ui
	await press_now(saves.slot_buttons[0]["save"],"Save row opens confirmation")
	check(saves.confirm_open,"Save confirmation actual")
	var save_before:int=game.sfx.fired.save_done
	await press_now(saves.confirm_proceed,"Save confirmation")
	check(game.sfx.fired.save_done==save_before+1,"Save domain completion counted without second audible click")
	await press_now(saves.close_button,"Save panel close")
	await press_now(menu.pause_panel.get_node("Відновити"),"Pause Resume")
	await wait_page()
	both_dock("After Pause resume")
	# Reopen real private saved slot: chart, banked items and normal controls survive.
	var serialized:Dictionary=JSON.parse_string(game.ledger._encode())
	await title()
	game.sfx.set_levels(0,.5)
	game.sfx.set_muted(false)
	await choose(0)
	check(game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED and game.map_button.visible,"Reload actual chart-unlocked slot")
	both_dock("Reload existing map")
	# Inconsistent old map-unlocked metadata cannot re-lock advanced dock.
	var stale:Dictionary=serialized.duplicate(true)
	stale.tutorial_progress.stage=Progress.Stage.CATCH
	stale.tutorial_progress.page=0
	var file:=FileAccess.open(directory.path_join("slot_2.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(stale))
	file.close()
	await title()
	game.sfx.set_levels(0,.5)
	game.sfx.set_muted(false)
	await choose(1)
	check(game.tutorial_stage()==Progress.Stage.COMPLETE and not game.dialogue.visible and game.ledger.tutorial_progress.banked==serialized.tutorial_progress.banked,"Map milestone normalizes only stale tutorial metadata, preserves counts")
	both_dock("Reload stale unlocked map")
	# True legacy recovered v7 enters chest quest once, not the old tutorial.
	var old:Dictionary=serialized.duplicate(true)
	old.version=7
	old.erase("treasure_quest")
	old.erase("treasure_page")
	old.water_world.version=3
	for row in old.water_world.sites: row.erase("kind")
	file=FileAccess.open(directory.path_join("slot_3.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	await title()
	game.sfx.set_levels(0,.5)
	game.sfx.set_muted(false)
	await choose(2)
	await reveal_to_map("legacy")
	print("R33_DOCK_AUDIO ",checks-fails,"/",checks," sync_events=",sync_checked," max_us=",max_sync_usec)
	quit(1 if fails else 0)
