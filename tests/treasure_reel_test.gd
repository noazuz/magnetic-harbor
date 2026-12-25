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
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.28).timeout
	click(menu.slot_buttons[slot])
	await create_timer(maxf(menu.tuning.page_seconds, menu.tuning.fade_seconds) * 2.5+.28).timeout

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

func configure(line: int, reel: int) -> void:
	game.ledger.upgrades["line"]=line
	game.ledger.upgrades["time"]=game.rules.cap("time")
	game.ledger.upgrades["capacity"]=game.rules.cap("capacity")
	game.ledger.upgrades["reel"]=reel
	game._sync_outfit()

func safe() -> bool:
	return game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+.05 and (game.hook.y<game.SURFACE or game.hook.y<=game.floor_for_magnet(game.hook.x)+.05)

func approach(level: int) -> bool:
	game.set_process(false)
	game.camera_offset=Vector2.ZERO
	var x: float=game.treasure_anchor().x
	var cast_x:float=game.max_cast_x()
	game._begin_cast(cast_x)
	for i in range(300):
		game._step(DT)
		if game.mode==game.DIVING:break
	check(game.mode==game.DIVING,"Actual cast enters dive")
	var bounded:=true
	for i in range(1000):
		if game.mode!=game.DIVING:break
		var dx:float=x-game.hook.x
		game.pressed[KEY_A]=dx<-4.0
		game.pressed[KEY_D]=dx>4.0
		if absf(dx)<18.0:
			Input.action_press("sink_fast")
		game._step(DT)
		bounded=bounded and safe()
		if game.hook.distance_to(game.treasure_anchor())<=game.налаштування_скрині.радіус_підбирання or game.treasure_attached:break
	game.pressed.clear()
	Input.action_release("sink_fast")
	check(bounded,"Physical route bounded at level "+str(level))
	return game.mode==game.DIVING and game.hook.distance_to(game.treasure_anchor())<=game.налаштування_скрині.радіус_підбирання+.1

func reel_home() -> bool:
	key_event(KEY_SPACE,true)
	for i in range(700):
		game._step(DT)
		if game.mode!=game.DIVING:break
	key_event(KEY_SPACE,false)
	return game.mode==game.SURFACE_AIM

func reset_break() -> void:
	game.dive_left=0.0
	game._step(DT)
	for i in range(250):
		game._step(DT)
		if game.mode==game.SURFACE_AIM:break

func finish_page() -> void:
	for i in range(1200):
		if game.dialogue.can_advance(): break
		game.dialogue._process(.05)
	check(game.dialogue.can_advance(),"Narrated page reaches legitimate Continue")
	click(game.dialogue.continue_button)
	await create_timer(.28).timeout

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

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	await title()
	await choose(0)
	check(game.dialogue.visible and game.ledger.upgrade_level("reel")==0,"Actual fresh voyage starts with base reel")
	tap(KEY_ALT)
	click(game.debug_menu.coins_button)
	await create_timer(.28).timeout
	click(game.debug_menu.skip_button)
	await create_timer(.35).timeout
	check(game.tutorial_stage()==Progress.Stage.COMPLETE and not game.dialogue.visible,"Debug skip uses real UI")
	game.set_process(false)
	game.shop_ui.set_open(true)
	game.shop_ui._select_category(game.shop_ui.Category.EQUIPMENT,false)
	check(game.shop_ui.row_buttons.size()==7 and game.shop_ui.UPGRADE_IDS[6]=="reel","Authored seventh shop row")
	check(game.shop_ui.row_buttons[6].get_global_rect().end.y<=game.shop_ui.panel.get_global_rect().end.y,"New row fits panel")
	await capture("reel-shop")
	var before:int=game.ledger.coins
	var price:int=game.rules.price("reel",0)
	check(price==5 and game.buy_upgrade("reel") and game.ledger.coins==before-price and is_equal_approx(game.reel_multiplier,1.15),"Actual affordable purchase sets +15% base speed and debits five")
	check(disk(0).upgrade_level("reel")==1,"Purchased reel persists")
	var fast:Vector2=game.rig.step_motion(Vector2.ZERO,0.0,true,0,1.0,game.steering_speed,game.tuning,Vector2.UP,1.0,false,Vector2.ZERO,game.reel_multiplier)
	var slow:Vector2=game.rig.step_motion(Vector2.ZERO,0.0,true,0,1.0,game.steering_speed,game.tuning)
	check(fast.length()>slow.length()*1.14 and fast.length()<slow.length()*1.16,"Reel multiplier accelerates actual lift")
	var free_fast:Vector2=game.rig.step_motion(Vector2.ZERO,0.4,false,0,1.0,game.steering_speed,game.tuning,Vector2.UP,1.0,true,Vector2.ZERO,1.9)
	var free_base:Vector2=game.rig.step_motion(Vector2.ZERO,0.4,false,0,1.0,game.steering_speed,game.tuning,Vector2.UP,1.0,true,Vector2.ZERO,1.0)
	check(free_fast==free_base,"No effect on steering or sink")
	for i in range(1,game.rules.cap("reel")):
		check(game.buy_upgrade("reel"),"Can buy reel level "+str(i+1))
	check(not game.buy_upgrade("reel") and game.shop_ui.row_buttons[6].disabled and game.shop_ui.row_buttons[6].text=="MAX","Cap rejects extra purchase")
	game.shop_ui.set_open(false)
	var anchor:Vector2=game.treasure_anchor()
	check(anchor.x>game.MAP.x-55 and anchor.y>game.SURFACE+340 and game.floor_for_magnet(anchor.x)+4>=anchor.y,"Far right deep seabed position physically placed")
	var contact_gap:=10000.0
	for i in game.TREASURE_BOTTOM_PROFILE.size():
		var contact: float=game._bed(anchor.x+float(i-14))-anchor.y-float(game.TREASURE_BOTTOM_PROFILE[i]-11)
		check(contact>=-0.01,"No opaque chest pixel under terrain")
		contact_gap=minf(contact_gap,contact)
	check(contact_gap<=.01 and game.treasure_rotation()==0.0,"Upright opaque chest foot physically rests on seabed")
	var configured_cap:int=game.rules.cap("line")
	var levels:Array=[0,configured_cap-1] if DisplayServer.get_name()!="headless" else [0,1,2,3,4,5]
	for level in levels:
		configure(level,game.rules.cap("reel"))
		# Every possible legal cast is bounded by the maximum monotonic
		# payout. Even the pickup radius cannot touch the chest earlier.
		var max_paid:float=game.pulley_anchor.distance_to(Vector2(game.max_cast_x(),game.SURFACE))+game.cable_limit
		var required:float=game.pulley_anchor.distance_to(anchor)-game.налаштування_скрині.радіус_підбирання
		check(max_paid<required,"All legal casts physically fall short of chest at level "+str(level))
		var near:=approach(level)
		check(not near and not game.can_recover_treasure() and not game.treasure_attached and not game.ledger.treasure_recovered,"Actual max cast/steer cannot reach chest at earlier level "+str(level))
		if level==configured_cap-1:
			game.hud.refresh()
			await capture("chest-locked")
		if game.mode==game.DIVING:
			if not reel_home():reset_break()
		else:reset_break()
		check(game.mode==game.SURFACE_AIM,"Earlier-level dive returns or safely resets")
	# A designer changing the cap changes the eligibility gate without a literal sixth level.
	var rules_copy=game.rules
	game.rules=rules_copy.duplicate(true)
	game.rules.line_cap=3
	game.ledger.upgrades["line"]=2
	check(not game.can_recover_treasure(),"Edited cap still blocks previous level")
	game.ledger.upgrades["line"]=3
	check(game.can_recover_treasure(),"Edited cap permits actual last level")
	game.rules=rules_copy
	configure(configured_cap,game.rules.cap("reel"))
	check(game.pulley_anchor.distance_to(anchor)<=game.pulley_anchor.distance_to(Vector2(game.max_cast_x(),game.SURFACE))+game.cable_limit,"Final maximum paid length reaches chest center")
	check(approach(configured_cap) and game.treasure_attached,"Final configured level physically attaches chest")
	var seabed:Vector2=game.treasure_anchor()
	key_event(KEY_SPACE,true)
	for i in range(30):game._step(DT)
	key_event(KEY_SPACE,false)
	check(game.treasure_attached and game.treasure_pose().y<seabed.y-10.0,"Chest visibly follows actual reel away from seabed")
	await capture("chest-attached")
	game.renderer._present_treasure()
	check(game.renderer.treasure_link.visible and game.renderer.treasure_link.points.size()==2 and game.renderer.treasure_link.points[0].distance_to(game.hook+game.cargo_attachment_offset)<=1.0,"Visible attachment physically joins chest to magnet")
	check(game.cargo_count()<=game.capacity_limit,"Chest uses one real cargo slot")
	game.dive_left=0.0
	game._step(DT)
	game.renderer._present_treasure()
	check(not game.treasure_attached and not game.ledger.treasure_recovered and game.treasure_pose()==anchor and not game.renderer.treasure_link.visible,"Immediate exact respawn and attachment removed on break")
	reset_break()
	check(not game.treasure_attached and not game.ledger.treasure_recovered and game.treasure_pose()==anchor,"Broken lift returns unique chest to its ledge")
	check(approach(configured_cap) and game.treasure_attached,"Reattempt successfully attaches same treasure")
	var coins:int=game.ledger.coins
	check(reel_home() and game.ledger.treasure_recovered and not game.treasure_attached,"Actual Space reel brings chest to bank")
	check(game.ledger.coins==coins and disk(0).treasure_recovered,"Unique flag persisted; no invented sale credit")
	check(disk(0).treasure_quest==Ledger.TreasureQuest.DIALOGUE,"Bank atomically starts treasure quest")
	check(game.renderer.treasure_sprite.visible or game.phase-game.treasure_banked_at<.05,"Chest retained until landing")
	for i in range(42):game._step(DT)
	await capture("treasure-landing")
	check(game.renderer.treasure_sprite.visible and game.treasure_pose().distance_to(game.home_anchor)<50,"Landed chest visible on short dock arc")
	for i in range(95):game._step(DT)
	game._tutorial_check()
	check(game.treasure_dialogue_active and game.dialogue.visible and not game.map_button.visible,"Actual narration before map")
	game.dialogue._voice_muted=true
	await finish_page()
	check(game.dialogue.current_page==1 and disk(0).treasure_page==1,"Page advancement persists independently")
	await title()
	await choose(0)
	check(game.treasure_dialogue_active and game.dialogue.visible and game.dialogue.current_page==1,"Reload resumes actual second treasure line")
	game.dialogue._voice_muted=true
	await capture("treasure-dialogue")
	await finish_page()
	check(game.reveal_ui.visible and disk(0).treasure_quest==Ledger.TreasureQuest.OPEN_CHEST,"Final dialogue opens reveal and phase persists")
	await capture("chest-closed")
	await title()
	await choose(0)
	check(game.reveal_ui.visible and not game.dialogue.visible,"Reload directly resumes unopened chest")
	var lid:Control=game.reveal_ui.get_node("Панель/Сцена/Кришка")
	var grip:Vector2=lid.get_global_transform_with_canvas()*Vector2(lid.size.x*.5,lid.size.y*.33)
	var end_pos:=grip-Vector2(0,65)
	mouse_button(grip,true)
	mouse_motion(end_pos)
	mouse_button(end_pos,false)
	check(game.reveal_ui.state>=2,"Real drag lifts lid rather than click skip")
	for i in range(250):
		if game.reveal_ui.can_continue():break
		await create_timer(.025).timeout
	check(game.reveal_ui.can_continue(),"Await manual Continue after bottle rises")
	await capture("bottle-rising")
	click(game.reveal_ui.continue_button)
	await create_timer(2.7).timeout
	check(not game.reveal_ui.visible and game.map_button.visible and disk(0).treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED,"Bottle arrival unlocks map and persists")
	check(game.ledger.coins==coins,"No extra treasure coins awarded")
	click(game.map_button)
	await create_timer(.65).timeout
	check(game.map_ui.visible,"Actual map HUD click opens chart")
	await capture("world-map")
	click(game.map_ui.close_button)
	await create_timer(.65).timeout
	check(not game.map_ui.visible and game.map_button.visible,"Chart closes to same harbor")
	await title()
	await choose(0)
	check(game.ledger.treasure_recovered and game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED and not game.renderer.treasure_sprite.visible and not game.can_recover_treasure() and game.map_button.visible,"Reload never respawns recovered chest; map retained")
	check(game.ledger.upgrade_level("reel")==game.rules.cap("reel"),"Reel max persists after reload")
	# Recovered V7 slot enters dialogue once; no saved progress lost.
	var v7_path:=directory.path_join("legacy7.json")
	var v7:=JSON.parse_string(game.ledger._encode()) as Dictionary
	v7.version=7
	v7.erase("treasure_quest")
	v7.erase("treasure_page")
	var v7_file:=FileAccess.open(v7_path,FileAccess.WRITE)
	v7_file.store_string(JSON.stringify(v7))
	v7_file.close()
	var old7:=Ledger.new()
	old7.setup(v7_path)
	check(old7.treasure_recovered and old7.treasure_quest==Ledger.TreasureQuest.DIALOGUE and old7.treasure_page==0 and old7.coins==coins,"V7 recovered migrates into new quest once")
	# Exercise actual legacy V6 migration from prior authored IDs.
	var legacy_path:=directory.path_join("legacy.json")
	var legacy:=JSON.parse_string(game.ledger._encode()) as Dictionary
	legacy.version=6
	legacy.upgrades.erase("reel")
	legacy.erase("treasure_recovered")
	var file:=FileAccess.open(legacy_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	var old:=Ledger.new()
	old.setup(legacy_path)
	check(old.upgrade_level("reel")==0 and not old.treasure_recovered and old.coins==game.ledger.coins and old.inventory==game.ledger.inventory,"V6 migrates without losing real data")
	await title()
	await choose(1)
	check(not game.ledger.treasure_recovered and game.ledger.upgrade_level("reel")==0,"Independent slot starts without chest or reel changes")
	tap(KEY_ALT)
	click(game.debug_menu.max_button)
	check(game.ledger.upgrade_level("reel")==game.rules.cap("reel") and not game.ledger.treasure_recovered,"Debug max applies new reel but never grants chest")
	tap(KEY_ALT)
	print("TREASURE_REEL ",checks-fails,"/",checks)
	quit(1 if fails else 0)
