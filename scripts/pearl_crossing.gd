extends RefCounted
## The pearl takes the boat to the next sea. A directed scene: the pearl wakes
## under the crane, shoots off on the line, jerks the hull twice, drags it over
## the waves stern first and tears it down at a slant; a breath of silence, then
## the last pull into the dark. The boat bursts out of the water elsewhere.
## Only the picture and its clock; harbor.gd changes the region in the dark.
enum Phase { NONE, PULL, DARK, RISE }
const State = preload("res://scripts/dive_state.gd")
## Beats of the scene in seconds. pearl_pull.wav is written to the same beats
## (tools/mermaid_song.mjs): change them together.
const SHOOT := 1.4
const FIRST := 1.8
const SECOND := 2.6
const DRAG := 3.3
const UNDER := 5.0
const HUSH := 7.4
const YANK := 8.3
const FINISH := 10.4
const BURST := .55
const MOST_DROPS := 460
enum Drop { SPRAY, BUBBLE, FOAM, MIST }
static var _ring: ImageTexture

var game
var tuning
var phase: int = Phase.NONE
var age := 0.0
## A crossing that could not be saved is not tried again until the next launch.
var given_up := false
## Where the hull has been dragged from its berth.
var _at := Vector2.ZERO
var _side := 1.0
var _slant := .75
var _pace := 1.0
## Over a shallow the hull is dragged farther along the waves first.
var _haul := 1.0
var _speed := 0.0
var _camera := Vector2.ZERO
var _drops: Array[Dictionary] = []
var _owed := {}
var _said := {}
var _rng := RandomNumberGenerator.new()

func _init(owner_game, texts) -> void:
	game = owner_game
	tuning = texts

func active() -> bool:
	return phase != Phase.NONE

## The world runs, although the player's hands are off it.
func moving() -> bool:
	return phase == Phase.PULL or phase == Phase.RISE

func begin() -> void:
	phase = Phase.PULL
	age = 0.0
	_at = Vector2.ZERO
	_speed = 0.0
	_camera = Vector2.ZERO
	_drops.clear()
	_owed.clear()
	_said.clear()
	_choose_way()

func go_dark() -> void:
	phase = Phase.DARK
	_drops.clear()

func rise() -> void:
	phase = Phase.RISE
	age = 0.0
	_at = Vector2.ZERO
	_said.clear()
	_side = game.crane_side()

func stop() -> void:
	phase = Phase.NONE
	_at = Vector2.ZERO
	_drops.clear()

# --- The way down -----------------------------------------------------------
## The slant with the most open water in front; the boat turns round when only
## the other side is free.
func _choose_way() -> void:
	_side = game.crane_side()
	var here := _best_slant(_side)
	var there := _best_slant(-_side)
	if here.y < 1300.0 and there.y > here.y + 250.0:
		_side = -_side
		here = there
		# The bow looks away from the pull.
		game.renderer.surface_view.boat_3d.steer(-_side)
	_slant = here.x
	_haul = here.z
	# The whole dive fits the water that is really there.
	var whole := 0.0
	var t := UNDER
	while t < FINISH:
		whole += _dive_speed(t) * .02
		t += .02
	_pace = clampf(here.y / whole, .3, 1.0)

## Angle, open water along it and how hard the hull is hauled before it.
func _best_slant(side: float) -> Vector3:
	var best := Vector3(deg_to_rad(tuning.кут_занурення), 0.0, 1.0)
	var top := -INF
	for haul: float in [1.0, 1.6, 2.3, 3.0]:
		for off: float in [0.0, -6.0, 6.0, -12.0, 12.0, 18.0, 24.0]:
			var angle := deg_to_rad(tuning.кут_занурення + off)
			var way := Vector2(cos(angle) * side, sin(angle))
			var from := Vector2(game.pulley_anchor.x + side * (90.0 + 250.0 * haul), State.SURFACE)
			var free := 0.0
			while free < tuning.довжина_занурення:
				var at := from + way * free
				if at.y > State.SURFACE + 80.0 and not game.collision_region.contains_water(at, 70.0): break
				if at.x < 200.0 or at.x > game.world_extent().x - 200.0: break
				free += 25.0
			var worth := free - absf(off) * 12.0 - (haul - 1.0) * 160.0
			if worth > top:
				top = worth
				best = Vector3(angle, free, haul)
	return best

func _dive_speed(t: float) -> float:
	var swim := (390.0 + 110.0 * smoothstep(UNDER, HUSH, t)) * (1.0 - .92 * smoothstep(HUSH - .1, HUSH + .4, t))
	return swim + 780.0 * smoothstep(YANK, YANK + .3, t)

func _speed_at(t: float) -> float:
	var pull := _after(FIRST, 6.0) * 150.0 + _after(SECOND, 5.0) * 330.0 + 300.0 * _haul * smoothstep(DRAG, UNDER - .1, t)
	return lerpf(pull, _dive_speed(t) * _pace, smoothstep(UNDER, UNDER + .4, t))

## 1 at the moment, then dying away.
func _after(moment: float, rate: float) -> float:
	return exp(-(age - moment) * rate) if age >= moment else 0.0

## The angle of travel: level over the waves, then the slant.
func _heading() -> float:
	var turn := smoothstep(UNDER - .3, UNDER + .5, age)
	var sway := .10 * sin((age - UNDER) * 2.6) * turn * (1.0 - smoothstep(HUSH, HUSH + .3, age))
	return _slant * turn * (1.0 - .35 * smoothstep(HUSH, YANK, age) * (1.0 - smoothstep(YANK, YANK + .25, age))) + sway

## True once, when the last light is gone.
func advance(dt: float) -> bool:
	age += dt
	_move_drops(dt)
	if phase == Phase.PULL:
		_speed = _speed_at(age)
		var angle := _heading()
		_at += Vector2(cos(angle) * _side, sin(angle)) * _speed * dt
		_shed(dt)
		return age >= FINISH
	if phase == Phase.RISE:
		_shed(dt)
		if _once("burst", BURST): game.sfx.cue("water_exit")
		if age >= tuning.виринання: phase = Phase.NONE
	return false

func _once(what: String, moment: float) -> bool:
	if age < moment or _said.has(what): return false
	_said[what] = true
	return true

# --- The hull and the line --------------------------------------------------
func shift() -> float:
	return _at.x if phase == Phase.PULL else 0.0

## How deep the waterline of the hull lies under the sea.
func sink() -> float:
	if phase == Phase.PULL:
		var bob := 9.0 * _after(FIRST, 3.0) + 15.0 * _after(SECOND, 2.6) + 11.0 * smoothstep(DRAG, DRAG + .8, age)
		return _at.y + bob
	if phase == Phase.RISE:
		if age < BURST: return lerpf(150.0, 60.0, pow(age / BURST, 2.0))
		var u := age - BURST
		# Out of the water like a cork, back in, and afloat.
		return 60.0 * exp(-9.0 * u) - 62.0 * sin(u * 5.0) * exp(-2.0 * u) * smoothstep(0.0, .12, u)
	return 150.0 if phase == Phase.DARK else 0.0

func _pitch() -> float:
	var steep: float = tuning.нахил
	var swing := 9.0 * _after(FIRST, 2.6) * cos((age - FIRST) * 7.0) + 17.0 * _after(SECOND, 2.4) * cos((age - SECOND) * 6.0)
	var pitch := swing + 22.0 * smoothstep(DRAG, DRAG + .9, age)
	pitch = lerpf(pitch, steep, smoothstep(UNDER - .55, UNDER + .45, age))
	pitch = lerpf(pitch, steep * .35, smoothstep(HUSH, YANK, age))
	return lerpf(pitch, steep + 7.0, smoothstep(YANK, YANK + .22, age))

func tilt() -> float:
	if phase == Phase.PULL:
		return -_side * deg_to_rad(_pitch()) + .014 * sin(age * 39.0) * minf(1.0, _speed / 200.0)
	if phase == Phase.RISE:
		var u := maxf(0.0, age - BURST)
		return _side * .78 * exp(-1.7 * u) * cos(u * 3.6)
	return 0.0

## The hull also rolls about its own length.
func roll() -> float:
	if phase == Phase.PULL:
		var wild := smoothstep(DRAG, UNDER, age) * (1.0 - .7 * smoothstep(HUSH, HUSH + .4, age)) + smoothstep(YANK, YANK + .3, age) * .8
		return .16 * _after(FIRST, 2.5) - .24 * _after(SECOND, 2.2) + .26 * sin(age * 2.7) * wild
	if phase == Phase.RISE: return .22 * exp(-1.5 * maxf(0.0, age - BURST)) * sin(maxf(0.0, age - BURST) * 4.4)
	return 0.0

func shake() -> float:
	if phase == Phase.RISE: return 5.0 * _after(BURST, 5.0)
	if phase != Phase.PULL: return 0.0
	var steady := .5 * smoothstep(.5, SHOOT, age) + 1.1 * smoothstep(DRAG, UNDER, age)
	steady *= 1.0 - smoothstep(HUSH - .1, HUSH + .3, age)
	return steady + 3.2 * _after(FIRST, 5.0) + 5.5 * _after(SECOND, 4.5) + 8.0 * _after(UNDER, 3.6) + 9.0 * _after(YANK, 1.6)

## From the crane to the magnet with the pearl: it runs ahead of the boat.
func drop() -> Vector2:
	if phase != Phase.PULL: return Vector2.ZERO
	var out := 108.0 * pow(clampf((age - SHOOT) / (FIRST - SHOOT), 0.0, 1.0), 1.6)
	out -= 16.0 * _after(FIRST, 7.0) + 22.0 * _after(SECOND, 6.0)
	out = lerpf(out, 88.0, smoothstep(UNDER, UNDER + .5, age))
	out = lerpf(out, 60.0, smoothstep(HUSH, YANK - .1, age))
	out = lerpf(out, 90.0, smoothstep(YANK, YANK + .16, age))
	# First it drops and swings out, then it leads along the way.
	var angle := lerpf(deg_to_rad(68.0), deg_to_rad(24.0), smoothstep(SECOND, UNDER - .6, age))
	angle = lerpf(angle, _heading() + .10, smoothstep(UNDER - .5, UNDER + .4, age))
	var tremble := Vector2(sin(age * 61.0), sin(age * 47.0)) * 1.1 * smoothstep(.3, SHOOT, age) * (1.0 - smoothstep(SHOOT, FIRST, age))
	return Vector2(cos(angle) * _side, sin(angle)) * maxf(0.0, out) + tremble

## How strongly the pearl burns.
func glow() -> float:
	if phase != Phase.PULL: return 1.0
	var power := .5 + .9 * smoothstep(.2, SHOOT, age) + .5 * _after(SHOOT, 3.0) + .35 * smoothstep(UNDER, UNDER + 1.0, age)
	power = lerpf(power, .45 + .15 * sin(age * 9.0), smoothstep(HUSH, HUSH + .5, age))
	return lerpf(power, 2.6, smoothstep(YANK - .12, YANK + .1, age))

## The light in the wheelhouse goes out in the silence.
func cabin_light() -> float:
	if phase != Phase.PULL or age < UNDER: return 0.0
	var dying := smoothstep(HUSH + .1, HUSH + .75, age)
	return (1.0 - dying) * (1.0 if sin(age * 23.0) + sin(age * 37.0) > -.9 - dying else .25)

func hull_middle() -> Vector2:
	return game.boat_pose * Vector2(86, 84)

# --- The camera -------------------------------------------------------------
## Called after the boat has taken its place in this step.
func follow(surface: Vector2, dt: float) -> Vector2:
	if phase != Phase.PULL:
		return surface + _jolt()
	var below := smoothstep(UNDER - .1, UNDER + .8, age)
	var goal := Vector2(_at.x, 0.0)
	goal.y = (_at.y - 40.0) * below
	# Look ahead of the hull, except where it is torn out of the frame.
	goal += Vector2(_side * 46.0, 34.0 * below) * smoothstep(DRAG, UNDER, age) + Vector2(cos(_heading()) * _side, sin(_heading())) * _speed * .16 * below
	_camera = _camera.lerp(goal, 1.0 - exp(-dt * lerpf(4.2, 4.0, smoothstep(YANK - .1, YANK + .1, age))))
	var place := surface + _camera
	var room := Vector2(game.world_extent()) - Vector2(State.VIEW)
	return place.clamp(Vector2(0, surface.y), room) + _jolt()

func _jolt() -> Vector2:
	return Vector2(sin(age * 47.0) + .6 * sin(age * 83.0 + 2.0), sin(age * 53.0 + 1.0) + .6 * sin(age * 71.0)) * shake() * .8 * float(tuning.сила_тряски)

func darkness() -> float:
	return smoothstep(FINISH - .4, FINISH - .08, age) if phase == Phase.PULL else 0.0

## 1 while the plates of the game are off the picture.
func hides_hud() -> float:
	if phase == Phase.PULL: return smoothstep(0.0, .6, age)
	if phase == Phase.RISE: return 1.0 - smoothstep(tuning.виринання - 1.0, tuning.виринання - .2, age)
	return 1.0 if phase == Phase.DARK else 0.0

## The hull keeps its colours under water.
func seen_below() -> bool:
	return phase == Phase.PULL or (phase == Phase.RISE and age < BURST + .8)

## Everything the lens over the picture needs.
func lens() -> Dictionary:
	if phase == Phase.RISE:
		var left := 1.0 - smoothstep(BURST, tuning.виринання - .3, age)
		return {"zoom": 1.0 + .22 * left, "roll": 0.0, "bars": hides_hud(), "blur": Vector2.ZERO, "rush": 0.0, "streaks": 0.0, "split": .5 * _after(BURST, 5.0), "flash": .30 * _after(BURST, 5.0), "vignette": .5 * left, "dark": 0.0, "focus": hull_middle()}
	var under := smoothstep(UNDER, UNDER + .3, age)
	var quiet := smoothstep(HUSH, YANK - .05, age) * (1.0 - smoothstep(YANK, YANK + .12, age))
	var zoom := 1.0 + .34 * smoothstep(.1, SHOOT + .2, age) - .20 * smoothstep(FIRST, SECOND + .5, age)
	zoom += .07 * _after(FIRST, 5.0) + .10 * _after(SECOND, 4.0) + .12 * _after(UNDER, 3.0) + .08 * under + .30 * quiet + .22 * _after(YANK, 2.0)
	# Against the slant: the way down must read as a slant, not as a fall.
	var roll := 3.0 * smoothstep(DRAG, UNDER, age) + 4.0 * under - 6.0 * quiet + 5.0 * smoothstep(YANK, YANK + .4, age) + 3.0 * _after(SECOND, 4.0) * sin((age - SECOND) * 17.0)
	var angle := _heading()
	var fast := clampf(_speed / 560.0, 0.0, 1.0)
	return {
		"zoom": zoom, "roll": deg_to_rad(roll) * _side, "bars": smoothstep(0.0, .8, age),
		"blur": Vector2(cos(angle) * _side, sin(angle)) * (.020 * fast * under + .016 * _after(SECOND, 6.0)),
		"rush": .10 * _after(YANK, 1.1) + .05 * _after(UNDER, 4.0), "streaks": fast * under,
		"split": .45 * _after(SECOND, 5.0) + .8 * _after(UNDER, 4.0) + 1.0 * _after(YANK, 2.2),
		"flash": .34 * _after(UNDER, 5.0) + .75 * _after(YANK, 3.6),
		"dark": smoothstep(YANK + .45, FINISH - .45, age),
		"vignette": .35 * smoothstep(0.0, 1.0, age) + .35 * under,
		"focus": hull_middle().lerp(game.hook, lerpf(.7, .3, smoothstep(FIRST, SECOND, age)) + .5 * smoothstep(YANK, YANK + .5, age))}

## The way of the picture past the lens.
func direction() -> Vector2:
	var angle := _heading()
	return Vector2(cos(angle) * _side, sin(angle))

# --- Water torn up on the way -----------------------------------------------
func _sea_level() -> float:
	return State.SURFACE - game.renderer.surface_view.sea_lift()

## A point of the hull along its length: 1 is the end the pearl pulls.
func _along(part: float) -> Vector2:
	var angle := deg_to_rad(_pitch())
	return hull_middle() + Vector2(cos(angle) * _side, sin(angle)) * 62.0 * part

func _shed(dt: float) -> void:
	var level := _sea_level()
	if phase == Phase.RISE:
		if age < BURST:
			for i in _due("boil", 90.0, dt): _throw(Drop.BUBBLE, Vector2(hull_middle().x + _rng.randf_range(-60, 60), level + _rng.randf_range(20, 90)), Vector2(_rng.randf_range(-20, 20), -120.0), .8)
		if _once("crown", BURST): _crown(hull_middle().x, 130, 380.0)
		if age > BURST and age < BURST + 1.2:
			for i in _due("wash", 70.0, dt): _throw(Drop.FOAM, Vector2(hull_middle().x + _rng.randf_range(-85, 85), level + _rng.randf_range(0, 5)), Vector2(_rng.randf_range(-35, 35), 0), 1.4)
		return
	var stern := _along(1.0)
	if age > SHOOT and age < UNDER + .5:
		for i in _due("line", 26.0, dt): _throw(Drop.BUBBLE, game.hook + _spread(5.0), _spread(24.0), .8)
	if _once("first", FIRST): _burst(Vector2(stern.x, level), 34, 190.0)
	if _once("second", SECOND): _burst(Vector2(stern.x, level), 62, 270.0)
	if age > DRAG and age < UNDER + .15:
		var power := smoothstep(DRAG, UNDER - .5, age)
		# Two sheets of water stand up from the stern, foam stays behind.
		for i in _due("haze", 26.0 * power, dt): _throw(Drop.MIST, Vector2(stern.x + _rng.randf_range(-20, 20), level - 4.0), Vector2(-_side * _rng.randf_range(0, 90), -_rng.randf_range(30, 130)), .9)
		for i in _due("sheet", 260.0 * power, dt):
			var up := _rng.randf_range(110.0, 330.0) * (.5 + .5 * power)
			_throw(Drop.SPRAY, Vector2(stern.x + _rng.randf_range(-16, 16), level), Vector2(-_side * _rng.randf_range(-70.0, 210.0) + _side * _speed * .45, -up), 1.3)
		for i in _due("wake", 80.0 * power, dt): _throw(Drop.FOAM, Vector2(hull_middle().x - _side * _rng.randf_range(-30, 80), level + _rng.randf_range(0, 6)), Vector2(-_side * 20.0, 0), 1.8)
	if _once("under", UNDER + .05): _crown(hull_middle().x + _side * 20.0, 150, 430.0)
	if age > UNDER - .4:
		var speed := clampf(_speed / 400.0, .12, 1.5)
		for i in _due("trail", 170.0 * speed, dt):
			var at := _along(_rng.randf_range(-1.1, 1.0)) + _spread(15.0)
			if at.y > level + 6.0: _throw(Drop.BUBBLE, at, direction() * _speed * .35 + _spread(38.0), 1.5)
		if _once("yank", YANK): _burst_below(90)

func _due(what: String, rate: float, dt: float) -> int:
	var owed: float = _owed.get(what, 0.0) + rate * dt
	_owed[what] = owed - floorf(owed)
	return int(owed)

func _spread(wide: float) -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * wide

func _burst(at: Vector2, count: int, power: float) -> void:
	for i in count * 2: _throw(Drop.SPRAY, at + Vector2(_rng.randf_range(-12, 12), 0), Vector2.from_angle(-PI * .5 + _rng.randf_range(-.9, .9)) * power * _rng.randf_range(.2, 1.0), 1.2)
	for i in count / 5: _throw(Drop.MIST, at + Vector2(_rng.randf_range(-20, 20), -4), Vector2(_rng.randf_range(-40, 40), -power * _rng.randf_range(.1, .4)), .9)

func _burst_below(count: int) -> void:
	for i in count: _throw(Drop.BUBBLE, _along(_rng.randf_range(-1.0, 1.0)), _spread(170.0) - direction() * 90.0, 1.4)

## A wall of water all along the hull.
func _crown(x: float, count: int, power: float) -> void:
	for i in count / 4: _throw(Drop.MIST, Vector2(x + _rng.randf_range(-80, 80), _sea_level() - 4.0), Vector2(_rng.randf_range(-50, 50), -power * _rng.randf_range(.1, .5)), 1.2)
	for i in count * 2:
		var part := _rng.randf_range(-1.0, 1.0)
		_throw(Drop.SPRAY, Vector2(x + part * 82.0, _sea_level()), Vector2(part * 150.0 + _rng.randf_range(-40, 40), -power * _rng.randf_range(.25, 1.0) * (1.0 - .45 * absf(part))), 1.7)

func _throw(kind: int, at: Vector2, speed: Vector2, life: float) -> void:
	if _drops.size() >= MOST_DROPS: _drops.pop_front()
	_drops.append({"kind": kind, "p": at, "v": speed, "life": life * _rng.randf_range(.6, 1.0), "full": life, "size": .45 + 2.2 * pow(_rng.randf(), 3.0) if kind != Drop.FOAM else _rng.randf_range(.8, 2.4)})

func _move_drops(dt: float) -> void:
	var level := _sea_level()
	for i in range(_drops.size() - 1, -1, -1):
		var one := _drops[i]
		one.life -= dt
		if one.kind == Drop.SPRAY: one.v.y += 430.0 * dt
		elif one.kind == Drop.BUBBLE: one.v = one.v.lerp(Vector2(4.0 * sin(age * 7.0 + one.size * 9.0), -46.0), 1.0 - exp(-dt * 2.4))
		one.p += one.v * dt
		if one.life <= 0.0 or (one.kind == Drop.SPRAY and one.v.y > 0.0 and one.p.y > level + 3.0) or (one.kind == Drop.BUBBLE and one.p.y < level + 2.0): _drops.remove_at(i)

func draw(canvas: CanvasItem) -> void:
	if not moving(): return
	if _ring == null: _ring = _bubble_art()
	var soft: Texture2D = game.expedition.soft_spot()
	for one in _drops:
		var left := clampf(one.life / one.full * 1.8, 0.0, 1.0)
		match one.kind:
			Drop.SPRAY:
				# Fast drops stretch along their way.
				canvas.draw_line(one.p - one.v * (.012 + .008 * one.size), one.p, Color(.88, .97, .97, .70 * left), minf(1.5, .55 + one.size * .4))
				if one.size > 1.0: canvas.draw_texture_rect(soft, Rect2(one.p - Vector2.ONE * one.size * 1.6, Vector2.ONE * one.size * 3.2), false, Color(.95, 1.0, 1.0, .9 * left))
			Drop.BUBBLE:
				var wide: float = 1.6 + one.size * 2.2
				canvas.draw_texture_rect(_ring, Rect2(one.p - Vector2.ONE * wide * .5, Vector2.ONE * wide), false, Color(1, 1, 1, .85 * left))
			Drop.FOAM:
				var foam: Vector2 = Vector2(16.0, 4.4) * one.size * (1.3 - left * .5)
				canvas.draw_texture_rect(soft, Rect2(one.p - foam * .5, foam), false, Color(.90, .98, .96, .62 * left))
			Drop.MIST:
				var cloud: float = 14.0 + 34.0 * (1.0 - left) + one.size * 6.0
				canvas.draw_texture_rect(soft, Rect2(one.p - Vector2.ONE * cloud * .5, Vector2.ONE * cloud), false, Color(.88, .97, .97, .34 * left))

## A round bubble: a thin bright rim and a spark at the top.
static func _bubble_art() -> ImageTexture:
	var picture := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var at := (Vector2(x, y) + Vector2(.5, .5)) / 12.0 - Vector2.ONE
			var out := at.length()
			var rim := smoothstep(.60, .84, out) * (1.0 - smoothstep(.86, .99, out)) * (.62 - .38 * at.y)
			var spark := 1.0 - smoothstep(.10, .30, at.distance_to(Vector2(-.32, -.38)))
			var body := .16 * (1.0 - smoothstep(.80, .98, out))
			picture.set_pixel(x, y, Color(Color(.78, .95, .95).lerp(Color.WHITE, spark), clampf(rim + spark + body, 0.0, 1.0)))
	return ImageTexture.create_from_image(picture)
