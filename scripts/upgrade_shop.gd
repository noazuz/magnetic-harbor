extends "res://scripts/dock_panel.gd"
## Scene nodes and row graphics are editable in the Godot editor.
const UPGRADE_IDS := ["line", "time", "speed", "capacity", "value", "spawn", "reel", "ballast", "pressure", "flux"]
const UPGRADE_TITLES := ["Line Length", "Dive Time", "Steering", "Magnet", "Salvage value", "More scrap", "Retrieval Speed", "Deepwater ballast", "Pressure seal", "Flux coil"]
const UPGRADE_UNITS := ["m", "s", "m/s", "items", "", "", "m/s", "%", "%", "m"]
const DISPLAY_MAGNITUDES := [1000000000000000, 1000000000000, 1000000000, 1000000, 1000]
const DISPLAY_SUFFIXES := ["Q", "T", "B", "M", "k"]
var row_values: Array[Label] = []
var row_levels: Array[Label] = []
var row_prices:Array[Label]=[]
var rank_gauges:Array[ProgressBar]=[]
var rank_motion:Dictionary={}
var rank_targets:Dictionary={}
var rank_model=null
var receipt := ""
enum Category { MAGNET, DIVING, TRADE, BOATS }
# Stable row IDs and prices are unchanged; only their visible category changes.
# Entries are indexes into UPGRADE_IDS, in the order the rows are authored.
const CATEGORY_ROWS := {
	Category.MAGNET: [0, 1, 2, 3, 6],
	Category.DIVING: [7, 8, 9],
	Category.TRADE: [4, 5],
	Category.BOATS: [],
}
const CATEGORY_TITLES := {
	Category.MAGNET: "Equipment",
	Category.DIVING: "Protection",
	Category.TRADE: "Trade",
	Category.BOATS: "Ship",
}
# These rows stay hidden inside their tab until the first Wreckwater visit.
const DEEP_ROWS := [7, 8, 9]
const DEEP_PREFIXES := {"ballast": "S thrust: ", "pressure": "Time drain: ", "flux": "Deep pickup: "}
const EXACT_ACTIVE_STYLES:Array[StyleBox]=[preload("res://scenes/ui/variant2/clean_r114/tab_equipment_active.tres"),preload("res://scenes/ui/variant2/clean_r114/tab_protection_active.tres"),preload("res://scenes/ui/variant2/clean_r114/tab_trade_active.tres"),preload("res://scenes/ui/variant2/clean_r114/tab_ship_active.tres")]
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
const HOVER_CARD=preload("res://scripts/shop_upgrade_tooltip_r114.gd")
var upgrade_hover
var _hover_key:=""
var _hover_age:=0.0
var _pointer_sample:=Vector2.ZERO
var _pointer_sample_valid:=false
const UPGRADE_EXPLAINS:= [
	"Extends the fishing cable, letting the magnet reach deeper.",
	"Increases the available dive time before you need to return.",
	"Makes the submerged magnet move left and right faster.",
	"Increases how many items the magnet can carry at once.",
	"Increases the value of recovered salvage when sold.",
	"Increases the abundance of salvage in the water.",
	"Increases the speed of pulling the magnet back to the surface.",
	"Improves fast descent thrust in deep water.",
	"Reduces dive-time drain under deep-water pressure.",
	"Extends the magnetic pickup radius in deep water."
]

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
		row_prices.append(row.get_node("Price"))
		rank_gauges.append(row.get_node("RankGauge"))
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
		var title:=Label.new()
		title.name="LiveCaption"
		title.clip_text=true
		title.text=tab.text
		title.position=Vector2(53,1)
		title.size=Vector2(51,tab.size.y-2)
		title.add_theme_font_override("font",preload("res://scenes/ui/variant2/clean_r114/font_heading.tres"))
		var title_font:=title.get_theme_font("font")
		var point:=11
		while point>8 and title_font.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,point).x>title.size.x-3:point-=1
		title.add_theme_font_size_override("font_size",point)
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		title.mouse_filter=Control.MOUSE_FILTER_IGNORE
		title.clip_text=true
		title.add_theme_color_override("font_color",Color("#f5dfb9"))
		tab.add_child(title)
		title.size=Vector2(51,tab.size.y-2)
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
	upgrade_hover=HOVER_CARD.new()
	overlay.add_child(upgrade_hover)
	set_process(false)
	set_process_input(false)
	_select_category(Category.MAGNET)

func _category_available(index: int) -> bool:
	return index in CATEGORY_ROWS and (index!=Category.BOATS or game.boat_category_available()) and (index!=Category.DIVING or game.ledger.deepwater_unlocked())

func _row_unlocked(row: int) -> bool:
	return row not in DEEP_ROWS or game.ledger.deepwater_unlocked()

func _select_category(index: int) -> void:
	if not _category_available(index):
		return
	category=index as Category
	if is_instance_valid(upgrade_hover):upgrade_hover.clear(true)
	_hover_key=""
	_hover_age=0.0
	for i in range(tabs.size()):
		_paint_tab(i)
	_sync_view()

## The open tab keeps one plate in every pointer state.
func _paint_tab(index: int) -> void:
	var active := index==category
	for style in TAB_STYLES:
		tabs[index].add_theme_stylebox_override(style,EXACT_ACTIVE_STYLES[index] if active else tab_styles[index][style])
	tabs[index].add_theme_color_override("icon_normal_color",Color.WHITE if active else Color(0.92,0.92,0.91))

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
	for i in [Category.MAGNET,Category.TRADE,Category.BOATS,Category.DIVING]:
		tabs[i].visible=_category_available(i)
		if tabs[i].visible: shown.append(tabs[i])
	for tab in shown:
		if not actions.is_empty():tab.focus_neighbor_right=tab.get_path_to(actions[0])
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
	set_process(is_open)
	set_process_input(is_open)
	_pointer_sample_valid=false
	if not is_open and is_instance_valid(upgrade_hover):
		upgrade_hover.clear(true)
		_hover_key=""
		_hover_age=0.0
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
		if is_instance_valid(upgrade_hover):upgrade_hover.clear(true)
		set_process(false)
		set_process_input(false)
		_pointer_sample_valid=false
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
		row_levels[index].text = "Rank %s / %s" % [compact_int(level), compact_int(cap)]
		_present_rank_gauge(index,level,cap)
		if maxed:
			row_values[index].text = current + (" items" if id == "capacity" else "")
			row_values[index].text=DEEP_PREFIXES.get(id,"")+row_values[index].text
			row_buttons[index].text = "MAX"
			_exact_action_label(index)
			row_prices[index].text="—"
			row_buttons[index].disabled = true
			row_buttons[index].icon = null
			continue
		var next := _format_value(float(game.rules.effective(id, level + 1,deepwater)), index)
		var price: int = game.rules.price(id, level,deepwater)
		var affordable: bool = game.ledger.can_buy(id, game.rules)
		row_values[index].text = "%s → %s" % [current.trim_suffix(" "+UPGRADE_UNITS[index]) if UPGRADE_UNITS[index]!="" else current, next]
		row_values[index].text=DEEP_PREFIXES.get(id,"")+row_values[index].text
		if id == "capacity":
			row_values[index].text += " items"
		row_buttons[index].text = "Limit" if price <= 0 else ("Buy" if affordable else "Need")
		row_prices[index].text=(str(price) if price<10000 else compact_int(price)) if price>0 else "-"
		row_prices[index].add_theme_color_override("font_color",Color("#f7dfb1") if affordable else Color("#bdb3a5"))
		row_buttons[index].disabled = not affordable
		_exact_action_label(index)
		row_buttons[index].icon = null
	_refresh_boat()
	_warn_or_note(receipt)

func _exact_action_label(index:int)->void:
	var b:=row_buttons[index]
	b.accessibility_name="%s, %s, %s, %s coins, %s"%[UPGRADE_TITLES[index],row_levels[index].text,row_values[index].text,row_prices[index].text,b.text]


## Compact only exceptionally large edited values so native row widths stay put.
## All balance and price arithmetic above remains exact.
## Native Range reflects actual bought rank; never mutates balance or save state.
func _present_rank_gauge(index:int,level:int,cap:int)->void:
	var meter:=rank_gauges[index]
	var fresh:bool=rank_model!=game.ledger
	if fresh:
		for motion in rank_motion.values():
			if motion!=null and motion.is_valid():motion.kill()
		rank_motion.clear()
		rank_targets.clear()
		rank_model=game.ledger
	if int(meter.max_value)!=cap:
		meter.max_value=float(maxi(1,cap))
		meter.set("segments",maxi(1,cap))
	if rank_targets.has(index) and int(rank_targets[index])==level:return
	var old:Tween=rank_motion.get(index)
	if old!=null and old.is_valid():old.kill()
	if not rank_targets.has(index) or ButtonFeedback.reduced_motion or float(level)<meter.value:
		meter.value=float(level)
	else:
		var motion:=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		motion.tween_property(meter,"value",float(level),.30)
		rank_motion[index]=motion
	rank_targets[index]=level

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
	if id=="flux":return "+%s m" % String.num(game.rules.meters(value),3).trim_suffix(".")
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


func _row_at(pointer:Vector2)->int:
	for i in range(category_rows.size()):
		var row:=category_rows[i]
		if row.is_visible_in_tree() and Rect2(Vector2.ZERO,row.size).has_point(row.get_global_transform().affine_inverse()*pointer):
			return i
	return -1

func _input(event:InputEvent)->void:
	if not is_open:return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		var mouse:=event as InputEventMouse
		_pointer_sample=get_canvas_transform().affine_inverse()*mouse.position
		_pointer_sample_valid=true

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_MOUSE_EXIT:
		_pointer_sample_valid=false
		_hover_key=""
		_hover_age=0.0
		if is_instance_valid(upgrade_hover):upgrade_hover.clear(true)

func _process(delta:float)->void:
	if not is_open or not is_instance_valid(upgrade_hover):
		if is_instance_valid(upgrade_hover):upgrade_hover.clear(true)
		return
	var pointer:=_pointer_sample if _pointer_sample_valid else get_global_mouse_position()
	var index:=_row_at(pointer)
	var boat_hover:bool=boat_card.is_visible_in_tree() and Rect2(Vector2.ZERO,boat_card.size).has_point(boat_card.get_global_transform().affine_inverse()*pointer)
	var key:=str(index) if index>=0 else ("boat" if boat_hover else "")
	if key!=_hover_key:
		_hover_key=key
		_hover_age=0.0
		upgrade_hover.clear()
	if key.is_empty():return
	_hover_age+=delta
	if _hover_age<.14:return
	if boat_hover and index<0:
		var owned:bool=game.boat_owned()
		var price:int=game.boat_price()
		var note:="Owned" if owned else ("Price: %d coins"%price)
		upgrade_hover.show_row("boat","Expedition boat","Unlock ocean travel and reach the chart's expedition locations.","Your boat is ready." if owned else "Available after your current quest requirements.",note,boat_card,panel,overlay)
		return
	var id:String=UPGRADE_IDS[index]
	var deep:bool=game.ledger.deepwater_unlocked()
	var lv:int=game.ledger.upgrade_level(id)
	var cap:int=game.rules.cap(id,deep)
	var current:=_format_value(float(game.rules.effective(id,lv,deep)),index)
	if id=="capacity":current+=" items"
	var stats:="Current: "+current
	var status:="Rank %d / %d"%[lv,cap]
	if lv<cap:
		var next:=_format_value(float(game.rules.effective(id,lv+1,deep)),index)
		if id=="capacity":next+=" items"
		stats+="\nNext: "+next
		# Distances use only the game's actual metres conversion above.
		var cost:int=game.rules.price(id,lv,deep)
		status+="  |  %d coins"%cost
		if game.ledger.persistence_blocked:status+="  ·  Save unavailable"
		elif game.ledger.coins<cost:status+="  ·  Need %d more"%maxi(0,cost-game.ledger.coins)
		elif not game.ledger.can_buy(id,game.rules):status+="  ·  Not available"
	else:
		stats+="\nMaximum rank"
	upgrade_hover.show_row(key,UPGRADE_TITLES[index],UPGRADE_EXPLAINS[index],stats,status,category_rows[index],panel,overlay)
