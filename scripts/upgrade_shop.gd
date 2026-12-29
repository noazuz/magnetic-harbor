extends "res://scripts/dock_panel.gd"
## Scene nodes and row graphics are editable in the Godot editor.
const UPGRADE_IDS := ["line", "time", "speed", "capacity", "value", "spawn", "reel", "ballast", "pressure", "flux"]
const UPGRADE_TITLES := ["Reinforced line", "Longer dives", "Faster steering", "Magnet capacity", "Salvage value", "More scrap", "Reel speed", "Deepwater ballast", "Pressure seal", "Flux coil"]
const UPGRADE_UNITS := ["m", "s", "m/s", "items", "", "", "m/s", "%", "%", "px"]
const DISPLAY_MAGNITUDES := [1000000000000000, 1000000000000, 1000000000, 1000000, 1000]
const DISPLAY_SUFFIXES := ["Q", "T", "B", "M", "k"]
var row_values: Array[Label] = []
var row_levels: Array[Label] = []
var receipt := ""
enum Category { MAGNET, DIVING, TRADE, BOATS }
# Stable row IDs and prices are unchanged; only their visible category changes.
# Entries are indexes into UPGRADE_IDS, in the order the rows are authored.
const CATEGORY_ROWS := {
	Category.MAGNET: [0, 6, 3, 9],
	Category.DIVING: [1, 2, 7, 8],
	Category.TRADE: [4, 5],
	Category.BOATS: [],
}
const CATEGORY_TITLES := {
	Category.MAGNET: "Magnet",
	Category.DIVING: "Diving",
	Category.TRADE: "Trade",
	Category.BOATS: "Boats",
}
# These rows stay hidden inside their tab until the first Wreckwater visit.
const DEEP_ROWS := [7, 8, 9]
const DEEP_PREFIXES := {"ballast": "S thrust: ", "pressure": "Time drain: ", "flux": "Deep pickup: "}
const TAB_ACTIVE := preload("res://scenes/ui/shop_tabs_r107/tab_active.tres")
const TAB_STYLES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed"]
var category: Category = Category.MAGNET
@export_group("Перехід категорій")
@export_range(0.10,0.40,0.01,"suffix:с") var час_переходу := 0.20
@export_range(0.0,10.0,0.5,"suffix:пкс") var зсув_категорії := 4.0
@export_group("")
## Indexed by Category.
var tabs: Array[Button] = []
var tab_styles: Array[Dictionary] = []
var category_title: Label
var category_count: Label
var boat_card: Panel
var boat_buy_button: Button
var boat_status: Label
var view_controls: Array[Control] = []
var view_rest: Dictionary = {}
var transition_busy := false
var transition_version := 0
var transition_motion: Tween
var category_rows: Array[Panel] = []

func _other_panel():
	return game.get("inventory_ui") if game != null else null
func _open_cue() -> String:
	return "shop_open"

func _bind_rows() -> void:
	for index in range(UPGRADE_IDS.size()):
		var row := panel.get_node("Row%d" % index) as Panel
		category_rows.append(row)
		row_values.append(row.get_node("Value"))
		row_levels.append(row.get_node("Level"))
		var button: Button = row.get_node("Action")
		button.pressed.connect(_buy.bind(index,button))
		row_buttons.append(button)
	for tab_name in ["MagnetTab","DivingTab","TradeTab","BoatsTab"]:
		var tab := panel.get_node(tab_name) as Button
		tab.pressed.connect(_request_category.bind(tabs.size(),tab))
		var authored := {}
		for style in TAB_STYLES:
			authored[style]=tab.get_theme_stylebox(style)
		tab_styles.append(authored)
		tabs.append(tab)
		extra_focus_buttons.append(tab)
	category_title=panel.get_node("CategoryTitle") as Label
	category_count=panel.get_node("CategoryCount") as Label
	boat_card=panel.get_node("BoatOffer") as Panel
	boat_buy_button=boat_card.get_node("BuyBoat") as Button
	boat_status=boat_card.get_node("Status") as Label
	boat_buy_button.pressed.connect(_buy_boat.bind(boat_buy_button))
	extra_focus_buttons.append(boat_buy_button)
	view_controls.assign(category_rows)
	view_controls.append_array([category_title,category_count,boat_card])
	for control in view_controls:
		view_rest[control]=control.position
	_select_category(Category.MAGNET)

func _category_available(index: int) -> bool:
	return index in CATEGORY_ROWS and (index!=Category.BOATS or game.boat_category_available())

func _row_unlocked(row: int) -> bool:
	return row not in DEEP_ROWS or game.ledger.deepwater_unlocked()

func _select_category(index: int) -> void:
	if not _category_available(index):
		return
	category=index as Category
	for i in range(tabs.size()):
		_paint_tab(i)
	_sync_view()

## The open tab keeps one plate in every pointer state.
func _paint_tab(index: int) -> void:
	var active := index==category
	for style in TAB_STYLES:
		tabs[index].add_theme_stylebox_override(style,TAB_ACTIVE if active else tab_styles[index][style])
	tabs[index].add_theme_color_override("icon_normal_color",Color.WHITE if active else Color(0.78,0.80,0.82))

## Shows the unlocked contents of the open tab and links keyboard focus.
func _sync_view() -> void:
	var actions: Array[Button] = []
	for row in range(category_rows.size()):
		category_rows[row].visible=row in CATEGORY_ROWS[category] and _row_unlocked(row)
	for row in CATEGORY_ROWS[category]:
		if _row_unlocked(row): actions.append(row_buttons[row])
	boat_card.visible=category==Category.BOATS
	category_title.text=CATEGORY_TITLES[category]
	category_count.text="" if actions.is_empty() else "%d upgrades" % actions.size()
	if category==Category.BOATS: actions.append(boat_buy_button)
	var shown: Array[Button] = []
	for i in range(tabs.size()):
		tabs[i].visible=_category_available(i)
		if tabs[i].visible: shown.append(tabs[i])
	for tab in shown:
		tab.focus_neighbor_right=tab.get_path_to(actions[0])
	_link_vertical(shown)
	_link_vertical(actions)
	for button in actions:
		button.focus_neighbor_left=button.get_path_to(tabs[category])

func _link_vertical(buttons: Array[Button]) -> void:
	for i in range(buttons.size()):
		buttons[i].focus_neighbor_top=buttons[i].get_path_to(buttons[wrapi(i-1,0,buttons.size())])
		buttons[i].focus_neighbor_bottom=buttons[i].get_path_to(buttons[wrapi(i+1,0,buttons.size())])

func _focus_current_view() -> void:
	tabs[category].grab_focus()

func _cancel_view_transition() -> void:
	transition_version+=1
	transition_busy=false
	if transition_motion!=null and transition_motion.is_valid():transition_motion.kill()
	for control in view_controls:
		control.position=view_rest[control]
		control.modulate.a=1.0

func _request_category(index: int, origin: Button) -> void:
	if not is_open or index==category or not _category_available(index):
		return
	if not ButtonFeedback.begin_activation(origin): return
	# A new tab may interrupt the previous page's fade.
	_cancel_view_transition()
	transition_busy=true
	var version:=transition_version
	_cue("shop_click")
	if not await ButtonFeedback.finish_activation(origin):
		if version==transition_version: transition_busy=false
		return
	if not is_open or version!=transition_version:return
	receipt=""
	if visual_ink!=null:visual_ink.reset()
	_select_category(index)
	refresh()
	transition_motion=create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for control in view_controls:
		if control.visible:
			control.modulate.a=0.20
			control.position=Vector2(view_rest[control])+Vector2.DOWN*зсув_категорії
			transition_motion.tween_property(control,"modulate:a",1.0,час_переходу)
			transition_motion.tween_property(control,"position",view_rest[control],час_переходу)
	transition_motion.finished.connect(func():
		if version==transition_version: transition_busy=false
	)

func go_back_or_close() -> void:
	if is_open: set_open(false)

func set_open(value: bool, audible: bool = true) -> void:
	var opening_shop:=value and not is_open
	if opening_shop:
		receipt=""
		_cancel_view_transition()
		_select_category(Category.MAGNET)
	if not value:
		_cancel_view_transition()
	super.set_open(value, audible)
	if opening_shop and is_open:_focus_current_view()

## The mechanical control owns the press; keep purchase stamp/coin animation,
## but avoid layering the old simple press rectangle over the new movement.
func _press_visual(_button: Button) -> void:
	pass

func can_buy_selected(id: String) -> bool:
	if not is_open or transition_busy or id not in UPGRADE_IDS: return false
	var row := UPGRADE_IDS.find(id)
	return category_rows[row].is_visible_in_tree() and _row_unlocked(row)

func refresh() -> void:
	if not _refresh_shell():
		return
	var deepwater:bool=game.ledger.deepwater_unlocked()
	if _category_available(category):
		_sync_view()
	else:
		_cancel_view_transition()
		_select_category(Category.MAGNET)
	for index in range(UPGRADE_IDS.size()):
		var id: String = UPGRADE_IDS[index]
		var level: int = game.ledger.upgrade_level(id)
		var cap: int = game.rules.cap(id,deepwater)
		var maxed := level >= cap
		var current := _format_value(float(game.rules.effective(id, level,deepwater)), index)
		row_levels[index].text = "Lv. %s / %s" % [compact_int(level), compact_int(cap)]
		if maxed:
			row_values[index].text = current + (" items" if id == "capacity" else "")
			row_values[index].text=DEEP_PREFIXES.get(id,"")+row_values[index].text
			row_buttons[index].text = "MAX"
			row_buttons[index].disabled = true
			row_buttons[index].icon = null
			continue
		var next := _format_value(float(game.rules.effective(id, level + 1,deepwater)), index)
		var price: int = game.rules.price(id, level,deepwater)
		var affordable: bool = game.ledger.can_buy(id, game.rules)
		row_values[index].text = "%s → %s" % [current, next]
		row_values[index].text=DEEP_PREFIXES.get(id,"")+row_values[index].text
		if id == "capacity":
			row_values[index].text += " items"
		row_buttons[index].text = "Limit" if price <= 0 else "%s %s" % ["Buy" if affordable else "Need", compact_int(price)]
		row_buttons[index].disabled = not affordable
		row_buttons[index].icon = coin_icon if price > 0 else null
	_refresh_boat()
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
	var id:String=UPGRADE_IDS[index]
	if id=="ballast":return "+%d%%" % roundi(value*100.0)
	if id=="pressure":return "-%d%%" % roundi(value*100.0)
	if id=="flux":return "+%d px" % roundi(value)
	if UPGRADE_IDS[index] == "capacity":
		return "%d" % roundi(value)
	if UPGRADE_IDS[index] in ["value","spawn"]:
		return "×" + compact_int(roundi(value)) if value >= 1000.0 else "×%.2f" % value
	if UPGRADE_IDS[index] == "reel":
		value = game.rules.meters(value * game.rig.physics.lift_speed)
	elif UPGRADE_IDS[index] in ["line","speed"]:
		value = game.rules.meters(value)
	if is_equal_approx(value, roundf(value)):
		return "%d %s" % [roundi(value), UPGRADE_UNITS[index]]
	var amount := String.num(value,5)
	if amount.contains("."):
		while amount.ends_with("0"):
			amount = amount.left(-1)
		amount = amount.trim_suffix(".")
	return "%s %s" % [amount, UPGRADE_UNITS[index]]

func _buy(index: int, origin: Button=null) -> void:
	if not is_open or game.mode!=game.SURFACE_AIM or row_buttons[index].disabled or not game.can_buy_upgrade(UPGRADE_IDS[index]):
		return
	if not ButtonFeedback.begin_activation(origin): return
	if origin!=null: _cue("shop_click")
	var id: String=UPGRADE_IDS[index]
	var purchased: bool=game.buy_upgrade(id,origin==null,origin==null)
	if not await ButtonFeedback.finish_activation(origin): return
	if not purchased:
		refresh()
		return
	_stamp_visual(row_buttons[index], true, true)
	receipt = "%s · level %d unlocked!" % [UPGRADE_TITLES[index], game.ledger.upgrade_level(id)]
	refresh()
	for label in row_values:
		label.modulate = Color.WHITE
	_pulse_label(row_values[index])
	if row_buttons[index].disabled:
		_focus_current_view()


func _refresh_boat() -> void:
	var price: int=game.boat_price()
	var owned: bool=game.boat_owned()
	var affordable: bool=game.ledger.can_buy_boat(price)
	boat_buy_button.disabled=owned or not affordable
	boat_buy_button.text="Owned" if owned else ("%s %s" % ["Buy" if affordable else "Need",compact_int(price)])
	boat_buy_button.icon=null if owned else coin_icon
	if owned:
		boat_status.text="Your boat is ready. Follow the chart."
	elif affordable:
		boat_status.text="Ready to set sail"
	elif game.ledger.persistence_blocked:
		boat_status.text="Save unavailable"
	else:
		boat_status.text="%s more coins to set sail" % compact_int(maxi(0,price-game.ledger.coins))

func _buy_boat(origin: Button=null) -> void:
	if not is_open or transition_busy or category!=Category.BOATS or boat_buy_button.disabled or not game.can_purchase_boat():
		return
	if not ButtonFeedback.begin_activation(origin):return
	if origin!=null: _cue("shop_click")
	var purchased: bool=game.purchase_boat(origin==null,origin==null)
	if not await ButtonFeedback.finish_activation(origin):return
	if purchased:
		_stamp_visual(boat_buy_button,true,true)
		receipt="Boat ready! The first point on your chart is unlocked."
		refresh()
		_pulse_label(boat_status)
		_focus_current_view()
	else:
		refresh()
