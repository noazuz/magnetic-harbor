extends Control
## Shared behavior only. All visual controls, styles, icons, and geometry are
## saved in scenes/ui/inventory.tscn, shop.tscn and dock_theme.tres for editing.
const REDISTRIBUTION_NOTICES = preload("res://scripts/third_party_notices.gd")
const DESIGN_SIZE := Vector2(640, 360)
const TEXT_COLOR := Color("#f2dfbd")
const MUTED_COLOR := Color("#b4bbd0")
const GOLD_COLOR := Color("#f1bf91")
const DIM_COLOR := Color("#a2a9bb")
const SAVE_WARNING_COLOR := Color("#edb18f")
## Тривалість плавного відкриття панелі.
@export_range(0.05,1.0,0.01,"suffix:с") var час_відкриття: float = 0.16
var open_seconds: float:
	get: return час_відкриття
	set(value): час_відкриття = value
## Зсув панелі на початку анімації.
@export_range(0.0,20.0,0.5,"suffix:пкс") var зсув_при_відкритті: float = 7.0
var open_lift: float:
	get: return зсув_при_відкритті
	set(value): зсув_при_відкритті = value
## Тривалість світлового відгуку після операції.
@export_range(0.05,1.0,0.01,"suffix:с") var тривалість_відгуку: float = 0.42
var pulse_seconds: float:
	get: return тривалість_відгуку
	set(value): тривалість_відгуку = value
var game
var is_open := false
var open_button: Button
var close_button: Button
var row_buttons: Array[Button] = []
var extra_focus_buttons: Array[Button] = []
var overlay: ColorRect
var panel: Panel
var balance_label: Label
var feedback_label: Label
var opening: Tween
var pulse: Tween
var coin_icon: Texture2D
var panel_rest := Vector2.ZERO
var panel_rest_scale:=Vector2.ONE

## The ledger animation paints only; every clickable control stays stationary.
class LedgerInk extends Control:
	const PRESS_TIME := 0.24
	const STAMP_TIME := 0.64
	const BRASS := Color("#e2c38e")
	var press_age := PRESS_TIME
	var stamp_age := STAMP_TIME
	var press_rect := Rect2()
	var stamp_at := Vector2.ZERO
	var stamp_end := Vector2.ZERO
	var coin: Texture2D
	var fly_coin := false
	var debit := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)


	func pressed(rect: Rect2) -> void:
		press_rect = rect
		press_age = 0.0
		set_process(true)
		queue_redraw()

	func stamp(at: Vector2, end: Vector2, texture: Texture2D, with_coin: bool, payment: bool = false) -> void:
		stamp_at = at
		stamp_end = end
		coin = texture
		fly_coin = with_coin
		debit = payment
		stamp_age = 0.0
		set_process(true)
		queue_redraw()

	func reset() -> void:
		press_age = PRESS_TIME
		stamp_age = STAMP_TIME
		set_process(false)
		queue_redraw()

	func _process(delta: float) -> void:
		press_age = minf(press_age + delta, PRESS_TIME)
		stamp_age = minf(stamp_age + delta, STAMP_TIME)
		queue_redraw()
		if press_age >= PRESS_TIME and stamp_age >= STAMP_TIME:
			set_process(false)

	func _draw() -> void:
		if press_age < PRESS_TIME:
			var u := press_age / PRESS_TIME
			var alpha := (1.0-u) * 0.30
			var inset := 2.0 + sin(u*PI)*2.0
			draw_rect(press_rect.grow(-inset), Color(BRASS, alpha), false, 1.0)
		if stamp_age < STAMP_TIME:
			var u := stamp_age / STAMP_TIME
			var arc := sin(u*PI)
			var pos := stamp_at
			if fly_coin:
				var progress := 1.0-pow(1.0-u, 2.0)
				pos = stamp_end.lerp(stamp_at, progress) if debit else stamp_at.lerp(stamp_end, progress)
				# The coin follows the shared icon column and never crosses the digits.
				pos.x -= 4.0*arc
				if coin != null:
					var size_px := 11.0 + arc*3.0
					draw_texture_rect(coin, Rect2(pos-Vector2.ONE*size_px*0.5,Vector2.ONE*size_px), false, Color(1.0, 0.90, 0.70, sin(minf(u*2.8,1.0)*PI*0.5)*(1.0-u*u)))
			var alpha := (1.0-u)*0.68
			draw_arc(stamp_at, 4.0 + 10.0*u, -PI*0.1, PI*1.65, 22, Color(BRASS,alpha), 1.0, true)
			for i in range(3):
				var angle := -PI*0.8 + float(i)*0.55
				var ray := Vector2.from_angle(angle)
				draw_line(pos+ray*(5.0+5.0*u),pos+ray*(8.0+7.0*u),Color(BRASS,alpha),1.0,true)

var closing_leaf: Panel
var closing_motion: Tween
var visual_ink: LedgerInk
var icon_pulses: Dictionary = {}


func bind(owner_game) -> void:
	game = owner_game
	open_button = $Open
	overlay = $Backing
	panel = $Backing/Panel
	panel_rest = panel.position
	panel_rest_scale=panel.scale
	balance_label = panel.get_node("Balance")
	coin_icon = panel.get_node("BalanceIcon").texture
	close_button = panel.get_node("Close")
	feedback_label = panel.get_node("Notification")
	open_button.pressed.connect(_request_panel.bind(true,open_button))
	close_button.pressed.connect(_request_panel.bind(false,close_button))
	_bind_rows()
	visual_ink = LedgerInk.new()
	visual_ink.name = "BookAnimation"
	visual_ink.size = panel.size
	panel.add_child(visual_ink)
	closing_leaf = Panel.new()
	closing_leaf.name = "ClosingPage"
	closing_leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closing_leaf.add_theme_stylebox_override("panel", panel.get_theme_stylebox("panel"))
	closing_leaf.size = panel.size
	closing_leaf.position = panel_rest
	closing_leaf.pivot_offset = panel.size * 0.5
	closing_leaf.hide()
	add_child(closing_leaf)
	for button in row_buttons + extra_focus_buttons:
		button.button_down.connect(_press_visual.bind(button))
	close_button.button_down.connect(_press_visual.bind(close_button))
	refresh()

func _other_panel():
	return null

func _other_panels() -> Array:
	var panels := []
	if game == null:
		return panels
	for property in ["inventory_ui", "shop_ui", "save_ui", "orders_ui", "album_ui"]:
		var candidate = game.get(property)
		if candidate != null and candidate != self and not panels.has(candidate):
			panels.append(candidate)
	return panels

func _open_cue() -> String:
	return ""

func _bind_rows() -> void:
	pass

func _set_panel_focus(enabled: bool) -> void:
	var mode_value := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	close_button.focus_mode = mode_value
	for button in row_buttons + extra_focus_buttons:
		button.focus_mode = mode_value


func available() -> bool:
	return game.dock_controls_available() and game.tutorial_allows_panel(self)

func _request_panel(value: bool, origin: Button) -> void:
	if game==null or value==is_open or not available(): return
	if not ButtonFeedback.begin_activation(origin): return
	_cue(_open_cue() if value else "panel_close")
	if not await ButtonFeedback.finish_activation(origin): return
	if value==is_open or not available(): return
	set_open(value,false)
	if not value: _flip_closed()

func set_open(value: bool, audible: bool = true) -> void:
	if game == null or open_button == null:
		return
	var previous := is_open
	is_open = value and available()
	var others := _other_panels()
	if is_open:
		for other in others:
			if other.is_open:
				# Switching panels plays only the new panel's opening cue.
				other.set_open(false, false)
	if not is_open:
		_cancel_opening()
		_clear_focus()
	refresh()
	for other in others:
		other.refresh()
	if is_open and not previous:
		_play_opening()
		close_button.grab_focus()
		if audible:
			_cue(_open_cue())
	elif previous and not is_open and audible and game.mode == game.SURFACE_AIM:
		_flip_closed()
		_cue("panel_close")

func _cue(id: String) -> void:
	var sound = game.get("sfx")
	if sound != null and sound.has_method("cue"):
		sound.cue(id)

func _cancel_opening() -> void:
	if opening != null and opening.is_valid():
		opening.kill()
	if panel != null:
		panel.position = panel_rest
		panel.scale=panel_rest_scale
		panel.modulate.a = 1.0
	if visual_ink != null:
		visual_ink.reset()

func _flip_closed() -> void:
	if closing_leaf == null or ButtonFeedback.reduced_motion:
		return
	if closing_motion != null and closing_motion.is_valid():
		closing_motion.kill()
	closing_leaf.show()
	closing_leaf.scale = panel_rest_scale
	closing_leaf.modulate = Color(1,1,1,0.55)
	closing_motion = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	closing_motion.tween_property(closing_leaf, "scale", panel_rest_scale*.96, open_seconds)
	closing_motion.tween_property(closing_leaf, "modulate:a", 0.0, open_seconds)
	closing_motion.chain().tween_callback(closing_leaf.hide)

func _play_opening() -> void:
	_cancel_opening()
	if closing_motion != null and closing_motion.is_valid():
		closing_motion.kill()
	if closing_leaf != null:
		closing_leaf.hide()
	if ButtonFeedback.reduced_motion:return
	panel.pivot_offset=panel.size*.5
	panel.modulate.a=.25
	panel.scale=panel_rest_scale*.985
	panel.position=panel_rest+Vector2(0,4)
	opening=create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	opening.tween_property(panel,"modulate:a",1.0,open_seconds)
	opening.tween_property(panel,"scale",panel_rest_scale,open_seconds)
	opening.tween_property(panel,"position",panel_rest,open_seconds)

func _press_visual(_button: Button) -> void:
	# The shared native button feedback owns the mechanical press.
	pass

func _stamp_visual(button: Button, trade: bool = true, payment: bool = false) -> void:
	if visual_ink == null or not is_open:
		return
	var to_panel:=panel.get_global_transform().affine_inverse()
	var start:=to_panel*button.get_global_transform()* (button.size*.5)
	if trade:
		var inset:=button.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
		start.x=(to_panel*button.get_global_transform()*Vector2(inset+6.5,button.size.y*.5)).x
	var coin_node:Control=panel.get_node("BalanceIcon")
	var finish:=to_panel*coin_node.get_global_transform()*(coin_node.size*.5)
	visual_ink.stamp(start,finish,coin_icon,trade,payment)


func _clear_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()

func _refresh_shell() -> bool:
	if game == null or open_button == null:
		return false
	var at_dock := available()
	if not at_dock:
		if closing_leaf != null:
			closing_leaf.hide()
		is_open = false
		_cancel_opening()
		_clear_focus()
	var another_open := false
	for other in _other_panels():
		another_open = another_open or other.is_open
	var book_open: bool=is_instance_valid(game.talent_ui) and game.talent_ui.is_open
	var usable:=at_dock and not is_open and not another_open
	var chrome:bool=open_button.has_meta("r110_sculpted_hud") and (is_open or another_open or book_open) and game.mode==game.SURFACE_AIM and not game.title_menu.visible and not game.dialogue.visible and not game.debug_menu.visible and game.tutorial_allows_panel(self)
	open_button.visible = usable or chrome
	if open_button.has_meta("r110_sculpted_hud"):
		open_button.disabled=not usable
		open_button.mouse_filter=Control.MOUSE_FILTER_STOP if usable else Control.MOUSE_FILTER_IGNORE
		open_button.focus_mode=Control.FOCUS_ALL if usable else Control.FOCUS_NONE
	overlay.visible = at_dock and is_open
	if at_dock:
		balance_label.text = _wallet_text(game.ledger.coins)
	return at_dock

func _wallet_text(coins: int) -> String:
	return str(coins)

func refresh() -> void:
	_refresh_shell()

func _pulse_label(label: Label) -> void:
	if pulse != null and pulse.is_valid():
		pulse.kill()
	label.modulate = Color(1.35, 1.25, 1.1)
	pulse = create_tween()
	pulse.tween_property(label, "modulate", Color.WHITE, pulse_seconds)

func _storage_warning() -> bool:
	return bool(game.ledger.get("persistence_blocked"))

func _warn_or_note(note: String) -> void:
	var failed := _storage_warning()
	feedback_label.text = "Save unavailable - changes may not persist." if failed else note
	feedback_label.add_theme_color_override("font_color", SAVE_WARNING_COLOR if failed else MUTED_COLOR)
