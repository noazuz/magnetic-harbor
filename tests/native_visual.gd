extends SceneTree
## Native GPU integration check. Real input through the physical viewport, not
## direct calls to the purchase/sale API. Never read or write the player's save.
const WIRE_SPAWN := 9
const WIRE_X := 235.0
const DESIGN_DOCK_CAST := 270.0
const SIM_DT := 1.0 / 60.0
const MAX_SIM_STEPS := 650
const PANEL_SETTLE := 0.22
var g
var out: String
var issues: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func test(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		issues.append(label)
		push_error(label)

func _physical(p: Vector2) -> Vector2:
	return root.get_final_transform() * p

func _mouse(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = _physical(p)
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	root.push_input(e, false)

func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _physical(p)
	e.global_position = e.position
	root.push_input(e, false)

func _click(p: Vector2) -> void:
	_move(p)
	_mouse(p, true)
	_mouse(p, false)

func _key_event(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.pressed = down
	e.physical_keycode = code
	e.keycode = code
	root.push_input(e, false)

func _key(code: Key) -> void:
	_key_event(code, true)
	_key_event(code, false)

func _click_button(button: Button) -> void:
	_click(button.get_global_rect().get_center())

func _capture() -> Image:
	g._draw_frame()
	await process_frame
	await RenderingServer.frame_post_draw
	var raw := root.get_texture().get_image()
	if not raw:
		return raw
	if raw.get_size() == root.size:
		return raw
	# Godot can round a preserved 16:9 viewport down by one physical pixel.
	# Reinsert the actual black letterbox without resizing the rendered pixels.
	var screen := Image.create_empty(root.size.x, root.size.y, false, raw.get_format())
	screen.fill(Color.BLACK)
	screen.blit_rect(raw, Rect2i(Vector2i.ZERO, raw.get_size()), Vector2i(root.get_final_transform().origin.round()))
	return screen

func _store(im: Image, name: String) -> void:
	test(im.save_png(out.path_join(name + ".png")) == OK, "Saved actual native viewport: " + name)

func _region(im: Image, rect: Rect2) -> Image:
	var a := Vector2i(_physical(rect.position).round())
	var b := Vector2i(_physical(rect.end).round())
	return im.get_region(Rect2i(a, b - a))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	g = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	g.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	g.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	g.save_path = ""
	root.add_child(g)
	g.set_process(false)
	await process_frame
	await process_frame
	var coast := await _capture()
	if not coast:
		push_error("Missing physical framebuffer")
		quit(2)
		return

	print("GPU ", RenderingServer.get_video_adapter_name(), " native framebuffer ", coast.get_size(), " window ", root.size)
	test(coast.get_size() == Vector2i(1366, 768), "Actual laptop viewport")
	test(g.sfx.fired.shop_open == 0 and g.sfx.fired.inventory_open == 0 and g.sfx.fired.panel_close == 0, "Game start produces no UI transition cues")
	test(g.sfx.music_starts == 1 and g.sfx.music.playing, "Soundtrack starts once on scene entry")
	_store(coast, "rig-dock")
	g.hud.hide()
	var no_overlay := await _capture()
	g.hud.show()
	test(_region(no_overlay, Rect2(0, 320, 360, 40)).get_data() == _region(coast, Rect2(0, 320, 360, 40)).get_data(), "Lower-left corner remains clear")
	test(_region(no_overlay, Rect2(5, 6, 100, 28)).get_data() != _region(coast, Rect2(5, 6, 100, 28)).get_data(), "Native HUD drawn")
	_click(g._screen_point(Vector2(221, g._bed(221)+4)))
	test(g.mode == g.SURFACE_AIM, "Sediment click rejected")
	_click(g._screen_point(Vector2(g.max_cast_x() + 55, g.SURFACE)))
	test(g.mode == g.CASTING and is_equal_approx(g.entry.x,g.max_cast_x()), "Water beyond starting line clamps to legal edge")
	g._finish(false)

	var initial_budget: float = g.dive_budget
	var initial_line: float = g.cable_limit
	var price: int = g.rules.price("line", 0)
	test(g.ledger.coins == 0 and g.ledger.upgrade_level("line") == 0, "Fresh in-memory start, no seeded coins")
	_click_button(g.shop_ui.open_button)
	await create_timer(PANEL_SETTLE).timeout
	test(g.shop_ui.is_open and g.shop_ui.row_buttons[0].disabled, "Real shop opens with unaffordable line")
	test(g.shop_ui.row_buttons.size() == 6 and g.shop_ui.row_buttons[4].text == "Need 20" and g.shop_ui.row_buttons[5].text == "Need 50" and g.shop_ui.row_values[5].text == "×1.00  →  ×1.50", "Spawn shop row layout and real price")
	test(g.sfx.fired.shop_open == 1, "Native click to open plays exactly one shop cue")
	test(g.shop_ui.panel.size == g.inventory_ui.panel.size, "Consistent dock modal dimensions")
	_click_button(g.shop_ui.row_buttons[0])
	test(g.ledger.coins == 0 and g.ledger.upgrade_level("line") == 0, "Disabled buy cannot spend")
	_click(g._screen_point(Vector2(WIRE_X, g.SURFACE)))
	test(g.mode == g.SURFACE_AIM, "Modal prevents a click from casting under the shop")
	test(g.shop_ui.panel.find_children("Credits*","",true,false).is_empty(), "No attribution button or focus trap in the shop")
	_key(KEY_ESCAPE)
	test(not g.shop_ui.is_open, "Escape closes the shop")
	test(g.sfx.fired.panel_close == 1, "Escape produces one close cue")

	_click(g._screen_point(Vector2(WIRE_X, g.SURFACE+85)))
	test(g.mode == g.CASTING and absf(g.entry.x - WIRE_X) < 1.5, "Native selected entry point")
	for step in range(MAX_SIM_STEPS):
		g._step(SIM_DT)
		if WIRE_SPAWN in g.carry:
			break
	test(g.mode == g.DIVING and WIRE_SPAWN in g.carry and g.ledger.coins == 0, "Starter line and timer allow an unseeded wire catch")
	test(not g.shop_ui.open_button.visible and not g.inventory_ui.open_button.visible, "Both dock controls hidden underwater")
	test(g.hud.get_node_or_null("Reel") == null, "HUD contains no Reel button")
	_store(await _capture(), "rig-dive")
	_key_event(KEY_SPACE, true)
	g._step(SIM_DT)
	test(g.mode == g.DIVING and g.lifting, "Holding Space initiates ascent without any clickable Reel control")
	for step in range(MAX_SIM_STEPS):
		g._step(SIM_DT)
		if g.mode == g.SURFACE_AIM:
			break
	_key_event(KEY_SPACE, false)
	var kind: int = g.tuning.spawn_kinds[WIRE_SPAWN]
	var sale_price: int = g.tuning.item_prices[kind]
	test(g.ledger.inventory[kind] >= 1 and g.ledger.coins == 0 and g.sfx.fired.sale == 0, "Landed catch still goods, not coins")
	await _capture()
	_click_button(g.inventory_ui.open_button)
	await process_frame
	await create_timer(PANEL_SETTLE).timeout
	test(g.inventory_ui.is_open and g.inventory_ui.row_buttons.size() == 6, "Inventory opened by native mouse")
	test(g.sfx.fired.inventory_open == 1, "Native inventory click cues once")
	for item_icon in g.inventory_ui.icon_views:
		test(item_icon.texture != null and item_icon.texture.resource_path.begins_with("res://assets/ui/"), "Inventory uses an actual imported ready-made icon")
	_store(await _capture(), "rig-inventory")
	var btn: Button = g.inventory_ui.sell_all_button
	var initial_stock: int = g.ledger.inventory[kind]
	test(not btn.disabled, "Earned wire is sellable using Sell All")
	_click_button(btn)
	await process_frame
	test(g.ledger.inventory[kind] == 0 and g.ledger.coins == sale_price and g.sfx.fired.sale == 1, "Native Sell All click transfers earned stock once")
	_store(await _capture(), "rig-sale")
	g._step(g.tuning.credit_seconds + 0.01)
	_key(KEY_U)
	await create_timer(PANEL_SETTLE).timeout
	test(g.shop_ui.is_open and not g.inventory_ui.is_open, "U switches modals without leaving overlapping input areas")
	test(g.sfx.fired.shop_open == 2 and g.sfx.fired.panel_close == 1 and g.sfx.fired.inventory_open == 1, "Switching inventory to shop has only one opening cue, no closing noise")
	test(g.ledger.coins >= price and not g.shop_ui.row_buttons[0].disabled, "Earned sale can fund actual upgrade")
	_store(await _capture(), "rig-shop")
	var next_line: float = g.rules.effective("line", 1)
	_click_button(g.shop_ui.row_buttons[0])
	await process_frame
	test(g.ledger.upgrade_level("line") == 1 and g.ledger.coins == sale_price - price and is_equal_approx(g.cable_limit, next_line) and g.cable_limit > initial_line and g.dive_budget == initial_budget, "Real purchase spends earned coins and changes only line")
	test(g.sfx.fired.purchase == 1, "Successful purchase triggers sound event exactly once")
	test(g.shop_ui.feedback_label.text.contains("level 1"), "Purchased state displays feedback")
	g._step(g.tuning.credit_seconds + 0.01)
	_store(await _capture(), "rig-purchase")
	_click_button(g.shop_ui.row_buttons[0])
	test(g.ledger.upgrade_level("line") == 1 and g.sfx.fired.purchase == 1, "Repeated unaffordable buy cannot spend or play sound")
	_click_button(g.shop_ui.close_button)
	test(not g.shop_ui.is_open and g.mode == g.SURFACE_AIM, "Close consumes click and leaves dock")
	test(g.sfx.fired.panel_close == 2, "Shop X has exactly one close cue")
	_key(KEY_I)
	test(g.inventory_ui.is_open, "I opens inventory")
	_key(KEY_ESCAPE)
	test(not g.inventory_ui.is_open, "Escape closes inventory")
	test(g.sfx.fired.panel_close == 3 and g.sfx.fired.inventory_open == 2, "Keyboard inventory shortcut and Escape both cue")
	test(g.sfx.music_starts == 1 and g.sfx.music.playing, "Soundtrack persists while switching and closing both modals")

	root.mode = Window.MODE_WINDOWED
	await create_timer(0.25).timeout
	root.size = Vector2i(960, 720)
	DisplayServer.window_set_size(Vector2i(960, 720))
	await create_timer(0.4).timeout
	var resized := await _capture()
	test(resized.get_size() == Vector2i(960, 720), "Actual letterboxed resize")
	_click_button(g.shop_ui.open_button)
	await create_timer(PANEL_SETTLE).timeout
	test(g.shop_ui.is_open, "Shop opens after resize")
	_click_button(g.shop_ui.close_button)
	_click(g._screen_point(Vector2(DESIGN_DOCK_CAST, g.SURFACE)))
	test(g.mode == g.CASTING and absf(g.entry.x - DESIGN_DOCK_CAST) < 1.5, "Precise starter cast after resize")
	print("RIG_NATIVE ", checks - issues.size(), "/", checks, " checks passed")
	quit(0 if issues.is_empty() else 1)
