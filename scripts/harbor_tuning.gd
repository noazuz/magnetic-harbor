@tool
extends Resource
const Catalog = preload("res://scripts/salvage_catalog.gd")
## Inspector-editable gameplay and presentation settings.
## World distances are 1:1 art pixels, times are seconds, speeds are pixels/second.
@export_group("Занурення")
@export_storage var sink_speed: float = 29.12
## Швидкість опускання магніту у воді, пікселів за секунду.
@export_custom(PROPERTY_HINT_RANGE, "1,100,.5", PROPERTY_USAGE_EDITOR) var швидкість_занурення: float:
	get: return sink_speed
	set(value):
		sink_speed = value
		emit_changed()

@export_storage var sink_response: float = 2.3
## Наскільки швидко магніт набирає швидкість занурення.
@export_custom(PROPERTY_HINT_RANGE, ".5,12,.1", PROPERTY_USAGE_EDITOR) var плавність_занурення: float:
	get: return sink_response
	set(value):
		sink_response = value
		emit_changed()

@export_storage var steering_response: float = 6.8
## Швидкість зміни горизонтального руху під час керування.
@export_custom(PROPERTY_HINT_RANGE, "1,20,.1", PROPERTY_USAGE_EDITOR) var реакція_на_керування: float:
	get: return steering_response
	set(value):
		steering_response = value
		emit_changed()

@export_storage var braking_response: float = 9.5
## Швидкість зупинки після відпускання керування.
@export_custom(PROPERTY_HINT_RANGE, "1,24,.1", PROPERTY_USAGE_EDITOR) var реакція_гальмування: float:
	get: return braking_response
	set(value):
		braking_response = value
		emit_changed()

@export_storage var load_drag_per_find: float = 1.8
## На скільки пікселів за секунду кожна знахідка уповільнює магніт.
@export_custom(PROPERTY_HINT_RANGE, "0,5,.1", PROPERTY_USAGE_EDITOR) var уповільнення_від_знахідки: float:
	get: return load_drag_per_find
	set(value):
		load_drag_per_find = value
		emit_changed()

@export_storage var mouse_dead_zone: float = 4.0
## Відстань від магніту, на якій миша ще не змінює напрямок.
@export_custom(PROPERTY_HINT_RANGE, "0,30,.5", PROPERTY_USAGE_EDITOR) var мертва_зона_миші: float:
	get: return mouse_dead_zone
	set(value):
		mouse_dead_zone = value
		emit_changed()

@export_storage var full_steer_distance: float = 34.0
## Відстань миші, необхідна для максимальної горизонтальної швидкості.
@export_custom(PROPERTY_HINT_RANGE, "1,90,1", PROPERTY_USAGE_EDITOR) var дистанція_повного_керування: float:
	get: return full_steer_distance
	set(value):
		full_steer_distance = value
		emit_changed()

@export_storage var pickup_radius: float = 20.0
## Максимальна відстань до знахідки, на якій магніт її підбирає.
@export_custom(PROPERTY_HINT_RANGE, "5,50,1", PROPERTY_USAGE_EDITOR) var радіус_підбирання: float:
	get: return pickup_radius
	set(value):
		pickup_radius = value
		emit_changed()

@export_storage var floor_clearance: float = 12.0
## Запас між вантажем або магнітом та морським дном, у пікселях.
@export_custom(PROPERTY_HINT_RANGE, "1,32,1", PROPERTY_USAGE_EDITOR) var відстань_від_дна: float:
	get: return floor_clearance
	set(value):
		floor_clearance = value
		emit_changed()

@export_storage var puck_radius: float = 7.0
## Радіус магніту для перевірки зіткнень із рельєфом.
@export_custom(PROPERTY_HINT_RANGE, "1,24,1", PROPERTY_USAGE_EDITOR) var радіус_магніту: float:
	get: return puck_radius
	set(value):
		puck_radius = value
		emit_changed()

@export_group("Закидання та камера")
@export_storage var cast_reach_per_line_pixel: float = 1.2
## Дальність закидання на одиницю довжини волосіні.
@export_custom(PROPERTY_HINT_RANGE, "0.5,3,.01", PROPERTY_USAGE_EDITOR) var множник_дальності_закидання: float:
	get: return cast_reach_per_line_pixel
	set(value):
		cast_reach_per_line_pixel = value
		emit_changed()

@export_storage var descend_entry_depth: float = 68.0
## Глибина першої фази плавного занурення, у пікселях.
@export_custom(PROPERTY_HINT_RANGE, "1,130,0.01", PROPERTY_USAGE_EDITOR) var глибина_входу_у_воду: float:
	get: return descend_entry_depth
	set(value):
		descend_entry_depth = value
		emit_changed()

@export_storage var entry_seconds: float = 1.02
## Тривалість першої фази занурення, секунд.
@export_custom(PROPERTY_HINT_RANGE, "0.1,10,0.01", PROPERTY_USAGE_EDITOR) var тривалість_входу_у_воду: float:
	get: return entry_seconds
	set(value):
		entry_seconds = value
		emit_changed()

@export_storage var cast_base_seconds: float = .60
## Базова тривалість руху під час закидання, секунд.
@export_custom(PROPERTY_HINT_RANGE, "0.1,10,0.01", PROPERTY_USAGE_EDITOR) var основний_час_закидання: float:
	get: return cast_base_seconds
	set(value):
		cast_base_seconds = value
		emit_changed()

@export_storage var cast_seconds_per_pixel: float = .00105
## Додаткова тривалість за кожен піксель шляху закидання.
@export_custom(PROPERTY_HINT_RANGE, "0,0.1,0.01", PROPERTY_USAGE_EDITOR) var час_закидання_на_піксель: float:
	get: return cast_seconds_per_pixel
	set(value):
		cast_seconds_per_pixel = value
		emit_changed()

@export_storage var cast_windup_fraction: float = .14
## Частка часу анімації, відведена на замах перед польотом.
@export_custom(PROPERTY_HINT_RANGE, "0.01,0.95,0.01", PROPERTY_USAGE_EDITOR) var частка_замаху: float:
	get: return cast_windup_fraction
	set(value):
		cast_windup_fraction = value
		emit_changed()

@export_storage var cast_arc_height: float = 24.0
## Базова висота дуги закидання, пікселів.
@export_custom(PROPERTY_HINT_RANGE, "0,80,0.01", PROPERTY_USAGE_EDITOR) var висота_траєкторії: float:
	get: return cast_arc_height
	set(value):
		cast_arc_height = value
		emit_changed()

@export_storage var cast_arc_per_pixel: float = .095
## Додаткова висота дуги на піксель дальності закидання.
@export_custom(PROPERTY_HINT_RANGE, "0,1,0.01", PROPERTY_USAGE_EDITOR) var приріст_висоти_дуги: float:
	get: return cast_arc_per_pixel
	set(value):
		cast_arc_per_pixel = value
		emit_changed()

@export_storage var reel_base_seconds: float = .48

@export_storage var reel_speed: float = 266.0

@export_storage var dock_lift_seconds: float = .68
## Тривалість завершального підйому магніту на причал.
@export_custom(PROPERTY_HINT_RANGE, "0.1,10,0.01", PROPERTY_USAGE_EDITOR) var час_підйому_на_причал: float:
	get: return dock_lift_seconds
	set(value):
		dock_lift_seconds = value
		emit_changed()

@export_storage var snap_return_seconds: float = 2.15
## Тривалість повернення камери після обриву волосіні.
@export_custom(PROPERTY_HINT_RANGE, "0.2,10,0.01", PROPERTY_USAGE_EDITOR) var час_повернення_після_обриву: float:
	get: return snap_return_seconds
	set(value):
		snap_return_seconds = value
		emit_changed()

@export_storage var snap_hold_seconds: float = .78
## Пауза перед поверненням камери після обриву.
@export_custom(PROPERTY_HINT_RANGE, "0,5,0.01", PROPERTY_USAGE_EDITOR) var пауза_після_обриву: float:
	get: return snap_hold_seconds
	set(value):
		snap_hold_seconds = value
		emit_changed()

@export_subgroup("Камера під водою")
## Радіус спокійної зони: дрібні рухи магніту всередині не зсувають бухту.
@export_range(0.0, 60.0, 0.5, "suffix:пкс") var вільна_зона_по_горизонталі: float = 18.0
@export_range(0.0, 40.0, 0.5, "suffix:пкс") var вільна_зона_по_вертикалі: float = 11.0
## Коротке випередження лише фактичного переміщення, не хитання спрайта чи сили тяги.
@export_range(0.0, 0.30, 0.01, "suffix:с") var випередження_камери: float = 0.09
@export_range(0.0, 30.0, 1.0, "suffix:пкс") var межа_випередження: float = 10.0

@export_storage var camera_follow_response: float = 4.2
## Швидкість слідування камери за магнітом.
@export_custom(PROPERTY_HINT_RANGE, "0.2,20,0.01", PROPERTY_USAGE_EDITOR) var плавність_слідування_камери: float:
	get: return camera_follow_response
	set(value):
		camera_follow_response = value
		emit_changed()

@export_storage var camera_return_response: float = 8.0
## Швидкість повернення камери до причалу.
@export_custom(PROPERTY_HINT_RANGE, "0.2,30,0.01", PROPERTY_USAGE_EDITOR) var плавність_повернення_камери: float:
	get: return camera_return_response
	set(value):
		camera_return_response = value
		emit_changed()

@export_storage var camera_height_fraction: float = .46
## Частка висоти екрана, на якій камера утримує магніт.
@export_custom(PROPERTY_HINT_RANGE, "0.1,0.9,0.01", PROPERTY_USAGE_EDITOR) var положення_магніту_на_екрані: float:
	get: return camera_height_fraction
	set(value):
		camera_height_fraction = value
		emit_changed()

@export_subgroup("")
## Швидкість, з якою мітка наздоганяє курсор. Нуль — одразу, без згладжування.
@export_range(0.0, 40.0, 0.5, "suffix:1/с") var плавність_мітки_закидання: float = 19.0

@export_storage var keyboard_cast_step: float = 14.0
## Зміщення точки закидання за одне натискання клавіші, пікселів.
@export_custom(PROPERTY_HINT_RANGE, "1,50,0.01", PROPERTY_USAGE_EDITOR) var крок_прицілу_клавіатурою: float:
	get: return keyboard_cast_step
	set(value):
		keyboard_cast_step = value
		emit_changed()

@export_storage var waterline_click_slop: float = 15.0
## Допустиме відхилення натискання від рівня води, пікселів.
@export_custom(PROPERTY_HINT_RANGE, "2,35,0.01", PROPERTY_USAGE_EDITOR) var допуск_натискання_біля_води: float:
	get: return waterline_click_slop
	set(value):
		waterline_click_slop = value
		emit_changed()

@export_group("Межі ігрового світу")
@export_storage var left_water_limit: float = 151.0
## Ліва межа руху під водою, координата X.
@export_custom(PROPERTY_HINT_RANGE, "0,200,0.01", PROPERTY_USAGE_EDITOR) var ліва_межа_води: float:
	get: return left_water_limit
	set(value):
		left_water_limit = value
		emit_changed()

@export_storage var cast_min_x: float = 157.0
## Найлівіша дозволена точка закидання, координата X.
@export_custom(PROPERTY_HINT_RANGE, "140,650,0.01", PROPERTY_USAGE_EDITOR) var мінімальна_точка_закидання: float:
	get: return cast_min_x
	set(value):
		cast_min_x = value
		emit_changed()

@export_storage var surface_collar: float = 13.0

@export_storage var right_edge_padding: float = 11.0
## Запас до правого краю ігрового світу, пікселів.
@export_custom(PROPERTY_HINT_RANGE, "1,60,0.01", PROPERTY_USAGE_EDITOR) var відступ_від_правого_краю: float:
	get: return right_edge_padding
	set(value):
		right_edge_padding = value
		emit_changed()

@export_group("Візуальні ефекти")
@export_storage var splash_seconds: float = .8
## Тривалість ефекту сплеску при вході у воду.
@export_custom(PROPERTY_HINT_RANGE, "0.05,5,0.01", PROPERTY_USAGE_EDITOR) var тривалість_сплеску: float:
	get: return splash_seconds
	set(value):
		splash_seconds = value
		emit_changed()

@export_storage var pickup_seconds: float = .55
## Тривалість візуального ефекту підбирання знахідки.
@export_custom(PROPERTY_HINT_RANGE, "0.05,5,0.01", PROPERTY_USAGE_EDITOR) var тривалість_підбирання: float:
	get: return pickup_seconds
	set(value):
		pickup_seconds = value
		emit_changed()

@export_storage var credit_seconds: float = .68
## Тривалість зміни відображуваного балансу.
@export_custom(PROPERTY_HINT_RANGE, "0.05,5,0.01", PROPERTY_USAGE_EDITOR) var тривалість_анімації_монет: float:
	get: return credit_seconds
	set(value):
		credit_seconds = value
		emit_changed()

@export_storage var stock_pop_seconds: float = .75
## Тривалість підсвічування змін інвентарю.
@export_custom(PROPERTY_HINT_RANGE, "0.05,5,0.01", PROPERTY_USAGE_EDITOR) var тривалість_анімації_запасів: float:
	get: return stock_pop_seconds
	set(value):
		stock_pop_seconds = value
		emit_changed()

@export_storage var timer_urgent_seconds: float = 6.0
## Залишок секунд, за якого таймер попереджає про обрив.
@export_custom(PROPERTY_HINT_RANGE, "0.05,30,0.01", PROPERTY_USAGE_EDITOR) var поріг_попередження_таймера: float:
	get: return timer_urgent_seconds
	set(value):
		timer_urgent_seconds = value
		emit_changed()

@export_group("Знахідки та ціни")
@export_storage var item_names: PackedStringArray = PackedStringArray(Catalog.DEFAULT_NAMES)
## Назви за незмінним порядком ID: 0 цвяхи, 1 черевик, 2 банка, 3 виделка, 4 дріт, 5 уламок пляшки.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var назви_знахідок: PackedStringArray:
	get: return item_names
	set(value):
		item_names = value
		emit_changed()

@export_storage var item_prices: PackedInt32Array = PackedInt32Array(Catalog.DEFAULT_PRICES)
## Ціни однієї знахідки в монетах, у тому самому незмінному порядку ID.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var ціни_знахідок: PackedInt32Array:
	get: return item_prices
	set(value):
		item_prices = value
		emit_changed()

@export_group("Місця появи знахідок")
## For a designed tutorial or a deterministic fixture, authored coordinates remain available.
## Keep more stable identity slots than active objects; lowering the cap does not
## delete existing snapshot objects, it just lets natural catches reduce density.
@export_storage var spawn_capacity: int = 19
@export_custom(PROPERTY_HINT_RANGE, "1,100,1,or_greater", PROPERTY_USAGE_EDITOR) var ліміт_знахідок_у_воді: int:
	get: return spawn_capacity
	set(value):
		spawn_capacity = maxi(1,value)
		emit_changed()

@export_storage var random_spawn_positions: bool = true
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var випадкова_поява_здобичі: bool:
	get: return random_spawn_positions
	set(value):
		random_spawn_positions = value
		emit_changed()

## Optional probability for right-seabed placement. Zero = uniform legal water area.
@export_storage var bottom_right_spawn_weight: float = 0.0
@export_custom(PROPERTY_HINT_RANGE, "0,1,0.01", PROPERTY_USAGE_EDITOR) var вага_появи_праворуч_біля_дна: float:
	get: return bottom_right_spawn_weight
	set(value):
		bottom_right_spawn_weight = value
		emit_changed()

## Fraction of usable water width where the right-hand zone starts.
@export_storage var bottom_right_start_fraction: float = 0.60
@export_custom(PROPERTY_HINT_RANGE, "0,0.95,0.01", PROPERTY_USAGE_EDITOR) var початок_правої_зони_появи: float:
	get: return bottom_right_start_fraction
	set(value):
		bottom_right_start_fraction = value
		emit_changed()

## Random distance above the legal cargo ceiling (world pixels).
@export_storage var bottom_band_depth: float = 70.0
@export_custom(PROPERTY_HINT_RANGE, "10,160,1", PROPERTY_USAGE_EDITOR) var товщина_придонної_зони: float:
	get: return bottom_band_depth
	set(value):
		bottom_band_depth = value
		emit_changed()

@export_storage var starter_quota: int = 4
## Reserved accessible items at the start and when refilling vacancies.
@export_custom(PROPERTY_HINT_RANGE, "1,22,1,or_greater", PROPERTY_USAGE_EDITOR) var кількість_стартових_предметів: int:
	get: return starter_quota
	set(value):
		starter_quota = value
		emit_changed()

@export_storage var placement_attempts: int = 96
@export_custom(PROPERTY_HINT_RANGE, "8,100,1", PROPERTY_USAGE_EDITOR) var спроби_пошуку_місця_появи: int:
	get: return placement_attempts
	set(value):
		placement_attempts = value
		emit_changed()

@export_storage var spawn_separation_factor: float = 1.4
@export_custom(PROPERTY_HINT_RANGE, "0.5,3,0.05", PROPERTY_USAGE_EDITOR) var відстань_між_предметами: float:
	get: return spawn_separation_factor
	set(value):
		spawn_separation_factor = value
		emit_changed()

@export_storage var starter_depth_fraction: float = 0.78
@export_custom(PROPERTY_HINT_RANGE, "0.2,1,0.01", PROPERTY_USAGE_EDITOR) var стартова_частка_глибини: float:
	get: return starter_depth_fraction
	set(value):
		starter_depth_fraction = value
		emit_changed()

@export_storage var spawn_time_fraction: float = 0.46
@export_custom(PROPERTY_HINT_RANGE, "0.1,0.8,0.01", PROPERTY_USAGE_EDITOR) var частка_часу_для_занурення: float:
	get: return spawn_time_fraction
	set(value):
		spawn_time_fraction = value
		emit_changed()

@export_storage var spawn_line_fraction: float = 0.94
@export_custom(PROPERTY_HINT_RANGE, "0.5,1,0.01", PROPERTY_USAGE_EDITOR) var частка_ліски_для_появи: float:
	get: return spawn_line_fraction
	set(value):
		spawn_line_fraction = value
		emit_changed()

@export_storage var spawn_right_reach_fraction: float = 0.82
@export_custom(PROPERTY_HINT_RANGE, "0,0.95,0.01", PROPERTY_USAGE_EDITOR) var частка_горизонтальної_досяжності: float:
	get: return spawn_right_reach_fraction
	set(value):
		spawn_right_reach_fraction = value
		emit_changed()

@export_storage var spawn_kinds: PackedInt32Array = PackedInt32Array([0, 1, 2, 3, 4, 5, 2, 0, 1, 4, 1, 2, 3, 5, 0, 4, 5, 3, 2, 1, 4, 0])
## Для кожного місця вказано ID типу знахідки від 0 до 5; порядок місць слід зберігати.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var типи_знахідок_на_місцях: PackedInt32Array:
	get: return spawn_kinds
	set(value):
		spawn_kinds = value
		emit_changed()

@export_storage var spawn_x: PackedFloat32Array = PackedFloat32Array([298, 194, 436, 683, 544, 591, 341, 481, 641, 235, 178, 217, 265, 318, 368, 419, 505, 562, 619, 711, 789, 887])
## Координата X кожного місця появи, у пікселях світу.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var координати_місць_знахідок: PackedFloat32Array:
	get: return spawn_x
	set(value):
		spawn_x = value
		emit_changed()

@export_storage var height_above_bed: PackedFloat32Array = PackedFloat32Array([16, 11, 14, 15, 18, 13, 14, 15, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14])
## Висота кожної знахідки над дном, якщо вона не плаває у товщі води.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var висота_знахідок_над_дном: PackedFloat32Array:
	get: return height_above_bed
	set(value):
		height_above_bed = value
		emit_changed()

@export_storage var suspended_depth: PackedFloat32Array = PackedFloat32Array([105, 0, 0, 0, 93, 0, 0, 156, 0, 118, 90, 108, 78, 112, 178, 220, 235, 255, 290, 320, 350, 270])
## Глибина появи під поверхнею води; нуль означає знахідку на дні.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var глибина_плаваючих_знахідок: PackedFloat32Array:
	get: return suspended_depth
	set(value):
		suspended_depth = value
		emit_changed()

@export_group("Течія та відновлення знахідок")
## One arrival per interval at level zero. Shop rate divides this duration.
@export_storage var spawn_interval: float = 8.0
## Секунди між появами при нульовому рівні покращення; множник швидкості ділить цей час.
@export_custom(PROPERTY_HINT_RANGE, "1,120,.25", PROPERTY_USAGE_EDITOR) var інтервал_появи_знахідок: float:
	get: return spawn_interval
	set(value):
		spawn_interval = value
		emit_changed()

@export_storage var emerge_seconds: float = 1.4
## Тривалість плавної появи нової знахідки.
@export_custom(PROPERTY_HINT_RANGE, ".25,6,.05", PROPERTY_USAGE_EDITOR) var тривалість_появи_знахідки: float:
	get: return emerge_seconds
	set(value):
		emerge_seconds = value
		emit_changed()

@export_storage var arrival_drift: float = 12.0
## Початкове зміщення нової знахідки течією, у пікселях.
@export_custom(PROPERTY_HINT_RANGE, "2,30,.25", PROPERTY_USAGE_EDITOR) var зміщення_під_час_появи: float:
	get: return arrival_drift
	set(value):
		arrival_drift = value
		emit_changed()

@export_storage var spawn_scatter: float = 12.0
## Максимальне відхилення положення після відновлення, пікселів.
@export_custom(PROPERTY_HINT_RANGE, "0,32,.25", PROPERTY_USAGE_EDITOR) var розкид_місця_появи: float:
	get: return spawn_scatter
	set(value):
		spawn_scatter = value
		emit_changed()

@export_storage var lost_item_sink_speed: float = 48.0
## Швидкість падіння знахідки після обриву волосіні.
@export_custom(PROPERTY_HINT_RANGE, "6,150,.5", PROPERTY_USAGE_EDITOR) var швидкість_загубленої_знахідки: float:
	get: return lost_item_sink_speed
	set(value):
		lost_item_sink_speed = value
		emit_changed()

@export_storage var loss_sink_distance: float = 32.0
## Відстань видимого падіння після обриву перед початком згасання. Дно зупиняє падіння раніше.
@export_custom(PROPERTY_HINT_RANGE, "8,70,1", PROPERTY_USAGE_EDITOR) var відстань_падіння_знахідки: float:
	get: return loss_sink_distance
	set(value):
		loss_sink_distance = value
		emit_changed()

@export_storage var loss_fade_seconds: float = 0.85
## Тривалість зникнення загубленої знахідки. Після цього нова плавно з’явиться в іншому місці.
@export_custom(PROPERTY_HINT_RANGE, ".25,4,.05", PROPERTY_USAGE_EDITOR) var тривалість_згасання_знахідки: float:
	get: return loss_fade_seconds
	set(value):
		loss_fade_seconds = value
		emit_changed()

@export_storage var loss_relocation: float = 38.0
## Бажане мінімальне зміщення нової знахідки від місця зникнення, у пікселях.
@export_custom(PROPERTY_HINT_RANGE, "16,70,1", PROPERTY_USAGE_EDITOR) var відстань_повторної_появи: float:
	get: return loss_relocation
	set(value):
		loss_relocation = value
		emit_changed()

## Stable site IDs initially occupied on a brand-new save, not a cast-time reset.
@export_storage var initial_debris_sites := PackedInt32Array([0, 1, 3, 6, 9, 10, 11, 14, 15, 16, 17, 18, 19])
## Індекси місць, зайнятих при створенні нового збереження. Не скидаються при закиданні.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var початкові_місця_знахідок: PackedInt32Array:
	get: return initial_debris_sites
	set(value):
		initial_debris_sites = value
		emit_changed()

## Incoming current favors these accessible sites when a starter location is vacant.
@export_storage var shallow_drift_sites := PackedInt32Array([0, 9, 10, 11, 12, 13])
## Індекси доступних початківцю місць, які течія час від часу заповнює в першу чергу.
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR) var пріоритетні_мілководні_місця: PackedInt32Array:
	get: return shallow_drift_sites
	set(value):
		shallow_drift_sites = value
		emit_changed()

const MATERIAL_COUNT := Catalog.COUNT
const WORLD_WIDTH := 960.0
const VIEW_WIDTH := 704.0

func valid() -> bool:
	if not is_finite(плавність_мітки_закидання) or плавність_мітки_закидання < 0.0 or плавність_мітки_закидання > 40.0: return false
	# Inspector slider ranges do not protect resources loaded or generated in code.
	# Reject invalid ratios, inverted limits and non-finite values before simulation.
	var strictly_positive := [
		sink_speed, sink_response, steering_response, braking_response,
		full_steer_distance, pickup_radius, cast_reach_per_line_pixel, floor_clearance, puck_radius, descend_entry_depth,
		entry_seconds, cast_base_seconds, dock_lift_seconds, snap_return_seconds,
		camera_follow_response, camera_return_response, keyboard_cast_step, waterline_click_slop,
		spawn_interval, emerge_seconds, arrival_drift, lost_item_sink_speed, loss_sink_distance, loss_fade_seconds, loss_relocation, right_edge_padding, splash_seconds, pickup_seconds, credit_seconds, stock_pop_seconds, timer_urgent_seconds
	]
	for value: float in strictly_positive:
		if not is_finite(value) or value <= 0.0:
			return false
	for value: float in [вільна_зона_по_горизонталі, вільна_зона_по_вертикалі, випередження_камери, межа_випередження, spawn_scatter, load_drag_per_find, mouse_dead_zone, cast_seconds_per_pixel, cast_arc_height, cast_arc_per_pixel, left_water_limit, snap_hold_seconds]:
		if not is_finite(value) or value < 0.0:
			return false
	if not is_finite(cast_windup_fraction) or cast_windup_fraction <= 0.0 or cast_windup_fraction >= 1.0:
		return false
	if not is_finite(camera_height_fraction) or camera_height_fraction <= 0.0 or camera_height_fraction >= 1.0:
		return false
	if not is_finite(cast_min_x) or cast_min_x < left_water_limit or cast_min_x >= VIEW_WIDTH - right_edge_padding:
		return false
	if snap_hold_seconds >= snap_return_seconds:
		return false
	if item_names.size() != MATERIAL_COUNT or item_prices.size() != MATERIAL_COUNT:
		return false
	# Reject invalid spawn policy values even when edited outside the Inspector.
	for ratio: float in [bottom_right_spawn_weight,bottom_right_start_fraction,starter_depth_fraction,spawn_time_fraction,spawn_line_fraction,spawn_right_reach_fraction]:
		if not is_finite(ratio) or ratio<0.0 or ratio>1.0:
			return false
	if starter_quota<1 or placement_attempts<8 or placement_attempts>500 or not is_finite(bottom_band_depth) or bottom_band_depth<10.0 or not is_finite(spawn_separation_factor) or spawn_separation_factor<=0.0:
		return false
	var spawn_count := spawn_kinds.size()
	if spawn_capacity < 1 or spawn_count == 0 or spawn_x.size() != spawn_count or height_above_bed.size() != spawn_count or suspended_depth.size() != spawn_count:
		return false
	for kind in range(MATERIAL_COUNT):
		if item_names[kind].is_empty() or item_prices[kind] < 1:
			return false
	for spawn in Array(initial_debris_sites)+Array(shallow_drift_sites):
		if spawn < 0 or spawn >= spawn_count:
			return false
	for spot in range(spawn_count):
		if spawn_kinds[spot] < 0 or spawn_kinds[spot] >= MATERIAL_COUNT:
			return false
		if not is_finite(spawn_x[spot]) or spawn_x[spot] < left_water_limit or spawn_x[spot] > WORLD_WIDTH - right_edge_padding:
			return false
		if not is_finite(height_above_bed[spot]) or height_above_bed[spot] < 0.0 or not is_finite(suspended_depth[spot]) or suspended_depth[spot] < 0.0:
			return false
	return true
