extends "res://scripts/dock_panel.gd"
## Separate sale categories on the one real ledger, no second shop.
const SCRAP_RANGE := Vector2i(0,6)
const CARGO_RANGE := Vector2i(6,16)
var quantity_labels: Array[Label] = []
var name_labels: Array[Label] = []
var icon_views: Array[TextureRect] = []
var rows: Array[Control] = []
var category_buttons: Array[Button] = []
var category_scroll: ScrollContainer
var category_rule: ColorRect
var selected_category := 0
var total_label: Label
var sell_all_button: Button

func _other_panel():
	return game.get("shop_ui") if game != null else null

func _open_cue() -> String:
	return "inventory_open"

func active_ids() -> Array[int]:
	var bounds:=SCRAP_RANGE if selected_category==0 else CARGO_RANGE
	var ids:Array[int]=[]
	for kind in range(bounds.x,min(bounds.y,rows.size())): ids.append(kind)
	return ids

func _bind_rows() -> void:
	category_scroll=panel.get_node("СписокВантажу")
	category_rule=panel.get_node("АктивнаКатегорія")
	_style_scrollbar()
	category_buttons.assign([panel.get_node("КатегоріяБухти"),panel.get_node("КатегоріяОкеану")])
	for i in range(category_buttons.size()):
		var button:=category_buttons[i]
		extra_focus_buttons.append(button)
		button.pressed.connect(_request_category.bind(i,button))
	for kind in range(CARGO_RANGE.y):
		var row:Control=panel.get_node("Рядок%d" % kind) if kind<SCRAP_RANGE.y else category_scroll.get_node("Рядки/Рядок%d" % kind)
		rows.append(row)
		icon_views.append(row.get_node("РамкаІконки/Іконка"))
		name_labels.append(row.get_node("НазваПредмета"))
		quantity_labels.append(row.get_node("Кількість"))
		var sale: Button = row.get_node("Дія")
		sale.pressed.connect(_sell.bind(kind,sale))
		row_buttons.append(sale)
	total_label = feedback_label
	sell_all_button = panel.get_node("ПродатиВсе")
	extra_focus_buttons.append(sell_all_button)
	sell_all_button.pressed.connect(_sell_all.bind(sell_all_button))
	_show_category()

func set_open(value:bool,audible:bool=true) -> void:
	if value and not is_open and game!=null:
		selected_category=1 if game.is_ocean_region() else 0
		_show_category()
	super.set_open(value,audible)

## The native scrollbar uses the same dark navy and warm copper edge, without
## introducing a second sound or a generic white focus outline.
func _style_scrollbar() -> void:
	var bar:=category_scroll.get_v_scroll_bar()
	bar.tooltip_text=""
	var track:=StyleBoxFlat.new()
	track.bg_color=Color("#101a2b")
	track.border_color=Color("#8f674f")
	track.set_border_width_all(1)
	track.content_margin_left=4.0
	track.content_margin_right=4.0
	var thumb:=StyleBoxFlat.new()
	thumb.bg_color=Color("#916445")
	thumb.border_color=Color("#e2aa78")
	thumb.set_border_width_all(1)
	thumb.content_margin_left=4.0
	thumb.content_margin_right=4.0
	thumb.content_margin_top=3.0
	thumb.content_margin_bottom=3.0
	var hover:=thumb.duplicate() as StyleBoxFlat
	hover.bg_color=Color("#b67d50")
	var dragging:=thumb.duplicate() as StyleBoxFlat
	dragging.bg_color=Color("#684831")
	bar.add_theme_stylebox_override("scroll",track)
	bar.add_theme_stylebox_override("scroll_focus",track)
	bar.add_theme_stylebox_override("grabber",thumb)
	bar.add_theme_stylebox_override("grabber_highlight",hover)
	bar.add_theme_stylebox_override("grabber_pressed",dragging)

func _show_category() -> void:
	if category_scroll==null or category_buttons.is_empty():return
	category_scroll.visible=selected_category==1
	category_scroll.scroll_vertical=0
	for i in range(rows.size()):
		rows[i].visible=(i<SCRAP_RANGE.y and selected_category==0) or (i>=CARGO_RANGE.x and selected_category==1)
	for i in range(category_buttons.size()):
		var button:=category_buttons[i]
		button.add_theme_color_override("font_color",GOLD_COLOR if selected_category==i else TEXT_COLOR)
	category_rule.position.x=category_buttons[selected_category].position.x+4.0
	category_rule.size.x=category_buttons[selected_category].size.x-8.0

func _request_category(category:int,origin:Button=null) -> void:
	if not is_open or category==selected_category or category<0 or category>=category_buttons.size():return
	if not ButtonFeedback.begin_activation(origin):return
	if origin!=null:_cue("shop_click")
	if not await ButtonFeedback.finish_activation(origin):return
	selected_category=category
	_show_category()
	refresh()

func refresh() -> void:
	if not _refresh_shell():
		return
	var total: int = 0
	var prices = game.sale_prices()
	for kind in range(mini(row_buttons.size(),game.ledger.inventory.size())):
		var quantity: int = game.ledger.inventory[kind]
		var price: int = prices[kind]
		if (kind<SCRAP_RANGE.y)==(selected_category==0):total+=quantity
		var has_stock := quantity > 0
		quantity_labels[kind].text = str(quantity)
		quantity_labels[kind].add_theme_color_override("font_color", TEXT_COLOR if has_stock else DIM_COLOR)
		name_labels[kind].text = str(game.tuning.item_names[kind])
		name_labels[kind].add_theme_color_override("font_color", TEXT_COLOR if has_stock else MUTED_COLOR)
		icon_views[kind].modulate.a = 1.0 if has_stock else 0.58
		row_buttons[kind].text = "Sell +%d" % price
		row_buttons[kind].disabled = not has_stock
	var proceeds: int = game.ledger.category_sale_value(prices,active_ids())
	sell_all_button.disabled = proceeds <= 0
	sell_all_button.text = "Sell all" if proceeds <= 0 else "Sell all +%d" % proceeds
	var note := "%d %s at dock." % [total,"item" if total==1 else "items"]
	_warn_or_note(note)
	if _storage_warning():feedback_label.text = "Progress not saved."

func _sell(kind: int, origin: Button=null) -> void:
	if not is_open or game.mode!=game.SURFACE_AIM or not active_ids().has(kind) or row_buttons[kind].disabled or not game.can_sell_item(kind):
		return
	if not ButtonFeedback.begin_activation(origin): return
	if origin!=null: _cue("shop_click")
	var sold: bool=game.sell_item(kind,origin==null,origin==null)
	if not await ButtonFeedback.finish_activation(origin): return
	if sold:
		_stamp_visual(row_buttons[kind])
		refresh()
		_pulse_label(balance_label)
		if row_buttons[kind].disabled:
			close_button.grab_focus()

func _sell_all(origin: Button=null) -> void:
	var ids:=active_ids()
	if not is_open or game.mode!=game.SURFACE_AIM or sell_all_button.disabled or not game.can_sell_category(ids):
		return
	if not ButtonFeedback.begin_activation(origin): return
	if origin!=null: _cue("shop_click")
	var sold: bool=game.sell_category_items(ids,origin==null,origin==null)
	if not await ButtonFeedback.finish_activation(origin): return
	if sold:
		_stamp_visual(sell_all_button)
		refresh()
		_pulse_label(balance_label)
		close_button.grab_focus()
