extends SceneTree
## Isolated disk slot + actual title and keyboard/GUI input flow.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Progress := preload("res://scripts/tutorial_progress.gd")
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
var game
var menu
var checks := 0
var fails := 0
var directory := "user://r32-grounded-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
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


func verify_full_contact() -> void:
	var anchor:Vector2=game.treasure_anchor()
	check(anchor==Vector2(934,474) and game.treasure_rotation()==0.0,"Far-right chest remains upright on authored shelf")
	var sprite_image:Image=game.renderer.treasure_sprite.texture.get_image()
	var fore:Image=game.renderer.get_node("МорськеДно").texture.get_image()
	var columns:=0
	for sx in range(sprite_image.get_width()):
		var bottom: int=-1
		for sy in range(sprite_image.get_height()):
			if sprite_image.get_pixel(sx,sy).a>.5:bottom=sy
		if bottom<0:continue
		columns+=1
		var wx:int=roundi(anchor.x)-floori(sprite_image.get_width()*.5)+sx
		var wy:int=roundi(anchor.y)-floori(sprite_image.get_height()*.5)+bottom+1
		check(game._bed(wx)==wy,"Exact first soil row directly touches opaque column "+str(sx))
		var pixel:Color=fore.get_pixel(wx,wy)
		# Match any exact authored sediment rim color (one original palette
		# entry has B=105, not 106). Tolerate one channel unit in imports.
		var supported:=false
		for soil in [Color8(60,92,106),Color8(63,94,105),Color8(80,115,120)]:
			supported=supported or (abs(pixel.r8-soil.r8)<=1 and abs(pixel.g8-soil.g8)<=1 and abs(pixel.b8-soil.b8)<=1)
		check(pixel.a>.99 and supported,"Visible native shelf soil under column "+str(sx))
	check(columns==29,"Every opaque base column checked, not just center")

func finish_treasure_pages() -> void:
	game.dialogue._voice_muted=true
	for page in range(2):
		for i in range(1200):
			if game.dialogue.can_advance():break
			game.dialogue._process(.05)
		check(game.dialogue.can_advance(),"Actual Pasha page finished")
		game.dialogue.advance()
		await process_frame

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():out=args[0]
	await title()
	await choose(0)
	tap(KEY_ALT)
	click(game.debug_menu.skip_button)
	await create_timer(.38).timeout
	check(game.tutorial_stage()==Progress.Stage.COMPLETE,"Private actual voyage ready")
	game.set_process(false)
	await capture("r32-random-stock-shore")
	var cap:int=game.rules.cap("line")
	configure(cap,game.rules.cap("reel"))
	verify_full_contact()
	var anchor:Vector2=game.treasure_anchor()
	game.mode=game.DIVING
	game.hook=anchor+Vector2(-30,-50)
	game.camera_offset=Vector2(game.MAP-game.VIEW)
	game._draw_frame()
	await capture("r32-chest-grounded-native")
	game.mode=game.SURFACE_AIM
	game.camera_offset=Vector2.ZERO
	configure(cap-1,game.rules.cap("reel"))
	var limit:float=game.pulley_anchor.distance_to(Vector2(game.max_cast_x(),game.SURFACE))+game.cable_limit
	check(limit<game.pulley_anchor.distance_to(anchor)-game.налаштування_скрині.радіус_підбирання,"Penultimate max paid line still physically short")
	check(not approach(cap-1) and not game.treasure_attached,"Actual penultimate route cannot catch chest")
	if game.mode==game.DIVING:
		if not reel_home():reset_break()
	else:reset_break()
	configure(cap,game.rules.cap("reel"))
	check(approach(cap) and game.treasure_attached,"Actual final paid line reaches and catches chest")
	reset_break()
	check(not game.treasure_attached and game.treasure_pose()==anchor and not game.ledger.treasure_recovered,"Break immediately returns to exact grounded shelf")
	check(approach(cap) and game.treasure_attached,"Actual recatch works")
	check(reel_home() and game.ledger.treasure_recovered,"Actual reel banks chest")
	for i in range(95):game._step(DT)
	game._tutorial_check()
	check(game.treasure_dialogue_active and game.dialogue.visible,"Pasha narrates landed chest")
	await finish_treasure_pages()
	check(game.reveal_ui.visible and game.ledger.treasure_quest==Ledger.TreasureQuest.OPEN_CHEST,"Actual chest opening modal visible")
	await create_timer(.35).timeout
	var lid:Control=game.reveal_ui.get_node("Панель/Сцена/Кришка")
	var grip:Vector2=lid.get_global_transform_with_canvas()*Vector2(lid.size.x*.5,lid.size.y*.33)
	mouse_button(grip,true)
	mouse_motion(grip-Vector2(0,65))
	mouse_button(grip-Vector2(0,65),false)
	check(not game.reveal_ui.can_continue(),"Continue cannot trigger during lid opening")
	for i in range(250):
		if game.reveal_ui.can_continue():break
		await create_timer(.025).timeout
	check(game.reveal_ui.can_continue() and game.reveal_ui.continue_button.visible and game.reveal_ui.continue_button.tooltip_text.is_empty(),"Continue appears ONLY after bottle fully rises")
	await capture("r32-bottle-continue")
	await create_timer(1.2).timeout
	check(game.reveal_ui.can_continue() and not game.map_button.visible and disk(0).treasure_quest==Ledger.TreasureQuest.OPEN_CHEST,"No auto-flight; persisted unopened stage until Continue")
	var before:int=game.sfx.ui_activations
	click(game.reveal_ui.continue_button)
	check(game.reveal_ui.continue_button.visible and game.sfx.ui_activations==before+1,"Accepted Continue visibly starts shared click/recoil")
	await create_timer(2.0).timeout
	check(not game.reveal_ui.visible and game.map_button.visible and disk(0).treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED,"Flight starts only after accepted Continue and unlocks map once")
	check(game.sfx.ui_activations==before+1,"No duplicate Continue sound")
	await capture("r32-map-unlocked")
	print("R32_CONTACT_CONTINUE ",checks-fails,"/",checks)
	quit(1 if fails else 0)
