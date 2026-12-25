extends SceneTree
## In-memory panel contract checks; never read/write player saves.
const Shop := preload("res://scenes/ui/shop.tscn")
const Inventory := preload("res://scenes/ui/inventory.tscn")
const MAX_LEVEL := 2
const INITIAL_COINS := 12

class MockRules extends RefCounted:
	func meters(value: float) -> float: return value*.05
	func cap(id: String) -> int:
		return 6 if id == "capacity" else (1 if id == "value" else 2)
	func effective(id: String, level: int) -> float:
		var base: float = {"line": 485.0, "time": 30.0, "speed": 100.0, "capacity": 1.0, "value": 1.0, "spawn": 1.0}[id]
		var step: float = {"line": 45.0, "time": 5.0, "speed": 20.0, "capacity": 1.0, "value": 1.0, "spawn": 0.5}[id]
		return base + level * step
	func price(id: String, level: int) -> int:
		if id == "capacity":return ceili(5.0 * pow(1.89,level))
		return 50 if id == "spawn" else (20 if id == "value" else 5 + 2 * level)

class MockLedger extends RefCounted:
	var coins: int = INITIAL_COINS
	var inventory: Array[int] = [1, 0, 0, 0, 1, 0]
	var levels: Dictionary = {"line": 0, "time": 0, "speed": 0, "capacity": 0, "value": 0, "spawn": 0}
	var persistence_blocked: bool = false
	func all_sale_value(prices) -> int:
		var total: int = 0
		for kind in range(inventory.size()):
			total += inventory[kind] * prices[kind]
		return total
	func upgrade_level(id: String) -> int:
		return levels.get(id, 0)
	func can_buy(id: String, rules) -> bool:
		var level := upgrade_level(id)
		return level < rules.cap(id) and coins >= rules.price(id, level)
	func buy(id: String, rules) -> bool:
		if not can_buy(id, rules):
			return false
		coins -= rules.price(id, upgrade_level(id))
		levels[id] += 1
		return true

class MockSound extends Node:
	var cues: Array[String] = []
	func cue(id: String) -> void:
		cues.append(id)

class MockGame extends Node:
	const SURFACE_AIM := 0
	var mode: int = SURFACE_AIM
	var inventory_ui := Inventory.instantiate()
	var shop_ui := Shop.instantiate()
	var ledger := MockLedger.new()
	var rules := MockRules.new()
	var sfx := MockSound.new()
	var tuning := {"item_names": ["Rusty nails", "Torn boot", "Crushed can", "Bent fork", "Tangled wire", "Bottle shard"], "item_prices": [1,2,1,2,3,1]}
	func sale_prices() -> PackedInt32Array:
		var prices := PackedInt32Array(tuning.item_prices)
		for i in range(prices.size()):
			prices[i] *= 2 if ledger.upgrade_level("value") > 0 else 1
		return prices
	func buy_upgrade(id: String) -> bool:
		return ledger.buy(id, rules)
	func sell_all_items() -> bool:
		var total: int = ledger.all_sale_value(sale_prices())
		if total <= 0:
			return false
		ledger.inventory.fill(0)
		ledger.coins += total
		return true
	func sell_item(kind: int) -> bool:
		if ledger.inventory[kind] <= 0:
			return false
		ledger.inventory[kind] -= 1
		ledger.coins += sale_prices()[kind]
		return true

var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		push_error(description)

func _has_popup(root_node: Node) -> bool:
	if root_node is Control and not root_node.tooltip_text.is_empty():
		return true
	for child in root_node.get_children():
		if _has_popup(child):
			return true
	return false

func _run() -> void:
	var game := MockGame.new()
	root.add_child(game)
	game.add_child(game.sfx)
	game.add_child(game.inventory_ui)
	game.add_child(game.shop_ui)
	var shop = game.shop_ui
	var inv = game.inventory_ui
	shop.refresh()
	inv.refresh()
	inv.bind(game)
	shop.bind(game)
	_check(shop.open_button.visible and inv.open_button.visible and not shop.is_open and not inv.is_open, "Both panels initially closed at dock")
	_check(game.sfx.cues.is_empty(), "Startup silent")
	_check(shop.row_buttons.size() == 7 and inv.row_buttons.size() == 6, "Six upgrade and six item rows")
	_check(shop.panel.size == inv.panel.size and shop.panel.position == inv.panel.position, "Shared exterior geometry")
	_check(not _has_popup(shop) and not _has_popup(inv), "No hover popup text anywhere")
	_check(shop.row_buttons[5].text == "Need 50" and shop.row_values[5].text == "×1.00  →  ×1.50", "Spawn multiplier row and initial price")
	_check(shop.row_buttons[5].disabled, "New spawn upgrade requires funds")
	_check(shop.row_buttons[4].text == "Need 20" and shop.row_buttons[4].disabled, "Value row penultimate with true price")
	inv.set_open(true)
	_check(inv.is_open and game.sfx.cues == ["inventory_open"], "Opening inventory produces one cue")
	inv.set_open(true)
	_check(game.sfx.cues.size() == 1, "Idempotent open silent")
	for modal in [inv,shop]:
		_check(modal.panel.find_children("Credits*","",true,false).is_empty(), "No Credits overlay or button in dock transactions")
		for action in modal.row_buttons:
			for appearance in ["normal","hover","pressed","disabled"]:
				_check(action.get_theme_stylebox(appearance).get_margin(SIDE_LEFT)==5.0,"Price icon has constant inset across button states")
	shop.set_open(true)
	shop._select_category(shop.Category.EQUIPMENT,false)
	_check(shop.is_open and not inv.is_open and game.sfx.cues == ["inventory_open", "shop_open"], "Switching panels plays only new panel cue")
	_check(shop.overlay.visible and shop.overlay.mouse_filter == Control.MOUSE_FILTER_STOP, "Modal blocks world clicks")
	_check(shop.row_buttons[0].text == "Buy 5", "Initial line price")
	shop.row_buttons[0].pressed.emit()
	_check(game.ledger.coins == 7 and game.ledger.upgrade_level("line") == 1, "One purchase applies only selected row")
	_check(shop.balance_label.text == "7" and shop.row_buttons[0].text == "Buy 7", "Price and balance refresh")
	_check(shop.feedback_label.text.contains("level 1"), "Successful purchase receipt")
	shop.row_buttons[0].pressed.emit()
	_check(game.ledger.coins == 0 and game.ledger.upgrade_level("line") == MAX_LEVEL, "Second purchase applies exact cap")
	_check(shop.row_buttons[0].disabled and shop.row_buttons[0].text == "MAX", "Maxed row disabled")
	_check(shop.row_buttons[1].disabled and shop.row_buttons[1].text == "Need 5", "Unaffordable row disabled")
	shop.row_buttons[1].pressed.emit()
	shop.row_buttons[0].pressed.emit()
	_check(game.ledger.coins == 0 and game.ledger.upgrade_level("line") == MAX_LEVEL and game.ledger.upgrade_level("time") == 0, "No overspend or max override")
	await create_timer(0.2).timeout
	_check(shop.panel.get_global_rect().end.x <= shop.DESIGN_SIZE.x and shop.panel.get_global_rect().end.y <= shop.DESIGN_SIZE.y, "Panel stays inside design viewport")
	for button in shop.row_buttons:
		_check(shop.panel.get_global_rect().encloses(button.get_global_rect()), "Shop row entirely inside modal")
	shop.close_button.pressed.emit()
	_check(not shop.is_open and not shop.overlay.visible and shop.open_button.visible and inv.open_button.visible, "Close X restores both dock chips")
	_check(game.sfx.cues.back() == "panel_close" and game.sfx.cues.size() == 3, "Explicit close cue exactly once")
	inv.set_open(true)
	await create_timer(0.2).timeout
	_check(inv.panel.position == shop.panel.position, "Inventory uses same settled position")
	for button in inv.row_buttons:
		_check(inv.panel.get_global_rect().encloses(button.get_global_rect()), "Inventory row entirely inside modal")
	inv.row_buttons[0].pressed.emit()
	_check(game.ledger.inventory[0] == 0 and game.ledger.coins == 1 and inv.row_buttons[0].disabled, "Inventory sale updates stock")
	_check(inv.sell_all_button.text == "Sell all +3" and not inv.sell_all_button.disabled, "Sell All quotes exact remaining stock")
	inv.sell_all_button.pressed.emit()
	_check(game.ledger.coins == 4 and inv.sell_all_button.disabled and game.ledger.inventory[4] == 0, "Sell All actor transfers remaining stock once")
	inv.sell_all_button.pressed.emit()
	_check(game.ledger.coins == 4, "Empty Sell All cannot duplicate proceeds")
	game.ledger.levels["value"] = 1
	game.ledger.inventory[0] = 1
	game.ledger.inventory[4] = 1
	inv.refresh()
	_check(inv.row_buttons[0].text == "Sell +2" and inv.row_buttons[4].text == "Sell +6", "Unit price displays effective multiplier")
	_check(inv.sell_all_button.text == "Sell all +8", "Sell All displays effective multiplier")
	game.ledger.coins=5
	shop.set_open(true)
	shop._select_category(shop.Category.EQUIPMENT,false)
	_check(shop.UPGRADE_IDS[3]=="capacity" and shop.UPGRADE_IDS[4]=="value" and shop.UPGRADE_IDS[5]=="spawn", "Capacity row uses stable ID after steering")
	_check(shop.row_buttons[3].text=="Buy 5" and shop.row_values[3].text=="1  →  2 items", "Capacity quote uses actual item count")
	shop.row_buttons[3].pressed.emit()
	_check(game.ledger.coins==0 and game.ledger.upgrade_level("capacity")==1 and shop.row_values[3].text=="2  →  3 items", "Capacity purchase updates only its row")
	var prior_cues := game.sfx.cues.size()
	game.mode = 1
	inv.refresh()
	shop.refresh()
	_check(not shop.is_open and not inv.is_open and not shop.overlay.visible and not inv.overlay.visible and not shop.open_button.visible and not inv.open_button.visible, "Hide all dock controls during dive")
	_check(game.sfx.cues.size() == prior_cues, "Mode-change refresh silent")
	shop.set_open(true)
	shop._select_category(shop.Category.EQUIPMENT,false)
	_check(not shop.is_open and game.sfx.cues.size() == prior_cues, "Cannot open at sea")
	print("DRIFT_PANELS ", checks - failures.size(), "/", checks, " checks passed")
	quit(0 if failures.is_empty() else 1)
