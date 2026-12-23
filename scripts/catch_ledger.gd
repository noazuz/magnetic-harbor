extends RefCounted
## Inventory, coins and owned upgrades. Stable string IDs keep saves independent of UI order.
## setup() is read-only. A damaged/future save is never silently reset on disk.
const ITEM_IDS: Array[String] = [
	"rusty_nails", "torn_boot", "crushed_can", "bent_fork", "tangled_wire", "bottle_shard"
]
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
const SAVE_VERSION: int = 5
const LEGACY_VALUE_VERSION: int = 4
const LEGACY_VALUE_IDS: Array[String] = ["line", "time", "speed", "value", "spawn"]
const LEGACY_WORLD_VERSION: int = 3
const LEGACY_WORLD_IDS: Array[String] = ["line", "time", "speed", "spawn"]
const LEGACY_SAVE_VERSION: int = 1
const LEGACY_UPGRADE_VERSION: int = 2
const LEGACY_UPGRADE_IDS: Array[String] = ["line", "time", "speed"]
const DEFAULT_PATH: String = "user://magnetic_harbor_ledger_v1.json"
# JSON numbers are read as floats by Godot. Stay in the exact integer range.
const MAX_EXACT_INTEGER: int = 9007199254740991

var inventory: Array[int] = [0, 0, 0, 0, 0, 0]
var coins: int = 0
var upgrades: Dictionary = _new_upgrade_levels()
## Optional opaque world snapshot. Water simulation owns validation of its fields.
var water_world: Dictionary = {}
var storage_path: String = ""
var last_error: String = ""
var persistence_blocked: bool = false

var _primary_fingerprint: String = ""
var _backup_fingerprint: String = ""
var _primary_valid: bool = false

func setup(path: String = DEFAULT_PATH) -> void:
	inventory.fill(0)
	coins = 0
	upgrades = _new_upgrade_levels()
	water_world = {}
	storage_path = path
	last_error = ""
	persistence_blocked = false
	_primary_valid = false
	_primary_fingerprint = ""
	_backup_fingerprint = ""
	if path.is_empty():
		return # Tests and preview sessions can opt into in-memory accounting.
	var backup_path := path + ".bak"
	_primary_fingerprint = _fingerprint(path)
	_backup_fingerprint = _fingerprint(backup_path)
	var primary := _read_save(path)
	var backup := _read_save(backup_path)
	if primary.status == "future" or backup.status == "future":
		_block_writes("Save uses a newer ledger version; existing files preserved")
		# A valid current primary can still be displayed, without writing over it.
		if primary.status == "valid":
			_apply(primary)
		return
	if primary.status == "valid":
		_primary_valid = true
		_apply(primary)
	elif backup.status == "valid":
		_apply(backup)
		last_error = "Loaded backup; next successful transaction repairs primary"
	elif primary.status != "missing" or backup.status != "missing":
		_block_writes("Ledger unreadable and no valid backup; existing files preserved")

func total_quantity() -> int:
	var total: int = 0
	for quantity in inventory:
		total += quantity
	return total

func land(ids: Array[int]) -> void:
	var changed := false
	for id in ids:
		if id < 0 or id >= ITEM_IDS.size():
			continue
		if inventory[id] >= MAX_EXACT_INTEGER:
			continue
		inventory[id] += 1
		changed = true
	if changed:
		_save()

func sell_one(id: int, unit_price: int) -> bool:
	if id < 0 or id >= ITEM_IDS.size():
		return false
	if inventory[id] <= 0 or unit_price <= 0:
		return false
	if unit_price > MAX_EXACT_INTEGER - coins:
		return false
	inventory[id] -= 1
	coins += unit_price
	_save()
	return true

## One sale for all six rows, one verified save. Validate the complete quote
## before mutating any slot; multiplication is guarded before it can overflow.
func all_sale_value(unit_prices: Variant) -> int:
	if not (unit_prices is PackedInt32Array or unit_prices is PackedInt64Array):
		return 0
	if unit_prices.size() != ITEM_IDS.size() or inventory.size() != ITEM_IDS.size():
		return 0
	if coins < 0 or coins > MAX_EXACT_INTEGER:
		return 0
	var gain: int = 0
	for id in ITEM_IDS.size():
		var quantity: int = inventory[id]
		var price: int = unit_prices[id]
		if quantity < 0 or price <= 0:
			return 0
		# Exact integer division: a quantity above this limit would exceed the wallet.
		@warning_ignore("integer_division")
		var affordable_quantity: int = (MAX_EXACT_INTEGER - coins - gain) / price
		if quantity > affordable_quantity:
			return 0
		gain += quantity * price
	return gain

func sell_all(unit_prices: Variant) -> int:
	var gain := all_sale_value(unit_prices)
	if gain == 0:
		return 0
	inventory.fill(0)
	coins += gain
	_save()
	return gain

func save_water_world(snapshot: Dictionary) -> void:
	# JSON reloads integer numbers as floats, so compare their canonicalized
	# wire format to avoid needless writes/backup rotations after a reload.
	if _normalized_world(snapshot) == _normalized_world(water_world):
		return
	water_world = snapshot.duplicate(true)
	_save()

func _normalized_world(snapshot: Dictionary) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(snapshot)), "", true, true)

func _new_upgrade_levels() -> Dictionary:
	var levels: Dictionary = {}
	for id in UpgradeRules.IDS:
		levels[id] = 0
	return levels

func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))

func can_buy(id: String, rules: UpgradeRules) -> bool:
	if rules == null or not id in UpgradeRules.IDS:
		return false
	var level := upgrade_level(id)
	var cost := rules.price(id, level)
	return level < rules.cap(id) and level < UpgradeRules.MAX_STORED_LEVEL and cost > 0 and cost <= coins

func buy(id: String, rules: UpgradeRules) -> bool:
	if not can_buy(id, rules):
		return false
	var level := upgrade_level(id)
	var cost := rules.price(id, level)
	# One transaction: coins are debited exactly once, and inventory never changes.
	coins -= cost
	upgrades[id] = level + 1
	_save()
	return true

func _block_writes(reason: String) -> void:
	persistence_blocked = true
	last_error = reason
	push_warning(reason)

func _fingerprint(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "missing"
	var digest := FileAccess.get_sha256(path)
	return "unreadable" if digest.is_empty() else digest

func _valid_count(value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	var number := float(value)
	return is_finite(number) and number >= 0 and number <= MAX_EXACT_INTEGER and floor(number) == number

func _read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"status": "missing"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"status": "invalid"}
	var parse := JSON.new()
	if parse.parse(file.get_as_text()) != OK:
		return {"status": "invalid"}
	var data: Variant = parse.data
	if not data is Dictionary or not _valid_count(data.get("version")):
		return {"status": "invalid"}
	if int(data.version) > SAVE_VERSION:
		return {"status": "future"}
	if int(data.version) not in [LEGACY_SAVE_VERSION, LEGACY_UPGRADE_VERSION, LEGACY_WORLD_VERSION, LEGACY_VALUE_VERSION, SAVE_VERSION]:
		return {"status": "invalid"}
	if not _valid_count(data.get("coins")) or not data.get("inventory") is Dictionary:
		return {"status": "invalid"}
	var found: Dictionary = data.inventory
	if found.size() != ITEM_IDS.size():
		return {"status": "invalid"}
	var quantities: Array[int] = []
	for key in ITEM_IDS:
		if not _valid_count(found.get(key)):
			return {"status": "invalid"}
		quantities.append(int(found[key]))
	var levels := _new_upgrade_levels()
	if int(data.version) >= LEGACY_UPGRADE_VERSION:
		if not data.get("upgrades") is Dictionary:
			return {"status": "invalid"}
		var owned: Dictionary = data.upgrades
		var stored_ids := UpgradeRules.IDS
		if int(data.version) == LEGACY_UPGRADE_VERSION:
			stored_ids = LEGACY_UPGRADE_IDS
		elif int(data.version) == LEGACY_WORLD_VERSION:
			stored_ids = LEGACY_WORLD_IDS
		elif int(data.version) == LEGACY_VALUE_VERSION:
			stored_ids = LEGACY_VALUE_IDS
		if owned.size() != stored_ids.size():
			return {"status": "invalid"}
		for id in stored_ids:
			if not _valid_count(owned.get(id)) or int(owned[id]) > UpgradeRules.MAX_STORED_LEVEL:
				return {"status": "invalid"}
			levels[id] = int(owned[id])
	var snapshot: Dictionary = {}
	if int(data.version) >= LEGACY_WORLD_VERSION and data.has("water_world"):
		if not data.water_world is Dictionary:
			return {"status": "invalid"}
		snapshot = data.water_world.duplicate(true)
	# Older saves migrate by read. The next transaction publishes version 5
	# and preserves the prior valid file as the normal backup.
	return {"status": "valid", "coins": int(data.coins), "quantities": quantities, "levels": levels, "water_world": snapshot}

func _apply(data: Dictionary) -> void:
	inventory.assign(data.quantities)
	coins = data.coins
	upgrades = data.levels.duplicate()
	water_world = data.water_world.duplicate(true)

func _encode() -> String:
	var quantities := {}
	for i in ITEM_IDS.size():
		quantities[ITEM_IDS[i]] = inventory[i]
	return JSON.stringify({"version": SAVE_VERSION, "coins": coins, "inventory": quantities, "upgrades": upgrades, "water_world": water_world}, "  ") + "\n"

func _save() -> void:
	if storage_path.is_empty() or persistence_blocked:
		return
	var backup_path := storage_path + ".bak"
	# Detect a second open game or externally modified/corrupt save before writing.
	if _fingerprint(storage_path) != _primary_fingerprint or _fingerprint(backup_path) != _backup_fingerprint:
		_block_writes("Ledger changed on disk; refusing to replace other saved progress")
		return
	var temp_path := storage_path + ".tmp-" + str(Time.get_ticks_usec()) + "-" + str(OS.get_process_id())
	if FileAccess.file_exists(temp_path):
		_block_writes("Ledger temporary file already exists; progress retained in memory")
		return
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		_block_writes("Cannot create ledger temporary file; progress retained in memory")
		return
	file.store_string(_encode())
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK or _read_save(temp_path).status != "valid":
		DirAccess.remove_absolute(temp_path)
		_block_writes("Ledger write verification failed; original save preserved")
		return
	# Rotate only a verified primary into backup. An invalid primary must not
	# replace the good backup we recovered from. Rename stays on the same volume.
	if _primary_valid:
		if DirAccess.rename_absolute(storage_path, backup_path) != OK:
			DirAccess.remove_absolute(temp_path)
			_block_writes("Could not rotate ledger backup; original save preserved")
			return
	if DirAccess.rename_absolute(temp_path, storage_path) != OK:
		# The complete prior save is still available as backup.
		DirAccess.remove_absolute(temp_path)
		_block_writes("Could not publish saved ledger; prior data preserved")
		return
	_primary_fingerprint = _fingerprint(storage_path)
	_backup_fingerprint = _fingerprint(backup_path)
	_primary_valid = true
	last_error = ""


func storage_status(path: String) -> String:
	if path.is_empty():
		return "empty"
	var primary := _read_save(path)
	var backup := _read_save(path + ".bak")
	if primary.status == "future" or backup.status == "future":
		return "future"
	if primary.status == "valid" or backup.status == "valid":
		return "ready"
	if primary.status == "missing" and backup.status == "missing":
		return "empty"
	return "corrupt"

func file_revision(path: String) -> String:
	return _fingerprint(path)

func snapshot() -> Dictionary:
	return {"coins": coins, "inventory": inventory.duplicate(), "upgrades": upgrades.duplicate(true), "water_world": water_world.duplicate(true)}

func commit() -> bool:
	if storage_path.is_empty() or persistence_blocked:
		return false
	_save()
	return _primary_valid and not persistence_blocked

func detach() -> void:
	# Leave the player's session intact while preventing all future disk writes.
	storage_path = ""
	_primary_valid = false
	_primary_fingerprint = ""
	_backup_fingerprint = ""
	persistence_blocked = false
	last_error = ""
