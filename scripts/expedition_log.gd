extends RefCounted
## The voyage's album: discoveries, claimed sets, the boss and the purse with
## money for valuables and streaks. Coins reach the wallet only when collected.
const Catalog = preload("res://scripts/salvage_catalog.gd")
const VALUABLES: Array[String] = ["porcelain_vase","ship_safe","brass_sextant","ship_bell"]
const VALUABLE_NAMES: Array[String] = ["Porcelain vase","Ship's safe","Brass sextant","Ship's bell"]
## Finds of the open sea, in the order of sea_find_models.gd and of the places
## they lie in: four of the temple, five of the sailing ship, three of the
## submarine, three of the copper station and one of the caves.
const OPEN_SEA: Array[String] = ["gold_mask","amphora","bronze_trident","jade_seahorse","ship_wheel","ship_in_bottle","hourglass","spyglass","ship_cannon","diving_helmet","engine_telegraph","periscope","pressure_gauge","gramophone","clockwork_crab","pearl_shell"]
const OPEN_SEA_NAMES: Array[String] = ["Golden mask","Amphora","Bronze trident","Jade seahorse","Ship's wheel","Ship in a bottle","Hourglass","Spyglass","Ship's cannon","Diving helmet","Engine telegraph","Periscope","Pressure gauge","Gramophone","Clockwork crab","Pearl shell"]
const OPEN_SEA_PLACES: Array[int] = [0,0,0,0,1,1,1,1,1,2,2,2,3,3,3,4]
enum Place {TEMPLE, SHIP, SUBMARINE, STATION, CAVES}
const PLACE_NAMES: Array[String] = ["Temple","Sailing ship","Submarine","Copper station","Caves"]
const FISH: Array[String] = ["pike","snapper","angler"]
## Hunters of the open sea, in the order of line_hunter.gd after Ironjaw.
const ROVERS: Array[String] = ["barracuda","swordfish","tiger_shark","hammerhead","viperfish"]
const FIRST_ROVER := 4
const TOOTH := "ironjaw_tooth"
const MAX_COUNT := 1000000
const MAX_PURSE := 1000000000
const SETS := [
	{"id":"scrap","name":"Harbor scrap","reward":"+40 coins","coins":40},
	{"id":"cargo","name":"Lost cargo","reward":"+150 coins","coins":150},
	{"id":"captain","name":"Captain's cabin","reward":"+1 bait per dive","coins":0},
	{"id":"hunters","name":"Line hunters","reward":"+120 coins","coins":120},
	{"id":"relics","name":"Temple and sailing ship","reward":"+400 coins","coins":400},
	{"id":"machines","name":"Machines of the deep","reward":"+400 coins","coins":400},
	{"id":"rovers","name":"Open sea hunters","reward":"+300 coins","coins":300},
	{"id":"legend","name":"Legend of the deep","reward":"+200 coins","coins":200},
]
var found: Dictionary = {}
var claimed: Dictionary = {}
var purse := 0
## Finds of the open sea set aside for an order of Ostap: how many of each ID.
var kept: Dictionary = {}
## Deep dives since the boss was last seen.
var boss_misses := 0
## The tooth has reached the boat; the next location's story starts from here.
var trophy_raised := false

static func entries(set_id: String) -> Array[String]:
	var ids: Array[String] = []
	match set_id:
		"scrap": ids.assign(Catalog.IDS.slice(0,Catalog.SCRAP_COUNT))
		"cargo": ids.assign(Catalog.IDS.slice(Catalog.SCRAP_COUNT))
		"captain": ids.assign(VALUABLES)
		"relics": ids.assign(OPEN_SEA.slice(0,9)+OPEN_SEA.slice(15))
		"machines": ids.assign(OPEN_SEA.slice(9,15))
		"hunters": ids.assign(FISH)
		"rovers": ids.assign(ROVERS)
		"legend": ids.append(TOOTH)
	return ids

static func set_info(set_id: String) -> Dictionary:
	for info in SETS:
		if info.id==set_id: return info
	return {}

static func fish_id(kind: int) -> String:
	if kind<FISH.size(): return FISH[kind]
	return ROVERS[kind-FIRST_ROVER] if kind>=FIRST_ROVER and kind-FIRST_ROVER<ROVERS.size() else ""

func has(id: String) -> bool:
	return found.has(id)

func discover(id: String, count: int=1) -> void:
	found[id]=mini(MAX_COUNT,int(found.get(id,0))+count)

func progress(set_id: String) -> int:
	var count:=0
	for id in entries(set_id): count+=int(has(id))
	return count

func complete(set_id: String) -> bool:
	return progress(set_id)==entries(set_id).size()

func can_claim(set_id: String) -> bool:
	return not set_info(set_id).is_empty() and complete(set_id) and not claimed.has(set_id)

func waiting() -> bool:
	if purse>0: return true
	for info in SETS:
		if can_claim(info.id): return true
	return false

func keep(id: String) -> void:
	kept[id]=int(kept.get(id,0))+1

func hand_over(id: String, count: int) -> void:
	kept[id]=int(kept.get(id,0))-count
	if kept[id]<=0: kept.erase(id)

func add_to_purse(amount: int) -> void:
	purse=mini(MAX_PURSE,purse+maxi(0,amount))

## Voyages that began before the album keep the finds still in their bag.
func recognise(inventory: Array[int]) -> void:
	for i in range(mini(inventory.size(),Catalog.COUNT)):
		if inventory[i]>0 and not has(Catalog.IDS[i]): discover(Catalog.IDS[i],inventory[i])

func snapshot() -> Dictionary:
	return {"found":found.duplicate(),"claimed":claimed.keys(),"purse":purse,"boss_misses":boss_misses,"trophy_raised":trophy_raised,"kept":kept.duplicate()}

## A damaged album entry is dropped; it never makes the voyage unreadable.
func restore(raw: Variant) -> void:
	found.clear()
	claimed.clear()
	kept.clear()
	purse=0
	boss_misses=0
	trophy_raised=false
	if not raw is Dictionary: return
	purse=_count(raw.get("purse"),MAX_PURSE)
	boss_misses=_count(raw.get("boss_misses"),MAX_COUNT)
	var stored: Variant=raw.get("found")
	if stored is Dictionary:
		for info in SETS:
			for id in entries(info.id):
				var count:=_count(stored.get(id),MAX_COUNT)
				if count>0: found[id]=count
	var aside: Variant=raw.get("kept")
	if aside is Dictionary:
		for id in OPEN_SEA:
			var count:=_count(aside.get(id),MAX_COUNT)
			if count>0: kept[id]=count
	trophy_raised=raw.get("trophy_raised") is bool and raw.trophy_raised and has(TOOTH)
	var rewards: Variant=raw.get("claimed")
	if rewards is Array:
		for info in SETS:
			if rewards.has(info.id): claimed[info.id]=true

func _count(value: Variant, limit: int) -> int:
	if not (value is int or value is float) or not is_finite(float(value)) or value<0: return 0
	return mini(int(value),limit)
