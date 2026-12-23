extends "res://scripts/dock_panel.gd"
## Scene nodes and row graphics are editable in the Godot editor.
const UPGRADE_IDS := ["line", "time", "speed", "capacity", "value", "spawn"]
const UPGRADE_TITLES := ["Reinforced line", "Longer dives", "Faster steering", "Magnet capacity", "Salvage value", "More scrap"]
const UPGRADE_UNITS := ["m", "s", "m/s", "items", "", ""]
const DISPLAY_MAGNITUDES := [1000000000000000, 1000000000000, 1000000000, 1000000, 1000]
const DISPLAY_SUFFIXES := ["Q", "T", "B", "M", "k"]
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
		row_levels[index].text = "Lv. %s / %s" % [compact_int(level), compact_int(cap)]
		if maxed:
			row_values[index].text = current + (" items / fully upgraded" if id == "capacity" else " / fully upgraded")
			row_buttons[index].text = "MAX"
			row_buttons[index].disabled = true
			row_buttons[index].icon = null
			continue
		var next := _format_value(float(game.rules.effective(id, level + 1)), index)
		var price: int = game.rules.price(id, level)
		var affordable: bool = game.ledger.can_buy(id, game.rules)
		row_values[index].text = "%s  →  %s" % [current, next]
		if id == "capacity":
			row_values[index].text += " items"
		row_buttons[index].text = "Limit" if price <= 0 else "%s %s" % ["Buy" if affordable else "Need", compact_int(price)]
		row_buttons[index].disabled = not affordable
		row_buttons[index].icon = coin_icon if price > 0 else null
	_warn_or_note(receipt)

## Compact only exceptionally large edited values so native row widths stay put.
## All balance and price arithmetic above remains exact.
static func compact_int(number: int) -> String:
	if number < 1000:
		return str(number)
	for index in range(DISPLAY_MAGNITUDES.size()):
		if number >= DISPLAY_MAGNITUDES[index]:
			return String.num(float(number) / DISPLAY_MAGNITUDES[index], 2) + DISPLAY_SUFFIXES[index]
	return str(number)

func _format_value(value: float, index: int) -> String:
	if UPGRADE_IDS[index] == "capacity":
		return "%d" % roundi(value)
	if UPGRADE_IDS[index] in ["value","spawn"]:
		return "×" + compact_int(roundi(value)) if value >= 1000.0 else "×%.2f" % value
	if UPGRADE_IDS[index] in ["line","speed"]:
		value = game.rules.meters(value)
	if is_equal_approx(value, roundf(value)):
		return "%d %s" % [roundi(value), UPGRADE_UNITS[index]]
	var amount := String.num(value,5)
	if amount.contains("."):
		while amount.ends_with("0"):
			amount = amount.left(-1)
		amount = amount.trim_suffix(".")
	return "%s %s" % [amount, UPGRADE_UNITS[index]]

func _buy(index: int) -> void:
	if not is_open or game.mode != game.SURFACE_AIM:
		return
	var id: String = UPGRADE_IDS[index]
	if not game.buy_upgrade(id):
		refresh()
		return
	_stamp_visual(row_buttons[index], true, true)
	receipt = "%s · level %d unlocked!" % [UPGRADE_TITLES[index], game.ledger.upgrade_level(id)]
	refresh()
	for label in row_values:
		label.modulate = Color.WHITE
	_pulse_label(row_values[index])
	if row_buttons[index].disabled:
		close_button.grab_focus()
