@tool
extends Resource
## All shop progression values are configured in balance/upgrade_rules.tres.
## Levels start at zero. Price is the cost of the NEXT level.
const LINE: String = "line"
const TIME: String = "time"
const SPEED: String = "speed"
const SPAWN: String = "spawn"
const IDS: Array[String] = [LINE, TIME, SPEED, SPAWN]
const MAX_STORED_LEVEL: int = 10000
const MAX_PRICE: int = 9007199254740991
# Prevent unreasonable/infinite world-space movement or durations from edited resources.
const MAX_EFFECTIVE_VALUE: float = 1000000.0
const MIN_LINE_LENGTH: float = 30.0

@export_group("Волосінь")
@export_storage var line_base: float = 160.0
## Початкова величина (довжина волосіні), одиниця вимірювання: пікселі.
@export_custom(PROPERTY_HINT_RANGE, "30.0,1000000.0,0.01", PROPERTY_USAGE_EDITOR) var початкове_значення_волосіні: float:
	get: return line_base
	set(value):
		line_base = value
		emit_changed()

@export_storage var line_increment: float = 45.0
## Додаток за кожен рівень покращення (пікселі).
@export_custom(PROPERTY_HINT_RANGE, "0.01,1000000.0,0.01", PROPERTY_USAGE_EDITOR) var приріст_волосіні: float:
	get: return line_increment
	set(value):
		line_increment = value
		emit_changed()

@export_storage var line_cap: int = 8
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10000,1", PROPERTY_USAGE_EDITOR) var максимальний_рівень_волосіні: int:
	get: return line_cap
	set(value):
		line_cap = value
		emit_changed()

@export_storage var line_first_price: int = 2
## Ціна першого рівня покращення в монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_волосіні: int:
	get: return line_first_price
	set(value):
		line_first_price = value
		emit_changed()

@export_storage var line_price_growth: float = 1.89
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

@export_storage var time_cap: int = 8
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10000,1", PROPERTY_USAGE_EDITOR) var максимальний_рівень_часу: int:
	get: return time_cap
	set(value):
		time_cap = value
		emit_changed()

@export_storage var time_first_price: int = 2
## Ціна першого рівня покращення в монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_часу: int:
	get: return time_first_price
	set(value):
		time_first_price = value
		emit_changed()

@export_storage var time_price_growth: float = 1.89
## Множник ціни для кожного наступного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_зростання_ціни_часу: float:
	get: return time_price_growth
	set(value):
		time_price_growth = value
		emit_changed()


@export_group("Горизонтальна швидкість")
@export_storage var speed_base: float = 86.0
## Початкова величина (горизонтальна швидкість), одиниця вимірювання: пікселів за секунду.
@export_custom(PROPERTY_HINT_RANGE, "0.01,1000000.0,0.01", PROPERTY_USAGE_EDITOR) var початкове_значення_швидкості: float:
	get: return speed_base
	set(value):
		speed_base = value
		emit_changed()

@export_storage var speed_increment: float = 12.0
## Додаток за кожен рівень покращення (пікселів за секунду).
@export_custom(PROPERTY_HINT_RANGE, "0.01,1000000.0,0.01", PROPERTY_USAGE_EDITOR) var приріст_швидкості: float:
	get: return speed_increment
	set(value):
		speed_increment = value
		emit_changed()

@export_storage var speed_cap: int = 7
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10000,1", PROPERTY_USAGE_EDITOR) var максимальний_рівень_швидкості: int:
	get: return speed_cap
	set(value):
		speed_cap = value
		emit_changed()

@export_storage var speed_first_price: int = 2
## Ціна першого рівня покращення в монетах.
@export_custom(PROPERTY_HINT_RANGE, "1,1000000,1,or_greater", PROPERTY_USAGE_EDITOR) var перша_ціна_швидкості: int:
	get: return speed_first_price
	set(value):
		speed_first_price = value
		emit_changed()

@export_storage var speed_price_growth: float = 1.89
## Множник ціни для кожного наступного рівня.
@export_custom(PROPERTY_HINT_RANGE, "1.0,10.0,0.01,or_greater", PROPERTY_USAGE_EDITOR) var множник_зростання_ціни_швидкості: float:
	get: return speed_price_growth
	set(value):
		speed_price_growth = value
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

@export_storage var spawn_cap: int = 6
## Максимальна кількість рівнів покращення; нуль вимикає покупки.
@export_custom(PROPERTY_HINT_RANGE, "0,10000,1", PROPERTY_USAGE_EDITOR) var максимальний_рівень_появи: int:
	get: return spawn_cap
	set(value):
		spawn_cap = value
		emit_changed()

@export_storage var spawn_first_price: int = 50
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


## Editor ranges are hints, not a security boundary: .tres can be edited manually.
## The game calls this before use and falls back to the script defaults on failure.
func valid() -> bool:
	return (
		_valid_group(line_base, line_increment, line_cap, line_first_price, line_price_growth)
		and line_base >= MIN_LINE_LENGTH
		and _valid_group(time_base, time_increment, time_cap, time_first_price, time_price_growth)
		and _valid_group(speed_base, speed_increment, speed_cap, speed_first_price, speed_price_growth)
		and _valid_spawn_group()
	)

func _valid_group(start: float, increment: float, max_level: int, first_price: int, growth: float) -> bool:
	if not is_finite(start) or start <= 0.0 or not is_finite(increment) or increment <= 0.0:
		return false
	if not _valid_price_curve(max_level, first_price, growth):
		return false
	var maximum_effect := start + increment * max_level
	if not is_finite(maximum_effect) or maximum_effect > MAX_EFFECTIVE_VALUE:
		return false
	return true

func _valid_spawn_group() -> bool:
	if not is_finite(spawn_base) or spawn_base <= 0.0:
		return false
	if not is_finite(spawn_multiplier) or spawn_multiplier <= 1.0:
		return false
	if not _valid_price_curve(spawn_cap, spawn_first_price, spawn_price_growth):
		return false
	var max_rate := spawn_base * pow(spawn_multiplier, spawn_cap)
	return is_finite(max_rate) and max_rate <= MAX_EFFECTIVE_VALUE

func _valid_price_curve(max_level: int, first_price: int, growth: float) -> bool:
	if max_level < 0 or max_level > MAX_STORED_LEVEL:
		return false
	if first_price <= 0 or first_price > MAX_PRICE or not is_finite(growth) or growth < 1.0:
		return false
	# Buying the last level (max_level - 1) must still fit the integer wallet.
	var maximum_cost := float(first_price) * pow(growth, maxi(0, max_level - 1))
	return is_finite(maximum_cost) and maximum_cost <= float(MAX_PRICE)

func cap(id: String) -> int:
	match id:
		LINE: return clampi(line_cap, 0, MAX_STORED_LEVEL)
		TIME: return clampi(time_cap, 0, MAX_STORED_LEVEL)
		SPEED: return clampi(speed_cap, 0, MAX_STORED_LEVEL)
		SPAWN: return clampi(spawn_cap, 0, MAX_STORED_LEVEL)
	return 0

func effective(id: String, level: int) -> float:
	if id == SPAWN:
		# A multiplicative rate, not an additive delay. Higher is faster.
		var multiplier := spawn_base * pow(spawn_multiplier, clampi(level, 0, cap(id)))
		return multiplier if is_finite(multiplier) and multiplier > 0.0 else 0.0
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
		_: return 0.0
	# Misconfigured editable parameters cannot create non-finite or negative movement.
	if not is_finite(start) or not is_finite(increment):
		return 0.0
	var value := maxf(0.0, start) + clampi(level, 0, cap(id)) * maxf(0.0, increment)
	return value if is_finite(value) else 0.0

func price(id: String, level: int) -> int:
	if not id in IDS or level < 0 or level >= cap(id):
		return 0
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
		SPAWN:
			first_price = spawn_first_price
			growth = spawn_price_growth
	if first_price <= 0 or first_price > MAX_PRICE or not is_finite(growth) or growth < 1.0:
		return 0
	var cost := float(first_price) * pow(growth, level)
	# Return a valid bounded price even if a very large custom cap overflows pow().
	if not is_finite(cost) or cost >= float(MAX_PRICE):
		return MAX_PRICE
	return ceili(cost)
