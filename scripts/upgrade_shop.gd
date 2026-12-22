extends "res://scripts/dock_panel.gd"
## Scene nodes and row graphics are editable in the Godot editor.
const UPGRADE_IDS := ["line", "time", "speed", "spawn"]
const UPGRADE_TITLES := ["Reinforced line", "Longer dives", "Faster steering", "More scrap"]
const UPGRADE_UNITS := ["px", "s", "px/s", ""]
const NOTE_IDLE := "Sell landed scrap in Inventory to earn coins."
var row_values: Array[Label] = []
var row_levels: Array[Label] = []
var receipt := ""

func _other_panel():
	return game.get("inventory_ui") if game != null else null
func _open_cue() -> String:
	return "shop_open"

func _bind_rows() -> void:
	for index in range(UPGRADE_IDS.size()):
		var row := panel.get_node("Row%d" % index)
		row_values.append(row.get_node("Values"))
		row_levels.append(row.get_node("Level"))
		var button: Button = row.get_node("Action")
		button.pressed.connect(_buy.bind(index))
		row_buttons.append(button)

func set_open(value: bool, audible: bool = true) -> void:
	if value and not is_open:
		receipt = ""
	super.set_open(value, audible)

func refresh() -> void:
	if not _refresh_shell():
		return
	for index in range(UPGRADE_IDS.size()):
		var id: String = UPGRADE_IDS[index]
		var level: int = game.ledger.upgrade_level(id)
		var cap: int = game.rules.cap(id)
		var maxed := level >= cap
		var current := _format_value(float(game.rules.effective(id, level)), index)
		row_levels[index].text = "Lv. %d / %d" % [level, cap]
		if maxed:
			row_values[index].text = current + " / fully upgraded"
			row_buttons[index].text = "MAX"
			row_buttons[index].disabled = true
			row_buttons[index].icon = null
			continue
		var next := _format_value(float(game.rules.effective(id, level + 1)), index)
		var price: int = game.rules.price(id, level)
		var affordable: bool = game.ledger.can_buy(id, game.rules)
		row_values[index].text = "%s  →  %s" % [current, next]
		row_buttons[index].text = "%s %d" % ["Buy" if affordable else "Need", price]
		row_buttons[index].disabled = not affordable
		row_buttons[index].icon = coin_icon
	_warn_or_note(receipt if not receipt.is_empty() else NOTE_IDLE)

func _format_value(value: float, index: int) -> String:
	if UPGRADE_IDS[index] == "spawn":
		return "×%.2f" % value
	if is_equal_approx(value, roundf(value)):
		return "%d %s" % [roundi(value), UPGRADE_UNITS[index]]
	return "%.1f %s" % [value, UPGRADE_UNITS[index]]

func _buy(index: int) -> void:
	if not is_open or credits_open or game.mode != game.SURFACE_AIM:
		return
	var id: String = UPGRADE_IDS[index]
	if not game.buy_upgrade(id):
		refresh()
		return
	receipt = "%s · level %d unlocked!" % [UPGRADE_TITLES[index], game.ledger.upgrade_level(id)]
	refresh()
	for label in row_values:
		label.modulate = Color.WHITE
	_pulse_label(row_values[index])
	if row_buttons[index].disabled:
		close_button.grab_focus()

