@tool
extends Resource
## All shop progression values are configured in balance/upgrade_rules.tres.
## Levels start at zero. Price is the cost of the NEXT level.
const LINE: String = "line"
const TIME: String = "time"
const SPEED: String = "speed"
const SPAWN: String = "spawn"
const VALUE: String = "value"
const CAPACITY: String = "capacity"
const REEL: String = "reel"
const BALLAST: String = "ballast"
const PRESSURE: String = "pressure"
const FLUX: String = "flux"
const BASE_IDS: Array[String] = [LINE, TIME, SPEED, VALUE, SPAWN, CAPACITY, REEL]
const DEEP_IDS: Array[String] = [BALLAST, PRESSURE, FLUX]
const IDS: Array[String] = [LINE, TIME, SPEED, VALUE, SPAWN, CAPACITY, REEL, BALLAST, PRESSURE, FLUX]
const MAX_VALUE_MULTIPLIER: int = 1000000
## JSON stores numbers as doubles: preserve exact integers in every save.
const MAX_STORED_LEVEL: int = 9007199254740991
## PackedInt32 sale prices × multiplier must remain exact within the wallet.
const MAX_TOTAL_VALUE_MULTIPLIER: int = 4194304
const MAX_PRICE: int = 9007199254740991
# Prevent unreasonable/infinite world-space movement or durations from edited resources.
const MAX_EFFECTIVE_VALUE: float = 1000000.0
const MIN_LINE_LENGTH: float = 30.0

@export_group("Одиниці відстані")
## 0,05 м/пкс: 160 пікселів = 8 м. Відображення не змінює фізику або збереження.
@export_range(0.005,0.20,0.001,"suffix:м/пкс") var метрів_на_піксель: float = 0.05

func meters(world_distance: float) -> float:
	return world_distance * метрів_на_піксель

## Player-facing distance formatter. Internal world coordinates remain
## unchanged. Talents must use this rather than printing raw world units.
func distance_text(world_distance: float) -> String:
	var value:=meters(world_distance)
	var precision:=3
	# A small non-zero effect must never display as zero after conversion.
	while value!=0.0 and round(absf(value)*pow(10.0,precision))==0.0 and precision<12:
		precision+=1
	var display:=String.num(value,precision)
	if display.contains("."):
		display=display.rstrip("0").rstrip(".")
	return "%s m" % display

func world_units(distance_m: float) -> float:
	return distance_m / maxf(метрів_на_піксель, 0.005)

@export_group("Волосінь")
@export_storage var line_base: float = 160.0
## Початкова величина (довжина волосіні), одиниця вимірювання: метри.
@export_custom(PROPERTY_HINT_RANGE, "0.001,100000.0,0.001,or_greater,suffix:м", PROPERTY_USAGE_EDITOR) var початкове_значення_волосіні: float:
	get: return meters(line_base)
	set(value):
		line_base = world_units(value)
		emit_changed()

@export_storage var line_increment: float = 45.0
## Додаток за кожен рівень покращення (метри).
@export_custom(PROPERTY_HINT_RANGE, "0.001,100000.0,0.001,or_greater,suffix:м", PROPERTY_USAGE_EDITOR) var приріст_волосіні: float:
	get: return meters(line_increment)
	set(value):
		line_increment = world_units(value)
		emit_changed()

@export_storage var line_cap: int = 3
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10,1,or_greater", PROPERTY_USAGE_EDITOR) var максимальний_рівень_волосіні: int:
	get: return clampi(line_cap, 0, MAX_STORED_LEVEL)
	set(value):
		line_cap = clampi(value, 0, MAX_STORED_LEVEL)
		emit_changed()

@export_storage var line_first_price: int = 3
## Ціна першого рівня покращення в монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_волосіні: int:
	get: return line_first_price
	set(value):
		line_first_price = value
		emit_changed()

@export_storage var line_price_growth: float = 1.65
## Множник ціни для кожного наступного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_зростання_ціни_волосіні: float:
	get: return line_price_growth
	set(value):
		line_price_growth = value
		emit_changed()


@export_group("Час занурення")
@export_storage var time_base: float = 6.0
## Початкова величина (час занурення), одиниця вимірювання: секунди.
@export_custom(PROPERTY_HINT_RANGE, "0.01,1000000.0,0.01", PROPERTY_USAGE_EDITOR) var початкове_значення_часу: float:
	get: return time_base
	set(value):
		time_base = value
		emit_changed()

@export_storage var time_increment: float = 3.0
## Додаток за кожен рівень покращення (секунди).
@export_custom(PROPERTY_HINT_RANGE, "0.01,1000000.0,0.01", PROPERTY_USAGE_EDITOR) var приріст_часу: float:
	get: return time_increment
	set(value):
		time_increment = value
		emit_changed()

@export_storage var time_cap: int = 3
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10,1,or_greater", PROPERTY_USAGE_EDITOR) var максимальний_рівень_часу: int:
	get: return clampi(time_cap, 0, MAX_STORED_LEVEL)
	set(value):
		time_cap = clampi(value, 0, MAX_STORED_LEVEL)
		emit_changed()

@export_storage var time_first_price: int = 4
## Ціна першого рівня покращення в монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_часу: int:
	get: return time_first_price
	set(value):
		time_first_price = value
		emit_changed()

@export_storage var time_price_growth: float = 1.65
## Множник ціни для кожного наступного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_зростання_ціни_часу: float:
	get: return time_price_growth
	set(value):
		time_price_growth = value
		emit_changed()


@export_group("Горизонтальна швидкість")
@export_storage var speed_base: float = 86.0
## Початкова величина (горизонтальна швидкість), одиниця вимірювання: метрів за секунду.
@export_custom(PROPERTY_HINT_RANGE, "0.001,100000.0,0.001,or_greater,suffix:м/с", PROPERTY_USAGE_EDITOR) var початкове_значення_швидкості: float:
	get: return meters(speed_base)
	set(value):
		speed_base = world_units(value)
		emit_changed()

@export_storage var speed_increment: float = 12.0
## Додаток за кожен рівень покращення (метрів за секунду).
@export_custom(PROPERTY_HINT_RANGE, "0.001,100000.0,0.001,or_greater,suffix:м/с", PROPERTY_USAGE_EDITOR) var приріст_швидкості: float:
	get: return meters(speed_increment)
	set(value):
		speed_increment = world_units(value)
		emit_changed()

@export_storage var speed_cap: int = 3
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10,1,or_greater", PROPERTY_USAGE_EDITOR) var максимальний_рівень_швидкості: int:
	get: return clampi(speed_cap, 0, MAX_STORED_LEVEL)
	set(value):
		speed_cap = clampi(value, 0, MAX_STORED_LEVEL)
		emit_changed()

@export_storage var speed_first_price: int = 3
## Ціна першого рівня покращення в монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_швидкості: int:
	get: return speed_first_price
	set(value):
		speed_first_price = value
		emit_changed()

@export_storage var speed_price_growth: float = 1.55
## Множник ціни для кожного наступного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_зростання_ціни_швидкості: float:
	get: return speed_price_growth
	set(value):
		speed_price_growth = value
		emit_changed()


@export_group("Швидкість витягування")
## Множник базової швидкості котушки із ресурсу Фізика магніта.
@export_storage var reel_base: float = 1.0
@export_custom(PROPERTY_HINT_RANGE, "0.1,5.0,0.05", PROPERTY_USAGE_EDITOR) var початковий_множник_витягування: float:
	get: return reel_base
	set(value):
		reel_base = value
		emit_changed()
## Додатковий множник за кожен придбаний рівень (0.15 = +15% бази).
@export_storage var reel_increment: float = 0.15
@export_custom(PROPERTY_HINT_RANGE, "0.01,1.0,0.01", PROPERTY_USAGE_EDITOR) var приріст_швидкості_витягування: float:
	get: return reel_increment
	set(value):
		reel_increment = value
		emit_changed()
@export_storage var reel_cap: int = 6
@export_custom(PROPERTY_HINT_RANGE, "0,10,1,or_greater", PROPERTY_USAGE_EDITOR) var максимальний_рівень_витягування: int:
	get: return reel_cap
	set(value):
		reel_cap = value
		emit_changed()
@export_storage var reel_first_price: int = 5
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_витягування: int:
	get: return reel_first_price
	set(value):
		reel_first_price = value
		emit_changed()
@export_storage var reel_price_growth: float = 1.62
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_ціни_витягування: float:
	get: return reel_price_growth
	set(value):
		reel_price_growth = value
		emit_changed()

@export_group("Вартість знахідок")
@export_storage var value_multiplier: int = 2
## Цілі числа: множник ціни кожної непроданої знахідки після покращення.
@export_custom(PROPERTY_HINT_RANGE, "2,1000000,1", PROPERTY_USAGE_EDITOR) var множник_ціни_знахідок: int:
	get: return value_multiplier
	set(value):
		value_multiplier = value
		emit_changed()

@export_storage var value_first_price: int = 40
## Ціна кожного рівня покращення вартості знахідок, у монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var ціна_покращення_вартості: int:
	get: return value_first_price
	set(value):
		value_first_price = value
		emit_changed()

@export_storage var value_cap: int = 1
## Один рівень; нуль вимикає купівлю.
@export_custom(PROPERTY_HINT_RANGE, "0,10,1,or_greater", PROPERTY_USAGE_EDITOR) var максимальний_рівень_вартості: int:
	get: return clampi(value_cap, 0, MAX_STORED_LEVEL)
	set(value):
		value_cap = clampi(value, 0, MAX_STORED_LEVEL)
		emit_changed()

@export_group("Відновлення знахідок")
@export_storage var spawn_base: float = 1.0
## Початкова величина (множник появи знахідок), одиниця вимірювання: множник.
@export_custom(PROPERTY_HINT_RANGE, "0.01,1000000.0,0.01", PROPERTY_USAGE_EDITOR) var початкове_значення_появи: float:
	get: return spawn_base
	set(value):
		spawn_base = value
		emit_changed()

@export_storage var spawn_multiplier: float = 1.5
## У скільки разів кожен наступний рівень прискорює появу знахідок.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_прискорення_появи: float:
	get: return spawn_multiplier
	set(value):
		spawn_multiplier = value
		emit_changed()

@export_storage var spawn_cap: int = 1
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10,1,or_greater", PROPERTY_USAGE_EDITOR) var максимальний_рівень_появи: int:
	get: return clampi(spawn_cap, 0, MAX_STORED_LEVEL)
	set(value):
		spawn_cap = clampi(value, 0, MAX_STORED_LEVEL)
		emit_changed()

@export_storage var spawn_first_price: int = 28
## Ціна першого рівня покращення в монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_появи: int:
	get: return spawn_first_price
	set(value):
		spawn_first_price = value
		emit_changed()

@export_storage var spawn_price_growth: float = 2.5
## Множник ціни для кожного наступного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_зростання_ціни_появи: float:
	get: return spawn_price_growth
	set(value):
		spawn_price_growth = value
		emit_changed()


@export_group("Місткість магніта")
@export_storage var capacity_base: int = 1
## Скільки предметів можна нести до першого покращення.
@export_custom(PROPERTY_HINT_RANGE, "1,100,1,or_greater", PROPERTY_USAGE_EDITOR) var початкова_місткість: int:
	get: return capacity_base
	set(value):
		capacity_base = value
		emit_changed()

@export_storage var capacity_increment: int = 1
## Додаткові місця для кожного придбаного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1,100,1,or_greater", PROPERTY_USAGE_EDITOR) var приріст_місткості: int:
	get: return capacity_increment
	set(value):
		capacity_increment = value
		emit_changed()

@export_storage var capacity_cap: int = 6
## Кількість доступних покращень, незалежно від початкової місткості.
@export_custom(PROPERTY_HINT_RANGE, "0,10,1,or_greater", PROPERTY_USAGE_EDITOR) var максимальний_рівень_місткості: int:
	get: return clampi(capacity_cap, 0, MAX_STORED_LEVEL)
	set(value):
		capacity_cap = clampi(value, 0, MAX_STORED_LEVEL)
		emit_changed()

@export_storage var capacity_first_price: int = 7
## Вартість придбання першого рівня за монети.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var ціна_місткості: int:
	get: return capacity_first_price
	set(value):
		capacity_first_price = value
		emit_changed()

@export_storage var capacity_price_growth: float = 1.75
## Множник вартості наступного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_зростання_ціни_місткості: float:
	get: return capacity_price_growth
	set(value):
		capacity_price_growth = value
		emit_changed()

@export_group("Глибоководне спорядження")
## Додаткові рівні відкриваються лише після прибуття у Wreckwater.
## Довжина і швидкості в пікселях світу, час у секундах.
@export var додаткова_волосінь: PackedFloat32Array = PackedFloat32Array([245.0,235.0,290.0,670.0])
@export var ціна_глибокої_волосіні: PackedInt32Array = PackedInt32Array([95,155,245,390])
@export var додатковий_час: PackedFloat32Array = PackedFloat32Array([5.0,6.0,7.0,8.0])
@export var ціна_глибокого_часу: PackedInt32Array = PackedInt32Array([90,140,205,295])
@export var додаткове_витягування: PackedFloat32Array = PackedFloat32Array([0.18,0.20,0.22,0.25])
@export var ціна_глибокого_витягування: PackedInt32Array = PackedInt32Array([105,160,235,340])
@export var додаткове_керування: PackedFloat32Array = PackedFloat32Array([16.0,20.0])
@export var ціна_глибокого_керування: PackedInt32Array = PackedInt32Array([75,120])
@export var додаткова_місткість: PackedFloat32Array = PackedFloat32Array([1.0,1.0])
@export var ціна_глибокої_місткості: PackedInt32Array = PackedInt32Array([170,250])
## Баласт додає частку лише існуючій швидкості занурення при натисканні S.
@export var баласт_приріст: PackedFloat32Array = PackedFloat32Array([0.35,0.35,0.35])
@export var ціни_баласту: PackedInt32Array = PackedInt32Array([80,140,215])
## Ущільнення зменшує витрату часу лише нижче порогу глибини.
@export var ущільнення_приріст: PackedFloat32Array = PackedFloat32Array([0.10,0.10,0.10])
@export var ціни_ущільнення: PackedInt32Array = PackedInt32Array([120,190,280])
## Котушка підсилює радіус підбирання на глибині.
@export var котушка_приріст: PackedFloat32Array = PackedFloat32Array([4.0,4.0,4.0])
@export var ціни_котушки: PackedInt32Array = PackedInt32Array([95,155,235])
@export_range(100.0,1500.0,5.0,"suffix:пкс") var поріг_глибоководного_ефекту: float = 500.0
var deep_effect_depth:float:
	get: return поріг_глибоководного_ефекту

func deep_steps(id:String)->PackedFloat32Array:
	match id:
		LINE:return додаткова_волосінь
		TIME:return додатковий_час
		REEL:return додаткове_витягування
		SPEED:return додаткове_керування
		CAPACITY:return додаткова_місткість
		BALLAST:return баласт_приріст
		PRESSURE:return ущільнення_приріст
		FLUX:return котушка_приріст
	return PackedFloat32Array()

func deep_prices(id:String)->PackedInt32Array:
	match id:
		LINE:return ціна_глибокої_волосіні
		TIME:return ціна_глибокого_часу
		REEL:return ціна_глибокого_витягування
		SPEED:return ціна_глибокого_керування
		CAPACITY:return ціна_глибокої_місткості
		BALLAST:return ціни_баласту
		PRESSURE:return ціни_ущільнення
		FLUX:return ціни_котушки
	return PackedInt32Array()

func _deep_sum(id:String,count:int)->float:
	var steps:=deep_steps(id)
	var total:=0.0
	for i in range(mini(maxi(count,0),steps.size())):total+=steps[i]
	return total

func _valid_deep_parameters()->bool:
	if not is_finite(deep_effect_depth) or deep_effect_depth<0.0:return false
	for id in IDS:
		var steps:=deep_steps(id)
		var prices:=deep_prices(id)
		if steps.size()!=prices.size() or steps.size()>32:return false
		for i in range(steps.size()):
			if not is_finite(steps[i]) or steps[i]<=0.0 or steps[i]>MAX_EFFECTIVE_VALUE or prices[i]<=0:return false
	# Never turn a purchasable pressure seal into infinite air or a nonfinite rate.
	return _deep_sum(PRESSURE,32)<=0.8 and _deep_sum(BALLAST,32)<=5.0 and _deep_sum(FLUX,32)<=100.0

## Editor ranges are hints, not a security boundary: .tres can be edited manually.
## The game calls this before use and falls back to the script defaults on failure.
func valid() -> bool:
	return (
		is_finite(метрів_на_піксель) and метрів_на_піксель >= 0.005 and метрів_на_піксель <= 0.20
		and _valid_group(line_base, line_increment, line_cap, line_first_price, line_price_growth)
		and line_base >= MIN_LINE_LENGTH
		and _valid_group(time_base, time_increment, time_cap, time_first_price, time_price_growth)
		and _valid_group(speed_base, speed_increment, speed_cap, speed_first_price, speed_price_growth)
		and _valid_group(reel_base, reel_increment, reel_cap, reel_first_price, reel_price_growth)
		and _valid_spawn_group()
		and _valid_value_group()
		and _valid_group(capacity_base, capacity_increment, capacity_cap, capacity_first_price, capacity_price_growth)
		and _valid_deep_parameters()
	)

func _valid_group(start: float, increment: float, max_level: int, first_price: int, growth: float) -> bool:
	if not is_finite(start) or start <= 0.0 or not is_finite(increment) or increment <= 0.0:
		return false
	if not _valid_price_curve(max_level, first_price, growth):
		return false
	return start <= MAX_EFFECTIVE_VALUE and increment <= MAX_EFFECTIVE_VALUE

func _valid_value_group() -> bool:
	return value_multiplier >= 2 and value_multiplier <= MAX_VALUE_MULTIPLIER and _valid_price_curve(value_cap, value_first_price, 1.0)

func _valid_spawn_group() -> bool:
	if not is_finite(spawn_base) or spawn_base <= 0.0:
		return false
	if not is_finite(spawn_multiplier) or spawn_multiplier <= 1.0:
		return false
	if not _valid_price_curve(spawn_cap, spawn_first_price, spawn_price_growth):
		return false
	return spawn_base <= MAX_EFFECTIVE_VALUE

func _valid_price_curve(max_level: int, first_price: int, growth: float) -> bool:
	if max_level < 0 or max_level > MAX_STORED_LEVEL:
		return false
	if first_price <= 0 or first_price > MAX_PRICE or not is_finite(growth) or growth < 1.0:
		return false
	## A large editable cap is legal even if a later price cannot be represented.
	return true

## The first-stage cap remains the public default (including the treasure gate).
func base_cap(id: String) -> int:
	match id:
		LINE: return clampi(line_cap, 0, MAX_STORED_LEVEL)
		TIME: return clampi(time_cap, 0, MAX_STORED_LEVEL)
		SPEED: return clampi(speed_cap, 0, MAX_STORED_LEVEL)
		REEL: return clampi(reel_cap, 0, MAX_STORED_LEVEL)
		CAPACITY: return clampi(capacity_cap, 0, MAX_STORED_LEVEL)
		VALUE: return clampi(value_cap, 0, MAX_STORED_LEVEL)
		SPAWN: return clampi(spawn_cap, 0, MAX_STORED_LEVEL)
	return 0

func cap(id:String,deepwater:bool=false)->int:
	var base:=base_cap(id)
	return mini(MAX_STORED_LEVEL,base+deep_steps(id).size()) if deepwater else base

## A lower purchase ceiling must not erase previously earned effects.
## Saved historical levels are trusted within the ledger's numerical safety bounds.
func effective(id: String, level: int, deepwater:bool=false) -> float:
	var owned_level := clampi(level, 0, MAX_STORED_LEVEL)
	if id in DEEP_IDS:
		return _deep_sum(id,owned_level) if deepwater else 0.0
	if id == VALUE:
		# Each owned level multiplies the original unit price; the historical
		# single purchased level still gives the exact same effect.
		var factor := float(clampi(value_multiplier, 2, MAX_VALUE_MULTIPLIER))
		var combined := pow(factor, owned_level)
		return minf(combined, float(MAX_TOTAL_VALUE_MULTIPLIER)) if is_finite(combined) else float(MAX_TOTAL_VALUE_MULTIPLIER)
	if id == SPAWN:
		# A multiplicative rate, not an additive delay. Higher is faster.
		var multiplier := spawn_base * pow(spawn_multiplier, owned_level)
		return MAX_EFFECTIVE_VALUE if not is_finite(multiplier) else clampf(multiplier, 0.0, MAX_EFFECTIVE_VALUE)
	var start: float
	var increment: float
	match id:
		LINE:
			start = line_base
			increment = line_increment
		TIME:
			start = time_base
			increment = time_increment
		SPEED:
			start = speed_base
			increment = speed_increment
		REEL:
			start = reel_base
			increment = reel_increment
		CAPACITY:
			start = float(capacity_base)
			increment = float(capacity_increment)
		_: return 0.0
	# Misconfigured editable parameters cannot create non-finite or negative movement.
	if not is_finite(start) or not is_finite(increment):
		return 0.0
	var value := maxf(0.0, start) + owned_level * maxf(0.0, increment)
	var normal_cap:=base_cap(id)
	var steps:=deep_steps(id)
	if deepwater and not steps.is_empty() and owned_level>normal_cap:
		# Only the post-harbor portion changes; earlier purchased levels and
		# historical edited levels beyond the configured curve retain value.
		var extra:=owned_level-normal_cap
		value=maxf(0.0,start)+normal_cap*maxf(0.0,increment)+_deep_sum(id,extra)
		value+=maxi(0,extra-steps.size())*maxf(0.0,increment)
	return minf(value, MAX_EFFECTIVE_VALUE) if value >= 0.0 else 0.0

func price(id: String, level: int, deepwater:bool=false) -> int:
	if not id in IDS or level < 0 or level >= cap(id,deepwater):
		return 0
	# A zero quote is an unbuyable numerical limit, never a free upgrade.
	# Do not debit the wallet after effect saturation.
	if effective(id, level + 1,deepwater) <= effective(id, level,deepwater):
		return 0
	if deepwater and level>=base_cap(id):
		var extra:=level-base_cap(id)
		var quotes:=deep_prices(id)
		return int(quotes[extra]) if extra<quotes.size() and quotes[extra]>0 else 0
	if id == VALUE:
		# Never charge for a partly saturated multiplier. Every purchasable
		# level must retain its full configured multiplication.
		var next_multiplier := pow(float(clampi(value_multiplier, 2, MAX_VALUE_MULTIPLIER)), level + 1)
		if not is_finite(next_multiplier) or next_multiplier > float(MAX_TOTAL_VALUE_MULTIPLIER):
			return 0
		return value_first_price if value_first_price > 0 and value_first_price <= MAX_PRICE else 0
	var first_price: int
	var growth: float
	match id:
		LINE:
			first_price = line_first_price
			growth = line_price_growth
		TIME:
			first_price = time_first_price
			growth = time_price_growth
		SPEED:
			first_price = speed_first_price
			growth = speed_price_growth
		REEL:
			first_price = reel_first_price
			growth = reel_price_growth
		CAPACITY:
			first_price = capacity_first_price
			growth = capacity_price_growth
		SPAWN:
			first_price = spawn_first_price
			growth = spawn_price_growth
	if first_price <= 0 or first_price > MAX_PRICE or not is_finite(growth) or growth < 1.0:
		return 0
	var cost := float(first_price) * pow(growth, level)
	# Never turn an overflowed geometric quote into a purchasable MAX_PRICE
	# offer: if the exact wallet cannot represent it, reject the transaction.
	if not is_finite(cost) or cost > float(MAX_PRICE):
		return 0
	return ceili(cost)
