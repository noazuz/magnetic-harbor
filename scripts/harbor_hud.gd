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
const DOCK_NUMBER_WIDTH := 52.0
const STOCK_NUMBER_WIDTH := 34.0
const DOCK_END_MARGIN := 9.0
var game
@onready var dock: Control = $Pier
@onready var dock_plate: Panel = $Pier/Background
@onready var stock_plate: Panel = $Pier/StockPlate
@onready var menu_rail: Control = $MenuRail
@onready var coin_icon: TextureRect = $Pier/Coin
@onready var wallet: Label = $Pier/Wallet
@onready var coin_gain: Label = $Pier/CoinGain
@onready var dock_bag: TextureRect = $Pier/StockIcon
@onready var stock: Label = $Pier/Stock
@onready var stock_gain: Label = $Pier/StockGain
@onready var cargo: Control = $Cargo
@onready var cargo_icon: TextureRect = $Cargo/Icon
@onready var cargo_quantity: Label = $Cargo/Quantity
@onready var pickup_gain: Label = $Cargo/CatchGain
@onready var timer_block: Control = $Timer
@onready var timer_icon: TextureRect = $Timer/Icon
@onready var timer_label: Label = $Timer/Time
@onready var timer_meter: ProgressBar = $Timer/Meter
@onready var depth_notice: Label = $DiveLimit
@onready var line_block: Control = $LineHealth
@onready var line_meter: ProgressBar = $LineHealth/Meter
var _line_shown := 0.0
var _line_seen_at := 0.0
@onready var tutorial_plate: Panel = $Objective
@onready var tutorial_label: Label = $Objective/Text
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
	skills_button.pressed.connect(_open_skills)
	var rail_buttons: Array[Button]=[game.inventory_ui.get_node("Open"),game.shop_ui.get_node("Open")]
	menu_rail.bind(rail_buttons)
	game.progression_changed.connect(_refresh_progression)
	game.catch_progressed.connect(_on_catch_progressed)
	refresh()

## A theme override re-lays out the label, so apply it only on a real change.
var _inks: Dictionary = {}
func _ink(label: Label, tint: Color) -> void:
	if _inks.get(label)==tint: return
	_inks[label]=tint
	label.add_theme_color_override("font_color",tint)

## The plaque stays compact for small numbers and grows for long ones.
var _dock_text := ""
func _fit_dock() -> void:
	var shown:=wallet.text+"|"+stock.text
	if shown==_dock_text:return
	_dock_text=shown
	# Exact source plate geometry remains fixed. Unusually long real values
	# fit by smaller font rather than stretching the approved artwork.
	for label in [wallet,stock]:
		var font:Font=label.get_theme_font("font")
		var point:=14
		while point>7 and font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,point).x>label.size.x-2:point-=1
		label.add_theme_font_size_override("font_size",point)
	stock_gain_origin.x=stock.position.x

func refresh() -> void:
	if game == null or dock == null:
		return
	_refresh_progression()
	var objective: String=game.tutorial_objective()
	tutorial_plate.visible = not objective.is_empty()
	# The compact center instrument stays below the tutorial objective if present.
	experience_meter.position.y=42.0 if tutorial_plate.visible else 8.0
	if tutorial_label.text!=objective:
		tutorial_label.text = objective
		var font := tutorial_label.get_theme_font("font")
		var text_width := font.get_string_size(objective,HORIZONTAL_ALIGNMENT_LEFT,-1,tutorial_label.get_theme_font_size("font_size")).x
		var plate_width := clampf(text_width+24.0,145.0,260.0)
		tutorial_plate.size.x=plate_width
		tutorial_plate.position.x=290.0-plate_width*.5
		tutorial_label.size.x=plate_width-16.0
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
	_refresh_line_health()
	if surface:
		var gain: float = game.wallet_gain_pulse()
		coin_icon.scale = Vector2(1.0-0.07*gain,1.0+0.16*gain)
		coin_icon.rotation = -0.12 * gain
		coin_icon.modulate = Color.WHITE.lerp(Color("#fff1c3"), gain)
		dock_plate.modulate=Color.WHITE.lerp(Color("#fff0bb"),gain*.35)
		wallet.text = str(game.wallet_shown())
		_ink(wallet, INK.lerp(GOLD, gain * 0.67))
		var stock_pulse: float = clampf(game.stock_pop_left / game.tuning.stock_pop_seconds, 0, 1)
		var settle := sin(stock_pulse*PI)
		dock_bag.scale = Vector2(1.0+0.13*settle,1.0-0.07*settle)
		dock_bag.rotation = 0.07*settle
		stock_plate.modulate=Color.WHITE.lerp(Color("#9eeaea"),settle*.25)
		stock.text = str(game.ledger.total_quantity())
		_fit_dock()
		_layout_top_instruments()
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
		_ink(timer_label, CREAM.lerp(Color("#ecc09f"), urgency))

func _layout_top_instruments()->void:
	var left_edge:=stock_plate.position.x+stock_plate.size.x+7.0
	var right_edge:=640.0-8.0
	for button in [game.inventory_ui.get_node("Open"),game.shop_ui.get_node("Open")]:
		if button.visible:right_edge=minf(right_edge,button.position.x-7.0)
	var centered_x:=320.0-experience_meter.size.x*.5
	var fits_top:=left_edge+experience_meter.size.x<=right_edge
	var gauge_x:=clampf(centered_x,left_edge,right_edge-experience_meter.size.x) if fits_top else centered_x
	if tutorial_plate.visible:
		var width:=tutorial_plate.size.x
		tutorial_plate.pivot_offset=Vector2(width*.5,0.0)
		if left_edge+width<=right_edge:
			tutorial_plate.position=Vector2(clampf(290.0-width*.5,left_edge,right_edge-width),7.0)
		else:
			tutorial_plate.position=Vector2(290.0-width*.5,43.0)
		experience_meter.position=Vector2(gauge_x,tutorial_plate.position.y+35.0)
	else:
		experience_meter.position=Vector2(gauge_x,2.68 if fits_top else 43.0)

## The line gauge appears with the first threat and stays while it is worn.
func _refresh_line_health() -> void:
	var hunters=game.renderer.line_hunters
	var active: bool=game.is_hunting_region() and game.mode==game.DIVING
	var wanted:=1.0 if active and (hunters.alert>.05 or hunters.integrity<.999 or game.expedition.rival()!=null) else 0.0
	var step:=clampf(game.phase-_line_seen_at,0.0,.1)
	_line_seen_at=game.phase
	_line_shown=move_toward(_line_shown,wanted,step*4.0) if active else 0.0
	line_block.visible=_line_shown>.01
	if not line_block.visible: return
	var danger:=1.0-smoothstep(.15,.60,float(hunters.integrity))
	var throb: float=.5+.5*sin(game.phase*11.0) if hunters.holding() else 0.0
	line_block.modulate.a=_line_shown
	line_meter.value=lerpf(line_meter.value,hunters.integrity,1.0-exp(-step*14.0)) if _line_shown>.1 else hunters.integrity
	line_meter.modulate=Color.WHITE.lerp(Color("#ff8f6e"),maxf(danger,throb*.7))

## A one-shot contextual notice follows the actual magnet in camera space.
## Hysteresis prevents repeating sounds when the rope constraint jitters.
func _refresh_limit_notice() -> void:
	var active: bool = game.mode==game.DIVING and not game.lifting and game.hook.y>=game.SURFACE
	var taut: bool = active and game.descent_limit_reason()==game.DescentLimit.TETHER
	var banked: bool = game.mode==game.SURFACE_AIM and game.phase-game.treasure_banked_at<тривалість_попередження
	var bitten: bool = game.mode==game.DIVING and game.is_hunting_region() and game.renderer.line_hunters.holding()
	active=active or bitten
	var kind := "treasure" if banked else "bite" if bitten else ("heavy" if active and game.chest_locked_nearby() else ("line" if taut else ""))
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
				"bite": depth_notice.text="Fish on the line! Shake it: A / D"
				"heavy": depth_notice.text="Heavy chest · Max line needed"
				_: depth_notice.text="Line taut · Upgrade Line" if game.ledger.upgrade_level("line")<game.rules.cap("line") else "Maximum line length"
			if kind not in ["treasure","bite"]: game.sfx.cue("line_limit")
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

## Experience is presented only on real gain. Independent fade, fill and
## dwell tweens preserve every level boundary, even during rapid pickups.
@onready var progression_view: Control = $Progression
@onready var experience_meter: ProgressBar = $ExperienceBar
@onready var skills_button: Button = $Progression/SkillsButton
@onready var skill_points_badge: Panel = $Progression/SkillsButton/PointsBadge
@onready var skill_points_number: Label = $Progression/SkillsButton/PointsBadge/Number
const XP_SHOW_SECONDS:=0.24
const XP_FILL_SECONDS:=0.60
const XP_WRAP_SECONDS:=0.24
const XP_DWELL_SECONDS:=2.0
const XP_HIDE_SECONDS:=0.80
var _xp_fade:Tween
var _xp_fill:Tween
var _xp_dwell:Tween
var _xp_pending:Array[Dictionary]=[]
var _xp_model
var _xp_last_total:int=-1
var _xp_last_level:int=-1

func _open_skills() -> void:
	if game!=null and is_instance_valid(game.talent_ui):
		game.talent_ui.request_open(skills_button)

func _refresh_progression() -> void:
	if game==null or game.progression==null:return
	var model=game.progression
	var cap:int=model.next_level_xp()
	var live_level:Label=experience_meter.get_node("LevelText")
	var live_xp:Label=experience_meter.get_node("XpText")
	var level_text:="Level %d" % model.level
	var xp_text:="%d / %d XP" % [model.xp,cap] if cap>0 else "MAX LEVEL"
	if live_level.text!=level_text:live_level.text=level_text
	if live_xp.text!=xp_text:live_xp.text=xp_text
	var target:=clampf(float(model.xp)/float(cap),0.0,1.0) if cap>0 else 1.0
	# A new slot/load seeds the real ratio silently; it never impersonates gain.
	if _xp_model!=model or _xp_last_total<0 or model.total_xp<_xp_last_total:
		_reset_xp_popup(target)
		_xp_model=model
	elif model.total_xp>_xp_last_total:
		var levels:int=maxi(0,model.level-_xp_last_level)
		_queue_xp_gain(target,levels,cap==0)
	_xp_last_total=model.total_xp
	_xp_last_level=model.level
	var can_show:bool=is_instance_valid(game.talent_ui) and game.can_open_talents()
	var book_open:bool=is_instance_valid(game.talent_ui) and game.talent_ui.is_open
	var modal_chrome:bool=(book_open or game.dock_panel_open()) and game.mode==game.SURFACE_AIM and game.tutorial_stage()==game.Tutorial.Stage.COMPLETE and not game.title_menu.visible and not game.dialogue.visible and not game.debug_menu.visible
	skills_button.visible=can_show or modal_chrome
	skills_button.disabled=not can_show
	skills_button.mouse_filter=Control.MOUSE_FILTER_STOP if can_show else Control.MOUSE_FILTER_IGNORE
	skills_button.focus_mode=Control.FOCUS_ALL if can_show else Control.FOCUS_NONE
	skill_points_badge.visible=skills_button.visible and model.points>0
	$MapModalArt.visible=modal_chrome and game.ledger.treasure_quest==game.CatchLedger.TreasureQuest.MAP_UNLOCKED and not game.stranded() and not game.map_button.visible
	if skill_points_number.text!=str(model.points):skill_points_number.text=str(model.points)
	skills_button.accessibility_name="Open Talent Chart, %d available skill points" % model.points

func _reset_xp_popup(target:float)->void:
	for motion in [_xp_fade,_xp_fill,_xp_dwell]:
		if motion!=null and motion.is_valid():motion.kill()
	_xp_fade=null
	_xp_fill=null
	_xp_dwell=null
	_xp_pending.clear()
	experience_meter.value=target
	experience_meter.modulate.a=0.0
	experience_meter.hide()
	experience_meter.call("reset_compass")

func _queue_xp_gain(target:float,levels:int,max_level:bool)->void:
	# Same-level receipts waiting in the queue can share one smooth target;
	# a level-up is never coalesced away, and always gets a needle rotation.
	if levels==0 and not _xp_pending.is_empty() and int(_xp_pending.back().levels)==0:
		_xp_pending.back().target=target
	else:
		_xp_pending.append({"target":target,"levels":levels,"max_level":max_level})
	if _xp_dwell!=null and _xp_dwell.is_valid():_xp_dwell.kill()
	_xp_dwell=null
	if _xp_fade!=null and _xp_fade.is_valid():_xp_fade.kill()
	_xp_fade=null
	experience_meter.show()
	if ButtonFeedback.reduced_motion:
		experience_meter.modulate.a=1.0
		_start_xp_segment()
	elif experience_meter.modulate.a>=.999:
		experience_meter.modulate.a=1.0
		_start_xp_segment()
	else:
		# Reversal during fade-out starts at current alpha, never flashes.
		_xp_fade=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_xp_fade.tween_property(experience_meter,"modulate:a",1.0,XP_SHOW_SECONDS*(1.0-experience_meter.modulate.a)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_xp_fade.tween_callback(_start_xp_segment)

func _start_xp_segment()->void:
	if _xp_fill!=null and _xp_fill.is_running():return
	if _xp_pending.is_empty():return
	var event:Dictionary=_xp_pending.pop_front()
	# Distinct original chime, once per real level-up presentation.
	if int(event.levels)>0:game.sfx.cue("level_up")
	if ButtonFeedback.reduced_motion:
		experience_meter.value=float(event.target)
		_finish_xp_segment()
		return
	_xp_fill=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if int(event.levels)>0:
		experience_meter.call("celebrate_level")
		# First finish the preceding progress bar, then wrap to the new level.
		_xp_fill.tween_property(experience_meter,"value",1.0,XP_WRAP_SECONDS).set_trans(Tween.TRANS_SINE)
		if not bool(event.max_level):
			_xp_fill.tween_callback(func():experience_meter.value=0.0)
	_xp_fill.tween_property(experience_meter,"value",float(event.target),XP_FILL_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_xp_fill.tween_callback(_finish_xp_segment)

func _finish_xp_segment()->void:
	_xp_fill=null
	if not _xp_pending.is_empty():
		_start_xp_segment()
		return
	_xp_dwell=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_xp_dwell.tween_interval(XP_DWELL_SECONDS)
	_xp_dwell.tween_callback(_fade_xp_out)

func _fade_xp_out()->void:
	_xp_dwell=null
	if not _xp_pending.is_empty():return
	if ButtonFeedback.reduced_motion:
		experience_meter.modulate.a=0.0
		experience_meter.hide()
		return
	_xp_fade=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_xp_fade.tween_property(experience_meter,"modulate:a",0.0,XP_HIDE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_xp_fade.tween_callback(experience_meter.hide)

func _on_catch_progressed(xp_gain:int,_levels_gained:int)->void:
	# Same authoritative path for catch receipt or any later XP source.
	if xp_gain>0:_refresh_progression()
