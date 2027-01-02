extends "res://scripts/dock_panel.gd"
## Ostap's order board. Quotes, checks and the saved exchange stay in the game.
const Orders = preload("res://scripts/repair_orders.gd")
const Catalog = preload("res://scripts/salvage_catalog.gd")
const SCRAP_ICONS: Array[Texture2D] = [
	preload("res://assets/ui/rusty_nails.png"), preload("res://assets/ui/torn_boot.png"),
	preload("res://assets/ui/crushed_can.png"), preload("res://assets/ui/bent_fork.png"),
	preload("res://assets/ui/tangled_wire.png"), preload("res://assets/ui/bottle_shard.png")
]
const CARGO_ICONS = preload("res://art/lost_cargo_icons.png")
const FIND_ICONS = preload("res://art/open-sea-finds-icons.png")
const ICON_CELL := 32.0
const ENOUGH_COLOR := Color("#a9d8a4")
var cards: Array[Control] = []
var speech: Label
var _icons: Array[Texture2D] = []

func _open_cue() -> String:
	return "inventory_open"

func _bind_rows() -> void:
	speech=panel.get_node("Speech")
	_icons.assign(SCRAP_ICONS)
	for kind in range(Catalog.SCRAP_COUNT,Catalog.COUNT):
		var icon:=AtlasTexture.new()
		icon.atlas=CARGO_ICONS
		icon.region=Rect2((kind-Catalog.SCRAP_COUNT)*ICON_CELL,0,ICON_CELL,ICON_CELL)
		_icons.append(icon)
	for index in range(Orders.Log.OPEN_SEA.size()):
		var icon:=AtlasTexture.new()
		icon.atlas=FIND_ICONS
		icon.region=Rect2(index*ICON_CELL,0,ICON_CELL,ICON_CELL)
		_icons.append(icon)
	for index in range(Orders.BOARD_SIZE):
		var card: Control=panel.get_node("Order%d" % index)
		cards.append(card)
		var button: Button=card.get_node("Action")
		button.pressed.connect(_hand_over.bind(index,button))
		row_buttons.append(button)

func set_open(value: bool, audible: bool=true) -> void:
	if value and not is_open and game!=null:
		if game.ledger.orders.intro!=Orders.Intro.OPEN:
			if available(): game.request_orders_introduction()
			return
		var lines=game.налаштування_замовлень
		speech.text=lines.pick(lines.готово if game.ledger.orders.any_ready(game.ledger.order_stock()) else lines.очікування)
	super.set_open(value,audible)

func refresh() -> void:
	if not _refresh_shell(): return
	var orders=game.ledger.orders
	# The dock button warms up as soon as something can be handed over.
	var ready:bool=orders.any_ready(game.ledger.order_stock())
	if open_button.has_meta("r110_sculpted_hud"):
		var caption:Label=open_button.get_node("SculptedCaption")
		caption.add_theme_color_override("font_color",GOLD_COLOR if ready else TEXT_COLOR)
	else:open_button.add_theme_color_override("font_color",GOLD_COLOR if ready else TEXT_COLOR)
	if not is_open: return
	for index in range(cards.size()):
		cards[index].visible=index<orders.board.size()
		if cards[index].visible: _refresh_card(cards[index],index,orders)
	_warn_or_note("No orders filled yet." if orders.completed==0 else "Orders filled: %d" % orders.completed)

func _refresh_card(card: Control, index: int, orders) -> void:
	var order: Array=orders.board[index]
	var stocks: Array[int]=game.ledger.order_stock()
	for slot in range(Orders.MAX_LINES):
		var cell: Control=card.get_node("Item%d" % slot)
		cell.visible=slot<order.size()
		if not cell.visible: continue
		var kind: int=order[slot].x
		var needed: int=order[slot].y
		var stock: int=stocks[kind]
		cell.get_node("IconFrame/Icon").texture=_icons[kind]
		cell.get_node("ItemName").text=Orders.Log.OPEN_SEA_NAMES[kind-Orders.FIRST_FIND] if Orders.is_find(kind) else str(game.tuning.item_names[kind])
		var count: Label=cell.get_node("Count")
		count.text="%d / %d" % [mini(stock,needed),needed]+_origin(kind)
		count.add_theme_color_override("font_color",ENOUGH_COLOR if stock>=needed else MUTED_COLOR)
	card.get_node("Note").text=game.налаштування_замовлень.note(order[0].x)
	card.get_node("Coins").text="+%d" % game.order_reward(index)
	card.get_node("Experience").text="+%d XP" % game.order_xp(index)
	row_buttons[index].disabled=not game.can_fill_order(index)

func _origin(kind: int) -> String:
	if Orders.is_find(kind): return "  "+Orders.Log.PLACE_NAMES[Orders.Log.OPEN_SEA_PLACES[kind-Orders.FIRST_FIND]]
	return "  Wreckwater" if Catalog.is_cargo(kind) else ""

func _hand_over(index: int, origin: Button=null) -> void:
	if not game.can_fill_order(index) or not ButtonFeedback.begin_activation(origin): return
	var filled: bool=game.fill_order(index,origin==null)
	if not await ButtonFeedback.finish_activation(origin): return
	if not filled:
		refresh()
		return
	_stamp_visual(row_buttons[index])
	speech.text=game.налаштування_замовлень.pick(game.налаштування_замовлень.подяка)
	refresh()
	_pulse_label(balance_label)
	if row_buttons[index].disabled: close_button.grab_focus()
