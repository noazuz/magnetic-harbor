extends SceneTree
## Focused sale-value upgrade through genuine controller + three-slot backend.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Slots := preload("res://scripts/save_slots.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	assert(file != null)
	file.store_string(text)
	file.close()

func _run() -> void:
	root.size = Vector2i(640,360)
	var game = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	game.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	game.save_path = ""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	var rules = game.rules
	expect(rules.valid() and rules.IDS==["line","time","speed","value","spawn","capacity"] and rules.price("value",0)==20 and rules.cap("value")==1 and rules.effective("value",0)==1.0 and rules.effective("value",1)==2.0,"New fifth stable identifier and default pricing")
	var stored_ids: Array[int] = [0,0,1,2,3,4,5]
	game.ledger.land(stored_ids)
	var starting_stock: Array[int] = game.ledger.inventory.duplicate()
	var base_prices: PackedInt64Array = game.sale_prices()
	for i in range(6):
		expect(base_prices[i]==game.tuning.item_prices[i],"No multiplier before purchase "+str(i))
	game.ledger.coins=19
	game.shop_ui.set_open(true)
	game.shop_ui._select_category(game.shop_ui.Category.ECONOMY,false)
	expect(not game.buy_upgrade("value") and game.ledger.coins==19 and game.ledger.upgrade_level("value")==0,"Insufficient funds does not buy")
	game.ledger.coins=20
	var sale_events: int = game.sfx.fired.sale
	var buy_events: int = game.sfx.fired.purchase
	expect(game.buy_upgrade("value") and game.ledger.coins==0 and game.ledger.upgrade_level("value")==1 and game.ledger.inventory==starting_stock,"Purchase charges 20 and never converts existing stock to cash")
	expect(game.sfx.fired.sale==sale_events and game.sfx.fired.purchase==buy_events+1,"Purchase is separate from sale feedback")
	expect(not game.buy_upgrade("value") and game.ledger.coins==0 and game.rules.price("value",1)==0,"One-time limit")
	var doubled: PackedInt64Array = game.sale_prices()
	for i in range(6):
		expect(doubled[i]==int(base_prices[i])*2,"Every find doubled exactly once "+str(i))
	game.inventory_ui.set_open(true)
	var total_quote: int = game.ledger.all_sale_value(doubled)
	expect(total_quote==int(base_prices[0])*4 + 2*(base_prices[1]+base_prices[2]+base_prices[3]+base_prices[4]+base_prices[5]),"All unsold stock gets upgraded quote")
	expect(game.sell_item(0) and game.ledger.coins==doubled[0] and game.ledger.inventory[0]==1,"Actual controller individual sale uses same quote")
	expect(game.sell_all_items() and game.ledger.coins==total_quote and game.ledger.total_quantity()==0,"Actual controller bulk sale uses remaining doubled prices only")
	expect(not game.sell_all_items() and not game.sell_item(0) and game.ledger.coins==total_quote and game.sfx.fired.sale==sale_events+2,"Empty or repeated sale cannot double credit")
	game.tuning = game.tuning.duplicate(true)
	game.tuning.item_prices[0]=2147483647
	var huge_quote: PackedInt64Array = game.sale_prices()
	expect(huge_quote[0]==4294967294,"Packed 64-bit price avoids INT32 overflow")
	var large := Ledger.new()
	large.setup("")
	large.land([0,0])
	expect(large.sell_all(huge_quote)==8589934588 and large.coins==8589934588,"Bulk arithmetic remains 64-bit and exact")
	large.land([0])
	large.coins=Ledger.MAX_EXACT_INTEGER-1
	expect(large.sell_all(huge_quote)==0 and not large.sell_one(0,huge_quote[0]) and large.inventory[0]==1 and large.coins==Ledger.MAX_EXACT_INTEGER-1,"Both sale paths reject wallet overflow without consuming stock")
	root.remove_child(game)
	game.free()

	# Prior v3 slots have original four keys. Migrate each independently and only
	# rewrite the selected slot after the actual new purchase.
	var directory := "user://mh-value-test-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	assert(not DirAccess.dir_exists_absolute(directory))
	assert(DirAccess.make_dir_recursive_absolute(directory)==OK)
	var world := {"version":1,"serial":12,"sites":[{"stage":2,"x":201,"y":183}]}
	var stock := {"rusty_nails":2,"torn_boot":1,"crushed_can":0,"bent_fork":3,"tangled_wire":1,"bottle_shard":1}
	for i in range(3):
		var payload := {"version":3,"coins":100+i,"inventory":stock,"upgrades":{"line":3,"time":2,"speed":1,"spawn":1},"water_world":world}
		write_text(directory.path_join("slot_%d.json"%(i+1)),JSON.stringify(payload))
	write_text(directory.path_join("active.txt"),"1\n")
	var other_a := FileAccess.get_sha256(directory.path_join("slot_1.json"))
	var chosen_old := FileAccess.get_sha256(directory.path_join("slot_2.json"))
	var other_c := FileAccess.get_sha256(directory.path_join("slot_3.json"))
	var manager := Slots.new()
	manager.setup(directory,"")
	var chosen := manager.load_slot(manager.active_slot)
	expect(chosen!=null and chosen.coins==101 and chosen.total_quantity()==8 and chosen.upgrade_level("value")==0 and chosen.upgrade_level("line")==3 and chosen.water_world.serial==12,"Actual v3 selected slot migrated read-only with all progress")
	expect(FileAccess.get_sha256(directory.path_join("slot_2.json"))==chosen_old,"Read migration writes nothing")
	expect(chosen.buy("value",rules) and chosen.coins==81 and chosen.total_quantity()==8,"Old slot buys new benefit without retroactive credit")
	var serialized: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("slot_2.json")))
	expect(serialized.version==Ledger.SAVE_VERSION and serialized.upgrades.value==1 and serialized.water_world.serial==12,"New transaction persists keyed current state")
	expect(FileAccess.get_sha256(directory.path_join("slot_2.json.bak"))==chosen_old and FileAccess.get_sha256(directory.path_join("slot_1.json"))==other_a and FileAccess.get_sha256(directory.path_join("slot_3.json"))==other_c,"Only selected slot changes; old file retained in backup")
	var restored := Slots.new()
	restored.setup(directory,"")
	var reloaded := restored.load_slot(restored.active_slot)
	expect(reloaded!=null and reloaded.upgrade_level("value")==1 and reloaded.coins==81 and reloaded.inventory[3]==3 and reloaded.water_world.serial==12,"Upgraded slot reload persists all state")
	for i in [0,2]:
		var old_slot := restored.load_slot(i)
		expect(old_slot.upgrade_level("value")==0 and old_slot.coins==100+i,"Other slot unaffected "+str(i))
	for filename in ["slot_1.json","slot_2.json","slot_2.json.bak","slot_3.json","active.txt"]:
		var path: String = directory.path_join(filename)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if FileAccess.file_exists(directory.path_join("legacy-imported.txt")):
		DirAccess.remove_absolute(directory.path_join("legacy-imported.txt"))
	DirAccess.remove_absolute(directory)
	print("VALUE_UPGRADE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
