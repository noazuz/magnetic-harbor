extends SceneTree
const Ledger := preload("res://scripts/catch_ledger.gd")
const TEST_PREFIX: String = "user://mh-ledger-test-"
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func write_text(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()

func _run() -> void:
	var path := TEST_PREFIX + str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec()) + ".json"
	assert(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"))
	var ledger := Ledger.new()
	ledger.setup(path)
	check(not FileAccess.file_exists(path), "Setup must never create the save")
	check(ledger.coins == 0 and ledger.total_quantity() == 0, "Fresh zero balance")
	check(not ledger.sell_one(0, 2) and not FileAccess.file_exists(path), "Empty sale produces no write")
	ledger.land([0, 0, 4, -1, 6])
	check(ledger.inventory[0] == 2 and ledger.inventory[4] == 1 and ledger.coins == 0 and ledger.total_quantity() == 3, "Landing counts repeats, skips invalid IDs, awards no coins")
	var loaded := Ledger.new()
	loaded.setup(path)
	check(loaded.inventory == ledger.inventory and loaded.coins == 0, "Landed inventory persists")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(data.inventory.has("rusty_nails") and data.inventory.rusty_nails == 2 and data.version == Ledger.SAVE_VERSION, "On-disk stable keys/version")
	check(loaded.sell_one(0, 2) and loaded.sell_one(0, 2), "Sell two distinct owned units")
	check(loaded.inventory[0] == 0 and loaded.coins == 4 and loaded.total_quantity() == 1, "Sales account exactly once")
	var digest := FileAccess.get_sha256(path)
	check(not loaded.sell_one(0, 2) and not loaded.sell_one(4, 0) and not loaded.sell_one(-1, 3), "Prevents oversell and nonsensical prices")
	check(digest == FileAccess.get_sha256(path), "Rejected sales do not write")
	var reload := Ledger.new()
	reload.setup(path)
	check(reload.coins == 4 and reload.inventory[4] == 1, "Repeated saves remain loadable")
	check(FileAccess.file_exists(path + ".bak"), "Backup exists after repeated writes")
	check(not ledger.sell_one(4, 3) or ledger.persistence_blocked, "Concurrent stale instance cannot replace newer save")
	check(FileAccess.get_sha256(path) == digest, "Stale writer preserves current bytes")
	write_text(path, "{broken")
	var recovered := Ledger.new()
	recovered.setup(path)
	check(recovered.inventory[0] == 1 and recovered.coins == 2 and not recovered.persistence_blocked, "Malformed primary falls back to previous valid save")
	var invalid_digest := FileAccess.get_sha256(path)
	check(invalid_digest == FileAccess.get_sha256(path), "Fallback setup does not write")
	recovered.land([5])
	var repaired := Ledger.new()
	repaired.setup(path)
	check(repaired.inventory[5] == 1 and repaired.coins == 2, "Next transaction repairs primary from backup")
	write_text(path, JSON.stringify({"version":Ledger.SAVE_VERSION+1,"coins":99,"inventory":{}}))
	var future_digest := FileAccess.get_sha256(path)
	var newer := Ledger.new()
	newer.setup(path)
	newer.land([1])
	check(newer.persistence_blocked and FileAccess.get_sha256(path) == future_digest, "Unknown newer schema is never overwritten")
	# Invalid primary and invalid backup: preserve both instead of silently resetting.
	write_text(path, "not-json")
	write_text(path + ".bak", "also-invalid")
	var bad_primary := FileAccess.get_sha256(path)
	var bad_backup := FileAccess.get_sha256(path + ".bak")
	var broken := Ledger.new()
	broken.setup(path)
	broken.land([2])
	check(broken.persistence_blocked and FileAccess.get_sha256(path) == bad_primary and FileAccess.get_sha256(path + ".bak") == bad_backup, "Unrecoverable data is preserved")
	var ephemeral := Ledger.new()
	ephemeral.setup("")
	ephemeral.land([4, 4])
	check(ephemeral.sell_one(4, 1) and ephemeral.coins == 1 and ephemeral.inventory[4] == 1, "Explicit memory-only tests work")
	# Migrate actual version-1 data without losing inventory or balance first.
	var prior := {"version": 1, "coins": 16, "inventory": {"rusty_nails": 3, "torn_boot": 1, "crushed_can": 0, "bent_fork": 0, "tangled_wire": 0, "bottle_shard": 2}}
	write_text(path, JSON.stringify(prior))
	DirAccess.remove_absolute(path + ".bak")
	var legacy_digest := FileAccess.get_sha256(path)
	var migrant := Ledger.new()
	migrant.setup(path)
	check(migrant.coins == 16 and migrant.total_quantity() == 6 and migrant.upgrade_level("line") == 0, "v1 loads and initializes all upgrade levels to zero")
	check(legacy_digest == FileAccess.get_sha256(path) and not FileAccess.file_exists(path + ".bak"), "Migration read is nondestructive")
	var rules := preload("res://tests/fixtures/upgrade_rules.tres")
	check(rules.valid() and rules.get_script().new().valid(), "Configured and fallback defaults are valid")
	var bad_rules = rules.duplicate()
	bad_rules.line_base = 29.0
	check(not bad_rules.valid(), "Line must clear minimum geometry")
	bad_rules = rules.duplicate()
	bad_rules.time_base = 0.0
	check(not bad_rules.valid(), "Time base must be positive")
	bad_rules = rules.duplicate()
	bad_rules.speed_increment = -1.0
	check(not bad_rules.valid(), "Every increment must be positive")
	bad_rules = rules.duplicate()
	bad_rules.time_increment = INF
	check(not bad_rules.valid(), "Non-finite values rejected")
	bad_rules = rules.duplicate()
	bad_rules.speed_cap = 10001
	check(bad_rules.valid() and bad_rules.cap("speed") == 10001, "Editable cap may exceed the historical 10000 levels")
	bad_rules.speed_cap = Ledger.MAX_EXACT_INTEGER
	check(bad_rules.valid() and bad_rules.cap("speed") == Ledger.MAX_EXACT_INTEGER, "Largest exactly persisted level is supported")
	bad_rules.speed_cap = Ledger.MAX_EXACT_INTEGER + 1
	check(not bad_rules.valid(), "Cap beyond exact persisted level range rejected")
	bad_rules = rules.duplicate()
	bad_rules.time_first_price = 0
	check(not bad_rules.valid(), "First price must be positive")
	bad_rules = rules.duplicate()
	bad_rules.line_price_growth = 0.9
	check(not bad_rules.valid(), "Non-monotonic price growth rejected")
	bad_rules = rules.duplicate()
	bad_rules.line_price_growth = 1e100
	check_quote_limit("line", bad_rules)
	bad_rules = rules.duplicate()
	bad_rules.speed_increment = 1e100
	check(not bad_rules.valid(), "Numerically unreasonable max movement rejected")
	check(migrant.can_buy("line", rules) and migrant.buy("line", rules), "Affordable line upgrade can be purchased")
	check(migrant.coins == 14 and migrant.upgrade_level("line") == 1 and migrant.total_quantity() == 6, "Buy debits exact cost while preserving inventory")
	var migrated: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(migrated.version == Ledger.SAVE_VERSION and migrated.upgrades.line == 1 and migrated.upgrades.time == 0, "First purchase writes stable current upgrade keys")
	check(FileAccess.get_sha256(path + ".bak") == legacy_digest, "v1 save remains intact as backup")
	var again := Ledger.new()
	again.setup(path)
	check(again.coins == 14 and again.upgrade_level("line") == 1 and again.inventory[5] == 2, "Current-version round-trip")
	check(again.buy("line", rules) and again.coins == 10 and again.upgrade_level("line") == 2, "Second purchase uses next-level price")
	check(not again.buy("nonsense", rules) and again.upgrade_level("nonsense") == 0, "Invalid upgrade rejected")
	check(again.buy("time", rules) and again.buy("speed", rules) and again.upgrade_level("time") == 1 and again.upgrade_level("speed") == 1, "Separate upgrade groups")
	for id in rules.IDS:
		check(rules.effective(id, 0) > 0 and rules.price(id, 0) > 0, "Positive defaults " + id)
		var monotonic := true
		for level in range(1, rules.cap(id)):
			monotonic = monotonic and rules.effective(id, level) > rules.effective(id, level - 1) and rules.price(id, level) >= rules.price(id, level - 1)
		check(monotonic and rules.price(id, rules.cap(id)) == 0 and rules.effective(id, rules.cap(id) + 1) > rules.effective(id, rules.cap(id)), "Monotonic progression with cap: " + id)
	var limited := Ledger.new()
	limited.setup("")
	var cheap := rules.duplicate()
	cheap.line_cap = 1
	check(not limited.can_buy("line", cheap) and not limited.buy("line", cheap), "Insufficient funds no free upgrade")
	limited.land([0, 0])
	limited.sell_one(0, 2)
	check(limited.buy("line", cheap) and limited.coins == 0 and limited.upgrade_level("line") == 1, "Purchase works at exact balance")
	limited.sell_one(0, 2)
	check(not limited.can_buy("line", cheap) and not limited.buy("line", cheap) and limited.coins == 2, "Cap prevents repeated charge")
	cheap.speed_first_price = -5
	check(not limited.buy("speed", cheap), "Misconfigured negative price cannot credit coins")
	# v2 saves had the three original upgrades. Preserve all of them and add
	# only the new zero-level spawn upgrade on read.
	write_text(path, JSON.stringify({"version": 2, "coins": 1000, "inventory": prior.inventory, "upgrades": {"line": 2, "time": 3, "speed": 1}}))
	DirAccess.remove_absolute(path + ".bak")
	var previous_v2 := FileAccess.get_sha256(path)
	var v2 := Ledger.new()
	v2.setup(path)
	check(not v2.persistence_blocked and v2.coins == 1000 and v2.total_quantity() == 6 and v2.upgrade_level("line") == 2 and v2.upgrade_level("time") == 3 and v2.upgrade_level("speed") == 1 and v2.upgrade_level("spawn") == 0 and v2.water_world.is_empty(), "v2 migration retains existing progress, spawn starts zero")
	check(FileAccess.get_sha256(path) == previous_v2, "v2 setup does not rewrite saves")
	for id in ["line", "time", "speed"]:
		check(rules.price(id, 0) == 2 and rules.price(id, 1) == 4 and rules.price(id, 2) == 8 and rules.price(id, 3) == 14 and rules.price(id, 6) == 0 and rules.cap(id) == 6, "Expected rounded original prices: " + id)
	check(rules.price("spawn", 0) == 50 and rules.price("spawn", 1) == 0 and rules.price("spawn", 2) == 0 and rules.cap("spawn") == 1, "More Scrap can be bought exactly once")
	check(rules.effective("spawn", 0) == 1.0 and rules.effective("spawn", 1) == 1.5 and rules.effective("spawn", 2) == 2.25, "Spawn rate geometric multiplier")
	check(v2.buy("spawn", rules) and not v2.buy("spawn", rules) and v2.coins == 950 and v2.upgrade_level("spawn") == 1, "More Scrap charges exactly 50, then refuses additional purchase")
	check(FileAccess.get_sha256(path + ".bak") == previous_v2, "Only the first purchase rotates the previous v2 save")
	var all_levels := Ledger.new()
	all_levels.setup(path)
	check(all_levels.upgrade_level("line") == 2 and all_levels.upgrade_level("time") == 3 and all_levels.upgrade_level("speed") == 1 and all_levels.upgrade_level("spawn") == 1 and all_levels.total_quantity() == 6 and all_levels.coins == 950, "All four owned upgrade levels survive v4 round-trip")
	var capped = rules.duplicate()
	capped.spawn_cap = 6
	var extended := Ledger.new()
	extended.setup("")
	extended.upgrades["spawn"] = 1
	extended.coins = 20000
	check(capped.valid() and capped.cap("spawn") == 6 and capped.price("spawn", 1) == 125, "Raised spawn cap quotes the next level")
	for owned in range(1, 6):
		var before_buy := extended.coins
		var delta: int = capped.price("spawn", owned)
		check(delta > 0 and extended.buy("spawn", capped) and extended.coins == before_buy - delta and extended.upgrade_level("spawn") == owned + 1, "Editable spawn cap charges exact cost for level %d" % (owned + 1))
	var capped_balance := extended.coins
	check(capped.price("spawn", 6) == 0 and not extended.can_buy("spawn", capped) and not extended.buy("spawn", capped) and extended.coins == capped_balance and extended.upgrade_level("spawn") == 6, "Edited spawn cap prevents additional charge")
	capped.spawn_multiplier = 0.5
	check(not capped.valid(), "Invalid slow-down multiplier rejected")
	capped = rules.duplicate()
	capped.spawn_multiplier = INF
	check(not capped.valid(), "Non-finite spawn multiplier rejected")
	capped = rules.duplicate()
	capped.spawn_price_growth = 1e100
	capped.spawn_cap = 6
	check_quote_limit("spawn", capped)
	# World envelope is optional, opaque and written together with stock when landed.
	var world := {"version": 1, "slots": [{"id": 3, "xy": [120.0, 400.0], "clock": 7.5}]}
	all_levels.water_world = world.duplicate(true)
	all_levels.land([0])
	var world_reload := Ledger.new()
	world_reload.setup(path)
	check(world_reload.water_world.version == 1 and world_reload.water_world.slots[0].id == 3 and world_reload.water_world.slots[0].clock == 7.5 and world_reload.inventory[0] == 4, "Landing persists world and inventory together")
	var world_digest := FileAccess.get_sha256(path)
	var backup_digest := FileAccess.get_sha256(path + ".bak")
	world_reload.save_water_world(world)
	check(FileAccess.get_sha256(path) == world_digest and FileAccess.get_sha256(path + ".bak") == backup_digest, "Identical snapshot does not write or rotate backup")
	var altered := world.duplicate(true)
	altered.slots[0].clock = 8.0
	world_reload.save_water_world(altered)
	altered.slots[0].clock = 99.0
	var changed_world := Ledger.new()
	changed_world.setup(path)
	check(changed_world.water_world.slots[0].clock == 8.0 and world_reload.water_world.slots[0].clock == 8.0, "Snapshot replacement round-trip and defensive deep copy")
	var malformed_world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	malformed_world.water_world = "invalid"
	write_text(path, JSON.stringify(malformed_world))
	var backup_world := Ledger.new()
	backup_world.setup(path)
	check(not backup_world.persistence_blocked and backup_world.water_world.version == 1 and backup_world.water_world.slots[0].id == 3 and backup_world.water_world.slots[0].clock == 7.5 and backup_world.inventory[0] == 4, "Non-dictionary snapshot falls back to previous valid save")
	# Bulk sale: no partial mutation, no repeated writes, one backup rotation.
	var bulk_path := path + ".bulk"
	assert(not FileAccess.file_exists(bulk_path))
	var bulk := Ledger.new()
	bulk.setup(bulk_path)
	var prices := PackedInt32Array([1,2,1,2,2,1])
	check(bulk.sell_all(prices) == 0 and not FileAccess.file_exists(bulk_path), "Empty bulk sale creates no save")
	bulk.land([0,0,1,2,3,4,5,5])
	var pre_sale := FileAccess.get_sha256(bulk_path)
	check(bulk.sell_all(PackedInt32Array([1,2])) == 0 and bulk.total_quantity() == 8, "Reject incomplete prices before removing any stock")
	check(bulk.sell_all(PackedInt32Array([1,2,1,2,2,-1])) == 0 and bulk.total_quantity() == 8, "Reject invalid final price without partial sale")
	check(FileAccess.get_sha256(bulk_path) == pre_sale and not FileAccess.file_exists(bulk_path + ".bak"), "Rejected sale never writes")
	bulk.water_world = {"version":1,"stock":[2,4]}
	check(bulk.sell_all(prices) == 11 and bulk.coins == 11 and bulk.total_quantity() == 0, "Bulk computes total from six owned quantities")
	check(FileAccess.get_sha256(bulk_path + ".bak") == pre_sale, "One transaction rotates only the original pre-sale file")
	var sold_digest := FileAccess.get_sha256(bulk_path)
	check(bulk.sell_all(prices) == 0 and FileAccess.get_sha256(bulk_path) == sold_digest and FileAccess.get_sha256(bulk_path + ".bak") == pre_sale, "Double-click empty sale causes no debit or save")
	var bulk_loaded := Ledger.new()
	bulk_loaded.setup(bulk_path)
	check(bulk_loaded.coins == 11 and bulk_loaded.total_quantity() == 0 and bulk_loaded.water_world.version == 1, "Bulk sale balance, empty stock and world persist together")
	bulk_loaded.land([0,1,1])
	check(bulk_loaded.sell_one(1,prices[1]) and bulk_loaded.sell_all(prices) == 3 and bulk_loaded.coins == 16, "Bulk and individual sales interoperate")
	var overflow := Ledger.new()
	overflow.setup("")
	overflow.coins = Ledger.MAX_EXACT_INTEGER-1
	overflow.land([0,0,5])
	check(overflow.sell_all(prices) == 0 and overflow.total_quantity() == 3 and overflow.coins == Ledger.MAX_EXACT_INTEGER-1, "Wallet overflow rejects entire bulk sale")
	overflow.coins = 0
	overflow.inventory[1] = Ledger.MAX_EXACT_INTEGER
	check(overflow.sell_all(prices) == 0 and overflow.inventory[1] == Ledger.MAX_EXACT_INTEGER and overflow.coins == 0, "Huge quantity times price is rejected before multiplication")
	write_text(bulk_path,JSON.stringify({"version":Ledger.SAVE_VERSION+1,"coins":99,"inventory":{}}))
	var future_bytes := FileAccess.get_sha256(bulk_path)
	var protected := Ledger.new()
	protected.setup(bulk_path)
	protected.land([0,1])
	protected.sell_all(prices)
	check(protected.persistence_blocked and FileAccess.get_sha256(bulk_path) == future_bytes, "Bulk sale cannot overwrite future-schema data")
	DirAccess.remove_absolute(bulk_path)
	DirAccess.remove_absolute(bulk_path + ".bak")
	# Rapid separate requests can each grant only one level, and caps stop all further debit.
	var rapid := Ledger.new()
	rapid.setup("")
	rapid.coins = 1000
	for id in rules.IDS:
		var cap_value: int = rules.cap(id)
		var initial_value: int = rapid.coins
		var paid: int = 0
		for level in range(cap_value):
			var cost: int = rules.price(id, level)
			var before_coins: int = rapid.coins
			check(rapid.buy(id,rules) and rapid.upgrade_level(id)==level+1 and rapid.coins==before_coins-cost, "Exactly one level and charge: " + id)
			paid += cost
		for attempt in range(8):
			check(not rapid.buy(id,rules) and rapid.upgrade_level(id)==cap_value, "Rapid MAX requests rejected: " + id)
		check(rapid.coins==initial_value-paid,"No extra charge after cap: " + id)
	# Historic v3 levels from the older limits survive reload and keep old effects.
	var historic_path := path + ".historic"
	var historic_levels := {"line":8,"time":8,"speed":7,"spawn":6}
	var historic_inventory := {"rusty_nails":1,"torn_boot":0,"crushed_can":0,"bent_fork":0,"tangled_wire":1,"bottle_shard":0}
	write_text(historic_path, JSON.stringify({"version":3,"coins":2000,"inventory":historic_inventory,"upgrades":historic_levels,"water_world":{"version":1,"serial":5}}))
	check(FileAccess.file_exists(historic_path), "Write genuine v3 legacy high-level fixture")
	var historic := Ledger.new()
	historic.setup(historic_path)
	for id in historic_levels:
		var owned: int = historic.upgrade_level(id)
		check(owned==historic_levels[id] and not historic.can_buy(id,rules) and not historic.buy(id,rules) and rules.price(id,owned)==0,"Grandfathered ownership retained but MAX blocks purchase: " + id)
	check(historic.upgrade_level("value")==0 and historic.can_buy("value",rules) and historic.water_world.serial==5,"Old v3 four-key save gets zero-level value and keeps world")
	check(rules.effective("line",8)==520.0 and rules.effective("time",8)==30.0 and rules.effective("speed",7)==170.0 and is_equal_approx(rules.effective("spawn",6),11.390625),"Historic earned effects unchanged")
	check(historic.total_quantity()==2 and historic.coins==2000,"Historic inventory and wallet unchanged")
	DirAccess.remove_absolute(historic_path)
	DirAccess.remove_absolute(historic_path+".bak")
	# Clean up only our two uniquely named files.
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	print("LEDGER_TEST ", checks - failures, "/", checks)
	quit(1 if failures else 0)

# A representable first purchase remains valid when later prices exceed the wallet.
# Zero means "no quote" (not free); even the largest wallet must not be debited.
func check_quote_limit(id: String, fixture: Resource) -> void:
	var book := Ledger.new()
	book.setup("")
	book.land([0, 5])
	book.coins = Ledger.MAX_EXACT_INTEGER
	var first: int = fixture.price(id, 0)
	check(fixture.valid() and first > 0 and book.buy(id, fixture) and book.coins == Ledger.MAX_EXACT_INTEGER - first, "Affordable first quote before overflow: " + id)
	book.coins = Ledger.MAX_EXACT_INTEGER
	for owned in [1, 4]:
		# The line fixture's default cap is 3, so expand it to exercise actual
		# finite and infinite price overflows, not just the ordinary MAX limit.
		fixture.set(id + "_cap", 6)
		book.upgrades[id] = owned
		check(fixture.cap(id) > owned and fixture.effective(id, owned + 1) > fixture.effective(id, owned) and fixture.price(id, owned) == 0, "Unrepresentable price has no quote: %s/%d" % [id, owned])
		check(not book.can_buy(id, fixture) and not book.buy(id, fixture) and book.coins == Ledger.MAX_EXACT_INTEGER and book.upgrade_level(id) == owned and book.inventory[0] == 1 and book.inventory[5] == 1, "Overflow preserves funds, upgrade level, and stock: %s/%d" % [id, owned])
