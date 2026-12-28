extends RefCounted
## Persistent diver rank. Only successful banked catches award experience.
const MAX_LEVEL := 50
const Catalog = preload("res://scripts/salvage_catalog.gd")
const MetricRules = preload("res://scripts/upgrade_rules.gd")
const DEFAULT_METRIC_RULES = preload("res://balance/upgrade_rules.tres")
# One authoritative per-rank effect in internal physical coordinates.
const MAGNET_PULL_RADIUS_PER_RANK := 3.0
## Share of predator bite damage the line shrugs off per Reinforced Line rank.
const LINE_ARMOR_PER_RANK := 0.2
## The Defense discipline stays hidden until fish first bite through the line and Pasha explains it.
enum DefenseStory { LOCKED, DIALOGUE, UNLOCKED }
const DEFENSE_BRANCH := "defense"
var level: int = 1
var xp: int = 0
var points: int = 0
var total_xp: int = 0
var talents: Dictionary = {}
var defense_story: int = DefenseStory.LOCKED
var defense_page: int = 0

# Distances in player-facing talent descriptions are always meters;
# use the active UpgradeRules conversion instead of raw world coordinates.
static func catalog(rules:MetricRules=null) -> Array[Dictionary]:
	var metric:MetricRules=rules if rules!=null else DEFAULT_METRIC_RULES
	return [
		_node("magnet_pull","Magnetic Reach","Add %s of pickup radius per rank." % metric.distance_text(MAGNET_PULL_RADIUS_PER_RANK),"magnet","Recovery",0,0,3,{},"magnet"),
		_node("sure_grip","Sure Grip","Reduce cargo drag by 20% per rank.","magnet","Recovery",0,1,2,{"magnet_pull":1},"chain"),
		_node("steady_hand","Steady Hand","Steer 10% faster per rank.","magnet","Handling",1,0,3,{},"helm"),
		_node("swift_reel","Swift Reel","Reel 12% faster per rank.","magnet","Recovery",0,2,3,{"sure_grip":1},"winch"),
		_node("wide_sweep","Wide Sweep","Gain 10% pickup radius per rank while returning.","magnet","Handling",1,1,2,{"steady_hand":2},"waves"),
		_node("ironheart","Ironheart","Returning magnet ignores all cargo drag.","magnet","Recovery",0,3,1,{"swift_reel":2},"anchor"),
		_node("deep_breath","Deep Breath","Gain 2 seconds of dive time per rank.","explorer","Endurance",0,0,3,{},"clock"),
		_node("long_line","Long Line","Extend your line by 8% per rank. Chest lock still requires final shop upgrade.","explorer","Endurance",0,1,3,{"deep_breath":1},"rope"),
		_node("calm_descent","Calm Descent","Boost fast-sink thrust by 15% per rank.","explorer","Descent",1,0,2,{},"arrow"),
		_node("return_reserve","Return Reserve","Spend 10% less dive time per rank while returning.","explorer","Endurance",0,2,2,{"long_line":2},"clock"),
		_node("abyss_focus","Abyss Focus","Steer 12% faster per rank below half your cable depth.","explorer","Descent",1,1,2,{"calm_descent":1},"eye"),
		_node("second_wind","Second Wind","Once per dive, gain 3 extra seconds when time expires while returning.","explorer","Endurance",0,3,1,{"return_reserve":1},"compass"),
		_node("fair_trade","Fair Trade","Gain 1 extra coin per sold item, per rank.","merchant","Trade",0,0,3,{},"coin"),
		_node("appraisal","Appraisal","Gain 1 extra coin for deep cargo, per rank.","merchant","Trade",0,1,2,{"fair_trade":1},"lens"),
		_node("cargo_pack","Cargo Pack","Carry 1 extra item per rank.","merchant","Salvage",1,0,2,{},"crate"),
		_node("bulk_dealer","Bulk Dealer","Gain 1 extra coin per rank for every item with base value at least 3.","merchant","Trade",0,2,3,{"appraisal":1},"coins"),
		_node("salvage_scholar","Salvage Scholar","Earn 2 additional XP per banked item, per rank.","merchant","Salvage",1,1,2,{"cargo_pack":1},"book"),
		_node("master_salvor","Master Salvor","Land at least three different types together for 20 bonus XP.","merchant","Salvage",1,2,1,{"salvage_scholar":1},"crown"),
		_node("reinforced_line","Reinforced Line","Fish bites damage your line %d%% less per rank." % roundi(LINE_ARMOR_PER_RANK*100.0),DEFENSE_BRANCH,"Protection",0,0,3,{},"shield"),
		_node("electric_line","Electric Line","Press E to shock attached fish. 32% damage; 8 s recharge.",DEFENSE_BRANCH,"Electric Shock",1,0,1,{},"bolt"),
		_node("high_voltage","High Voltage","Each rank adds 14% shock damage.",DEFENSE_BRANCH,"Electric Shock",1,1,2,{"electric_line":1},"voltage"),
		_node("quick_recharge","Quick Recharge","Reduce shock recharge by 1.5 s per rank.",DEFENSE_BRANCH,"Electric Shock",1,2,2,{"high_voltage":2},"capacitor"),
		_node("storm_breaker","Storm Breaker","Shock adds 20% damage and 0.75 s stun.",DEFENSE_BRANCH,"Electric Shock",1,3,1,{"quick_recharge":1},"storm")
	]

static func _node(id:String, name:String, description:String, branch:String, subtype:String, x:int, y:int, max_rank:int, prerequisites:Dictionary, icon_hint:String) -> Dictionary:
	return {"id":id,"name":name,"description":description,"branch":branch,"subtype":subtype,"position":Vector2(x,y),"max_rank":max_rank,"prerequisites":prerequisites,"icon_hint":icon_hint,"cost":1}

static func threshold(current:int) -> int:
	if current>=MAX_LEVEL: return 0
	return 20+12*(current-1)+roundi(2.0*pow(float(current-1),1.4))

func next_level_xp() -> int:
	return threshold(level)

func rank(id:String) -> int:
	return int(talents.get(id,0))

func talent(id:String,rules:MetricRules=null) -> Dictionary:
	for definition in catalog(rules):
		if definition.id==id: return definition
	return {}

func branch_available(branch:String) -> bool:
	return branch!=DEFENSE_BRANCH or defense_story==DefenseStory.UNLOCKED

func bite_damage_factor() -> float:
	return maxf(0.0,1.0-LINE_ARMOR_PER_RANK*rank("reinforced_line"))

func shock_ready() -> bool:
	return rank("electric_line")>0

func shock_damage() -> float:
	return .32+.14*rank("high_voltage")+.20*rank("storm_breaker")

func shock_recharge() -> float:
	return 8.0-1.5*rank("quick_recharge")

func shock_stun() -> float:
	return 1.35+.75*rank("storm_breaker")

func can_unlock(id:String) -> bool:
	if points<1: return false
	var definition:=talent(id)
	if definition.is_empty() or rank(id)>=int(definition.max_rank) or not branch_available(definition.branch): return false
	for requirement in definition.prerequisites:
		if rank(requirement)<int(definition.prerequisites[requirement]): return false
	return true

func unlock(id:String) -> bool:
	if not can_unlock(id): return false
	talents[id]=rank(id)+1
	points-=1
	return true

func award_xp(amount:int) -> void:
	if amount<=0 or level>=MAX_LEVEL: return
	while amount>0 and level<MAX_LEVEL:
		var take:=mini(amount,next_level_xp()-xp)
		xp+=take
		total_xp+=take
		amount-=take
		if xp>=next_level_xp():
			level+=1
			points+=1
			xp=0

func award_catch(ids:Array[int], treasure:bool=false) -> void:
	var amount:=40 if treasure else 0
	var different:Dictionary={}
	for id in ids:
		if id<0 or id>=Catalog.IDS.size(): continue
		amount+=(12 if id>=Catalog.SCRAP_COUNT else 7)+2*rank("salvage_scholar")
		different[id]=true
	if different.size()>=3 and rank("master_salvor")>0: amount+=20
	award_xp(amount)

func sale_bonus(id:int,base_price:int) -> int:
	return rank("fair_trade")+(rank("appraisal") if id>=Catalog.SCRAP_COUNT else 0)+(rank("bulk_dealer") if base_price>=3 else 0)

func snapshot() -> Dictionary:
	var saved := {"total_xp":total_xp,"talents":talents.duplicate()}
	# Optional field: untouched voyages keep the exact earlier save shape.
	if defense_story!=DefenseStory.LOCKED:
		saved.defense_story=defense_story
		saved.defense_page=defense_page
	return saved

func _whole(value:Variant,limit:int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=0 and value<=limit and floor(float(value))==float(value)

## Validate every persisted talent, point budget and prerequisite. Legacy
## saves without the optional field start at rank one; no retro-awarded XP.
func restore(raw:Variant) -> bool:
	if not raw is Dictionary or not raw.has("total_xp") or not raw.get("talents") is Dictionary: return false
	var value:Variant=raw.total_xp
	if not (value is int or value is float) or not is_finite(float(value)) or float(value)<0 or floor(float(value))!=float(value): return false
	var max_xp:=0
	for i in range(1,MAX_LEVEL): max_xp+=threshold(i)
	if value>max_xp: return false
	var story:Variant=raw.get("defense_story",DefenseStory.LOCKED)
	var page:Variant=raw.get("defense_page",0)
	if not _whole(story,DefenseStory.UNLOCKED) or not _whole(page,1000): return false
	var proposed:Dictionary={}
	var spent:=0
	for id in raw.talents:
		var definition:=talent(str(id))
		var amount:Variant=raw.talents[id]
		if definition.is_empty() or not (amount is int or amount is float) or not is_finite(float(amount)) or amount<1 or floor(float(amount))!=float(amount) or amount>definition.max_rank: return false
		if definition.branch==DEFENSE_BRANCH and int(story)!=DefenseStory.UNLOCKED: return false
		proposed[id]=int(amount)
		spent+=int(amount)
	# R104 allows every previously legal rank without taking away points or
	# rewriting saves. Old Quick Recharge required only Electric Line; its
	# new sequential path requires High Voltage II for any future purchase.
	for id in proposed:
		var requirements:Dictionary=talent(id).prerequisites
		for dependency in requirements:
			if int(proposed.get(dependency,0))>=int(requirements[dependency]):continue
			if id=="quick_recharge" and int(proposed.get("electric_line",0))>=1:continue
			return false
	var rank_level:=1
	var remainder:=int(value)
	while rank_level<MAX_LEVEL and remainder>=threshold(rank_level):
		remainder-=threshold(rank_level)
		rank_level+=1
	if spent>rank_level-1: return false
	level=rank_level
	xp=remainder
	points=level-1-spent
	total_xp=int(value)
	talents=proposed
	defense_story=int(story)
	defense_page=int(page) if defense_story==DefenseStory.DIALOGUE else 0
	return true
