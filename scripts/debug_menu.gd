extends Control
## Development-only modal. Alt toggles on release, so system chords never open it.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Tutorial := preload("res://scripts/tutorial_progress.gd")

@onready var max_button: Button = $Panel/AllUpgrades
@onready var talents_button: Button = $Panel/MaxTalents
@onready var coins_button: Button = $Panel/AddCoins
@onready var skip_button: Button = $Panel/SkipTutorial
@onready var close_button: Button = $Panel/Close
@onready var status: Label = $Panel/Notification

@onready var time_button: Button = $Panel/InfiniteTime
@onready var line_button: Button = $Panel/InfiniteLine

@onready var speed_button: Button = $Panel/MovementSpeed

var game
var _alt_armed := false
var _owns_pause := false
var _previous_pause := false
var _previous_focus: Control

func _ready() -> void:
	hide()
	set_process_input(false)
	max_button.pressed.connect(_run_action.bind(Ledger.DebugAction.MAX_UPGRADES,max_button))
	talents_button.pressed.connect(_run_action.bind(Ledger.DebugAction.MAX_TALENTS,talents_button))
	coins_button.pressed.connect(_run_action.bind(Ledger.DebugAction.ADD_COINS,coins_button))
	skip_button.pressed.connect(_run_action.bind(Ledger.DebugAction.SKIP_TUTORIAL,skip_button))
	time_button.pressed.connect(_run_action.bind(Ledger.DebugAction.INFINITE_TIME,time_button))
	line_button.pressed.connect(_run_action.bind(Ledger.DebugAction.INFINITE_LINE,line_button))
	speed_button.pressed.connect(_run_action.bind(Ledger.DebugAction.MOVEMENT_SPEED,speed_button))
	close_button.pressed.connect(close_menu.bind(true,close_button))

func bind(controller: Node) -> void:
	game = controller
	set_process_input(OS.is_debug_build())

func _input(event: InputEvent) -> void:
	if ButtonFeedback.has_pending_activation():
		_alt_armed=false
		return
	if not OS.is_debug_build() or not is_instance_valid(game):
		return
	if event is InputEventKey:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key == KEY_ALT:
			if event.echo:
				return
			if event.pressed:
				_alt_armed = (visible or game.can_open_debug_menu()) and not event.ctrl_pressed and not event.shift_pressed and not event.meta_pressed
			else:
				var toggle: bool = _alt_armed and not event.ctrl_pressed and not event.shift_pressed and not event.meta_pressed
				_alt_armed = false
				if toggle:
					if visible:
						close_menu()
					else:
						open_menu()
					get_viewport().set_input_as_handled()
			return
		if event.pressed:
			_alt_armed = false
		if visible and key == KEY_ESCAPE and event.pressed and not event.echo and not event.alt_pressed:
			close_menu()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		_alt_armed = false

func open_menu() -> void:
	if visible or not OS.is_debug_build() or not is_instance_valid(game) or not game.can_open_debug_menu():
		return
	game.prepare_debug_pause()
	game.sfx.cue("shop_click")
	_previous_pause = get_tree().paused
	_previous_focus = get_viewport().gui_get_focus_owner()
	show()
	_refresh_switches()
	status.text = _context_status()
	_owns_pause = true
	get_tree().paused = true
	close_button.grab_focus()

func close_menu(audible: bool=true, origin: Button=null) -> void:
	if not visible or not ButtonFeedback.begin_activation(origin): return
	if audible: game.sfx.cue("shop_click")
	if not await ButtonFeedback.finish_activation(origin): return
	_alt_armed = false
	hide()
	if _owns_pause:
		get_tree().paused = _previous_pause
	_owns_pause = false
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree() and _previous_focus.focus_mode != Control.FOCUS_NONE:
		_previous_focus.grab_focus()
	_previous_focus = null
	game._refresh_tutorial_view()
	game._refresh_map_button()
	game._tutorial_check.call_deferred()

func _on_off(active: bool) -> String:
	return "ON" if active else "OFF"

func _context_status() -> String:
	if game.mode!=game.SURFACE_AIM:
		if game.debug_line_enabled() and not game.debug_action_error(Ledger.DebugAction.INFINITE_LINE).is_empty():
			return "Reel in or dock to disable line. Upgrades/talents/tutorial: dock only."
		return "Upgrades, talents and tutorial change at the dock only."
	if game.ledger.treasure_recovered:
		return "Tutorial locked after the treasure quest."
	return "Cheats affect only this voyage."

func _refresh_switches() -> void:
	max_button.text="Max upgrades: "+_on_off(game.ledger.debug_upgrades_maxed(game.rules))
	talents_button.text="All talents: MAX" if game.ledger.debug_talents_maxed() else "Max Talents (all ranks)"
	coins_button.text="100,000 coins: "+_on_off(game.debug_coin_active())
	skip_button.text="Skip tutorial: "+_on_off(game.tutorial_stage()==Tutorial.Stage.COMPLETE)
	time_button.text="Infinite charge: "+_on_off(game.debug_time_enabled())
	line_button.text="Infinite line: "+_on_off(game.debug_line_enabled())
	speed_button.text="Movement ×3: "+_on_off(game.debug_speed_multiplier()>1)
	for pair in [[max_button,Ledger.DebugAction.MAX_UPGRADES],[talents_button,Ledger.DebugAction.MAX_TALENTS],[coins_button,Ledger.DebugAction.ADD_COINS],[skip_button,Ledger.DebugAction.SKIP_TUTORIAL],[time_button,Ledger.DebugAction.INFINITE_TIME],[line_button,Ledger.DebugAction.INFINITE_LINE],[speed_button,Ledger.DebugAction.MOVEMENT_SPEED]]:
		pair[0].disabled=not game.debug_action_error(pair[1]).is_empty()
	if game.ledger.debug_talents_maxed():talents_button.disabled=true

func _run_action(action: int, origin: Button=null) -> void:
	if not visible or not OS.is_debug_build() or not is_instance_valid(game):
		return
	var denied: String=game.debug_action_error(action)
	if not denied.is_empty():
		status.text=denied
		return
	if not ButtonFeedback.begin_activation(origin): return
	if origin!=null: game.sfx.cue("shop_click")
	var error: String=game.apply_debug_action(action)
	if error.is_empty() and origin==null: game.sfx.cue("shop_click")
	if not await ButtonFeedback.finish_activation(origin): return
	_refresh_switches()
	if not error.is_empty():
		status.text=error
		return
	match action:
		Ledger.DebugAction.MAX_UPGRADES:
			status.text="All upgrades maximized." if game.ledger.debug_upgrades_maxed(game.rules) else "All upgrades returned to level 0."
		Ledger.DebugAction.MAX_TALENTS:
			status.text="All talents maximized. Level %d." % game.progression.level
		Ledger.DebugAction.ADD_COINS:
			status.text="Wallet set to %d coins." % game.ledger.coins
		Ledger.DebugAction.SKIP_TUTORIAL:
			close_menu(false)
		Ledger.DebugAction.INFINITE_TIME:
			status.text="Charge will not drain." if game.debug_time_enabled() else "Normal charge drain restored."
		Ledger.DebugAction.INFINITE_LINE:
			status.text="Full world reach enabled." if game.debug_line_enabled() else "Normal paid line restored."
		Ledger.DebugAction.MOVEMENT_SPEED:
			status.text="Magnet movement tripled." if game.debug_speed_multiplier()>1 else "Normal magnet speed restored."

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_alt_armed = false

func _exit_tree() -> void:
	if _owns_pause and get_tree() != null:
		get_tree().paused = _previous_pause
	_owns_pause = false
