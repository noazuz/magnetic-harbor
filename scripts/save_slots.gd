extends RefCounted
## Three explicitly selected save files. Slot state is independent of the UI.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Tutorial := preload("res://scripts/tutorial_progress.gd")
const DEFAULT_DIRECTORY := "user://magnetic_harbor_slots"
const SLOT_COUNT := 3
const NO_SLOT := -1
const ACTIVE_FILE := "active.txt"
const MIGRATION_RECEIPT := "legacy-imported.txt"

var directory: String = DEFAULT_DIRECTORY
var active_slot: int = NO_SLOT
var first_run: bool = true
var last_error: String = ""
var _active_ledger: Ledger
var _memory_slots: Dictionary = {}
var _memory: bool = false

func setup(path: String = DEFAULT_DIRECTORY, legacy_path: String = Ledger.DEFAULT_PATH) -> void:
	detach(_active_ledger)
	directory = path
	_memory = path.is_empty()
	_memory_slots.clear()
	last_error = ""
	active_slot = NO_SLOT
	first_run = true
	if _memory:
		return
	first_run = not FileAccess.file_exists(directory.path_join(MIGRATION_RECEIPT)) and not FileAccess.file_exists(directory.path_join(ACTIVE_FILE))
	if not legacy_path.is_empty() and (FileAccess.file_exists(legacy_path) or FileAccess.file_exists(legacy_path + ".bak")):
		first_run = false
	for i in range(SLOT_COUNT):
		if FileAccess.file_exists(_slot_path(i)) or FileAccess.file_exists(_slot_path(i)+".bak") or FileAccess.file_exists(_deleted_path(i)):
			first_run = false
	_migrate_legacy(legacy_path)
	var chosen := _read_active()
	if chosen != NO_SLOT and slot_info(chosen).status == "ready":
		active_slot = chosen

func _is_slot(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT

func _slot_path(index: int) -> String:
	return directory.path_join("slot_%d.json" % (index + 1))

func _deleted_path(index: int) -> String:
	return _slot_path(index) + ".deleted"

func _fail(reason: String) -> void:
	last_error = reason
	push_warning(reason)

func _make_directory() -> bool:
	if DirAccess.dir_exists_absolute(directory):
		return true
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_fail("Cannot create save slot directory")
		return false
	return true

func _publish_text(path: String, content: String) -> bool:
	if not _make_directory():
		return false
	var temp := path + ".tmp-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(temp):
		_fail("Save metadata temporary file already exists")
		return false
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		_fail("Cannot write save metadata")
		return false
	file.store_string(content)
	file.flush()
	var code := file.get_error()
	file.close()
	if code != OK or FileAccess.get_file_as_string(temp) != content:
		DirAccess.remove_absolute(temp)
		_fail("Save metadata could not be verified")
		return false
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		_fail("Cannot publish save metadata")
		return false
	return true

func _ensure_migration_receipt() -> bool:
	var path := directory.path_join(MIGRATION_RECEIPT)
	# Existence is sufficient. Even an unreadable receipt must not enable reimport.
	return FileAccess.file_exists(path) or _publish_text(path, "done\n")

func _read_active() -> int:
	var path := directory.path_join(ACTIVE_FILE)
	if not FileAccess.file_exists(path):
		return NO_SLOT
	var value := FileAccess.get_file_as_string(path).strip_edges()
	if not value.is_valid_int():
		return NO_SLOT
	var chosen := int(value)
	return chosen if _is_slot(chosen) else NO_SLOT

func _store_active(index: int) -> bool:
	return _memory or _publish_text(directory.path_join(ACTIVE_FILE), str(index) + "\n")

func _migrate_legacy(path: String) -> void:
	if path.is_empty() or FileAccess.file_exists(directory.path_join(MIGRATION_RECEIPT)):
		return
	# Never import into a preexisting slot or resurrect a tombstoned one.
	for i in range(SLOT_COUNT):
		if FileAccess.file_exists(_slot_path(i)) or FileAccess.file_exists(_slot_path(i) + ".bak") or FileAccess.file_exists(_deleted_path(i)):
			_ensure_migration_receipt()
			return
	var old := Ledger.new()
	if old.storage_status(path) != "ready":
		return # Preserve invalid or future legacy files. A fresh open writes nothing.
	old.setup(path)
	var copy := Ledger.new()
	copy.setup(_slot_path(0))
	_copy_state(copy, old, old.water_world)
	if not _make_directory() or not copy.commit():
		_fail("Legacy save was preserved but could not be imported")
		return
	# If the process dies between copy and receipt, the existing slot prevents
	# a second copy next time. The source file is never removed or overwritten.
	_ensure_migration_receipt()
	_store_active(0)

func _read_slot(index: int) -> Ledger:
	if _memory:
		return _memory_slots.get(index)
	var candidate := Ledger.new()
	candidate.setup(_slot_path(index))
	return candidate if not candidate.persistence_blocked else null

func _revision(index: int) -> String:
	if _memory:
		var ledger: Ledger = _memory_slots.get(index)
		return "empty" if ledger == null else JSON.stringify(ledger.snapshot(), "", true, true).sha256_text()
	var path := _slot_path(index)
	return "|".join([Ledger.new().file_revision(path), Ledger.new().file_revision(path + ".bak"), Ledger.new().file_revision(_deleted_path(index))])

func slot_info(index: int) -> Dictionary:
	var result := {"status":"empty", "coins":0, "total_quantity":0, "upgrades":{}, "revision":"", "modified":0}
	if not _is_slot(index):
		result.status = "invalid"
		return result
	result.revision = _revision(index)
	if not _memory and FileAccess.file_exists(_deleted_path(index)):
		return result
	var candidate := Ledger.new()
	var status := "ready" if _memory and _memory_slots.has(index) else "empty"
	if not _memory:
		status = candidate.storage_status(_slot_path(index))
	result.status = status
	if status != "ready":
		return result
	var ledger := _read_slot(index)
	if ledger == null:
		result.status = "corrupt"
		return result
	result.coins = ledger.coins
	result.total_quantity = ledger.total_quantity()
	result.upgrades = ledger.upgrades.duplicate()
	if not _memory:
		result.modified = maxi(FileAccess.get_modified_time(_slot_path(index)), FileAccess.get_modified_time(_slot_path(index) + ".bak"))
	return result

func _copy_state(target: Ledger, source: Ledger, world: Dictionary) -> void:
	target.inventory.assign(source.inventory)
	target.coins = source.coins
	target.upgrades = source.upgrades.duplicate(true)
	target.water_world = world.duplicate(true)
	target.tutorial_progress = source.tutorial_progress.duplicate(true)
	target.treasure_recovered = source.treasure_recovered
	target.treasure_quest = source.treasure_quest
	target.treasure_page = source.treasure_page
	target.boat_offer = source.boat_offer
	target.boat_page = source.boat_page
	target.progression.restore(source.progression.snapshot())
	target.orders.restore(source.orders.snapshot())
	target.logbook.restore(source.logbook.snapshot())
	target.cheats = source.cheats.duplicate(true)

func _clone_memory(source: Ledger) -> Ledger:
	var copy := Ledger.new()
	copy.setup("")
	_copy_state(copy, source, source.water_world)
	return copy

func _activate(index: int, ledger: Ledger, saved_to_target: bool = false) -> Ledger:
	if not _store_active(index):
		if saved_to_target:
			first_run = false
			_fail("Slot %d was saved; the current slot was not changed. Saved files remain intact." % (index + 1))
		return null
	if _active_ledger != null and _active_ledger != ledger:
		if _memory and _is_slot(active_slot):
			_memory_slots[active_slot] = _clone_memory(_active_ledger)
		_active_ledger.detach()
	_active_ledger = ledger
	active_slot = index
	first_run = false
	if _memory:
		_memory_slots[index] = ledger
	return ledger

func load_slot(index: int) -> Ledger:
	last_error = ""
	if slot_info(index).status != "ready":
		_fail("Selected slot cannot be loaded")
		return null
	if index == active_slot and _active_ledger != null:
		return _active_ledger
	var chosen := _read_slot(index)
	if chosen == null:
		_fail("Selected slot was changed or is unreadable")
		return null
	return _activate(index, _clone_memory(chosen) if _memory else chosen)

func _clear_deleted_files(index: int) -> bool:
	# A durable tombstone is written before removing either copy. Never touch
	# anything except the exact primary and backup belonging to this slot.
	for path in [_slot_path(index), _slot_path(index) + ".bak"]:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			_fail("Deleted slot still has inaccessible file; retry cleanup")
			return false
	return true

func _prepare_empty(index: int) -> bool:
	if _memory:
		return true
	if not _make_directory() or not _ensure_migration_receipt():
		return false
	var tombstone := _deleted_path(index)
	if FileAccess.file_exists(tombstone):
		if not _clear_deleted_files(index):
			return false
		if DirAccess.remove_absolute(tombstone) != OK:
			_fail("Cannot reuse deleted slot")
			return false
	return true

func new_slot(index: int) -> Ledger:
	last_error = ""
	if slot_info(index).status != "empty":
		_fail("New game requires an empty slot")
		return null
	if not _prepare_empty(index):
		return null
	var ledger := Ledger.new()
	ledger.setup("" if _memory else _slot_path(index))
	ledger.tutorial_progress = Tutorial.fresh()
	if not _memory and not ledger.commit():
		_fail("Could not save new game")
		return null
	return _activate(index, ledger, not _memory)

func save_slot(index: int, source: Ledger, world: Dictionary, confirmed: bool = false, expected_revision: String = "") -> Ledger:
	last_error = ""
	if source == null:
		_fail("No running game to save")
		return null
	var info := slot_info(index)
	if info.status not in ["ready", "empty"]:
		_fail("Protected or invalid save slot")
		return null
	if info.status == "ready" and not confirmed:
		_fail("Replacing an existing slot requires confirmation")
		return null
	if not expected_revision.is_empty() and expected_revision != info.revision:
		_fail("Save slot changed while confirmation was open")
		return null
	if info.status == "empty" and not _prepare_empty(index):
		return null
	# Same active file keeps its original fingerprints, so an external change
	# cannot be silently overwritten by a stale running game.
	if index == active_slot and source == _active_ledger:
		source.water_world = world.duplicate(true)
		if not _memory and not source.commit():
			_fail(source.last_error)
			return null
		return source
	var target := Ledger.new()
	target.setup("" if _memory else _slot_path(index))
	if target.persistence_blocked:
		_fail(target.last_error)
		return null
	_copy_state(target, source, world)
	if not _memory and not target.commit():
		_fail(target.last_error)
		return null
	return _activate(index, target, not _memory)

func delete_slot(index: int, confirmed: bool, expected_revision: String = "") -> bool:
	last_error = ""
	if not confirmed or not _is_slot(index):
		_fail("Deleting a slot requires explicit confirmation")
		return false
	var info := slot_info(index)
	if not expected_revision.is_empty() and expected_revision != info.revision:
		_fail("Save slot changed while confirmation was open")
		return false
	if info.status == "empty":
		return false
	if not _memory:
		if not _ensure_migration_receipt() or not _publish_text(_deleted_path(index), "deleted\n"):
			return false
	if active_slot == index:
		if _active_ledger != null:
			_active_ledger.detach()
		_active_ledger = null
		active_slot = NO_SLOT
		_store_active(NO_SLOT)
	first_run = false
	if _memory:
		_memory_slots.erase(index)
	else:
		_clear_deleted_files(index) # Tombstone remains even if a file is locked.
	return true

func detach(ledger: Ledger) -> Ledger:
	if ledger == null:
		return null
	if ledger == _active_ledger:
		if _memory and _is_slot(active_slot):
			_memory_slots[active_slot] = _clone_memory(ledger)
		_active_ledger = null
		active_slot = NO_SLOT
	ledger.detach()
	return ledger
