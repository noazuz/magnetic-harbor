extends SceneTree
const Slots := preload("res://scripts/save_slots.gd")
const Ledger := preload("res://scripts/catch_ledger.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func write_text(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(contents)
	file.close()

func cleanup(directory: String) -> void:
	# Only files in our unique test directory and known exact names.
	for name in ["active.txt","legacy-imported.txt","slot_1.json","slot_1.json.bak","slot_1.json.deleted","slot_2.json","slot_2.json.bak","slot_2.json.deleted","slot_3.json","slot_3.json.bak","slot_3.json.deleted"]:
		var path := directory.path_join(name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)

func _run() -> void:
	var base := "user://mh-slots-test-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var old_path := base + "-legacy.json"
	var directory := base + "-slots"
	assert(not DirAccess.dir_exists_absolute(directory) and not FileAccess.file_exists(old_path))
	var manager := Slots.new()
	manager.setup(directory, old_path)
	expect(manager.first_run and manager.active_slot == -1 and not DirAccess.dir_exists_absolute(directory),"Fresh open writes no file")
	expect(manager.slot_info(99).status == "invalid","Index guard")
	var first := manager.new_slot(0)
	expect(first != null and not manager.first_run and manager.active_slot == 0 and manager.slot_info(0).status == "ready","First explicit choice saves active ready slot")
	first.land([0,1,1])
	first.sell_one(1,2)
	first.upgrades.line = 2
	first.save_water_world({"version":1,"site":7})
	# Create a fresh independent second game. First may no longer autosave.
	var second := manager.new_slot(1)
	expect(second != null and second.coins == 0 and second.total_quantity()==0 and manager.active_slot==1,"New slot independent")
	expect(first.storage_path.is_empty(),"Prior ledger detached on switch")
	var slot1_digest := FileAccess.get_sha256(directory.path_join("slot_1.json"))
	first.land([4])
	expect(FileAccess.get_sha256(directory.path_join("slot_1.json"))==slot1_digest,"Stale controller reference cannot autosave")
	second.land([2,3,3])
	expect(manager.slot_info(1).total_quantity==3 and manager.slot_info(0).total_quantity==2,"Slot stocks independent")
	var reopen := Slots.new()
	reopen.setup(directory,old_path)
	expect(reopen.active_slot==1 and not reopen.first_run,"Active selection survives restart")
	var restored := reopen.load_slot(0)
	expect(restored != null and restored.coins==2 and restored.inventory[0]==1 and restored.inventory[1]==1 and restored.upgrade_level("line")==2 and restored.water_world.site==7,"Load restores money, inventory, upgrades and world")
	expect(reopen.active_slot==0 and not reopen.first_run,"Load changes active")
	var before := reopen.slot_info(1)
	expect(reopen.save_slot(1, restored, restored.water_world)==null,"Occupied save requires confirmation")
	expect(reopen.new_slot(1)==null,"New never overwrites existing")
	var external := Ledger.new()
	external.setup(directory.path_join("slot_2.json"))
	external.land([4])
	expect(reopen.save_slot(1,restored,{},true,before.revision)==null,"Revision protects overwrite confirmation")
	var current := reopen.slot_info(1)
	var overwrite := reopen.save_slot(1,restored,{"version":1,"site":9},true,current.revision)
	expect(overwrite != null and reopen.active_slot==1 and overwrite.coins==2 and overwrite.total_quantity()==2 and overwrite.water_world.site==9 and restored.storage_path.is_empty(),"Confirmed save copies entire state into target")
	expect(reopen.slot_info(0).total_quantity==2 and FileAccess.get_sha256(directory.path_join("slot_1.json"))==slot1_digest,"Save-as preserves old slot")
	expect(not reopen.delete_slot(1,false),"No delete without confirmation")
	var slot2_revision: String = reopen.slot_info(1).revision
	expect(reopen.delete_slot(1,true,slot2_revision) and reopen.active_slot==-1 and reopen.slot_info(1).status=="empty" and overwrite.storage_path.is_empty(),"Active delete detaches running ledger and empties exact slot")
	overwrite.land([5])
	expect(not FileAccess.file_exists(directory.path_join("slot_2.json")) and not FileAccess.file_exists(directory.path_join("slot_2.json.bak")),"Detached catch does not recreate a deleted file")
	var after_delete := Slots.new()
	after_delete.setup(directory,old_path)
	expect(after_delete.active_slot==-1 and not after_delete.first_run and after_delete.slot_info(1).status=="empty","Deleted active does not select or recreate other slots on restart")
	var reused := after_delete.new_slot(1)
	expect(reused!=null and reused.total_quantity()==0 and reused.coins==0,"Explicitly reuse a deleted slot")
	reused.land([4])
	write_text(directory.path_join("slot_3.json"), '{"version":99}')
	expect(after_delete.slot_info(2).status=="future" and after_delete.load_slot(2)==null and after_delete.new_slot(2)==null and after_delete.save_slot(2,reused,{},true)==null,"Future slot protected from loading or replacement")
	expect(FileAccess.get_file_as_string(directory.path_join("slot_3.json"))=='{"version":99}',"Future bytes retained")
	# Corrupt primary falls back to a verified prior backup.
	reused.land([0])
	write_text(directory.path_join("slot_2.json"),"{broken")
	var recovery := Slots.new()
	recovery.setup(directory,old_path)
	var fallback := recovery.load_slot(1)
	expect(fallback!=null and fallback.total_quantity()==1 and fallback.inventory[4]==1,"Corrupt primary loads valid backup")
	write_text(directory.path_join("slot_3.json"),"invalid")
	expect(recovery.slot_info(2).status=="corrupt" and recovery.save_slot(2,fallback,{},true)==null,"Unrecoverable slot never overwritten")
	cleanup(directory)
	# Legacy import with real v1 fixture and durable deletion receipt.
	write_text(old_path, '{"version":1,"coins":17,"inventory":{"rusty_nails":2,"torn_boot":0,"crushed_can":0,"bent_fork":1,"tangled_wire":0,"bottle_shard":0}}')
	var legacy_digest := FileAccess.get_sha256(old_path)
	var imported := Slots.new()
	imported.setup(directory,old_path)
	expect(not imported.first_run and imported.active_slot==0 and imported.slot_info(0).status=="ready" and imported.slot_info(0).coins==17 and imported.slot_info(0).total_quantity==3,"Legacy v1 migrated to slot 1 and selected")
	var migrated := imported.load_slot(0)
	expect(migrated!=null and migrated.upgrade_level("spawn")==0 and FileAccess.get_sha256(old_path)==legacy_digest,"Source remains unchanged")
	expect(imported.delete_slot(0,true) and not imported.first_run,"Confirmed delete imported slot")
	var after_legacy_delete := Slots.new()
	after_legacy_delete.setup(directory,old_path)
	expect(after_legacy_delete.active_slot==-1 and not after_legacy_delete.first_run and after_legacy_delete.slot_info(0).status=="empty" and FileAccess.get_sha256(old_path)==legacy_digest,"Unchanged legacy cannot resurrect")
	cleanup(directory)
	DirAccess.remove_absolute(old_path)
	# Simulation mode uses no actual player files and still permits slot actions.
	var memory := Slots.new()
	memory.setup("")
	expect(memory.first_run and memory.active_slot==-1,"Memory mode begins empty")
	var m0 := memory.new_slot(0)
	m0.land([0,0])
	var m1 := memory.new_slot(1)
	expect(m1.total_quantity()==0 and memory.slot_info(0).total_quantity==2,"Memory slot independence")
	m0.land([2])
	expect(memory.slot_info(0).total_quantity==2,"Detached memory ledger cannot mutate prior slot")
	var loaded := memory.load_slot(0)
	expect(loaded.total_quantity()==2 and memory.active_slot==0,"Memory load mirrors disk API")
	expect(memory.delete_slot(0,true) and memory.active_slot==-1 and memory.slot_info(0).status=="empty" and not memory.first_run,"Memory deletion does not reset first-run")
	# Simulate metadata-specific I/O failure: the target ledger is writable,
	# but the active marker path is occupied by a test-owned directory.
	var failure_dir := base + "-metadata-failure"
	var failed_switch := Slots.new()
	failed_switch.setup(failure_dir,"")
	var present := failed_switch.new_slot(0)
	present.land([1,1])
	var marker_path := failure_dir.path_join("active.txt")
	assert(DirAccess.remove_absolute(marker_path)==OK)
	assert(DirAccess.make_dir_absolute(marker_path)==OK)
	var blocked := failed_switch.save_slot(1,present,{"version":1,"site":5})
	expect(blocked==null and failed_switch.active_slot==0 and not present.storage_path.is_empty(),"Metadata-only failure preserves current active pointer")
	var saved_info := failed_switch.slot_info(1)
	expect(saved_info.status=="ready" and saved_info.total_quantity==2 and failed_switch.last_error.contains("Slot 2 was saved") and failed_switch.last_error.contains("current slot was not changed"),"Successful target save but failed activation clearly reported")
	var blocked_new := failed_switch.new_slot(2)
	expect(blocked_new==null and failed_switch.active_slot==0 and failed_switch.slot_info(2).status=="ready" and failed_switch.last_error.contains("Slot 3 was saved"),"New slot survives metadata-only failure with explicit error")
	assert(DirAccess.remove_absolute(marker_path)==OK)
	cleanup(failure_dir)
	# A real v3 legacy backup can be the only readable source; do not lose
	# purchased equipment or the continuous underwater layout during import.
	var backup_dir := base + "-backup-import"
	var backup_legacy := base + "-backup-legacy.json"
	var legacy_v3 := {"version":3,"coins":5,"inventory":{"rusty_nails":0,"torn_boot":0,"crushed_can":0,"bent_fork":0,"tangled_wire":2,"bottle_shard":0},"upgrades":{"line":3,"time":2,"speed":0,"spawn":1},"water_world":{"version":1,"serial":12,"sites":[{"stage":3,"x":200.5,"y":180}]}}
	write_text(backup_legacy+".bak",JSON.stringify(legacy_v3))
	write_text(backup_legacy,"invalid primary")
	var broken_primary_hash := FileAccess.get_sha256(backup_legacy)
	var good_backup_hash := FileAccess.get_sha256(backup_legacy+".bak")
	var backup_manager := Slots.new()
	backup_manager.setup(backup_dir,backup_legacy)
	var preserved := backup_manager.load_slot(0)
	expect(preserved!=null and preserved.coins==5 and preserved.inventory[4]==2 and preserved.total_quantity()==2 and preserved.upgrade_level("line")==3 and preserved.upgrade_level("time")==2 and preserved.upgrade_level("spawn")==1 and preserved.upgrade_level("value")==0,"Migration from valid legacy v3 backup retains all stock, coin and equipment levels")
	expect(preserved.water_world.serial==12 and preserved.water_world.sites[0].x==200.5 and preserved.water_world.sites[0].stage==3,"Migration preserves full underwater layout")
	expect(FileAccess.get_sha256(backup_legacy)==broken_primary_hash and FileAccess.get_sha256(backup_legacy+".bak")==good_backup_hash,"Backup migration leaves both original legacy generations unchanged")
	cleanup(backup_dir)
	DirAccess.remove_absolute(backup_legacy)
	DirAccess.remove_absolute(backup_legacy+".bak")
	print("SAVE_SLOTS ",checks-failures,"/",checks)
	quit(1 if failures else 0)
