extends SceneTree
## Real native R30 visible action timing, same Back recoil, no tooltip.
const Installer := preload("res://scripts/button_feedback.gd")
var feedback: Installer
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://r30-ui-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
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
	await create_timer(maxf(menu.tuning.page_seconds,menu.tuning.fade_seconds)*2.5+.25).timeout

func wait_shop()->void:
	await create_timer(game.shop_ui.час_переходу+.24).timeout


func press_visible(button:Button,label:String,immediate_sound:bool=true,shot:String="") -> void:
	var before:=activation_count()
	var played:=playback_count()
	var hitbox:=button.get_global_rect()
	var effect=feedback.component(button)
	check(button.is_visible_in_tree() and not button.disabled and effect!=null,label+" actual available source")
	click(button)
	check(feedback.has_pending_activation(),label+" reserves visible activation")
	check(button.is_visible_in_tree() and button.get_global_rect()==hitbox,label+" screen and hitbox remain until recoil")
	check(effect!=null and is_equal_approx(effect.visual.scale.x,.94) and is_equal_approx(effect.visual.position.y,1.5),label+" exact Back peak")
	check(not effect.focus_ring.visible,label+" no white pointer ring")
	if immediate_sound:
		check(activation_count()==before+1 and playback_count()==played+1,label+" one immediate shared click")
	# A duplicate actual click while pending must neither run twice nor reset peak.
	click(button)
	check(activation_count()<=before+1,label+" duplicate denied")
	if not shot.is_empty():
		await capture(shot)
	for i in range(120):
		if not feedback.has_pending_activation(): break
		await process_frame
	check(not feedback.has_pending_activation(),label+" complete real recoil releases lock")
	check(activation_count()==before+1 and playback_count()==played+1,label+" exactly one accepted shared click overall")
	await process_frame

func no_hover_tips(node:Node)->int:
	var count:=0
	if node is Control and not node.tooltip_text.is_empty(): count+=1
	for child in node.get_children():count+=no_hover_tips(child)
	return count

func _run()->void:
	feedback=root.get_node_or_null("ButtonFeedback") as Installer
	check(feedback!=null,"Actual autoload installer")
	if feedback==null:
		quit(1)
		return
	root.child_entered_tree.connect(_prepare)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	await title()
	game.sfx.set_levels(0,.5)
	game.sfx.set_muted(false)
	feedback.set_reduced_motion(false)
	check(no_hover_tips(game)==0,"All native controls have no hover labels")
	await press_visible(menu.home.get_node("Налаштування"),"Title Settings",true,"r30-title-settings-pressed")
	await wait_page()
	await press_visible(menu.preferences.fullscreen,"Fullscreen",false,"r30-fullscreen-pressed")
	await create_timer(.35).timeout
	# Toggle reduced-motion on only after showing its visible release, then restore.
	await press_visible(menu.preferences.motion,"Reduced motion",true)
	check(feedback.reduced_motion,"Reduced motion setting accepted")
	click(menu.preferences.motion)
	await create_timer(.25).timeout
	check(not feedback.reduced_motion,"Motion restored without artificial delay")
	await press_visible(menu.preferences.get_node("Назад"),"Settings Back")
	await wait_page()
	await press_visible(menu.start,"Title Start",true,"r30-title-start-pressed")
	await wait_page()
	await press_visible(menu.slot_buttons[0],"Voyage slot",true,"r30-slot-pressed")
	await wait_page()
	check(game.dialogue.visible,"Actual new voyage still has mandatory introduction")
	var d=game.dialogue
	var rejected:=activation_count()
	tap(KEY_ENTER)
	check(activation_count()==rejected,"Early Continue still rejected and silent")
	d._voice_muted=true
	d.set_process(false)
	for i in range(900):
		if d.can_advance():break
		d._process(.05)
	d.set_process(true)
	check(d.can_advance(),"Speech/typewriter gate completed")
	check(d.current_page==0,"Initial page intact")
	await press_visible(d.continue_button,"Dialogue Continue",true,"r30-dialogue-pressed")
	check(d.current_page==1 and d.visible,"Only one actual page advances after recoil")
	tap(KEY_ALT)
	check(game.debug_menu.visible and paused,"Debug modal pauses actual scene")
	await press_visible(game.debug_menu.coins_button,"Debug coins")
	check(game.ledger.coins==100000,"Debug coins accepted once")
	await press_visible(game.debug_menu.skip_button,"Debug Skip",true,"r30-debug-skip-pressed")
	check(not game.debug_menu.visible and not paused and game.tutorial_stage()==Progress.Stage.COMPLETE,"Debug closes only after recoil and skips tutorial")
	# Actual controller landing transaction with one genuine water-stock site:
	# verifies the old caught material is banked before its replacement rerolls.
	var spawn: int=-1
	for i in range(game.water.sites.size()):
		if game.water.available(i):
			spawn=i
			break
	check(spawn>=0,"Actual active water site available")
	if spawn>=0:
		var original_kind:int=game.water.kind(spawn)
		var anchor:Vector2=game.water.sites[spawn].anchor
		var old_quantity:int=game.ledger.inventory[original_kind]
		var active:int=game.water.active_count()
		check(game.water.take(spawn),"Actual stock accepts catch")
		game.carry.append(spawn)
		game.mode=game.DIVING
		game._finish(true)
		check(game.ledger.inventory[original_kind]==old_quantity+1,"Actual bank receives original caught material once")
		check(game.water.sites[spawn].stage==game.WaterStock.Stage.ARRIVING and game.water.sites[spawn].anchor.distance_to(anchor)>1.0,"Immediate new arrival at different random anchor")
		check(game.water.active_count()==active and game.water.kind(spawn) in game.tuning.spawn_kinds,"No cap inflation; new material drawn from weighted pool")
		var saved:=disk(0)
		check(saved.inventory[original_kind]==old_quantity+1 and int(saved.water_world.version)==4 and int(saved.water_world.sites[spawn].kind)==game.water.kind(spawn),"Receipt and replacement saved in same slot snapshot")
	tap(KEY_ALT)
	var before:=activation_count()
	click(game.debug_menu.skip_button)
	check(activation_count()==before and not feedback.has_pending_activation(),"Disabled debug action silent, no lock")
	await press_visible(game.debug_menu.close_button,"Debug Close")
	var shop=game.shop_ui
	await press_visible(shop.open_button,"Shop HUD open",true,"r30-hud-shop-pressed")
	await create_timer(.3).timeout
	await press_visible(shop.chooser_buttons[0],"Equipment category")
	await wait_shop()
	await press_visible(shop.row_buttons[0],"Shop Buy")
	check(game.ledger.upgrade_level("line")==1,"Buy awarded exactly once")
	await press_visible(shop.back_button,"Actual Back benchmark",true,"r30-shop-back-pressed")
	await wait_shop()
	check(shop.category==shop.Category.CHOOSER,"Back returns chooser")
	await press_visible(shop.close_button,"Shop Close")
	var delivered:Array[int]=[0]
	game.ledger.land(delivered)
	var inventory=game.inventory_ui
	await press_visible(inventory.open_button,"Inventory HUD open")
	await create_timer(.3).timeout
	var quantity_before:int=game.ledger.inventory[0]
	await press_visible(inventory.row_buttons[0],"Inventory sell",true,"r30-inventory-sell-pressed")
	check(game.ledger.inventory[0]==quantity_before-1,"Sale awarded once; row refresh after recoil")
	await press_visible(inventory.close_button,"Inventory close",true,"r30-inventory-close-pressed")
	tap(KEY_ESCAPE)
	await wait_page()
	await press_visible(menu.pause_panel.get_node("Завантажити"),"Pause Save panel",true,"r30-pause-save-pressed")
	await create_timer(.3).timeout
	var saves=game.save_ui
	await press_visible(saves.slot_buttons[0]["save"],"Save row")
	check(saves.confirm_open,"Actual save confirmation persists")
	await press_visible(saves.confirm_cancel,"Cancel confirmation")
	await press_visible(saves.slot_buttons[0]["save"],"Save confirmation reopen")
	await press_visible(saves.confirm_proceed,"Confirm saved transaction",false,"r30-save-confirm-pressed")
	await press_visible(saves.close_button,"Save panel close")
	await press_visible(menu.pause_panel.get_node("Відновити"),"Pause Resume",true,"r30-pause-resume-pressed")
	await wait_page()
	# The chart is a previously earned fixture; R29 bottle-path test covers reveal.
	var empty:Array[int]=[]
	game.ledger.land(empty,true)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.OPEN_CHEST)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.MAP_UNLOCKED)
	game._sync_outfit()
	game._draw_frame()
	check(game.map_button.size==Vector2(44,44) and game.map_button.tooltip_text.is_empty(),"Compact right map without hover tooltip")
	await press_visible(game.map_button,"Map HUD open",true,"r30-map-hud-pressed")
	await create_timer(.4).timeout
	check(game.map_ui.visible,"Map opens after same recoil")
	await press_visible(game.map_ui.close_button,"Map close")
	await create_timer(.5).timeout
	check(not game.map_ui.visible and game.map_button.visible,"Map closes back to correct right HUD")
	check(no_hover_tips(game)==0,"No hover labels after dynamic panel creation")
	print("R30_UI_ACTIONS ",checks-fails,"/",checks)
	quit(1 if fails else 0)
