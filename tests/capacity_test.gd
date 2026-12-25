extends SceneTree
## Isolated actual controller: capacity checked before holding or triggering sound.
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

func _run() -> void:
	var game = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	game.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	game.save_path = ""
	game.tuning = game.tuning.duplicate(true)
	game.tuning.initial_debris_sites = PackedInt32Array(range(game.tuning.spawn_kinds.size()))
	root.add_child(game)
	game.set_process(false)
	await process_frame
	var rules = game.rules
	expect(rules.valid() and rules.cap("capacity")==6 and rules.effective("capacity",0)==1.0 and rules.effective("capacity",6)==7.0 and rules.price("capacity",0)==5,"Capacity default: six purchases, 1 through 7")
	expect(game.capacity_limit==1,"Fresh game can carry one")
	game.tuning.pickup_radius = 100000.0 # All stock simultaneously inside pickup range.
	var initial: int = game.sfx.fired.pickup
	game._collect()
	expect(game.carry.size()==1 and game.sfx.fired.pickup==initial+1,"Overlapping stock holds exactly one and cues once")
	game._collect()
	expect(game.carry.size()==1 and game.sfx.fired.pickup==initial+1,"Full capacity cannot hold or cue again")
	game._finish(true)
	expect(game.ledger.total_quantity()==1,"One find landed once")
	game.shop_ui.set_open(true)
	game.shop_ui._select_category(game.shop_ui.Category.EQUIPMENT,false)
	game.ledger.coins=4
	expect(not game.buy_upgrade("capacity") and game.ledger.coins==4,"Insufficient funds")
	game.ledger.coins=1000
	for level in range(6):
		var before: int=game.ledger.coins
		var price: int=rules.price("capacity",level)
		expect(game.buy_upgrade("capacity") and game.ledger.coins==before-price and game.capacity_limit==level+2,"Purchase %d charges once and adds one slot"%(level+1))
	var max_cost: int=game.ledger.coins
	expect(not game.buy_upgrade("capacity") and game.ledger.coins==max_cost and game.capacity_limit==7,"Six-level cap rejects further spending")
	game.shop_ui.set_open(false)
	game._collect()
	expect(game.carry.size()==7 and game.sfx.fired.pickup==initial+8,"Seven overlapping finds acquired, no excess cue")
	var unique := {}
	for id in game.carry:
		unique[id]=true
	expect(unique.size()==7,"No duplicate stock IDs")
	game._collect()
	expect(game.carry.size()==7 and game.sfx.fired.pickup==initial+8,"Second full collection remains stable")
	game._finish(true)
	expect(game.ledger.total_quantity()==8,"All seven landed without changing prior stock")
	root.remove_child(game)
	game.free()

	var path := "user://mh-capacity-test-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	assert(not FileAccess.file_exists(path))
	var prior := {"version":4,"coins":100,"inventory":{"rusty_nails":2,"torn_boot":1,"crushed_can":0,"bent_fork":3,"tangled_wire":1,"bottle_shard":1},"upgrades":{"line":3,"time":2,"speed":1,"value":1,"spawn":1},"water_world":{"version":1,"serial":12}}
	var file:=FileAccess.open(path,FileAccess.WRITE)
	assert(file!=null)
	file.store_string(JSON.stringify(prior))
	file.close()
	var checksum:=FileAccess.get_sha256(path)
	var ledger:=Ledger.new()
	ledger.setup(path)
	expect(not ledger.persistence_blocked and ledger.coins==100 and ledger.total_quantity()==8 and ledger.upgrade_level("capacity")==0 and ledger.upgrade_level("value")==1 and ledger.upgrade_level("spawn")==1 and ledger.water_world.serial==12,"v4 migration preserves all previous progress, capacity zero")
	expect(FileAccess.get_sha256(path)==checksum,"Migration read alone never overwrites prior save")
	expect(ledger.buy("capacity",rules) and ledger.coins==95,"v4 player may buy capacity")
	var loaded:=Ledger.new()
	loaded.setup(path)
	expect(not loaded.persistence_blocked and loaded.upgrade_level("capacity")==1 and loaded.upgrade_level("line")==3 and loaded.upgrade_level("value")==1 and loaded.coins==95 and loaded.total_quantity()==8 and loaded.water_world.serial==12,"v5 round trip preserves all progress and the new capacity")
	expect(FileAccess.get_sha256(path+".bak")==checksum,"Original v4 file retained as backup")
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(path+suffix)
	print("CAPACITY_UPGRADE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
