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
@onready var dock: Control = $Dock
@onready var coin_icon: TextureRect = $Dock/Coin
@onready var wallet: Label = $Dock/Wallet
@onready var coin_gain: Label = $Dock/CoinGain
@onready var dock_bag: TextureRect = $Dock/StockIcon
@onready var stock: Label = $Dock/Stock
@onready var stock_gain: Label = $Dock/StockGain
@onready var cargo: Control = $Cargo
@onready var cargo_icon: TextureRect = $Cargo/Icon
@onready var cargo_quantity: Label = $Cargo/Quantity
@onready var pickup_gain: Label = $Cargo/PickupGain
@onready var timer_block: Control = $TimerBlock
@onready var timer_icon: TextureRect = $TimerBlock/Icon
@onready var timer_label: Label = $TimerBlock/Time
@onready var timer_meter: ProgressBar = $TimerBlock/Meter
## М'яка зміна приладів, коли поплавок пірнає або повертається.
@export_range(0.12,0.8,0.02,"suffix:с") var тривалість_появи_приладів: float = 0.30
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
		cargo_quantity.text = str(game.carry.size())
		pickup_gain.visible = pick > 0.04 and not game.carry.is_empty() and game.mode == game.DIVING
		pickup_gain.modulate.a = pick
		pickup_gain.position = pickup_gain_origin + Vector2.DOWN * (PICKUP_LOWER_CLEARANCE - PICKUP_RISE * (1.0 - pick))
	if timer_block.visible:
		var q: float = clampf(game.dive_left / game.dive_budget, 0, 1)
		var urgency := 1.0 - smoothstep(0, game.tuning.timer_urgent_seconds, float(game.dive_left))
		timer_icon.rotation = 0.045 * urgency * sin(game.phase*4.0)
		timer_icon.modulate = Color.WHITE.lerp(Color("#ffc5aa"), urgency)
		timer_meter.value = q
		timer_meter.modulate = Color.WHITE.lerp(Color("#e5a37e"), urgency)
		timer_label.text = "%d s" % ceili(game.dive_left)
		timer_label.add_theme_color_override("font_color", CREAM.lerp(Color("#ecc09f"), urgency))
