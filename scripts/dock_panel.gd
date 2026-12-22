extends Control
## Shared behavior only. All visual controls, styles, icons, and geometry are
## saved in scenes/ui/inventory.tscn, shop.tscn and dock_theme.tres for editing.
const REDISTRIBUTION_NOTICES = preload("res://scripts/third_party_notices.gd")
const DESIGN_SIZE := Vector2(640, 360)
const TEXT_COLOR := Color("#eef2e8")
const MUTED_COLOR := Color("#a8bfc1")
const GOLD_COLOR := Color("#ecc893")
const DIM_COLOR := Color("#93a5a5")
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
var credits_open := false
var credits_button: Button
var credits_back: Button
var credits_layer: Panel
var panel_rest := Vector2.ZERO

func bind(owner_game) -> void:
	game = owner_game
	open_button = $Open
	overlay = $Overlay
	panel = $Overlay/Panel
	panel_rest = panel.position
	balance_label = panel.get_node("Balance")
	coin_icon = panel.get_node("BalanceIcon").texture
	close_button = panel.get_node("Close")
	feedback_label = panel.get_node("Feedback")
	credits_button = panel.get_node("CreditsButton")
	credits_layer = panel.get_node("Credits")
	credits_back = credits_layer.get_node("Back")
	open_button.pressed.connect(func(): set_open(true))
	close_button.pressed.connect(func(): set_open(false))
	credits_button.pressed.connect(_open_credits)
	credits_back.pressed.connect(close_credits)
	_bind_rows()
	refresh()

func _other_panel():
	return null

func _open_cue() -> String:
	return ""

func _bind_rows() -> void:
	pass

func _set_panel_focus(enabled: bool) -> void:
	var mode_value := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	close_button.focus_mode = mode_value
	credits_button.focus_mode = mode_value
	for button in row_buttons + extra_focus_buttons:
		button.focus_mode = mode_value

func _open_credits() -> void:
	if not is_open or credits_open:
		return
	credits_open = true
	_set_panel_focus(false)
	credits_layer.show()
	credits_back.grab_focus()

func close_credits() -> void:
	if not credits_open:
		return
	credits_open = false
	credits_layer.hide()
	_set_panel_focus(true)
	if is_open:
		credits_button.grab_focus()


func set_open(value: bool, audible: bool = true) -> void:
	if game == null or open_button == null:
		return
	var previous := is_open
	is_open = value and game.mode == game.SURFACE_AIM
	var other = _other_panel()
	if is_open and other != null and other.is_open:
		# Switching panels makes just one cue: the newly opened panel.
		other.set_open(false, false)
	if not is_open:
		close_credits()
		_cancel_opening()
		_clear_focus()
	refresh()
	if other != null:
		other.refresh()
	if is_open and not previous:
		_play_opening()
		close_button.grab_focus()
		if audible:
			_cue(_open_cue())
	elif previous and not is_open and audible and game.mode == game.SURFACE_AIM:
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
		panel.modulate.a = 1.0

func _play_opening() -> void:
	_cancel_opening()
	panel.position = panel_rest + Vector2(0, open_lift)
	panel.modulate.a = 0.36
	opening = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	opening.tween_property(panel, "position", panel_rest, open_seconds)
	opening.tween_property(panel, "modulate:a", 1.0, open_seconds)

func _clear_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()

func _refresh_shell() -> bool:
	if game == null or open_button == null:
		return false
	var at_dock: bool = game.mode == game.SURFACE_AIM
	if not at_dock:
		is_open = false
		close_credits()
		_cancel_opening()
		_clear_focus()
	var other = _other_panel()
	open_button.visible = at_dock and not is_open and (other == null or not other.is_open)
	overlay.visible = at_dock and is_open
	if at_dock:
		balance_label.text = "%d coins" % game.ledger.coins
	return at_dock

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
