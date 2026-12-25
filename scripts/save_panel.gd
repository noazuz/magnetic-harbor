extends "res://scripts/dock_panel.gd"
## Scene-owned local save slot UI. All validation and file changes live in game/ledger,
## not this panel. Only explicit affirmative confirmation can run destructive actions.
const SLOT_COUNT := 3
const ACTIONS := ["save", "load", "new", "delete"]
const ACTION_NODE_NAMES := {
	"save": "Зберегти",
	"load": "Завантажити",
	"new": "НоваГра",
	"delete": "Видалити",
}
const DAMAGE_STATES := ["damaged", "corrupt", "future", "invalid"]
const CLOSED_STATES := ["empty", "missing"]
var slot_buttons: Array[Dictionary] = []
var slot_names: Array[Label] = []
var slot_summaries: Array[Label] = []
var slot_states: Array[Label] = []
var slot_data: Array = []
var confirm_open := false
var confirm_layer: Panel
var confirm_title: Label
var confirm_body: Label
var confirm_cancel: Button
var confirm_proceed: Button
var pending_action := ""
var pending_index := -1
var pending_revision := ""
var pending_focus: Button
var receipt := ""

func available() -> bool:
	return game.title_menu.visible and game.title_menu.resuming

func _open_cue() -> String:
	return "save_open"

var _save_button_pending := false

func _reserve_save_button(button: Button) -> bool:
	if _save_button_pending:
		return false
	if button == null:
		return true
	var feedback := get_node_or_null("/root/ButtonFeedback")
	if feedback == null or not feedback.begin_activation(button):
		return false
	_save_button_pending = true
	return true

func _wait_save_button(button: Button) -> bool:
	if button == null:
		return true
	var feedback := get_node_or_null("/root/ButtonFeedback")
	if feedback == null:
		_save_button_pending = false
		return false
	var accepted: bool = await feedback.finish_activation(button)
	_save_button_pending = false
	return accepted

func _bind_rows() -> void:
	for index in range(SLOT_COUNT):
		var row := panel.get_node("Комірка%d" % index)
		slot_names.append(row.get_node("Заголовок"))
		slot_summaries.append(row.get_node("Огляд"))
		slot_states.append(row.get_node("Стан"))
		var buttons := {}
		for action in ACTIONS:
			var button: Button = row.get_node(ACTION_NODE_NAMES[action])
			button.pressed.connect(_request.bind(action, index, button))
			buttons[action] = button
			row_buttons.append(button)
		slot_buttons.append(buttons)
	confirm_layer = panel.get_node("Підтвердження")
	confirm_title = confirm_layer.get_node("Заголовок")
	confirm_body = confirm_layer.get_node("Повідомлення")
	confirm_cancel = confirm_layer.get_node("Скасувати")
	confirm_proceed = confirm_layer.get_node("Погодитися")
	confirm_cancel.button_down.connect(_press_visual.bind(confirm_cancel))
	confirm_proceed.button_down.connect(_press_visual.bind(confirm_proceed))
	confirm_cancel.pressed.connect(close_confirmation.bind(true, confirm_cancel))
	confirm_proceed.pressed.connect(_confirm.bind(confirm_proceed))

func set_open(value: bool, audible: bool = true) -> void:
	if not value:
		close_confirmation(false)
	elif not is_open:
		receipt = ""
	super.set_open(value, audible)

func refresh() -> void:
	var accessible := _refresh_shell()
	open_button.hide()
	if not accessible:
		close_confirmation(false)
		return
	slot_data = game.slot_rows()
	for index in range(SLOT_COUNT):
		_refresh_slot(index)
	var failure: String = str(game.get("slot_error"))
	var note := receipt
	if not failure.is_empty() and failure != "<null>":
		note = failure
		feedback_label.add_theme_color_override("font_color", SAVE_WARNING_COLOR)
	else:
		feedback_label.add_theme_color_override("font_color", MUTED_COLOR)
	feedback_label.text = note

func _row(index: int) -> Dictionary:
	for row in slot_data:
		if row is Dictionary and int(row.get("index", -1)) == index:
			return row
	return {"index": index, "state": "empty", "active": false}

func _state(row: Dictionary) -> String:
	return str(row.get("state", row.get("status", "empty"))).to_lower()

func _is_empty(row: Dictionary) -> bool:
	return _state(row) in CLOSED_STATES

func _is_damaged(row: Dictionary) -> bool:
	return _state(row) in DAMAGE_STATES

func _is_active(row: Dictionary) -> bool:
	return bool(row.get("active", false)) or _state(row) == "active"

func _refresh_slot(index: int) -> void:
	var row := _row(index)
	var active := _is_active(row)
	var empty := _is_empty(row)
	var damaged := _is_damaged(row)
	var title := str(row.get("label", "Slot %d" % (index + 1)))
	slot_names[index].text = title
	if damaged:
		slot_states[index].text = "DAMAGED"
		slot_states[index].add_theme_color_override("font_color", SAVE_WARNING_COLOR)
		slot_summaries[index].text = "Protected from overwrite"
	elif empty:
		slot_states[index].text = "ACTIVE" if active else "EMPTY"
		slot_states[index].add_theme_color_override("font_color", GOLD_COLOR if active else DIM_COLOR)
		slot_summaries[index].text = "Not saved yet" if active else "No voyage saved"
	else:
		slot_states[index].text = "ACTIVE" if active else "SAVED"
		slot_states[index].add_theme_color_override("font_color", GOLD_COLOR if active else TEXT_COLOR)
		var coins: int = int(row.get("coins", 0))
		var items: int = int(row.get("stock", 0))
		slot_summaries[index].text = "%d coins / %d %s" % [coins, items, "item" if items == 1 else "items"]
	var buttons := slot_buttons[index]
	buttons.save.disabled = damaged
	buttons.load.disabled = empty or damaged or active
	buttons.new.disabled = not empty
	buttons.delete.disabled = empty

## Read-only acceptance check before a visible save control can make a sound.
## request_slot still repeats every check after the mechanical recoil, and
## performs all actual persistence with the same displayed revision.
func _save_intent_valid(action: String, index: int, revision: String, confirmed: bool, opens_confirmation: bool) -> bool:
	if game == null or not is_open or not available() or not game.uses_slot_files or index < 0 or index >= SLOT_COUNT or action not in ACTIONS:
		return false
	var info: Dictionary = game.slots.slot_info(index)
	var status: String = str(info.get("status", "invalid"))
	if not revision.is_empty() and revision != str(info.get("revision", "")):
		game.slot_error = "This slot changed. Check it again."
		return false
	var allowed := false
	match action:
		"save":
			allowed = status in ["ready", "empty"] and (status == "empty" or confirmed or opens_confirmation)
		"load":
			allowed = status == "ready" and index != game.slots.active_slot and (confirmed or opens_confirmation)
		"new":
			allowed = status == "empty" and (confirmed or opens_confirmation)
		"delete":
			allowed = status != "empty" and (confirmed or opens_confirmation)
	if not allowed:
		game.slot_error = "This slot is no longer available for that action."
	return allowed

func _request(action: String, index: int, origin: Button = null) -> void:
	if not is_open or confirm_open or not available() or _save_button_pending:
		return
	if index < 0 or index >= SLOT_COUNT or action not in ACTIONS:
		return
	var button: Button = slot_buttons[index][action]
	if button.disabled:
		return
	var row := _row(index)
	# Capture the displayed revision before the visual wait; external save
	# changes still invalidate the actual transaction.
	var revision := str(row.get("revision", ""))
	# Creating a voyage and switching a voyage can discard unsaved session
	# progress, while deletion and replacing an existing file always require consent.
	var asks := action in ["new", "load", "delete"] or (action == "save" and not _is_empty(row))
	if not _save_intent_valid(action, index, revision, false, asks):
		refresh()
		return
	if not _reserve_save_button(origin):
		return
	# Validated visible intent gets its click on the release frame. The later
	# transaction records the specific semantic cue without replaying audio.
	if asks or origin != null:
		_cue("shop_click")
	if not await _wait_save_button(origin) or not is_open or confirm_open or not available():
		return
	if asks:
		_open_confirmation(action, index, button, false, revision)
	else:
		_execute(action, index, false, revision, origin == null)

func _open_confirmation(action: String, index: int, button: Button, audible: bool = true, revision: String = "") -> void:
	if audible: _cue("shop_click")
	pending_action = action
	pending_index = index
	pending_revision = revision if not revision.is_empty() else str(_row(index).get("revision", ""))
	pending_focus = button
	confirm_open = true
	_set_panel_focus(false)
	confirm_title.text = "%s Slot %d?" % [action.capitalize(), index + 1]
	match action:
		"save":
			confirm_body.text = "Replace the voyage saved in this slot with your current progress? This overwrites its previous checkpoint."
			confirm_proceed.text = "Overwrite"
		"load":
			confirm_body.text = "Leave this voyage and load the chosen save? Changes not saved to a slot may be lost."
			confirm_proceed.text = "Load"
		"new":
			confirm_body.text = "Start a new voyage using this empty slot? Your current voyage will no longer be active."
			confirm_proceed.text = "Start new"
		"delete":
			confirm_body.text = "Permanently delete this slot and its save data? This cannot be undone in the game."
			confirm_proceed.text = "Delete"
	confirm_layer.show()
	confirm_layer.modulate.a = 0.45
	var reveal := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.tween_property(confirm_layer,"modulate:a",1.0,0.16)
	confirm_cancel.grab_focus()

func close_confirmation(audible: bool=true, origin: Button = null) -> void:
	if not confirm_open or (_save_button_pending and audible):
		return
	if origin != null and not _reserve_save_button(origin):
		return
	if audible: _cue("shop_click")
	if origin != null and not await _wait_save_button(origin):
		return
	if not confirm_open:
		return
	confirm_open = false
	pending_action = ""
	pending_index = -1
	pending_revision = ""
	confirm_layer.hide()
	confirm_layer.modulate.a = 1.0
	_set_panel_focus(true)
	if is_open and is_instance_valid(pending_focus):
		if not pending_focus.disabled:
			pending_focus.grab_focus()
		else:
			close_button.grab_focus()
	pending_focus = null

func _confirm(origin: Button = null) -> void:
	if not confirm_open or not is_open or not available() or _save_button_pending:
		return
	var action := pending_action
	var index := pending_index
	var revision := pending_revision
	if not _save_intent_valid(action, index, revision, true, false):
		close_confirmation(false)
		refresh()
		return
	if not _reserve_save_button(origin):
		return
	if origin != null:
		_cue("shop_click")
	if not await _wait_save_button(origin):
		return
	# A forced panel closure or replacement during the wait cancels the action.
	if not confirm_open or not is_open or not available() or pending_index != index or pending_action != action or pending_revision != revision:
		return
	close_confirmation(false)
	_execute(action, index, true, revision, origin == null)

func _execute(action: String, index: int, confirmed: bool, revision: String, audible_ui: bool = true) -> void:
	if game.request_slot(action, index, confirmed, revision, audible_ui):
		_stamp_visual(slot_buttons[index][action], false)
		match action:
			"save": receipt = "Saved to Slot %d." % (index + 1)
			"load": receipt = "Loaded Slot %d." % (index + 1)
			"new": receipt = "New voyage in Slot %d." % (index + 1)
			"delete": receipt = "Deleted Slot %d." % (index + 1)
		refresh()
		if is_open:
			_pulse_label(feedback_label)
			close_button.grab_focus()
	else:
		receipt = ""
		refresh()

