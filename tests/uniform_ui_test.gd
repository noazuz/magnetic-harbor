extends SceneTree
## Isolated disk slot + actual title and keyboard/GUI input flow.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://uniform-ui-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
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

func activation_count()->int:return game.sfx.ui_activations
func playback_count()->int:return game.sfx.ui_playbacks

func accepted(before:int,played:int,label:String)->void:
	check(activation_count()==before+1 and playback_count()==played+1,label+" emits one uniform actual playback")
	check(game.sfx.voices.shop_click.playing,label+" starts the shared voice")

func wait_page()->void:
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5).timeout

func wait_shop()->void:
	await create_timer(game.shop_ui.затримка_після_кліку+game.shop_ui.час_переходу+.18).timeout

func _run()->void:
	root.child_entered_tree.connect(_prepare)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	await title()
	game.sfx.set_levels(0.0,.5)
	game.sfx.set_muted(false)
	var voice:AudioStreamPlayer=game.sfx.voices.shop_click
	check(voice.bus=="UI" and AudioServer.get_bus_index("UI")>0,"Dedicated UI bus")
	check(voice.stream==game.sfx.voices.panel_close.stream and voice.stream.resource_path.ends_with("panel_close.ogg"),"Exact R26 approved existing sample")
	check(is_equal_approx(game.sfx.гучність_кнопок_дб,-21.0) and is_equal_approx(game.sfx.base_volume.shop_click,db_to_linear(-21.0)) and is_equal_approx(voice.volume_linear,db_to_linear(-21.0)*.5) and is_equal_approx(voice.pitch_scale,1.08),"Quiet -21 dB shared click and settings-scaled")
	var before:=activation_count();var played:=playback_count()
	menu.home.get_node("Налаштування").grab_focus()
	await process_frame
	check(activation_count()==before and playback_count()==played and not menu.focus_sound.playing,"No hover or focus chime")
	click(menu.home.get_node("Налаштування"))
	accepted(before,played,"Title Settings")
	await wait_page()
	before=activation_count();played=playback_count()
	click(menu.preferences.motion)
	accepted(before,played,"Reduced motion option")
	before=activation_count();played=playback_count()
	click(menu.preferences.fullscreen)
	accepted(before,played,"Fullscreen option")
	await process_frame
	before=activation_count();played=playback_count()
	click(menu.preferences.get_node("Назад"))
	accepted(before,played,"Settings Back")
	await wait_page()
	before=activation_count();played=playback_count()
	click(menu.start)
	accepted(before,played,"Title Start")
	await wait_page()
	before=activation_count();played=playback_count()
	click(menu.slot_buttons[0])
	accepted(before,played,"Actual new slot")
	await wait_page()
	check(game.dialogue.visible,"Actual new voyage enters mandatory dialogue")
	before=activation_count();played=playback_count()
	tap(KEY_ENTER)
	check(activation_count()==before and playback_count()==played,"Rejected early Continue is silent")
	var d=game.dialogue
	# Existing deterministic test helper's private muted preference for the
	# dialogue voice only; UI Effects volume remains audible in this profile.
	d._voice_muted=true
	d.set_process(false)
	for i in range(800):
		if d.can_advance():break
		d._process(.05)
		if i%50==0:await process_frame
	check(d.can_advance(),"Completed speech/glyph gate before Continue")
	before=activation_count();played=playback_count()
	click(d.continue_button)
	accepted(before,played,"Dialogue Continue")
	check(d.current_page==1 and d.visible,"Continue still advances exactly one page")
	d.set_process(true)
	before=activation_count();played=playback_count()
	tap(KEY_ALT)
	accepted(before,played,"Debug opens while normal tree paused")
	before=activation_count();played=playback_count()
	click(game.debug_menu.coins_button)
	accepted(before,played,"Debug Coins")
	check(game.ledger.coins==100000,"Debug credit transaction unchanged")
	before=activation_count();played=playback_count()
	click(game.debug_menu.skip_button)
	accepted(before,played,"Debug Skip (no close duplicate)")
	check(not game.debug_menu.visible and game.tutorial_stage()==Progress.Stage.COMPLETE,"Debug skip remains correct")
	before=activation_count();played=playback_count()
	tap(KEY_ALT)
	accepted(before,played,"Debug replay open")
	before=activation_count();played=playback_count()
	click(game.debug_menu.skip_button)
	check(activation_count()==before and playback_count()==played,"Disabled debug action silent")
	click(game.debug_menu.close_button)
	accepted(before,played,"Debug close")
	var shop=game.shop_ui
	before=activation_count();played=playback_count()
	click(shop.open_button)
	accepted(before,played,"Shop HUD open")
	await create_timer(.25).timeout
	check(shop.category==shop.Category.CHOOSER and shop.category_rows.all(func(row):return not row.visible),"Chooser remains")
	before=activation_count();played=playback_count()
	click(shop.chooser_buttons[0])
	accepted(before,played,"Gear card")
	# An attempted rapid conflicting click cannot emit another sound.
	click(shop.chooser_buttons[1])
	check(activation_count()==before+1 and playback_count()==played+1,"Rejected transition click silent")
	await wait_shop()
	check(shop.back_button.visible and not shop.panel.has_node("Обладнання") and not shop.panel.has_node("Економіка") and not shop.panel.has_node("ПоясненняЕкономіки"),"Only back and rows, no other quick sections or filler")
	check(shop.back_button.icon.resource_path.ends_with("/back.png"),"Approved new original Back asset")
	await capture("equipment-back-only")
	before=activation_count();played=playback_count()
	click(shop.row_buttons[0])
	accepted(before,played,"Gear Buy")
	check(game.ledger.upgrade_level("line")==1,"Actual purchase preserved")
	before=activation_count();played=playback_count()
	click(shop.back_button)
	accepted(before,played,"Shop Back")
	await wait_shop()
	before=activation_count();played=playback_count()
	click(shop.chooser_buttons[1])
	accepted(before,played,"Economy card")
	await wait_shop()
	await capture("economy-back-only")
	before=activation_count();played=playback_count()
	click(shop.row_buttons[4])
	accepted(before,played,"Economy Buy")
	before=activation_count();played=playback_count()
	click(shop.row_buttons[4])
	check(activation_count()==before and playback_count()==played,"Disabled max purchase silent")
	click(shop.close_button)
	accepted(before,played,"Shop close")
	var delivered: Array[int]=[0]
	game.ledger.land(delivered)
	var inventory=game.inventory_ui
	before=activation_count();played=playback_count()
	click(inventory.open_button)
	accepted(before,played,"Inventory HUD open")
	await create_timer(.25).timeout
	before=activation_count();played=playback_count()
	click(inventory.row_buttons[0])
	accepted(before,played,"Inventory Sell")
	before=activation_count();played=playback_count()
	click(inventory.row_buttons[0])
	check(activation_count()==before and playback_count()==played,"Disabled sold-out row silent")
	click(inventory.close_button)
	accepted(before,played,"Inventory close")
	before=activation_count();played=playback_count()
	tap(KEY_ESCAPE)
	accepted(before,played,"Pause keyboard")
	await wait_page()
	before=activation_count();played=playback_count()
	click(menu.pause_panel.get_node("Завантажити"))
	accepted(before,played,"Pause save panel")
	await create_timer(.25).timeout
	var saves=game.save_ui
	before=activation_count();played=playback_count()
	click(saves.slot_buttons[0]["save"])
	accepted(before,played,"Save overwrite confirmation opens")
	check(saves.confirm_open,"Actual confirmation visible")
	before=activation_count();played=playback_count()
	click(saves.confirm_cancel)
	accepted(before,played,"Cancel confirmation")
	before=activation_count();played=playback_count()
	click(saves.slot_buttons[0]["save"])
	accepted(before,played,"Save confirmation reopen")
	before=activation_count();played=playback_count()
	click(saves.confirm_proceed)
	accepted(before,played,"Confirm save transaction (single sound)")
	before=activation_count();played=playback_count()
	click(saves.close_button)
	accepted(before,played,"Save panel close")
	before=activation_count();played=playback_count()
	click(menu.pause_panel.get_node("Відновити"))
	accepted(before,played,"Pause Resume")
	await wait_page()
	game.sfx.set_muted(true)
	before=activation_count();played=playback_count()
	tap(KEY_U)
	check(activation_count()==before+1 and playback_count()==played and not voice.playing,"Mute suppresses actual shared playback")
	tap(KEY_U)
	game.sfx.set_muted(false)
	game.sfx.set_levels(0,0)
	before=activation_count();played=playback_count()
	tap(KEY_I)
	check(activation_count()==before+1 and playback_count()==played,"Effects volume zero suppresses UI playback")
	tap(KEY_I)
	game.sfx.set_levels(0,.5)
	before=activation_count();played=playback_count()
	game.sfx.cue("pickup")
	check(activation_count()==before and playback_count()==played and game.sfx.voices.pickup.playing,"Separate gameplay pickup effect untouched")
	print("UNIFORM_UI ",checks-fails,"/",checks)
	quit(1 if fails else 0)
