extends Resource
## Фізика у світових пікселях та секундах. Гра продовжує сама перевіряти дно.
@export_group("Рух у воді")
## Частка швидкості падіння, компенсована плавучістю (0–1).
@export_range(0.0,0.8,0.01) var частка_плавучості: float = 0.08
## Швидкість піднімання порожнього магніту при утриманні Space (пкс/с).
@export_range(15.0,200.0,1.0) var швидкість_підйому: float = 118.0
## Швидкість реакції підйому при натисканні Space (1/с).
@export_range(0.1,16.0,0.1) var реакція_підйому: float = 6.2
## Частка втраченої швидкості за кожну знахідку.
@export_range(0.0,0.2,0.005) var сповільнення_за_знахідку: float = 0.045
## Нижня межа частки швидкості з вантажем.
@export_range(0.2,1.0,0.01) var мінімальна_частка_швидкості: float = 0.62
## Частка поперечної швидкості керування при натягнутій лісці.
@export_range(0.0,0.65,0.01) var керування_при_натягу: float = 0.28
## Радіус контакту з поплавком, у світових пікселях.
@export_range(7.0,15.0,0.5) var радіус_поплавка: float = 9.0
## Додаткова швидкість падіння, доки натиснуто S (пкс/с).
@export_range(0.0,120.0,1.0) var додаткова_швидкість_занурення: float = 42.0
## Додаткова реакція на утримання S (1/с). При відпусканні діє звичайний опір води.
@export_range(0.0,12.0,0.1) var додаткова_реакція_занурення: float = 2.2
@export_group("Ліска")
## Товщина ліски у світових пікселях.
@export_range(0.5,3.0,0.1) var товщина_ліски: float = 1.0
## Максимальне провисання ліски (пкс).
@export_range(0.0,35.0,0.5) var граничне_провисання: float = 12.0
## Спокійне провисання над водою (пкс).
@export_range(0.0,25.0,0.5) var провисання_над_водою: float = 9.0
## Амплітуда коливання послабленої ліски (пкс).
@export_range(0.0,5.0,0.1) var амплітуда_коливання: float = 1.1
## Частка відстані до межі кабелю, з якої він помітно натягується.
@export_range(0.1,0.98,0.01) var поріг_натягу: float = 0.72
## Плавність переходу натягу та провисання (1/с).
@export_range(0.5,20.0,0.1) var реакція_натягу: float = 7.0
## Кількість відрізків на кривій. 16-24 достатньо для піксельного стилю.
@export_range(5,48,1) var відрізки_ліски: int = 20
@export_group("Вигляд")
@export var колір_над_водою := Color("#8c8275")
@export var колір_у_воді := Color("#88a49c")
@export var колір_на_глибині := Color("#657f86")
## Частота змінювання пози магніту (градуси на один кадр спрайта).
@export_range(1.0,18.0,0.5) var кут_між_позами: float = 7.0
## Radius of the physical bank docking contact; no separate surface landing.
@export_range(0.2,4.0,0.1,"suffix:пкс") var радіус_контакту_причалу: float = 0.5
var bank_contact_radius: float:
	get: return радіус_контакту_причалу
	set(value): радіус_контакту_причалу=value

const MIN_AXIS := 0.01
var reel_side_fraction: float:
	get: return керування_при_натягу
	set(value): керування_при_натягу=value
var mooring_radius: float:
	get: return радіус_поплавка
	set(value): радіус_поплавка=value

# Stable programmatic accessors; only Ukrainian fields are exported to Inspector.
var sink_boost_speed: float:
	get: return додаткова_швидкість_занурення
	set(value): додаткова_швидкість_занурення=value
var sink_boost_response: float:
	get: return додаткова_реакція_занурення
	set(value): додаткова_реакція_занурення=value
var buoyancy_fraction: float:
	get: return частка_плавучості
	set(value): частка_плавучості=value
var lift_speed: float:
	get: return швидкість_підйому
	set(value): швидкість_підйому=value
var lift_response: float:
	get: return реакція_підйому
	set(value): реакція_підйому=value
var load_drag_per_item: float:
	get: return сповільнення_за_знахідку
	set(value): сповільнення_за_знахідку=value
var minimum_loaded_speed: float:
	get: return мінімальна_частка_швидкості
	set(value): мінімальна_частка_швидкості=value
var line_width: float:
	get: return товщина_ліски
	set(value): товщина_ліски=value
var max_slack: float:
	get: return граничне_провисання
	set(value): граничне_провисання=value
var surface_slack: float:
	get: return провисання_над_водою
	set(value): провисання_над_водою=value
var sway_amplitude: float:
	get: return амплітуда_коливання
	set(value): амплітуда_коливання=value
var tension_start: float:
	get: return поріг_натягу
	set(value): поріг_натягу=value
var rope_segments: int:
	get: return відрізки_ліски
	set(value): відрізки_ліски=value
var dry_color: Color:
	get: return колір_над_водою
	set(value): колір_над_водою=value
var wet_color: Color:
	get: return колір_у_воді
	set(value): колір_у_воді=value
var deep_color: Color:
	get: return колір_на_глибині
	set(value): колір_на_глибині=value
var pose_step: float:
	get: return кут_між_позами
	set(value): кут_між_позами=value
var tension_response: float:
	get: return реакція_натягу
	set(value): реакція_натягу=value

func valid() -> bool:
	for value: float in [lift_speed,lift_response,line_width,pose_step,tension_response,bank_contact_radius]:
		if not is_finite(value) or value<=0.0:
			return false
	for value: float in [buoyancy_fraction,load_drag_per_item,max_slack,surface_slack,sway_amplitude,sink_boost_speed,sink_boost_response]:
		if not is_finite(value) or value<0.0:
			return false
	return is_finite(reel_side_fraction) and reel_side_fraction>=0.0 and reel_side_fraction<=0.65 and is_finite(mooring_radius) and mooring_radius>=7.0 and mooring_radius<=15.0 and buoyancy_fraction<1.0 and load_drag_per_item<=0.2 and is_finite(minimum_loaded_speed) and minimum_loaded_speed>0.0 and minimum_loaded_speed<=1.0 and is_finite(tension_start) and tension_start>0.0 and tension_start<1.0 and rope_segments>=5 and rope_segments<=48

func loaded_speed_factor(cargo_count: int) -> float:
	return maxf(minimum_loaded_speed,1.0-float(maxi(cargo_count,0))*load_drag_per_item)
