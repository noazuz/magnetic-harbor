extends RefCounted
## What guards the labyrinth besides its fish: mines on chains and the stream
## before the great hall. Places come from balance/sea_labyrinth.tres.
const State = preload("res://scripts/dive_state.gd")
const Tuning = preload("res://scripts/cave_dangers_tuning.gd")
const BLAST_SECONDS := .7
const STREAKS := 34

class Mine:
	var home := Vector2.ZERO
	var pos := Vector2.ZERO
	var chain := 0.0
	var phase := 0.0
	## Seconds left on the clock; negative while it sleeps.
	var fuse := -1.0
	var beep := 0.0
	var gone := false

var tuning: Tuning = preload("res://balance/cave_dangers.tres")
var game
var mines: Array[Mine] = []
## Explosions still in the water: at, age.
var blasts: Array[Dictionary] = []
var _time := 0.0
var _hint_wait := 0.0

func _init(owner_game) -> void:
	game = owner_game

func here() -> bool:
	return game.current_region_id == State.REGION_OPEN and game.cave_line.labyrinth != null

## Every dive finds the minefield whole again.
func reset() -> void:
	mines.clear()
	blasts.clear()
	_hint_wait = 0.0
	if not here() or not tuning.міни_є: return
	for place: Vector3 in game.cave_line.labyrinth.mines:
		var mine := Mine.new()
		mine.home = Vector2(place.x, place.y)
		mine.pos = mine.home
		mine.chain = place.z
		mine.phase = place.x * .37 + place.y
		mines.append(mine)

func idle(dt: float) -> void:
	_time += dt
	for mine in mines:
		mine.pos = mine.home + Vector2(sin(_time * .8 + mine.phase) * 3.0, sin(_time * .53 + mine.phase * 2.0) * 1.5)
	for i in range(blasts.size() - 1, -1, -1):
		blasts[i].age += dt
		if blasts[i].age > BLAST_SECONDS: blasts.remove_at(i)

func tick(dt: float) -> void:
	_sing_hint(dt)
	for mine in mines:
		if mine.gone: continue
		var gap: float = mine.pos.distance_to(game.hook)
		if gap > tuning.чутливість * 3.0 and mine.fuse < 0.0: continue
		if mine.fuse < 0.0:
			if gap < tuning.чутливість:
				mine.fuse = tuning.запал
				mine.beep = 0.0
		else:
			mine.fuse = maxf(0.0, mine.fuse - dt)
			mine.beep -= dt
			if mine.beep <= 0.0:
				mine.beep = lerpf(.07, .24, mine.fuse / maxf(.01, tuning.запал))
				game.sfx.cue("mine_beep")
		if gap < tuning.дотик or mine.fuse == 0.0:
			_explode(mine)
			if game.mode != State.DIVING: return

func _explode(mine: Mine) -> void:
	mine.gone = true
	blasts.append({"at": mine.pos, "age": 0.0})
	game.sfx.cue("mine_blast")
	game.expedition.puff(mine.pos, 26, 150.0)
	var hunters = game.renderer.line_hunters
	hunters.stun_near(mine.pos, tuning.радіус_вибуху)
	# One mine wakes the next.
	for other in mines:
		if not other.gone and other.fuse < 0.0 and other.pos.distance_to(mine.pos) < tuning.радіус_вибуху: other.fuse = .35
	var away: Vector2 = game.hook - mine.pos
	var power := 1.0 - smoothstep(tuning.дотик, tuning.радіус_вибуху, away.length())
	if power <= 0.0: return
	game.vel += (away.normalized() if away.length() > .5 else Vector2.UP) * tuning.поштовх * power
	if power > .4: game.fish_drop_cargo()
	hunters._wear(tuning.шкода * power)

## Number of the first upgrade the stream still asks for, or -1. Line,
## steering and reel have to be bought out; nothing else is needed.
func first_missing() -> int:
	for i in range(tuning.потрібні_покращення.size()):
		var id := tuning.потрібні_покращення[i]
		if game.ledger.upgrade_level(id) < game.rules.cap(id, true): return i
	return -1

func rig_is_ready() -> bool:
	return first_missing() < 0

## Whoever is thrown back by the stream hears from her song why.
func _sing_hint(dt: float) -> void:
	_hint_wait = maxf(0.0, _hint_wait - dt)
	if _hint_wait > 0.0 or stream_at(game.hook) == Vector2.ZERO: return
	var missing := first_missing()
	if missing < 0 or missing >= tuning.пісня_про_нестачу.size(): return
	_hint_wait = tuning.пауза_пісні
	game.expedition.announce(tuning.пісня_про_нестачу[missing])

## Drift of the water in the last passage, away from the mermaid.
func stream_at(point: Vector2) -> Vector2:
	if not here(): return Vector2.ZERO
	var maze = game.cave_line.labyrinth
	if maze.stream.size() < 2 or not maze.near(point): return Vector2.ZERO
	var from: Vector2 = maze.center(maze.stream[0])
	var way: Vector2 = maze.center(maze.stream[1]) - from
	var long := way.length()
	way /= long
	var along := (point - from).dot(way) / long
	if absf((point - from).cross(way)) > 130.0: return Vector2.ZERO
	var power := smoothstep(.10, .26, along) * (1.0 - smoothstep(.52, .66, along))
	if power <= 0.0: return Vector2.ZERO
	return -way * power * (tuning.течія if rig_is_ready() else tuning.нездоланна_течія)

## Threads of silt racing down the stream; seen only where the lantern falls.
func draw(canvas: CanvasItem, view: Rect2) -> void:
	if not here(): return
	for blast in blasts:
		var t: float = blast.age / BLAST_SECONDS
		canvas.draw_arc(blast.at, 14.0 + 82.0 * (1.0 - pow(1.0 - t, 3.0)), 0.0, TAU, 40, Color(.80, .95, .95, .5 * (1.0 - t)), 2.5)
	var maze = game.cave_line.labyrinth
	if maze.stream.size() < 2: return
	var from: Vector2 = maze.center(maze.stream[0])
	var to: Vector2 = maze.center(maze.stream[1])
	if not view.grow(200.0).has_point(from.lerp(to, .4)): return
	var way := (to - from).normalized()
	var fast := stream_at(from.lerp(to, .38)).length()
	for i in range(STREAKS):
		var lane := fposmod(i * .618, 1.0) * 2.0 - 1.0
		var beat := fposmod(i * .377 - _time * fast / 300.0, 1.0)
		var at := from.lerp(to, lerpf(.02, .68, beat)) + way.orthogonal() * lane * 74.0
		if maze.room(at) < 4.0: continue
		var bright := .5 * sin(PI * beat)
		canvas.draw_line(at, at + way * (8.0 + fast * .07), Color(.78, .93, .92, bright), 1.0)

## Above the darkness: the eye of a woken mine and the fire of an explosion.
func draw_shine(expedition, canvas: CanvasItem) -> void:
	for mine in mines:
		if mine.gone or mine.fuse < 0.0: continue
		var beat := pow(clampf(mine.beep * 7.0, 0.0, 1.0), .5)
		expedition._draw_glow(canvas, mine.pos, 10.0 + 14.0 * beat, Color(1.0, .22, .12, .35 + .5 * beat))
	for blast in blasts:
		var t: float = blast.age / BLAST_SECONDS
		expedition._draw_glow(canvas, blast.at, 40.0 + 90.0 * t, Color(1.0, .72, .38, .9 * pow(1.0 - t, 2.0)))
		expedition._draw_glow(canvas, blast.at, 22.0 + 30.0 * t, Color(1.0, .96, .82, pow(1.0 - t, 3.0)))

func add_lights(light) -> void:
	for blast in blasts:
		light.add_light(blast.at, 260.0, 1.9 * pow(1.0 - blast.age / BLAST_SECONDS, 2.0), Color(1.0, .74, .42))
