extends SceneTree
## Native test of the shipped scene with real physical clicks. Uses a newly
## created throwaway directory passed by the launcher; never normal user saves.
const SIM_DT := 1.0 / 60.0
const WIRE_SPAWN := 9
const WIRE_X := 235.0
const SETTLE := 0.22
const MAX_STEPS := 720
var g
var out: String
var checks := 0
var issues: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func test(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		issues.append(description)
		push_error(description)

func key(code: Key, down: bool = true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	root.push_input(e, false)

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func click(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = root.get_final_transform() * p
	root.push_input(m, false)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = root.get_final_transform() * p
		e.global_position = e.position
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, false)

func button(b: Button) -> void:
	click(b.get_global_rect().get_center())

func wait_ui() -> void:
	await create_timer(SETTLE).timeout

func open_saves() -> void:
	if not g.save_ui.is_open:
		tap(KEY_P)
	await wait_ui()

func screen(name: String) -> void:
	g._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	var raw := root.get_texture().get_image()
	var im := raw
	if raw.get_size() != root.size:
		im = Image.create_empty(root.size.x, root.size.y, false, raw.get_format())
		im.fill(Color.BLACK)
		im.blit_rect(raw, Rect2i(Vector2i.ZERO, raw.get_size()), Vector2i(root.get_final_transform().origin.round()))
	test(im.save_png(out.path_join(name + ".png")) == OK, "Saved actual viewport " + name)

func row(index: int) -> Dictionary:
	return g.slot_rows()[index]

func mode_state(idx: int) -> String:
	return str(row(idx).state)

func open_pause_saves()->void:
	if not g.title_menu.visible:
		tap(KEY_ESCAPE)
		await create_timer(g.title_menu.tuning.page_seconds*3).timeout
	if not g.save_ui.is_open:
		button(g.title_menu.get_node("Пауза/Завантажити"))
		await wait_ui()

func resume_game()->void:
	if g.save_ui.is_open:
		button(g.save_ui.close_button)
		await wait_ui()
	if g.title_menu.visible:
		button(g.title_menu.get_node("Пауза/Відновити"))
		await create_timer(g.title_menu.tuning.fade_seconds+.35).timeout
	g.set_process(false)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out=args[0]
	root.child_entered_tree.connect(func(node:Node):
		if node.has_node("ШарМеню/ГоловнеМеню"):
			node.save_path=""
			node.slot_directory_override=args[1])
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await scene_changed
	g=current_scene
	await create_timer(g.title_menu.tuning.intro_seconds+.55).timeout
	print("MOORING GPU ",RenderingServer.get_video_adapter_name()," framebuffer ",root.size)
	test(root.size==Vector2i(1366,768),"Native laptop viewport")
	test(g.title_menu.visible and g.slots.active_slot<0 and mode_state(0)=="empty" and mode_state(1)=="empty" and mode_state(2)=="empty","Actual title has three fresh isolated slots")
	button(g.title_menu.start)
	await create_timer(g.title_menu.tuning.page_seconds*3).timeout
	test(g.title_menu.voyages.visible,"Title Start displays slot choices")
	button(g.title_menu.slot_buttons[0])
	await create_timer(g.title_menu.tuning.fade_seconds+.4).timeout
	test(not g.title_menu.visible and g.slots.active_slot==0 and mode_state(0)=="active","Title Slot 1 creates and activates only slot zero")
	g.set_process(false)
	test(not g.save_ui.open_button.visible and g.inventory_ui.open_button.visible and g.shop_ui.open_button.visible,"Current two dock openers fit, save opener intentionally hidden")
	await open_pause_saves()
	var view=g.save_ui
	test(view.is_open and g.title_menu.visible and g.sfx.fired.save_open==1,"Native Pause/Load opens Saves and one sound")
	await screen("mooring-active")
	button(view.slot_buttons[1].new)
	test(view.confirm_open and root.gui_get_focus_owner()==view.confirm_cancel,"New confirmation with cancel focused")
	await screen("mooring-confirm")
	tap(KEY_ESCAPE)
	test(view.is_open and not view.confirm_open and g.slots.active_slot==0 and mode_state(1)=="empty","Escape cancels without creating")
	await resume_game()
	test(not view.is_open and not g.title_menu.visible,"Close and Resume restore dock")
	# Real current random bay, choose the shallowest available item by its live coordinate.
	var nearest := -1
	var depth := INF
	for i in g.tuning.shallow_drift_sites:
		if g.water.available(i) and g.water.position(i).y < depth:
			nearest = i
			depth = g.water.position(i).y
	click(g._screen_point(Vector2(clampf(g.water.position(nearest).x,g.tuning.cast_min_x,g.max_cast_x()),g.SURFACE)))
	for step in range(MAX_STEPS):
		g._step(SIM_DT)
		if not g.carry.is_empty():break
	test(not g.carry.is_empty() and g.mode==g.DIVING,"Real starting magnet catches randomized loot")
	key(KEY_SPACE,true)
	for step in range(MAX_STEPS):
		g._step(SIM_DT)
		if g.mode==g.SURFACE_AIM:break
	key(KEY_SPACE,false)
	test(g.ledger.total_quantity()>=1 and g.ledger.coins==0,"Real held ascent lands goods")
	tap(KEY_I)
	await wait_ui()
	test(g.inventory_ui.is_open,"Native inventory shortcut")
	button(g.inventory_ui.sell_all_button)
	test(g.ledger.coins>=1 and g.ledger.total_quantity()==0 and g.sfx.fired.sale==1,"Real sale earns coins")
	tap(KEY_ESCAPE)
	await wait_ui()
	await open_pause_saves()
	test(view.is_open and not g.inventory_ui.is_open,"Close inventory then Pause/Load")
	var earned:int=g.ledger.coins
	button(view.slot_buttons[1].save)
	await wait_ui()
	test(g.slots.active_slot==1 and row(1).coins==earned and mode_state(0)=="saved","Earned progress saved to empty destination")
	test(g.sfx.fired.save_done==1,"One actual manual save cue")
	await screen("mooring-two-slots")
	var revision:String=row(1).revision
	button(view.slot_buttons[1].save)
	test(view.confirm_open,"Overwrite of nonempty active slot asks")
	button(view.confirm_cancel)
	test(not view.confirm_open and row(1).revision==revision and g.sfx.fired.save_done==1,"Cancel leaves saved revision and cue unchanged")
	button(view.slot_buttons[0].load)
	test(view.confirm_open,"Load different slot asks")
	button(view.confirm_proceed)
	await wait_ui()
	test(g.slots.active_slot==0 and g.sfx.fired.load_done==1,"Confirmed load switches active slot")
	await resume_game()
	tap(KEY_U)
	await wait_ui()
	test(g.shop_ui.is_open and not view.is_open,"Resume and U opens Shop")
	tap(KEY_ESCAPE)
	await wait_ui()
	await open_pause_saves()
	test(view.is_open and not g.shop_ui.is_open,"Close shop then Pause/Load")
	button(view.slot_buttons[1].delete)
	test(view.confirm_open,"Delete requires explicit confirmation")
	await screen("mooring-delete-confirm")
	tap(KEY_ESCAPE)
	test(not view.confirm_open and mode_state(1)=="saved" and g.sfx.fired.delete_done==0,"Escape refuses delete")
	button(view.slot_buttons[1].delete)
	button(view.confirm_proceed)
	await wait_ui()
	test(mode_state(1)=="empty" and g.slots.active_slot==0 and mode_state(0)=="active" and g.sfx.fired.delete_done==1,"Confirmed delete did not touch active slot")
	root.mode=Window.MODE_WINDOWED
	await create_timer(.25).timeout
	root.size=Vector2i(960,720)
	DisplayServer.window_set_size(Vector2i(960,720))
	await create_timer(.4).timeout
	test(root.size==Vector2i(960,720),"Actual letterboxed 4:3 viewport")
	await screen("mooring-letterbox")
	button(view.slot_buttons[0].save)
	test(view.confirm_open,"Physical button remains accurate after resize")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	test(not view.is_open and not view.confirm_open and g.title_menu.pause_panel.visible,"Esc first cancels then closes to Pause")
	await resume_game()
	test(not g.title_menu.visible and g.mode==g.SURFACE_AIM,"Actual Resume returns without game leak")
	print("MOORING_NATIVE_CURRENT ",checks-issues.size(),"/",checks)
	quit(0 if issues.is_empty() else 1)
