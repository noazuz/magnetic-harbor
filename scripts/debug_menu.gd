extends Control
## Developer cheat panel: tap Alt in any loaded voyage. Nothing here is ever
## greyed out; actions that need the dock bring the magnet home by themselves.
## Every saved cheat can be taken back on its own, all at once, or by loading
## the save point made before the first one.
const State := preload("res://scripts/dive_state.gd")
const DAY := [["Dawn",.04],["Noon",.25],["Dusk",.49],["Night",.75]]
const ON_COLOR := Color(.62,.93,.72)
const WARN_COLOR := Color(1.0,.74,.52)
const HOLD_SECONDS := 4.0
const LOG_ROWS := 6

@onready var status: Label = $Panel/Status
@onready var save_point: Label = $Panel/Undo/SavePoint
@onready var log_rows: VBoxContainer = $Panel/Undo/Log

var game
var _alt_armed := false
var _owns_pause := false
var _previous_pause := false
var _previous_focus: Control
var _muted_inputs: Array[Node] = []
## Loading or replacing the save point takes two presses of the same button.
var _confirming: Button
var _confirm_left := 0.0
var _buttons: Dictionary = {}

func _ready() -> void:
	hide()
	set_process_input(false)
	set_process(false)
	for section in [$Panel/Dive,$Panel/Voyage,$Panel/Undo]:
		for button in section.find_children("*","Button",true,false): _buttons[button.name]=button
	_buttons.Close=$Panel/Close
	for id in ["Charge","Line","Movement","Predators","TimeScale"]:
		_buttons[id].pressed.connect(_switch.bind(id.to_snake_case()))
	_buttons.DayTime.pressed.connect(_next_day_time)
	for pair in [["Coins1000","coins_1000"],["Coins100000","coins_100000"],["Finds","finds"],["Levels","levels"],["Tutorial","tutorial"],["Unlock","unlock"]]:
		_buttons[pair[0]].pressed.connect(_cheat.bind(pair[1]))
	_buttons.Upgrades.pressed.connect(_toggle_saved.bind("upgrades"))
	_buttons.Talents.pressed.connect(_toggle_saved.bind("talents"))
	_buttons.Travel.pressed.connect(func(): _travel(game.REGION_WRECK if not game.is_wreck_region() else game.REGION_HARBOR))
	_buttons.TravelSea.pressed.connect(func(): _travel(game.REGION_OPEN if not game.is_open_sea() else game.REGION_HARBOR))
	_buttons.UndoAll.pressed.connect(_undo_all)
	_buttons.LoadPoint.pressed.connect(_load_point)
	_buttons.NewPoint.pressed.connect(_new_point)
	_buttons.Close.pressed.connect(close_menu.bind(true))

func bind(controller: Node) -> void:
	game = controller
	set_process_input(OS.is_debug_build())
	# Input reaches the last sibling first, so no story or book can swallow Alt.
	var layer:=get_parent()
	layer.get_parent().move_child.call_deferred(layer,-1)

func _input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not is_instance_valid(game): return
	if event is InputEventMouseButton and event.pressed:
		_alt_armed=false
		return
	if not event is InputEventKey: return
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if key==KEY_ALT:
		if event.echo: return
		# The right Alt of many layouts also reports Ctrl.
		var clean: bool=not event.shift_pressed and not event.meta_pressed and (not event.ctrl_pressed or event.location==KEY_LOCATION_RIGHT)
		if event.pressed:
			_alt_armed=clean
			return
		var tapped:=_alt_armed and clean
		_alt_armed=false
		if tapped:
			get_viewport().set_input_as_handled()
			if visible: close_menu()
			else: open_menu()
		return
	# A steering key held since before Alt keeps repeating; only a new key
	# turns the tap into a system chord such as Alt+Tab.
	if event.pressed and not event.echo: _alt_armed=false
	if visible and key==KEY_ESCAPE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		close_menu()

func open_menu() -> void:
	if visible or not is_instance_valid(game) or not game.can_open_debug_menu(): return
	game.prepare_debug_pause()
	game.sfx.cue("shop_click")
	_previous_pause=get_tree().paused
	_previous_focus=get_viewport().gui_get_focus_owner()
	_muted_inputs.clear()
	for modal in [game.reveal_ui,game.map_ui,game.talent_ui,game.dialogue]:
		if is_instance_valid(modal) and modal.is_processing_input():
			modal.set_process_input(false)
			_muted_inputs.append(modal)
	show()
	_owns_pause=true
	get_tree().paused=true
	_disarm_confirmation()
	refresh()
	_say("Alt or Esc closes the panel.")
	_buttons.Close.grab_focus()

func close_menu(audible: bool=true) -> void:
	if not visible: return
	if audible: game.sfx.cue("shop_click")
	_alt_armed=false
	_disarm_confirmation()
	hide()
	_release_game()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree() and _previous_focus.focus_mode!=Control.FOCUS_NONE:
		_previous_focus.grab_focus()
	_previous_focus=null
	game._refresh_tutorial_view()
	game._refresh_map_button()
	game._tutorial_check.call_deferred()

func _release_game() -> void:
	for modal in _muted_inputs:
		if is_instance_valid(modal): modal.set_process_input(true)
	_muted_inputs.clear()
	if _owns_pause and get_tree()!=null: get_tree().paused=_previous_pause
	_owns_pause=false

func _say(text: String, color: Color=Color(.949,.886,.741)) -> void:
	status.text=text
	status.add_theme_color_override("font_color",color)

## Shared ending of every action: feedback, fresh labels, readable result.
func _report(error: String, success: String) -> void:
	_disarm_confirmation()
	game.sfx.cue("shop_click")
	if not visible: return
	refresh()
	if error.is_empty(): _say(success,ON_COLOR)
	else: _say(error,WARN_COLOR)

func _state_text(button: Button, title: String, value: String, active: bool) -> void:
	button.text="%s: %s" % [title,value]
	if active: button.add_theme_color_override("font_color",ON_COLOR)
	else: button.remove_theme_color_override("font_color")

func refresh() -> void:
	var ledger=game.ledger
	_state_text(_buttons.Charge,"Infinite charge","ON" if game.debug_unlimited_time else "OFF",game.debug_unlimited_time)
	_state_text(_buttons.Line,"Infinite line","ON" if game.debug_unlimited_line else "OFF",game.debug_unlimited_line)
	_state_text(_buttons.Movement,"Magnet speed","×%d" % game.debug_movement,game.debug_movement!=1)
	_state_text(_buttons.Predators,"No predators","ON" if game.debug_calm_water else "OFF",game.debug_calm_water)
	_state_text(_buttons.TimeScale,"Game speed","×%s" % (str(int(game.debug_time_scale)) if game.debug_time_scale>=1.0 else "0.5"),game.debug_time_scale!=1.0)
	_state_text(_buttons.DayTime,"Time of day",DAY[_day_index()][0],false)
	var upgraded: bool=ledger.debug_upgrades_maxed(game.rules)
	var talented: bool=ledger.debug_talents_maxed()
	_state_text(_buttons.Upgrades,"Max upgrades","ON" if upgraded else "OFF",upgraded)
	_state_text(_buttons.Talents,"All talents","ON" if talented else "OFF",talented)
	_buttons.Travel.text="To harbor" if game.is_wreck_region() else "To wrecks"
	_buttons.TravelSea.text="To harbor" if game.is_open_sea() else "To open sea"
	_refresh_log()
	if ledger.has_save_point():
		var zone:=int(Time.get_time_zone_from_system().bias)*60
		var made:=Time.get_datetime_dict_from_unix_time(int(ledger.cheats.time)+zone)
		save_point.text="Save point: %02d.%02d %02d:%02d" % [made.day,made.month,made.hour,made.minute]
	else: save_point.text="Save point: made with first cheat"

func _refresh_log() -> void:
	var log: Array=game.ledger.cheat_log()
	var first:=maxi(0,log.size()-LOG_ROWS)
	for row in range(LOG_ROWS):
		var button: Button=log_rows.get_child(row)
		var index:=log.size()-1-row
		for link in button.pressed.get_connections():
			if link.callable.get_object()==self: button.pressed.disconnect(link.callable)
		button.visible=index>=first and index>=0
		if button.visible:
			button.text="Undo: "+String(log[index].label)
			button.pressed.connect(_undo.bind(index))
	$Panel/Undo/Empty.visible=log.is_empty()

func _day_index() -> int:
	var best:=0
	for i in range(DAY.size()):
		if _day_gap(DAY[i][1])<_day_gap(DAY[best][1]): best=i
	return best

func _day_gap(phase: float) -> float:
	return absf(wrapf(game.debug_day_phase()-phase,-.5,.5))

func _switch(id: String) -> void:
	var diving: bool=game.mode!=State.SURFACE_AIM
	var error: String=game.debug_switch(id)
	var returned: bool=diving and game.mode==State.SURFACE_AIM
	_report(error,"Magnet brought home. Ordinary line is back." if returned else "Done. Lasts until another voyage is loaded.")

func _next_day_time() -> void:
	var next: Array=DAY[(_day_index()+1)%DAY.size()]
	game.debug_set_day(next[1])
	_report("","It is %s now." % String(next[0]).to_lower())

func _cheat(id: String) -> void:
	var error: String=game.debug_cheat(id)
	var log: Array=game.ledger.cheat_log()
	_report(error,"" if log.is_empty() else String(log[-1].label)+". Saved, can be undone.")

## ON raises to the maximum, OFF returns exactly what was there before.
func _toggle_saved(id: String) -> void:
	var ledger=game.ledger
	var maxed: bool=ledger.debug_upgrades_maxed(game.rules) if id=="upgrades" else ledger.debug_talents_maxed()
	if not maxed:
		_report(game.debug_cheat(id),"Maximum set. Press again to get yours back.")
		return
	var log: Array=ledger.cheat_log()
	for index in range(log.size()):
		if log[index].id==id:
			_report(game.debug_undo(index),"Your own values are back.")
			return
	_report("You earned this maximum yourself; nothing to take back.","")

func _undo(index: int) -> void:
	var label:=String(game.ledger.cheat_log()[index].label)
	_report(game.debug_undo(index),"Taken back: %s." % label)

func _undo_all() -> void:
	_report(game.debug_undo_all(),"All cheats are off. What you earned stays.")

func _load_point() -> void:
	if not game.ledger.has_save_point():
		_report("There is no save point yet.","")
		return
	if not _confirmed(_buttons.LoadPoint,"Press again: progress since the save point is lost."): return
	_report(game.debug_restore_save_point(),"")
	if status.text.is_empty(): close_menu(false)

func _new_point() -> void:
	if game.ledger.has_save_point() and not _confirmed(_buttons.NewPoint,"Press again: the older save point is replaced."): return
	_report(game.debug_new_save_point(),"New save point made from this moment.")

func _travel(destination: String) -> void:
	game.sfx.cue("shop_click")
	var error: String=await game.debug_travel(destination)
	if not error.is_empty() and visible: _report(error,"")

func _confirmed(button: Button, question: String) -> bool:
	if _confirming==button: return true
	_disarm_confirmation()
	_confirming=button
	_confirm_left=HOLD_SECONDS
	button.add_theme_color_override("font_color",WARN_COLOR)
	button.text="Sure? Press again"
	set_process(true)
	game.sfx.cue("shop_click")
	_say(question,WARN_COLOR)
	return false

func _disarm_confirmation() -> void:
	_confirming=null
	set_process(false)
	for pair in [["LoadPoint","Load save point"],["NewPoint","New save point"]]:
		_buttons[pair[0]].text=pair[1]
		_buttons[pair[0]].remove_theme_color_override("font_color")

func _process(delta: float) -> void:
	_confirm_left-=delta/maxf(.01,Engine.time_scale)
	if _confirm_left<=0.0:
		_disarm_confirmation()
		_say("Nothing changed.")

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_alt_armed=false

func _exit_tree() -> void:
	_release_game()
