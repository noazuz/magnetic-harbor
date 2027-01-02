extends RefCounted
## Inventory, coins and owned upgrades. Stable string IDs keep saves independent of UI order.
## setup() is read-only. A damaged/future save is never silently reset on disk.
const Catalog = preload("res://scripts/salvage_catalog.gd")
const ITEM_IDS: Array[String] = Catalog.IDS
const UpgradeRules := preload("res://scripts/upgrade_rules.gd")
const Tutorial := preload("res://scripts/tutorial_progress.gd")
const SAVE_VERSION: int = 11
const LEGACY_PROGRESSION_VERSION: int = 10
const LEGACY_CARGO_VERSION: int = 9
const Progression = preload("res://scripts/diver_progression.gd")
const Orders = preload("res://scripts/repair_orders.gd")
const Logbook = preload("res://scripts/expedition_log.gd")
const LEGACY_BOAT_VERSION: int = 8
const LEGACY_TREASURE_VERSION: int = 7
enum TreasureQuest { UNCATCHED, DIALOGUE, OPEN_CHEST, MAP_UNLOCKED }
enum BoatOffer { UNSEEN, DIALOGUE, AVAILABLE, OWNED }
const LEGACY_TUTORIAL_VERSION: int = 6
const LEGACY_CAPACITY_IDS: Array[String] = ["line", "time", "speed", "value", "spawn", "capacity"]
const LEGACY_CAPACITY_VERSION: int = 5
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

var inventory: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
var coins: int = 0
var progression := Progression.new()
var orders := Orders.new()
## Album of finds, the collector's purse and the boss trophy.
var logbook := Logbook.new()
var upgrades: Dictionary = _new_upgrade_levels()
## Optional opaque world snapshot. Water simulation owns validation of its fields.
var water_world: Dictionary = {}
## Never apply or replay tutorial stages on older records without metadata.
var tutorial_progress: Dictionary = Tutorial.completed()
## A unique recovered treasure, not part of sellable scrap.
var treasure_recovered := false
var treasure_quest: int = TreasureQuest.UNCATCHED
var treasure_page := 0
## The boat offer is a per-slot transaction, separate from the recovered chest.
var boat_offer: int = BoatOffer.UNSEEN
var boat_page := 0
var storage_path: String = ""
var last_error: String = ""
var persistence_blocked: bool = false

var _primary_fingerprint: String = ""
var _backup_fingerprint: String = ""
var _primary_valid: bool = false

func setup(path: String = DEFAULT_PATH) -> void:
	inventory.resize(ITEM_IDS.size())
	inventory.fill(0)
	coins = 0
	progression = Progression.new()
	orders = Orders.new()
	logbook = Logbook.new()
	upgrades = _new_upgrade_levels()
	water_world = {}
	tutorial_progress = Tutorial.completed()
	treasure_recovered = false
	treasure_quest = TreasureQuest.UNCATCHED
	treasure_page = 0
	boat_offer = BoatOffer.UNSEEN
	boat_page = 0
	cheats = {}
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

func land(ids: Array[int], treasure: bool=false, award_experience:bool=true) -> void:
	var accepted:Array[int]=[]
	var added := 0
	for id in ids:
		if id < 0 or id >= ITEM_IDS.size():
			continue
		if inventory[id] >= MAX_EXACT_INTEGER:
			continue
		inventory[id] += 1
		logbook.discover(ITEM_IDS[id])
		accepted.append(id)
		added += 1
	if added>0:
		Tutorial.increment(tutorial_progress,Tutorial.Stage.CATCH,"banked",added)
	var newly_recovered := treasure and not treasure_recovered
	treasure_recovered = treasure_recovered or treasure
	if newly_recovered:
		treasure_quest = TreasureQuest.DIALOGUE
		treasure_page = 0
	if added>0 or newly_recovered:
		if award_experience: progression.award_catch(accepted,newly_recovered)
		_save()

func sell_one(id: int, unit_price: int) -> bool:
	if persistence_blocked or id < 0 or id >= ITEM_IDS.size():
		return false
	if inventory[id] <= 0 or unit_price <= 0:
		return false
	if unit_price > MAX_EXACT_INTEGER - coins:
		return false
	var before_tutorial:=tutorial_progress.duplicate(true)
	inventory[id]-=1
	coins+=unit_price
	Tutorial.increment(tutorial_progress,Tutorial.Stage.SELL,"sold",1)
	if storage_path.is_empty() or commit():return true
	inventory[id]+=1
	coins-=unit_price
	tutorial_progress=before_tutorial
	return false

## A category quote addresses only its explicit distinct stable IDs.
## All prices are from the same full, upgrade-adjusted catalog.
func category_sale_value(unit_prices:Variant, ids:Array[int]) -> int:
	if not (unit_prices is PackedInt32Array or unit_prices is PackedInt64Array):return 0
	if unit_prices.size()!=ITEM_IDS.size() or inventory.size()!=ITEM_IDS.size():return 0
	if ids.is_empty() or coins<0 or coins>MAX_EXACT_INTEGER or persistence_blocked:return 0
	var gain:int=0
	var seen:Dictionary={}
	for id in ids:
		if id<0 or id>=ITEM_IDS.size() or seen.has(id):return 0
		seen[id]=true
		var quantity:int=inventory[id]
		var price:int=unit_prices[id]
		if quantity<0 or price<=0:return 0
		@warning_ignore("integer_division")
		var affordable_quantity:int=(MAX_EXACT_INTEGER-coins-gain)/price
		if quantity>affordable_quantity:return 0
		gain+=quantity*price
	return gain

func sell_category(unit_prices:Variant, ids:Array[int]) -> int:
	var gain:=category_sale_value(unit_prices,ids)
	if gain==0:return 0
	var before_inventory:Array[int]=inventory.duplicate()
	var before_coins:=coins
	var before_tutorial:=tutorial_progress.duplicate(true)
	var sold_count:=0
	for id in ids:
		sold_count+=inventory[id]
		inventory[id]=0
	coins+=gain
	Tutorial.increment(tutorial_progress,Tutorial.Stage.SELL,"sold",sold_count)
	if storage_path.is_empty() or commit():return gain
	inventory.assign(before_inventory)
	coins=before_coins
	tutorial_progress=before_tutorial
	return 0

func all_sale_value(unit_prices:Variant) -> int:
	return category_sale_value(unit_prices,Catalog.all_indices())

func sell_all(unit_prices:Variant) -> int:
	return sell_category(unit_prices,Catalog.all_indices())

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

## Durable per-slot entitlement. A map/boat purchase alone is not a visit;
## returning home retains the other-region snapshot, as does ordinary reload.
func deepwater_unlocked()->bool:
	if treasure_quest!=TreasureQuest.MAP_UNLOCKED or boat_offer!=BoatOffer.OWNED:return false
	var others:Variant=water_world.get("other_regions",{})
	return water_world.get("region")=="wreckwater" or (others is Dictionary and others.get("wreckwater") is Dictionary)

func can_buy(id: String, rules: UpgradeRules) -> bool:
	if rules == null or not id in UpgradeRules.IDS or persistence_blocked:
		return false
	var level := upgrade_level(id)
	var unlocked:=deepwater_unlocked()
	var cost := rules.price(id, level,unlocked)
	return level < rules.cap(id,unlocked) and level < UpgradeRules.MAX_STORED_LEVEL and cost > 0 and cost <= coins

func buy(id: String, rules: UpgradeRules) -> bool:
	if not can_buy(id, rules):
		return false
	var level := upgrade_level(id)
	var cost := rules.price(id, level,deepwater_unlocked())
	var previous_tutorial:=tutorial_progress.duplicate(true)
	# One saved transaction, with rollback if publication fails.
	coins -= cost
	upgrades[id] = level + 1
	Tutorial.increment(tutorial_progress,Tutorial.Stage.BUY,"bought",1)
	if storage_path.is_empty() or commit():return true
	coins+=cost
	upgrades[id]=level
	tutorial_progress=previous_tutorial
	return false

## Page/stage changes use the same fingerprinted atomic ledger transaction.
# --- Developer cheats -------------------------------------------------------
# Every cheat is an ordinary saved transaction plus a record of what it changed.
# "base" is a complete copy of this save from before the first cheat. Both live
# inside the slot's own file, so they follow copies, deletion and restarts.
const DEBUG_FINDS := 10
const DEBUG_LEVELS := 5
## {"time": unix seconds, "base": save record, "log": [entries]} or empty.
var cheats: Dictionary = {}

func cheat_log() -> Array:
	return cheats.get("log",[])

func has_save_point() -> bool:
	return cheats.has("base")

func cheat_active(id: String) -> bool:
	for entry in cheat_log():
		if entry.id==id: return true
	return false

func debug_upgrades_maxed(rules: UpgradeRules) -> bool:
	for id in UpgradeRules.IDS:
		if upgrade_level(id)<rules.cap(id,deepwater_unlocked()): return false
	return true

func debug_talents_maxed() -> bool:
	for definition in Progression.catalog():
		if progression.rank(definition.id)<int(definition.max_rank): return false
	return true

## Runs a change and publishes it, or puts every field back as it was.
func _debug_transaction(world: Dictionary, change: Callable) -> bool:
	if not OS.is_debug_build() or persistence_blocked: return false
	var before:=snapshot()
	water_world=world.duplicate(true)
	if change.call() and (storage_path.is_empty() or commit()): return true
	_reinstate(before)
	return false

func _reinstate(before: Dictionary) -> void:
	inventory.assign(before.inventory)
	coins=before.coins
	upgrades=before.upgrades
	water_world=before.water_world
	_restore_story(before)
	progression.restore(before.progression)
	logbook.restore(before.expedition)
	cheats=before.cheats

func _story() -> Dictionary:
	return {"tutorial_progress":tutorial_progress.duplicate(true),"treasure_recovered":treasure_recovered,"treasure_quest":treasure_quest,"treasure_page":treasure_page,"boat_offer":boat_offer,"boat_page":boat_page,"orders":orders.snapshot()}

func _restore_story(story: Dictionary) -> void:
	tutorial_progress=Tutorial.normalized(story.tutorial_progress)
	treasure_recovered=story.treasure_recovered
	treasure_quest=int(story.treasure_quest)
	treasure_page=int(story.treasure_page)
	boat_offer=int(story.boat_offer)
	boat_page=int(story.boat_page)
	orders.restore(story.orders)

func _remember_save_point(world: Dictionary) -> void:
	var record:=_record()
	record.erase("cheats")
	record.water_world=world.duplicate(true)
	cheats={"time":int(Time.get_unix_time_from_system()),"base":record,"log":[]}

func debug_ensure_save_point(world: Dictionary) -> bool:
	if has_save_point(): return true
	return debug_new_save_point(world)

func debug_new_save_point(world: Dictionary) -> bool:
	return _debug_transaction(world,func() -> bool:
		_remember_save_point(world)
		return true)

func debug_restore_save_point() -> bool:
	if not has_save_point(): return false
	var record:=_read_record(cheats.base)
	if record.status!="valid": return false
	return _debug_transaction({},func() -> bool:
		_apply(record)
		return true)

func debug_cheat(id: String, rules: UpgradeRules, order_tuning: Orders.Tuning, world: Dictionary) -> bool:
	return _debug_transaction(world,func() -> bool:
		if not has_save_point(): _remember_save_point(world)
		var entry:=_perform_cheat(id,rules,order_tuning)
		if entry.is_empty(): return false
		entry.id=id
		# Raising an already raised value again keeps the original "before".
		if not cheat_active(id) or not id in ["upgrades","talents"]: cheats.log.append(entry)
		return true)

func _perform_cheat(id: String, rules: UpgradeRules, order_tuning: Orders.Tuning) -> Dictionary:
	match id:
		"coins_1000","coins_100000":
			var gain:=mini(int(id.trim_prefix("coins_")),MAX_EXACT_INTEGER-coins)
			coins+=gain
			return {"label":"+1,000 coins" if id=="coins_1000" else "+100,000 coins","coins":gain}
		"finds":
			var added:={}
			for i in range(ITEM_IDS.size()):
				var amount:=mini(DEBUG_FINDS,MAX_EXACT_INTEGER-inventory[i])
				inventory[i]+=amount
				added[ITEM_IDS[i]]=amount
			return {"label":"+%d of every find" % DEBUG_FINDS,"finds":added}
		"upgrades":
			var before:=upgrades.duplicate()
			for key in UpgradeRules.IDS: upgrades[key]=maxi(upgrade_level(key),rules.cap(key,deepwater_unlocked()))
			return {"label":"Max upgrades","group":"upgrades","before":before}
		"levels":
			var before:=progression.snapshot()
			for i in range(DEBUG_LEVELS): progression.award_xp(progression.next_level_xp()-progression.xp)
			return {"label":"+%d levels" % DEBUG_LEVELS,"group":"progress","before":before,"after_xp":progression.total_xp}
		"talents":
			var before:=progression.snapshot()
			var ranks:={}
			for definition in Progression.catalog(): ranks[definition.id]=int(definition.max_rank)
			var maximum:=0
			for level in range(1,Progression.MAX_LEVEL): maximum+=Progression.threshold(level)
			if not progression.restore({"total_xp":maximum,"talents":ranks,"defense_story":Progression.DefenseStory.UNLOCKED}): return {}
			return {"label":"All talents","group":"progress","before":before,"after_xp":maximum}
		"tutorial":
			var before:=_story()
			_finish_tutorial()
			return {"label":"Tutorial skipped","group":"story","before":before}
		"unlock":
			var before:=_story()
			_finish_tutorial()
			treasure_recovered=true
			treasure_quest=TreasureQuest.MAP_UNLOCKED
			treasure_page=0
			boat_offer=BoatOffer.OWNED
			boat_page=0
			orders.intro=Orders.Intro.OPEN
			orders.page=0
			orders.fill(order_tuning,deepwater_unlocked())
			return {"label":"Everything unlocked","group":"story","before":before}
	return {}

func _finish_tutorial() -> void:
	var state:=tutorial_progress.duplicate(true)
	state.stage=Tutorial.Stage.COMPLETE
	state.page=0
	tutorial_progress=Tutorial.normalized(state)

## Would undoing this entry take the boat away?
func cheat_undo_story(index: int) -> Dictionary:
	var log:=cheat_log()
	if index<0 or index>=log.size() or log[index].get("group","")!="story": return {}
	return log[index].before

## Takes back one cheat and keeps everything earned besides it. Later cheats
## that built on the same values are taken back together with it.
func debug_undo(index: int, world: Dictionary) -> bool:
	if index<0 or index>=cheat_log().size(): return false
	return _debug_transaction(world,func() -> bool: return _undo_entry(index))

func debug_undo_all(world: Dictionary) -> bool:
	return _debug_transaction(world,func() -> bool:
		while not cheat_log().is_empty():
			if not _undo_entry(cheat_log().size()-1): return false
		return true)

func _undo_entry(index: int) -> bool:
	var log: Array=cheats.log
	var entry: Dictionary=log[index]
	var group:=String(entry.get("group",""))
	coins=maxi(0,coins-int(entry.get("coins",0)))
	var added: Dictionary=entry.get("finds",{})
	for key in added:
		var id:=ITEM_IDS.find(String(key))
		if id>=0: inventory[id]=maxi(0,inventory[id]-int(added[key]))
	match group:
		"upgrades":
			for key in UpgradeRules.IDS: upgrades[key]=int(entry.before.get(key,0))
		"progress":
			var before: Dictionary=entry.before.duplicate(true)
			# Honest experience gained after the newest boost stays.
			var newest:=entry
			for later in log:
				if later.get("group","")==group: newest=later
			var ceiling:=0
			for level in range(1,Progression.MAX_LEVEL): ceiling+=Progression.threshold(level)
			before.total_xp=mini(ceiling,int(before.total_xp)+maxi(0,progression.total_xp-int(newest.after_xp)))
			if not progression.restore(before): return false
		"story":
			_restore_story(entry.before)
	for i in range(log.size()-1,index,-1):
		if not group.is_empty() and log[i].get("group","")==group: log.remove_at(i)
	log.remove_at(index)
	return true

## A damaged cheat record must never make the voyage itself unreadable.
func _read_cheats(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.get("base") is Dictionary or not raw.get("log") is Array or not _valid_count(raw.get("time")): return {}
	if raw.base.has("cheats") or _read_record(raw.base).status!="valid": return {}
	var log: Array=[]
	for entry in raw.log:
		if entry is Dictionary and entry.get("id") is String and entry.get("label") is String and _valid_entry(entry): log.append(entry.duplicate(true))
	return {"time":int(raw.time),"base":raw.base.duplicate(true),"log":log}

func _valid_entry(entry: Dictionary) -> bool:
	if not _valid_count(entry.get("coins",0)) or not entry.get("finds",{}) is Dictionary: return false
	for amount in entry.get("finds",{}).values():
		if not _valid_count(amount): return false
	match entry.get("group",""):
		"": return true
		"upgrades":
			if not entry.get("before") is Dictionary: return false
			for level in entry.before.values():
				if not _valid_count(level): return false
			return true
		"progress":
			return _valid_count(entry.get("after_xp")) and Progression.new().restore(entry.get("before"))
		"story":
			var before: Variant=entry.get("before")
			if not before is Dictionary or not before.get("tutorial_progress") is Dictionary or not before.get("treasure_recovered") is bool or not before.has("orders"): return false
			for key in ["treasure_quest","treasure_page","boat_offer","boat_page"]:
				if not _valid_count(before.get(key)): return false
			return true
	return false

func save_tutorial(state: Dictionary) -> void:
	var normalized := Tutorial.normalized(state)
	if normalized==tutorial_progress:
		return
	tutorial_progress=normalized
	_save()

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
	return _read_record(parse.data)

func _read_record(data: Variant) -> Dictionary:
	if not data is Dictionary or not _valid_count(data.get("version")):
		return {"status": "invalid"}
	if int(data.version) > SAVE_VERSION:
		return {"status": "future"}
	if int(data.version) not in [LEGACY_SAVE_VERSION, LEGACY_UPGRADE_VERSION, LEGACY_WORLD_VERSION, LEGACY_VALUE_VERSION, LEGACY_CAPACITY_VERSION, LEGACY_TUTORIAL_VERSION, LEGACY_TREASURE_VERSION, LEGACY_BOAT_VERSION, LEGACY_CARGO_VERSION, LEGACY_PROGRESSION_VERSION, SAVE_VERSION]:
		return {"status": "invalid"}
	if not _valid_count(data.get("coins")) or not data.get("inventory") is Dictionary:
		return {"status": "invalid"}
	var found: Dictionary = data.inventory
	var stored_count:=Catalog.SCRAP_COUNT if int(data.version)<LEGACY_CARGO_VERSION else ITEM_IDS.size()
	if found.size()!=stored_count:
		return {"status":"invalid"}
	var quantities:Array[int]=[]
	for i in range(ITEM_IDS.size()):
		if i>=stored_count:
			quantities.append(0)
			continue
		var key:=ITEM_IDS[i]
		if not _valid_count(found.get(key)):
			return {"status":"invalid"}
		quantities.append(int(found[key]))
	var levels := _new_upgrade_levels()
	if int(data.version) >= LEGACY_UPGRADE_VERSION:
		if not data.get("upgrades") is Dictionary:
			return {"status": "invalid"}
		var owned: Dictionary = data.upgrades
		var stored_ids := UpgradeRules.IDS if int(data.version)>=SAVE_VERSION else UpgradeRules.BASE_IDS
		if int(data.version) == LEGACY_UPGRADE_VERSION:
			stored_ids = LEGACY_UPGRADE_IDS
		elif int(data.version) == LEGACY_WORLD_VERSION:
			stored_ids = LEGACY_WORLD_IDS
		elif int(data.version) == LEGACY_VALUE_VERSION:
			stored_ids = LEGACY_VALUE_IDS
		elif int(data.version) in [LEGACY_CAPACITY_VERSION, LEGACY_TUTORIAL_VERSION]:
			stored_ids = LEGACY_CAPACITY_IDS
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
	var recovered: Variant = data.get("treasure_recovered", false)
	if not recovered is bool:
		return {"status": "invalid"}
	var quest: int = TreasureQuest.DIALOGUE if recovered else TreasureQuest.UNCATCHED
	var page: int = 0
	if int(data.version) >= LEGACY_BOAT_VERSION:
		var saved_quest: Variant = data.get("treasure_quest")
		var saved_page: Variant = data.get("treasure_page")
		if not _valid_count(saved_quest) or not _valid_count(saved_page):
			return {"status":"invalid"}
		quest=int(saved_quest)
		page=int(saved_page)
		if quest<TreasureQuest.UNCATCHED or quest>TreasureQuest.MAP_UNLOCKED or recovered!=(quest!=TreasureQuest.UNCATCHED):
			return {"status":"invalid"}
		if quest!=TreasureQuest.DIALOGUE: page=0
	var offer: int = BoatOffer.UNSEEN
	var offer_page: int = 0
	if data.has("boat_offer") or data.has("boat_page"):
		if not _valid_count(data.get("boat_offer")) or not _valid_count(data.get("boat_page")):
			return {"status":"invalid"}
		offer=int(data.boat_offer)
		offer_page=int(data.boat_page)
		if offer<BoatOffer.UNSEEN or offer>BoatOffer.OWNED or (offer!=BoatOffer.UNSEEN and quest!=TreasureQuest.MAP_UNLOCKED):
			return {"status":"invalid"}
		if offer!=BoatOffer.DIALOGUE: offer_page=0
	elif quest==TreasureQuest.MAP_UNLOCKED:
		# R34 allowed travel without a purchase. Grandfather a genuinely visited
		# Wreckwater slot, including one that returned to harbor. Never retro-charge.
		var other_regions: Variant=snapshot.get("other_regions",{})
		if snapshot.get("region")=="wreckwater" or (other_regions is Dictionary and other_regions.get("wreckwater") is Dictionary):
			offer=BoatOffer.OWNED
	var loaded_progression:=Progression.new()
	if int(data.version)>=LEGACY_PROGRESSION_VERSION and not loaded_progression.restore(data.get("progression")):
		return {"status":"invalid"}
	# Older saves migrate by read; normal atomic publication keeps the backup.
	return {"status": "valid", "coins": int(data.coins), "quantities": quantities, "levels": levels, "water_world": snapshot, "tutorial_progress": Tutorial.normalized(data.get("tutorial_progress")), "treasure_recovered": recovered, "treasure_quest": quest, "treasure_page": page, "boat_offer": offer, "boat_page": offer_page, "progression": loaded_progression.snapshot(), "orders": data.get("orders"), "expedition": data.get("expedition"), "cheats": _read_cheats(data.get("cheats"))}

func _apply(data: Dictionary) -> void:
	inventory.assign(data.quantities)
	coins = data.coins
	upgrades = data.levels.duplicate()
	water_world = data.water_world.duplicate(true)
	tutorial_progress = data.tutorial_progress.duplicate(true)
	treasure_recovered = data.treasure_recovered
	treasure_quest = data.treasure_quest
	treasure_page = data.treasure_page
	boat_offer = data.boat_offer
	boat_page = data.boat_page
	progression.restore(data.progression)
	orders.restore(data.orders)
	logbook.restore(data.expedition)
	logbook.recognise(inventory)
	cheats = data.cheats.duplicate(true)
	_complete_tutorial_for_unlocked_map()

func _encode() -> String:
	return JSON.stringify(_record(), "  ") + "\n"

func _record() -> Dictionary:
	var quantities := {}
	for i in ITEM_IDS.size():
		quantities[ITEM_IDS[i]] = inventory[i]
	var record := {"version": SAVE_VERSION, "coins": coins, "inventory": quantities, "upgrades": upgrades, "water_world": water_world, "tutorial_progress": tutorial_progress, "treasure_recovered": treasure_recovered, "treasure_quest": treasure_quest, "treasure_page": treasure_page, "boat_offer": boat_offer, "boat_page": boat_page, "progression": progression.snapshot(), "orders": orders.snapshot(), "expedition": logbook.snapshot()}
	# Voyages that never used a cheat keep the exact ordinary save shape.
	if not cheats.is_empty(): record.cheats = cheats.duplicate(true)
	return record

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
	return {"coins": coins, "inventory": inventory.duplicate(), "upgrades": upgrades.duplicate(true), "water_world": water_world.duplicate(true), "tutorial_progress": tutorial_progress.duplicate(true), "treasure_recovered": treasure_recovered, "treasure_quest": treasure_quest, "treasure_page": treasure_page, "boat_offer": boat_offer, "boat_page": boat_page, "progression": progression.snapshot(), "orders": orders.snapshot(), "expedition": logbook.snapshot(), "cheats": cheats.duplicate(true)}

## This talent becomes available only after the durable first Wreckwater visit.
func talent_available(id:String) -> bool:
	return id!="long_line" or deepwater_unlocked()

func unlock_talent(id:String) -> bool:
	if persistence_blocked or not talent_available(id): return false
	var before:=progression.snapshot()
	if not progression.unlock(id): return false
	if storage_path.is_empty() or commit(): return true
	progression.restore(before)
	return false

## Hidden -> Pasha's briefing (resumes at its saved page) -> open discipline.
func advance_defense_story(next: int, page: int, world: Dictionary) -> bool:
	var stage:=progression.defense_story
	var next_page:=next==stage and next==Progression.DefenseStory.DIALOGUE and page>progression.defense_page
	if persistence_blocked or next>Progression.DefenseStory.UNLOCKED or not (next==stage+1 or next_page): return false
	var before:=progression.snapshot()
	var previous_world:=water_world
	progression.defense_story=next
	progression.defense_page=maxi(0,page) if next==Progression.DefenseStory.DIALOGUE else 0
	water_world=world.duplicate(true)
	if storage_path.is_empty() or commit(): return true
	progression.restore(before)
	water_world=previous_world
	return false

## Unknown -> Ostap's introduction (resumes at its saved page) -> open board.
func advance_orders_intro(next: int, page: int, tuning: Orders.Tuning, world: Dictionary) -> bool:
	var next_page:=next==orders.intro and next==Orders.Intro.DIALOGUE and page>orders.page
	if persistence_blocked or next>Orders.Intro.OPEN or not (next==orders.intro+1 or next_page): return false
	var before:=orders.snapshot()
	var previous_world:=water_world
	orders.intro=next
	orders.page=maxi(0,page) if next==Orders.Intro.DIALOGUE else 0
	if next==Orders.Intro.OPEN: orders.fill(tuning,deepwater_unlocked())
	water_world=world.duplicate(true)
	if storage_path.is_empty() or commit(): return true
	orders.restore(before)
	water_world=previous_world
	return false

## The bag and, after it, the open sea finds set aside for the board.
func order_stock() -> Array[int]:
	var stock: Array[int]=inventory.duplicate()
	for id in Logbook.OPEN_SEA: stock.append(int(logbook.kept.get(id,0)))
	return stock

## Items, payment, experience and the next order form one saved transaction.
func fill_order(index: int, reward: int, xp: int, tuning: Orders.Tuning, world: Dictionary) -> bool:
	if persistence_blocked or reward<=0 or reward>MAX_EXACT_INTEGER-coins or not orders.can_fill(index,order_stock()): return false
	var before:=snapshot()
	for line in orders.board[index]:
		if Orders.is_find(line.x): logbook.hand_over(Orders.item_id(line.x),line.y)
		else: inventory[line.x]-=line.y
	coins+=reward
	progression.award_xp(xp)
	orders.completed=mini(Orders.MAX_COMPLETED,orders.completed+1)
	orders.replace(index,tuning,deepwater_unlocked())
	water_world=world.duplicate(true)
	if storage_path.is_empty() or commit(): return true
	inventory.assign(before.inventory)
	coins=before.coins
	progression.restore(before.progression)
	orders.restore(before.orders)
	logbook.restore(before.expedition)
	water_world=before.water_world
	return false

## The purse and an album reward reach the wallet as one saved transaction.
func _pay_from_log(coins_gained: int, world: Dictionary, change: Callable) -> bool:
	if persistence_blocked or coins_gained>MAX_EXACT_INTEGER-coins: return false
	var before:=snapshot()
	coins+=coins_gained
	change.call()
	water_world=world.duplicate(true)
	if storage_path.is_empty() or commit(): return true
	coins=before.coins
	logbook.restore(before.expedition)
	water_world=before.water_world
	return false

func collect_purse(world: Dictionary) -> int:
	var amount:=logbook.purse
	return amount if amount>0 and _pay_from_log(amount,world,func(): logbook.purse=0) else 0

func claim_set(set_id: String, world: Dictionary) -> bool:
	return logbook.can_claim(set_id) and _pay_from_log(int(Logbook.set_info(set_id).coins),world,func(): logbook.claimed[set_id]=true)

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

## A chest quest advances monotonically, independently from tutorial and stock.
func advance_treasure_quest(next: int, page: int=0) -> bool:
	if not treasure_recovered or next<TreasureQuest.DIALOGUE or next>TreasureQuest.MAP_UNLOCKED:
		return false
	if next<treasure_quest or next>treasure_quest+1:
		return false
	if next==treasure_quest and (next!=TreasureQuest.DIALOGUE or page<treasure_page):
		return false
	treasure_quest=next
	treasure_page=maxi(0,page) if next==TreasureQuest.DIALOGUE else 0
	_complete_tutorial_for_unlocked_map()
	_save()
	return true

## A completed chart can only be reached after the tutorial. Reconcile
## older inconsistent metadata without discarding counters or affecting
## ordinary new/unfinished slots or a merely banked chest.
func _complete_tutorial_for_unlocked_map() -> void:
	if treasure_recovered and treasure_quest==TreasureQuest.MAP_UNLOCKED and int(tutorial_progress.stage)<Tutorial.Stage.COMPLETE:
		tutorial_progress.stage=Tutorial.Stage.COMPLETE
		tutorial_progress.page=0


## All three offer advances and the one-time payment use the same atomic save.
## A file conflict must never debit coins or grant travel.
func _commit_boat_offer(next: int, page: int, price: int, world: Dictionary) -> bool:
	if persistence_blocked or treasure_quest!=TreasureQuest.MAP_UNLOCKED:
		return false
	var previous_offer:=boat_offer
	var previous_page:=boat_page
	var previous_coins:=coins
	var previous_world:=water_world
	boat_offer=next
	boat_page=maxi(0,page) if next==BoatOffer.DIALOGUE else 0
	coins-=price
	water_world=world.duplicate(true)
	if storage_path.is_empty() or commit():
		return true
	boat_offer=previous_offer
	boat_page=previous_page
	coins=previous_coins
	water_world=previous_world
	return false

func begin_boat_offer(world: Dictionary) -> bool:
	return boat_offer==BoatOffer.UNSEEN and _commit_boat_offer(BoatOffer.DIALOGUE,0,0,world)

func advance_boat_offer(page: int, world: Dictionary) -> bool:
	return boat_offer==BoatOffer.DIALOGUE and page>boat_page and _commit_boat_offer(BoatOffer.DIALOGUE,page,0,world)

func finish_boat_offer(world: Dictionary) -> bool:
	return boat_offer==BoatOffer.DIALOGUE and _commit_boat_offer(BoatOffer.AVAILABLE,0,0,world)

func can_buy_boat(price: int) -> bool:
	return treasure_quest==TreasureQuest.MAP_UNLOCKED and boat_offer==BoatOffer.AVAILABLE and not persistence_blocked and price>0 and coins>=price

func buy_boat(price: int, world: Dictionary) -> bool:
	return can_buy_boat(price) and _commit_boat_offer(BoatOffer.OWNED,0,price,world)
