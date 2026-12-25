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
		if DisplayServer.get_name()!="headless":
			for candidate in node.find_children("*","Control",true,false):
				if candidate.get_script()!=null and candidate.get_script().resource_path=="res://scripts/title_menu.gd":
					candidate.tuning=candidate.tuning.duplicate()
					candidate.tuning.fullscreen=false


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

func photo(name: String) -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless": return
	game._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(args[0].path_join(name+".png"))==OK,"Capture "+name)

func press(button: Button, label: String) -> void:
	var before:=Vector2i(game.sfx.ui_activations,game.sfx.ui_playbacks)
	check(not button.disabled and button.is_visible_in_tree(),label+" enabled visible")
	click(button)
	check(Vector2i(game.sfx.ui_activations,game.sfx.ui_playbacks)==before+Vector2i(1,1),label+" single immediate click")
	await create_timer(.32).timeout
	check(Vector2i(game.sfx.ui_activations,game.sfx.ui_playbacks)==before+Vector2i(1,1),label+" no duplicate click")

func unlock_ocean_fixture(slot:int) -> void:
	var fixture:=Ledger.new()
	fixture.setup(directory.path_join("slot_%d.json"%(slot+1)))
	fixture.tutorial_progress=Progress.completed()
	fixture.treasure_recovered=true
	fixture.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fixture.boat_offer=Ledger.BoatOffer.OWNED
	fixture.water_world={"region":"wreckwater"}
	check(fixture.commit(),"Private ocean slot fixture saved")

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	await title()
	if not OS.is_debug_build():
		check(not game.debug_menu.visible,"Release hides debug UI")
		quit(0 if fails==0 else 1)
		return
	await choose(0)
	game.sfx.set_muted(false)
	game.sfx.set_levels(0.0,.5)
	check(game.dialogue.visible,"Fresh tutorial")
	tap(KEY_ALT)
	var d=game.debug_menu
	check(d.visible and paused,"Actual Alt modal opens")
	await photo("r41-debug-menu")
	var panel:Control=d.max_button.get_parent()
	check(root.get_visible_rect().encloses(panel.get_global_rect()),"Centered panel fits the logical screen")
	for button in [d.max_button,d.coins_button,d.skip_button,d.time_button,d.line_button,d.close_button]:
		check(Rect2(Vector2.ZERO,panel.size).encloses(button.get_rect()),"Button contained in panel")
		check(button.tooltip_text.is_empty(),"No hover label")

	check(d.max_button.text.ends_with("OFF") and d.coins_button.text.ends_with("OFF") and d.time_button.text.ends_with("OFF") and d.line_button.text.ends_with("OFF"),"Initial switches OFF")
	await press(d.max_button,"Max")
	for id in UpgradeRules.IDS:
		check(game.ledger.upgrade_level(id)==game.rules.cap(id) and disk(0).upgrade_level(id)==game.rules.cap(id),"Max persists "+id)
	check(d.max_button.text.ends_with("ON"),"Max state ON")
	await press(d.max_button,"Reset")
	for id in UpgradeRules.IDS:
		check(game.ledger.upgrade_level(id)==0 and disk(0).upgrade_level(id)==0,"Reset persists "+id)
	check(d.max_button.text.ends_with("OFF"),"Max state OFF")
	await press(d.coins_button,"Coins ON")
	check(game.ledger.coins==100000 and disk(0).coins==100000,"Wallet set exactly 100k")
	check(game.ledger.can_buy("line",game.rules),"Base reset permits buying again")
	# A purchase changes wallet while the debug switch is ON: next click still resets.
	check(game.ledger.buy("line",game.rules),"Actual ledger offers reset upgrade")
	check(game.ledger.coins<100000,"Purchase debits exact wallet")
	await press(d.coins_button,"Coins OFF")
	check(game.ledger.coins==0 and disk(0).coins==0,"Wallet toggle resets exact zero after spending")
	await press(d.max_button,"Max twice")
	await press(d.max_button,"Reset twice")
	check(game.ledger.upgrade_level("line")==0,"Purchased level can be reset again")
	var checkpoint:Dictionary=game.ledger.tutorial_progress.duplicate(true)
	await press(d.skip_button,"Skip ON")
	check(not d.visible and not paused and game.tutorial_stage()==Progress.Stage.COMPLETE,"Skip enables free play")
	check(disk(0).tutorial_progress.stage==Progress.Stage.COMPLETE,"Skip persisted")
	tap(KEY_ALT)
	await press(d.skip_button,"Skip OFF")
	await process_frame
	check(not d.visible and not paused and game.ledger.tutorial_progress==checkpoint,"Reverse skip restores exact previous checkpoint")
	check(game.dialogue.visible,"Restored tutorial opens same story")
	tap(KEY_ALT)
	await press(d.skip_button,"Skip ON again")
	check(game.tutorial_stage()==Progress.Stage.COMPLETE,"Skip reversible repeatedly")
	tap(KEY_ALT)
	await press(d.time_button,"Time ON")
	await press(d.line_button,"Line ON")
	check(game.debug_time_enabled() and game.debug_line_enabled(),"Both runtime flags enabled")
	check(game.cable_limit==game.rules.effective("line",0),"Real cable unchanged")
	check(not game.can_recover_treasure(),"Infinite line does not unlock heavy chest without purchased line")
	check(is_finite(game.paid_line_limit()),"Infinite radius is finite")
	tap(KEY_ALT)
	check(not paused,"Debug Alt close resumes")
	# Reload a different isolated voyage in genuinely deep Wreckwater; runtime
	# flags never carry across slots, even though wallet/upgrade edits persist.
	unlock_ocean_fixture(1)
	await title()
	await choose(1)
	d=game.debug_menu
	game.sfx.set_muted(false)
	game.sfx.set_levels(0.0,.5)
	check(game.is_ocean_region() and game.world_dimensions.y>game.MAP.y,"Actual Wreckwater loaded")
	check(not game.debug_line_enabled() and not game.debug_time_enabled(),"Runtime flags reset after slot switch")
	tap(KEY_ALT)
	check(d.skip_button.disabled,"Map/boat progress prevents tutorial rollback")
	check(game.ledger.boat_offer==Ledger.BoatOffer.OWNED and game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED,"Ocean quest preserved")
	await press(d.time_button,"Ocean infinite charge ON")
	await press(d.line_button,"Ocean infinite line ON")
	var normal_max:float=game.max_cast_x_for(game.cable_limit)
	var debug_max:float=game.max_cast_x()
	check(debug_max>normal_max,"Infinite line extends real cast into ocean")
	tap(KEY_ALT)
	game.set_process(false)
	# Cast from the hull into water, then genuinely steer down the unobstructed
	# central shaft rather than pinning the magnet to an outer cliff.
	var center:float=game.world_dimensions.x*.5
	var cast_x:float=game.normalize_cast_x(game.vessel_right_edge+10.0)
	game._begin_cast(cast_x)
	check(game.mode==game.CASTING,"Real deep cast begins")
	Input.action_press("sink_fast")
	for i in range(2300):
		if game.mode==game.DIVING:
			game.pressed[KEY_A]=game.hook.x>center+5.0
			game.pressed[KEY_D]=game.hook.x<center-5.0
		game._step(.1)
		if game.mode==game.DIVING and game.hook.y>=game.floor_for_magnet(game.hook.x)-1.5:break
	Input.action_release("sink_fast")
	game._clear_steering()
	print("R41 depth: hook=",game.hook," floor=",game.floor_for_magnet(game.hook.x)," paid=",game.paid_line_limit()," normal=",game.normal_paid_line_limit())
	check(game.mode==game.DIVING,"No time snap during deep descent")
	check(game.hook.y>=game.floor_for_magnet(game.hook.x)-2.5,"Reaches actual seabed through physics")
	check(game.hook.y>game.MAP.y,"Actual dive exceeds old harbor world depth")
	check(game.hook.y<=game.floor_for_magnet(game.hook.x)+.15,"Seabed collision retained")
	check(game.hook.distance_to(game.pulley_anchor)>game.normal_paid_line_limit() or game.entry.x>normal_max,"Outside ordinary reach")
	game.dive_left=.025
	game._step(.25)
	game.hud.refresh()
	check(game.mode==game.DIVING and game.dive_left==.025,"Infinite timer freezes deliberate low time")
	await photo("r41-deepest-floor-infinity")
	check(game.hud.timer_label.text=="∞" and is_equal_approx(game.hud.timer_meter.value,1.0),"HUD infinity and full meter")
	tap(KEY_ALT)
	check(d.visible and d.max_button.disabled and d.line_button.disabled,"Unsafe equipment/line reset disabled under water")
	var prior:Vector2=game.hook
	var before:=Vector2i(game.sfx.ui_activations,game.sfx.ui_playbacks)
	click(d.line_button)
	check(game.debug_line_enabled() and game.hook==prior and Vector2i(game.sfx.ui_activations,game.sfx.ui_playbacks)==before,"Rejected line shrink silent; no teleport")
	await press(d.time_button,"Ocean infinite charge OFF")
	tap(KEY_ALT)
	game.hud.refresh()
	check(game.hud.timer_label.text!="∞","Normal timer readout restored")
	game._step(.1)
	check(game.mode==game.SNAPPED,"Normal low-time deadline physically restored")
	for i in range(500):
		game._step(.075)
		if game.mode==game.SURFACE_AIM: break
	check(game.mode==game.SURFACE_AIM,"Magnet returns after ordinary snap")
	tap(KEY_ALT)
	await press(d.line_button,"Ocean infinite line OFF")
	check(not game.debug_line_enabled() and is_equal_approx(game.max_cast_x(),game.max_cast_x_for(game.cable_limit)),"Normal cast restored at current moving boat anchor")
	check(is_equal_approx(game.paid_line_limit(),game.normal_paid_line_limit()),"Normal paid radius restored")

	check(game.ledger.boat_offer==Ledger.BoatOffer.OWNED and game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED,"All quest/boat state preserved")
	tap(KEY_ALT)
	print("R41 reversible debug deep dive: %d/%d checks; %d failed" % [checks-fails,checks,fails])
	quit(0 if fails==0 else 1)
