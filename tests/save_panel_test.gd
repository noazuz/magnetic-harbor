extends SceneTree
## Mock slot actions only; no player save or live filesystem mutation.
const PanelScene := preload("res://scenes/ui/save_slots.tscn")

class OtherPanel extends RefCounted:
	var is_open := false
	var closes := 0
	func set_open(value: bool, audible: bool = true) -> void:
		if not value and is_open and not audible:
			closes += 1
		is_open = value
	func refresh() -> void:
		pass

class MockTitle extends RefCounted:
	var visible := false
	var resuming := false

class MockLedger extends RefCounted:
	var coins := 7

class MockSound extends Node:
	var cues: Array[String] = []
	func cue(id: String) -> void:
		cues.append(id)

class MockGame extends Node:
	const SURFACE_AIM := 0
	var mode := SURFACE_AIM
	var save_ui := PanelScene.instantiate()
	var inventory_ui := OtherPanel.new()
	var shop_ui := OtherPanel.new()
	var ledger := MockLedger.new()
	var title_menu := MockTitle.new()
	var slot_error := ""
	var sfx := MockSound.new()
	var calls: Array = []
	var rows := [
		{"index":0,"state":"empty","active":false,"revision":"empty"},
		{"index":1,"state":"saved","active":false,"revision":"v1","coins":3,"stock":4},
		{"index":2,"state":"damaged","active":false,"revision":"broken"}
	]
	func slot_rows() -> Array:
		return rows.duplicate(true)
	func request_slot(action: String, index: int, confirmed: bool, revision: String = "") -> bool:
		calls.append([action, index, confirmed, revision])
		if rows[index].revision != revision:
			slot_error = "Slot changed. Confirm again."
			return false
		slot_error = ""
		match action:
			"save", "new":
				if rows[index].state == "damaged":
					return false
				rows[index] = {"index":index,"state":"active","active":true,"revision":"saved","coins":7,"stock":2}
			"delete":
				if not confirmed:
					return false
				rows[index] = {"index":index,"state":"empty","active":false,"revision":"empty"}
		sfx.cue(action + "_done")
		return true

var checks := 0
var issues: Array[String] = []

func _initialize() -> void:
	call_deferred("_test")

func _assert(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		issues.append(label)
		push_error(label)

func _test() -> void:
	var game := MockGame.new()
	root.add_child(game)
	game.add_child(game.sfx)
	game.add_child(game.save_ui)
	var view = game.save_ui
	view.bind(game)
	_assert(not view.open_button.visible and not view.is_open and game.sfx.cues.is_empty(), "Silent startup outside paused dock")
	view.set_open(true)
	_assert(not view.is_open and game.sfx.cues.is_empty(), "Save panel cannot open outside pause menu")
	game.title_menu.visible = true
	game.title_menu.resuming = true
	view.refresh()
	_assert(not view.open_button.visible and not view.is_open and game.sfx.cues.is_empty(), "Pause Load owns opener; save panel stays silent")
	_assert(view.slot_buttons.size() == 3 and view.row_buttons.size() == 12, "Three real rows, four actions each")
	game.inventory_ui.is_open = true
	game.shop_ui.is_open = true
	view.set_open(true)
	_assert(view.is_open and not game.inventory_ui.is_open and not game.shop_ui.is_open and game.inventory_ui.closes == 1 and game.shop_ui.closes == 1, "Opening saves closes both other panels silently")
	_assert(game.sfx.cues == ["save_open"], "One open cue")
	await create_timer(0.2).timeout
	_assert(view.slot_buttons[0].load.disabled and view.slot_buttons[0].delete.disabled and not view.slot_buttons[0].save.disabled and not view.slot_buttons[0].new.disabled, "Empty slot actions")
	_assert(view.slot_buttons[2].save.disabled and view.slot_buttons[2].load.disabled and view.slot_buttons[2].new.disabled and not view.slot_buttons[2].delete.disabled, "Damaged slot protected")
	view.slot_buttons[1].save.pressed.emit()
	_assert(view.confirm_open and view.confirm_layer.visible and view.pending_revision == "v1" and game.calls.is_empty(), "Overwrite asks before mutation")
	_assert(root.gui_get_focus_owner() == view.confirm_cancel, "Cancel is the default key focus")
	view.confirm_cancel.pressed.emit()
	_assert(not view.confirm_open and game.calls.is_empty() and game.sfx.cues.size() == 1, "Cancel is silent, no mutation")
	view.slot_buttons[1].save.pressed.emit()
	game.rows[1].revision = "v2"
	view.confirm_proceed.pressed.emit()
	_assert(game.calls.size() == 1 and game.calls.back()[3] == "v1" and game.rows[1].revision == "v2", "Stale confirmation rejected")
	view.slot_buttons[1].save.pressed.emit()
	view.confirm_proceed.pressed.emit()
	_assert(game.calls.back() == ["save", 1, true, "v2"] and game.rows[1].state == "active" and game.sfx.cues.count("save_done") == 1, "Confirmed overwrite once")
	_assert(view.slot_buttons[1].load.disabled and not view.slot_buttons[1].save.disabled, "Do not load already-active slot")
	view.slot_buttons[0].new.pressed.emit()
	_assert(view.confirm_open and game.calls.size() == 2, "New voyage asks before leaving current")
	view.close_confirmation()
	view.slot_buttons[0].save.pressed.emit()
	_assert(game.calls.back() == ["save", 0, false, "empty"] and game.rows[0].state == "active", "Save to empty slot proceeds directly")
	view.slot_buttons[2].delete.pressed.emit()
	_assert(view.confirm_open and game.rows[2].state == "damaged", "Damaged deletion asks")
	view.confirm_proceed.pressed.emit()
	_assert(game.calls.back() == ["delete", 2, true, "broken"] and game.rows[2].state == "empty", "Confirmed deletion targets only selected slot")
	view.close_button.pressed.emit()
	_assert(not view.is_open and not view.confirm_open and game.sfx.cues.back() == "panel_close", "Close cleanly cues once")
	view.set_open(true)
	view.slot_buttons[0].save.pressed.emit()
	var before: int = game.sfx.cues.size()
	game.mode = 1
	game.title_menu.visible = false
	game.title_menu.resuming = false
	view.refresh()
	_assert(not view.is_open and not view.confirm_open and not view.open_button.visible and game.sfx.cues.size() == before, "Dive mode closes panel and confirmation silently")
	for button in view.row_buttons:
		_assert(view.panel.get_global_rect().encloses(button.get_global_rect()), "Every saved scene button inside panel")
	print("SAVE_PANEL ", checks - issues.size(), "/", checks, " checks passed")
	quit(0 if issues.is_empty() else 1)
