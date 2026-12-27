extends "res://scripts/dock_panel.gd"
## Separate sale categories on the one real ledger, no second shop.
const SCRAP_RANGE := Vector2i(0,6)
const CARGO_RANGE := Vector2i(6,16)
var quantity_labels: Array[Label] = []
var name_labels: Array[Label] = []
var icon_views: Array[TextureRect] = []
var rows: Array[Control] = []
var category_buttons: Array[Button] = []
var starter_row_positions: Array[Vector2] = []
var category_scroll: ScrollContainer
var category_rule: ColorRect
var selected_category := 0
const HEADER_TO_ROW_GAP := 4.0
const HIDDEN_TAB_ROW_SHIFT := 24.0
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
	category_scroll=panel.get_node("CargoList")
	category_rule=panel.get_node("ActiveCategory")
	_style_scrollbar()
	category_buttons.assign([panel.get_node("HarborCategory"),panel.get_node("OceanCategory")])
	for i in range(category_buttons.size()):
		var button:=category_buttons[i]
		extra_focus_buttons.append(button)
		button.pressed.connect(_request_category.bind(i,button))
	for kind in range(CARGO_RANGE.y):
		var row:Control=panel.get_node("Row%d" % kind) if kind<SCRAP_RANGE.y else category_scroll.get_node("Rows/Row%d" % kind)
		rows.append(row)
		if kind<SCRAP_RANGE.y:starter_row_positions.append(row.position)
		icon_views.append(row.get_node("IconFrame/Icon"))
		name_labels.append(row.get_node("ItemName"))
		quantity_labels.append(row.get_node("Quantity"))
		var sale: Button = row.get_node("Action")
		sale.pressed.connect(_sell.bind(kind,sale))
		row_buttons.append(sale)
	total_label = feedback_label
	sell_all_button = panel.get_node("SellAll")
	extra_focus_buttons.append(sell_all_button)
	sell_all_button.pressed.connect(_sell_all.bind(sell_all_button))
	# Cargo width includes the native scrollbar. Re-align the headings when
	# the VBox settles, instead of leaving the starter columns above cargo.
	rows[6].resized.connect(_layout_column_headers,CONNECT_DEFERRED)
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

## With only Brasswater unlocked there is no useful subcategory selector.
## Use the same voyage progression gate as the chart, not current location.
func _show_region_tabs() -> bool:
	return game!=null and game.boat_owned()

func _show_category(reset_scroll:bool=true) -> void:
	if category_scroll==null or category_buttons.is_empty():return
	var show_tabs:=_show_region_tabs()
	var previous:=selected_category
	if not show_tabs:selected_category=0
	category_scroll.visible=show_tabs and selected_category==1
	if reset_scroll or selected_category!=previous:category_scroll.scroll_vertical=0
	for i in range(rows.size()):
		rows[i].visible=(i<SCRAP_RANGE.y and selected_category==0) or (i>=CARGO_RANGE.x and selected_category==1)
		if i<SCRAP_RANGE.y:
			var position:=starter_row_positions[i]+(Vector2.ZERO if show_tabs else Vector2(0,-HIDDEN_TAB_ROW_SHIFT))
			if rows[i].position!=position:rows[i].position=position
	for i in range(category_buttons.size()):
		var button:=category_buttons[i]
		button.visible=show_tabs
		button.disabled=not show_tabs
		button.focus_mode=Control.FOCUS_ALL if show_tabs else Control.FOCUS_NONE
		button.add_theme_color_override("font_color",GOLD_COLOR if selected_category==i else TEXT_COLOR)
	category_rule.visible=show_tabs
	category_rule.position.x=category_buttons[selected_category].position.x+4.0
	category_rule.size.x=category_buttons[selected_category].size.x-8.0

	_layout_column_headers()

func _layout_column_headers() -> void:
	if rows.size()<CARGO_RANGE.y:return
	var row:Control=rows[0] if selected_category==0 else rows[CARGO_RANGE.x]
	var x:float=row.position.x if selected_category==0 else category_scroll.position.x+row.position.x
	var y:float=row.position.y if selected_category==0 else category_scroll.position.y
	for pair in [["ItemHeader","ItemName"],["MiddleHeader","Quantity"],["ActionHeader","Action"]]:
		var header:Label=panel.get_node(pair[0])
		var column:Control=row.get_node(pair[1])
		# Labels use the same real column rectangles as their rows, including
		# hidden-category offset and the cargo scrollbar's reduced width.
		header.position=Vector2(x+column.position.x,y-14.0-HEADER_TO_ROW_GAP)
		header.size=Vector2(column.size.x,14.0)

func _request_category(category:int,origin:Button=null) -> void:
	if not is_open or category==selected_category or category<0 or category>=category_buttons.size() or not _show_region_tabs():return
	if not ButtonFeedback.begin_activation(origin):return
	if origin!=null:_cue("shop_click")
	if not await ButtonFeedback.finish_activation(origin):return
	if not is_open or not _show_region_tabs():return
	selected_category=category
	_show_category()
	refresh()

func refresh() -> void:
	# A newly loaded slot can change progression with the panel still closed.
	_show_category(false)
	# set_open() refreshes the rows; nobody sees them while closed.
	if not _refresh_shell() or not is_open:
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
	var sold: bool=game.sell_item(kind,origin==null)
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
	var sold: bool=game.sell_category_items(ids,origin==null)
	if not await ButtonFeedback.finish_activation(origin): return
	if sold:
		_stamp_visual(sell_all_button)
		refresh()
		_pulse_label(balance_label)
		close_button.grab_focus()
