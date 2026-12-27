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
enum Category { EQUIPMENT, ECONOMY, CHOOSER, BOATS, DEEPWATER }
# Stable row IDs and prices are unchanged; only their visible category changes.
const EQUIPMENT_ROWS := [0, 1, 2, 3, 6]
const ECONOMY_ROWS := [4, 5]
const DEEP_ROWS := [7, 8, 9]
var category: Category = Category.CHOOSER
@export_group("Перехід категорій")
@export_range(0.05,0.3,0.01,"suffix:с") var затримка_після_кліку := 0.10
@export_range(0.10,0.40,0.01,"suffix:с") var час_переходу := 0.20
@export_range(0.0,10.0,0.5,"suffix:пкс") var зсув_категорії := 4.0
@export_group("")
var chooser_buttons: Array[Button] = []
var back_button: Button
var boat_category_button: Button
var deep_category_button: Button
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
	chooser_buttons.append(panel.get_node("EquipmentCard") as Button)
	chooser_buttons.append(panel.get_node("EconomyCard") as Button)
	back_button=panel.get_node("BackToCategories") as Button
	for index in range(2):
		chooser_buttons[index].pressed.connect(_request_category.bind(index,chooser_buttons[index]))
		extra_focus_buttons.append(chooser_buttons[index])
	back_button.pressed.connect(_request_category.bind(Category.CHOOSER,back_button))
	extra_focus_buttons.append(back_button)
	boat_category_button=panel.get_node("BoatsCard") as Button
	deep_category_button=panel.get_node("DeepwaterCard") as Button
	boat_card=panel.get_node("BoatOffer") as Panel
	boat_buy_button=boat_card.get_node("BuyBoat") as Button
	boat_status=boat_card.get_node("Status") as Label
	boat_category_button.pressed.connect(_request_category.bind(Category.BOATS,boat_category_button))
	deep_category_button.pressed.connect(_request_category.bind(Category.DEEPWATER,deep_category_button))
	boat_buy_button.pressed.connect(_buy_boat.bind(boat_buy_button))
	extra_focus_buttons.append(boat_category_button)
	extra_focus_buttons.append(deep_category_button)
	extra_focus_buttons.append(boat_buy_button)
	for control in category_rows:
		view_controls.append(control)
	for control in chooser_buttons:
		view_controls.append(control)
	view_controls.append(back_button)
	view_controls.append(boat_category_button)
	view_controls.append(deep_category_button)
	view_controls.append(boat_card)
	for name in ["CategorySelection","ItemHeader","MiddleHeader","ActionHeader"]:
		view_controls.append(panel.get_node(name))
	for control in view_controls:
		view_rest[control]=control.position
	_select_category(Category.CHOOSER,false)

## All page elements are authored controls; the animation temporarily locks
## purchases but never changes a stable row ID, coin price or saved upgrade.
func _select_category(index: int, focus: bool=true) -> void:
	if index not in [Category.EQUIPMENT, Category.ECONOMY, Category.CHOOSER, Category.BOATS, Category.DEEPWATER] or chooser_buttons.is_empty():
		return
	if index==Category.BOATS and not game.boat_category_available(): return
	if index==Category.DEEPWATER and not game.ledger.deepwater_unlocked():return
	match index:
		Category.EQUIPMENT: category=Category.EQUIPMENT
		Category.ECONOMY: category=Category.ECONOMY
		Category.BOATS: category=Category.BOATS
		Category.DEEPWATER: category=Category.DEEPWATER
		_: category=Category.CHOOSER
	var choosing := category==Category.CHOOSER
	var active_rows: Array = [] if choosing or category==Category.BOATS else (EQUIPMENT_ROWS if category==Category.EQUIPMENT else (DEEP_ROWS if category==Category.DEEPWATER else ECONOMY_ROWS))
	for i in range(category_rows.size()):
		category_rows[i].visible = i in active_rows
	for i in range(2):
		chooser_buttons[i].visible=choosing
	boat_category_button.visible=choosing and game.boat_category_available()
	deep_category_button.visible=choosing and game.ledger.deepwater_unlocked()
	boat_card.visible=category==Category.BOATS
	if choosing: _layout_chooser()
	back_button.visible=not choosing
	panel.get_node("CategorySelection").visible=choosing
	for name in ["ItemHeader","MiddleHeader","ActionHeader"]:
		panel.get_node(name).visible=not choosing and category!=Category.BOATS
	if not choosing and category!=Category.BOATS:
		var first_row := row_buttons[int(active_rows[0])]
		back_button.focus_neighbor_bottom = back_button.get_path_to(first_row)
		for i in range(active_rows.size()):
			var button := row_buttons[int(active_rows[i])]
			button.focus_neighbor_top = button.get_path_to(back_button if i==0 else row_buttons[int(active_rows[i-1])])
			button.focus_neighbor_bottom = button.get_path_to(back_button if i==active_rows.size()-1 else row_buttons[int(active_rows[i+1])])
	elif category==Category.BOATS:
		back_button.focus_neighbor_bottom=back_button.get_path_to(boat_buy_button)
		boat_buy_button.focus_neighbor_top=boat_buy_button.get_path_to(back_button)
		boat_buy_button.focus_neighbor_bottom=boat_buy_button.get_path_to(back_button)
	if focus and is_open:
		_focus_current_view()
		refresh()

## Preserve the exact original 2/3 card layouts. A fourth card joins
## only after Wreckwater has genuinely been visited in this saved voyage.
func _layout_chooser() -> void:
	var first:=chooser_buttons[0]
	var second:=chooser_buttons[1]
	var cards:Array[Button]=[first,second]
	if game.boat_category_available():cards.append(boat_category_button)
	if game.ledger.deepwater_unlocked():cards.append(deep_category_button)
	var left:float=35.0 if cards.size()==2 else (25.0 if cards.size()==3 else 20.0)
	var stride:float=182.0 if cards.size()==2 else (126.0 if cards.size()==3 else 96.0)
	var width:float=166.0 if cards.size()==2 else (116.0 if cards.size()==3 else 90.0)
	for i in range(cards.size()):
		var card:=cards[i]
		card.position=Vector2(left+stride*i,108.0)
		card.size=Vector2(width,152.0)
		card.add_theme_constant_override("icon_max_width",68 if cards.size()==4 else 90)
		card.focus_neighbor_left=card.get_path_to(cards[i-1]) if i>0 else NodePath("")
		card.focus_neighbor_right=card.get_path_to(cards[i+1]) if i<cards.size()-1 else NodePath("")
		view_rest[card]=card.position
	for control in [boat_category_button,deep_category_button]:
		if control not in cards:
			control.focus_neighbor_left=NodePath("")
			control.focus_neighbor_right=NodePath("")

func _focus_current_view() -> void:
	if category==Category.CHOOSER:chooser_buttons[0].grab_focus()
	else:back_button.grab_focus()

func _cancel_view_transition() -> void:
	transition_version+=1
	transition_busy=false
	if transition_motion!=null and transition_motion.is_valid():transition_motion.kill()
	for control in view_controls:
		control.position=view_rest[control]
		control.modulate.a=1.0

func _request_category(index: int, origin: Button=null) -> void:
	if not is_open or transition_busy or index==category:
		return
	if index not in [Category.CHOOSER,Category.EQUIPMENT,Category.ECONOMY,Category.BOATS,Category.DEEPWATER]:return
	if index==Category.BOATS and not game.boat_category_available():return
	if index==Category.DEEPWATER and not game.ledger.deepwater_unlocked():return
	if category!=Category.CHOOSER and index!=Category.CHOOSER:return
	if not ButtonFeedback.begin_activation(origin): return
	transition_busy=true
	transition_version+=1
	var version:=transition_version
	_cue("shop_click")
	# Exact same released motion on every visible origin, including Back.
	if origin!=null:
		if not await ButtonFeedback.finish_activation(origin):
			if version==transition_version: transition_busy=false
			return
	else:
		await get_tree().create_timer(затримка_після_кліку,false).timeout
	if not is_open or version!=transition_version:return
	receipt=""
	if visual_ink!=null:visual_ink.reset()
	_select_category(index,false)
	refresh()
	transition_motion=create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for control in view_controls:
		if control.visible:
			control.modulate.a=0.20
			control.position=Vector2(view_rest[control])+Vector2.DOWN*зсув_категорії
			transition_motion.tween_property(control,"modulate:a",1.0,час_переходу)
			transition_motion.tween_property(control,"position",view_rest[control],час_переходу)
	transition_motion.finished.connect(func():
		if version==transition_version and is_open:
			transition_busy=false
			_focus_current_view()
	)

func go_back_or_close() -> void:
	if not is_open:return
	if transition_busy:
		_cancel_view_transition()
		set_open(false)
	elif category==Category.CHOOSER:
		set_open(false)
	else:
		_request_category(Category.CHOOSER,back_button)

func set_open(value: bool, audible: bool = true) -> void:
	var opening_chooser:=value and not is_open
	if opening_chooser:
		receipt=""
		_cancel_view_transition()
		_select_category(Category.CHOOSER,false)
	if not value:
		_cancel_view_transition()
	super.set_open(value, audible)
	if opening_chooser and is_open:_focus_current_view()

## The mechanical control owns the press; keep purchase stamp/coin animation,
## but avoid layering the old simple press rectangle over the new movement.
func _press_visual(_button: Button) -> void:
	pass

func can_buy_selected(id: String) -> bool:
	return is_open and not transition_busy and category!=Category.CHOOSER and id in UPGRADE_IDS and category_rows[UPGRADE_IDS.find(id)].is_visible_in_tree() and (category!=Category.DEEPWATER or game.ledger.deepwater_unlocked())

func refresh() -> void:
	if not _refresh_shell():
		return
	var deepwater:bool=game.ledger.deepwater_unlocked()
	if category==Category.DEEPWATER and not deepwater:
		_cancel_view_transition()
		_select_category(Category.CHOOSER,false)
	for index in range(UPGRADE_IDS.size()):
		var id: String = UPGRADE_IDS[index]
		var level: int = game.ledger.upgrade_level(id)
		var cap: int = game.rules.cap(id,deepwater)
		var maxed := level >= cap
		var current := _format_value(float(game.rules.effective(id, level,deepwater)), index)
		row_levels[index].text = "Lv. %s / %s" % [compact_int(level), compact_int(cap)]
		if maxed:
			row_values[index].text = current + (" items / fully upgraded" if id == "capacity" else " / fully upgraded")
			if id in ["ballast","pressure","flux"]:
				var prefix:String={"ballast":"S thrust: ","pressure":"Deep time drain: ","flux":"Deep pickup: "}[id]
				row_values[index].text=prefix+row_values[index].text
			row_buttons[index].text = "MAX"
			row_buttons[index].disabled = true
			row_buttons[index].icon = null
			continue
		var next := _format_value(float(game.rules.effective(id, level + 1,deepwater)), index)
		var price: int = game.rules.price(id, level,deepwater)
		var affordable: bool = game.ledger.can_buy(id, game.rules)
		row_values[index].text = "%s  →  %s" % [current, next]
		if id in ["ballast","pressure","flux"]:
			var prefix:String={"ballast":"S thrust: ","pressure":"Deep time drain: ","flux":"Deep pickup: "}[id]
			row_values[index].text=prefix+row_values[index].text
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
		close_button.grab_focus()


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
		back_button.grab_focus()
	else:
		refresh()
