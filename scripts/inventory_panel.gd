extends "res://scripts/dock_panel.gd"
## Scene nodes are editable; transactions remain in the game ledger.
var quantity_labels: Array[Label] = []
var name_labels: Array[Label] = []
var icon_views: Array[TextureRect] = []
var total_label: Label
var sell_all_button: Button

func _other_panel():
	return game.get("shop_ui") if game != null else null

func _open_cue() -> String:
	return "inventory_open"

func _bind_rows() -> void:
	for kind in range(game.tuning.item_names.size()):
		var row := panel.get_node("Row%d" % kind)
		icon_views.append(row.get_node("IconFrame/Icon"))
		name_labels.append(row.get_node("ItemName"))
		quantity_labels.append(row.get_node("Quantity"))
		var sale: Button = row.get_node("Action")
		sale.pressed.connect(_sell.bind(kind))
		row_buttons.append(sale)
	total_label = feedback_label
	sell_all_button = panel.get_node("SellAll")
	extra_focus_buttons.append(sell_all_button)
	sell_all_button.pressed.connect(_sell_all)

func refresh() -> void:
	if not _refresh_shell():
		return
	var total: int = 0
	var prices = game.sale_prices()
	for kind in range(row_buttons.size()):
		var quantity: int = game.ledger.inventory[kind]
		var price: int = prices[kind]
		total += quantity
		var has_stock := quantity > 0
		quantity_labels[kind].text = str(quantity)
		quantity_labels[kind].add_theme_color_override("font_color", TEXT_COLOR if has_stock else DIM_COLOR)
		name_labels[kind].text = str(game.tuning.item_names[kind])
		name_labels[kind].add_theme_color_override("font_color", TEXT_COLOR if has_stock else MUTED_COLOR)
		icon_views[kind].modulate.a = 1.0 if has_stock else 0.58
		row_buttons[kind].text = "Sell +%d" % price
		row_buttons[kind].disabled = not has_stock
	var proceeds: int = game.ledger.all_sale_value(prices)
	sell_all_button.disabled = proceeds <= 0
	sell_all_button.text = "Sell all" if proceeds <= 0 else "Sell all +%d" % proceeds
	var note := "" if total == 0 else "%d %s at dock." % [total, "item" if total == 1 else "items"]
	_warn_or_note(note)
	if _storage_warning():
		feedback_label.text = "Progress not saved."

func _sell(kind: int) -> void:
	if not is_open or game.mode != game.SURFACE_AIM:
		return
	if game.sell_item(kind):
		_stamp_visual(row_buttons[kind])
		refresh()
		_pulse_label(balance_label)
		if row_buttons[kind].disabled:
			close_button.grab_focus()

func _sell_all() -> void:
	if not is_open or game.mode != game.SURFACE_AIM or sell_all_button.disabled:
		return
	if game.sell_all_items():
		_stamp_visual(sell_all_button)
		refresh()
		_pulse_label(balance_label)
		close_button.grab_focus()
