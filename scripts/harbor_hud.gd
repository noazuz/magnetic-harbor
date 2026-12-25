extends Control
## Native scene controls own layout and artwork. Only display-state and
## animated values are updated by the game; no procedural HUD geometry.
# The little +N stays inside the bag plaque throughout its arc.
const PICKUP_LOWER_CLEARANCE := 2.0
const PICKUP_RISE := 3.0
const INK := Color("#e8dbb9")
const CREAM := Color("#eee0ba")
const GOLD := Color("#ffe1a0")
const SALE_TRAIL_SECONDS := 1.10
const PICKUP_PEAK_SCALE := 0.15
var game
@onready var dock: Control = $Причал
@onready var coin_icon: TextureRect = $Причал/Монета
@onready var wallet: Label = $Причал/Гаманець
@onready var coin_gain: Label = $Причал/ПрирістМонет
@onready var dock_bag: TextureRect = $Причал/ІконкаЗапасу
@onready var stock: Label = $Причал/Запас
@onready var stock_gain: Label = $Причал/ПрирістЗапасу
@onready var cargo: Control = $Вантаж
@onready var cargo_icon: TextureRect = $Вантаж/Іконка
@onready var cargo_quantity: Label = $Вантаж/Кількість
@onready var pickup_gain: Label = $Вантаж/ПрирістВилову
@onready var timer_block: Control = $Таймер
@onready var timer_icon: TextureRect = $Таймер/Іконка
@onready var timer_label: Label = $Таймер/Час
@onready var timer_meter: ProgressBar = $Таймер/Шкала
@onready var depth_notice: Label = $МежаЗанурення
@onready var tutorial_plate: Panel = $Завдання
@onready var tutorial_label: Label = $Завдання/Текст
## М'яка зміна приладів, коли поплавок пірнає або повертається.
@export_range(0.12,0.8,0.02,"suffix:с") var тривалість_появи_приладів: float = 0.30
@export_group("Попередження під водою")
@export_range(0.15,0.8,0.05,"suffix:с") var поява_попередження := 0.25
@export_range(0.5,5.0,0.1,"suffix:с") var тривалість_попередження := 2.35
@export_range(0.15,1.0,0.05,"suffix:с") var згасання_попередження := 0.45
@export_range(15.0,60.0,1.0,"suffix:пкс") var висота_попередження := 29.0
@export_group("")
var notice_start := -100.0
var was_taut := false
var last_notice_kind := ""
var notice_release := -100.0
var last_surface := true
var plate_age := 0.0
var stock_gain_origin := Vector2.ZERO
var coin_gain_origin := Vector2.ZERO
var pickup_gain_origin := Vector2.ZERO

func bind(owner_game) -> void:
	game = owner_game
	stock_gain_origin = stock_gain.position
	coin_gain_origin = coin_gain.position
	pickup_gain_origin = pickup_gain.position
	refresh()

func refresh() -> void:
	if game == null or dock == null:
		return
	var objective: String=game.tutorial_objective()
	tutorial_plate.visible = not objective.is_empty()
	if tutorial_label.text!=objective:
		tutorial_label.text = objective
		var font := tutorial_label.get_theme_font("font")
		var text_width := font.get_string_size(objective,HORIZONTAL_ALIGNMENT_LEFT,-1,tutorial_label.get_theme_font_size("font_size")).x
		var plate_width := clampf(text_width+24.0,145.0,268.0)
		tutorial_plate.size.x=plate_width
		tutorial_plate.position.x=281.0-plate_width*.5
		tutorial_label.size.x=plate_width-12.0
	var surface: bool = game.mode in [game.SURFACE_AIM, game.CASTING]
	if surface != last_surface:
		last_surface = surface
		plate_age = game.phase
	var entry_fraction: float = clampf((game.phase-plate_age)/тривалість_появи_приладів,0.0,1.0)
	var reveal := smoothstep(0.0,1.0,entry_fraction)
	# The backing and letters appear as a unit. These readouts never receive clicks.
	for instrument in [dock] if surface else [cargo,timer_block]:
		instrument.modulate.a = lerpf(.62,1.0,reveal)
	dock.visible = surface
	cargo.visible = not surface
	timer_block.visible = game.mode in [game.DESCENDING, game.DIVING]
	_refresh_limit_notice()
	if surface:
		var gain: float = game.wallet_gain_pulse()
		coin_icon.scale = Vector2(1.0-0.07*gain,1.0+0.16*gain)
		coin_icon.rotation = -0.12 * gain
		coin_icon.modulate = Color.WHITE.lerp(Color("#fff1c3"), gain)
		wallet.text = str(game.wallet_shown())
		wallet.add_theme_color_override("font_color", INK.lerp(GOLD, gain * 0.67))
		var stock_pulse: float = clampf(game.stock_pop_left / game.tuning.stock_pop_seconds, 0, 1)
		var settle := sin(stock_pulse*PI)
		dock_bag.scale = Vector2(1.0+0.13*settle,1.0-0.07*settle)
		dock_bag.rotation = 0.07*settle
		stock.text = str(game.ledger.total_quantity())
		stock_gain.visible = game.stock_pop_left > 0
		stock_gain.text = "+%d" % game.landed_count
		stock_gain.position = stock_gain_origin - Vector2(0, 3 * (1 - stock_pulse))
		stock_gain.modulate.a = stock_pulse
		coin_gain.visible = game.wallet_gain > 0 and game.wallet_age < SALE_TRAIL_SECONDS
		var progress: float = clampf(game.wallet_age / SALE_TRAIL_SECONDS, 0, 1)
		coin_gain.text = "+%d" % game.wallet_gain
		coin_gain.modulate.a = smoothstep(0, 0.10, progress) * (1 - smoothstep(0.52, 1.0, progress))
		coin_gain.position = coin_gain_origin - Vector2(0, 5.3 * progress)
	else:
		var pick: float = clampf(game.pickup_time / game.tuning.pickup_seconds, 0, 1)
		var press := sin((1 - pick) * PI) * pick
		cargo_icon.scale = Vector2(1.0+PICKUP_PEAK_SCALE*press,1.0-0.07*press)
		cargo_icon.rotation = -0.10*press
		cargo_quantity.text = str(game.cargo_count())
		pickup_gain.visible = pick > 0.04 and game.cargo_count()>0 and game.mode == game.DIVING
		pickup_gain.modulate.a = pick
		pickup_gain.position = pickup_gain_origin + Vector2.DOWN * (PICKUP_LOWER_CLEARANCE - PICKUP_RISE * (1.0 - pick))
	if timer_block.visible:
		var unlimited: bool=game.debug_time_enabled()
		var q: float = 1.0 if unlimited else clampf(game.dive_left / game.dive_budget, 0, 1)
		var urgency := 0.0 if unlimited else 1.0 - smoothstep(0, game.tuning.timer_urgent_seconds, float(game.dive_left))
		timer_icon.rotation = 0.045 * urgency * sin(game.phase*4.0)
		timer_icon.modulate = Color.WHITE.lerp(Color("#ffc5aa"), urgency)
		timer_meter.value = q
		timer_meter.modulate = Color.WHITE.lerp(Color("#e5a37e"), urgency)
		timer_label.text = "∞" if unlimited else "%d s" % ceili(game.dive_left)
		timer_label.add_theme_color_override("font_color", CREAM.lerp(Color("#ecc09f"), urgency))

## A one-shot contextual notice follows the actual magnet in camera space.
## Hysteresis prevents repeating sounds when the rope constraint jitters.
func _refresh_limit_notice() -> void:
	var active: bool = game.mode==game.DIVING and not game.lifting and game.hook.y>=game.SURFACE
	var taut: bool = active and game.descent_limit_reason()==game.DescentLimit.TETHER
	var banked: bool = game.mode==game.SURFACE_AIM and game.phase-game.treasure_banked_at<тривалість_попередження
	var kind := "treasure" if banked else ("heavy" if active and game.chest_locked_nearby() else ("line" if taut else ""))
	if not active and not banked:
		was_taut=false
		last_notice_kind=""
		notice_start=-100.0
		depth_notice.hide()
		return
	if not kind.is_empty():
		notice_release=-100.0
		if not was_taut or kind!=last_notice_kind:
			was_taut=true
			last_notice_kind=kind
			notice_start=game.phase
			match kind:
				"treasure": depth_notice.text="Treasure recovered!"
				"heavy": depth_notice.text="Heavy chest · Max line needed"
				_: depth_notice.text="Line taut · Upgrade Line" if game.ledger.upgrade_level("line")<game.rules.cap("line") else "Maximum line length"
			if kind!="treasure": game.sfx.cue("line_limit")
	elif was_taut:
		if notice_release<0.0: notice_release=game.phase
		if game.phase-notice_release>0.6: was_taut=false
	var age: float=game.phase-notice_start
	var fade_in := maxf(0.01,поява_попередження)
	var fade_out := maxf(0.01,згасання_попередження)
	var duration := maxf(fade_in+fade_out,тривалість_попередження)
	var alpha := smoothstep(0.0,fade_in,age)*(1.0-smoothstep(duration-fade_out,duration,age))
	depth_notice.visible=age>=0.0 and age<duration
	depth_notice.modulate.a=alpha
	if depth_notice.visible:
		var point: Vector2=Vector2(game.DESIGN.x*.5,76.0) if banked else game._screen_point(game.hook)
		var rise := 7.0*smoothstep(0.0,fade_in,age)
		depth_notice.position=Vector2(clampf(point.x-depth_notice.size.x*.5,4.0,game.DESIGN.x-depth_notice.size.x-4.0),maxf(39.0,point.y-висота_попередження-rise))
