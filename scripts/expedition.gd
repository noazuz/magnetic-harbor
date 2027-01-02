extends Node2D
## Wreckwater dive extras: bait and lantern against fish, the growing
## streak, special finds, dive events and the boss. harbor.gd advances it; the
## renderer only asks for a redraw.
const State = preload("res://scripts/dive_state.gd")
const Sound = preload("res://scripts/harbor_sound.gd")
const Hunter = preload("res://scripts/line_hunter.gd")
const Log = preload("res://scripts/expedition_log.gd")
const Tuning = preload("res://scripts/expedition_tuning.gd")
const Ironjaw = preload("res://scripts/ironjaw.gd")
const Abyss = preload("res://scripts/abyss.gd")
const Shoal = preload("res://scripts/shoal.gd")
const Models = preload("res://scripts/find_models.gd")
## Turning atlases baked from find_models.gd: a column per frame, a row per kind.
const MOTION := preload("res://art/expedition-finds-motion.png")
const CARRIED := preload("res://art/expedition-finds-carry.png")
const PART_MOTION := preload("res://art/storm-compass-motion.png")
const PART_CARRIED := preload("res://art/storm-compass-carry.png")
const SEA_MOTION := preload("res://art/open-sea-finds-motion.png")
const SEA_CARRIED := preload("res://art/open-sea-finds-carry.png")
const WRECK_SHEET := preload("res://art/expedition-wreck.png")
const TILE := 32
const CARRIED_TILE := 24
const SHEET_COLUMNS := 10
## Seconds for one full turn of each find; heavy things turn slower.
const TURN_SECONDS := [14.5,20.0,15.5,17.5,16.5,6.0,9.0,17.0,14.0,18.5,12.0,16.0,15.0,14.0,13.0,17.0,15.5,14.5,13.5,20.0,18.0,16.5,15.0,16.0,17.5,13.0,16.0]
const WRECK_ROCK_SECONDS := 9.0
## Where the wreck's valuables sit on the model, in its own units.
const WRECK_BERTHS := [Vector3(-.78,.86,.62),Vector3(-.02,.86,.66),Vector3(.66,-.10,.12)]
## From CARD on: the parts of the storm compass, in the order of the story.
## PEARL is the mermaid's; it is never found loose in the water.
enum Kind {VASE, SAFE, SEXTANT, BELL, TOOTH, BAIT, LANTERN, CARD, GIMBAL, BOWL, PEARL}
## From here on: the open sea finds, in the order of Log.OPEN_SEA.
const FIRST_SEA := 11
const PLACE_GAP := 52.0
enum Event {NONE, SHOAL, STORM, WRECK}
const AMBUSH_DISTANCE := 185.0
const WRECK_LIMIT := 11.0
const NOTICE_SECONDS := 3.2
const PICKUP_GRACE := .5
## Loose finds farther than this from the boat are moved back within reach.
const NEARBY := 420.0
## After a fall a find cannot be caught at once, as with ordinary salvage.
const FALL_GRACE := 1.6
const SINK_SECONDS := 2.2
## Where valuables cling to the magnet, in pixels from the hook.
const SEATS := [Vector2(-12,6),Vector2(12,6),Vector2(0,17),Vector2(-14,16),Vector2(14,16)]
const LAMP_INK := Color(1.0,.82,.52)
const GOLD := Color(1.0,.80,.42)

class Valuable:
	var kind := 0
	var pos := Vector2.ZERO
	var phase := 0.0
	## Place on the falling wreck, or INF for a find resting in the water.
	var berth := Vector3.INF
	## Turns made so far; the direction differs from find to find.
	var turn := 0.0
	var spin := 1.0
	var caught_at := 0.0
	var caught_from := Vector2.ZERO
	## Shaken off the magnet: its speed, when it may be caught again, and
	## whether it is sinking for good after the line broke.
	var fall := Vector2.ZERO
	var loose_at := -10.0
	var pickup_after := 0.0
	var lost := false
	## Place on the magnet, relative to the hook.
	var seat := Vector2.ZERO

@export var налаштування: Tuning = preload("res://balance/expedition.tres")
var game
var valuables: Array[Valuable] = []
var baits := 0
var bait_pos := Vector2.ZERO
var bait_left := 0.0
var lantern := false
## The places of the open sea were filled once since the arrival.
var _places_filled := false
var streak := 0.0
var event: int = Event.NONE
var event_age := 0.0
var storm := 0.0
var notice := ""
var notice_age := NOTICE_SECONDS
var boss: Ironjaw
## The chasm of the last sea; null everywhere else.
var abyss: Abyss
var _creatures: Node2D
var _bait_vel := Vector2.ZERO
var _event_at := -1.0
var _dive_age := 0.0
var _boss_rolled := false
var shoal := Shoal.new()
var _shoal_pos := Vector2.ZERO
var _shoal_side := 1.0
var _hidden: Array[Hunter] = []
const Dangers = preload("res://scripts/cave_dangers.gd")
var dangers: Dangers
## How brightly each light of the deep answers the lantern now.
var _lit: Dictionary = {}
var _lit_at := 0.0
var _wreck_pos := Vector2.ZERO
var _lantern_glow := 0.0
var _bubbles: Array[Dictionary] = []
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _glow: GradientTexture2D
var _was_drawn := false

func bind(owner_game) -> void:
	game=owner_game
	_rng.randomize()
	boss=Ironjaw.new(self)
	dangers=Dangers.new(game)
	# Painted giants: smooth and behind the finds on the magnet.
	_creatures=Node2D.new()
	_creatures.name="Creatures"
	_creatures.show_behind_parent=true
	_creatures.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_creatures.draw.connect(func():
		if abyss!=null and game.is_far_sea(): abyss.draw_on(_creatures,Rect2(game.camera_offset,Vector2(State.VIEW))))
	add_child(_creatures)
	var ramp:=Gradient.new()
	ramp.set_color(0,Color(1,1,1,1))
	ramp.set_color(1,Color(1,1,1,0))
	ramp.add_point(.35,Color(1,1,1,.42))
	_glow=GradientTexture2D.new()
	_glow.gradient=ramp
	_glow.fill=GradientTexture2D.FILL_RADIAL
	_glow.fill_from=Vector2(.5,.5)
	_glow.fill_to=Vector2(1,.5)
	_glow.width=128
	_glow.height=128

## A new location or voyage: nothing of the previous one survives.
func populate() -> void:
	valuables.clear()
	_places_filled=false
	shoal.clear()
	boss.dismiss()
	abyss=Abyss.new(self) if game.is_far_sea() else null
	boss=abyss.shark if abyss!=null else Ironjaw.new(self)
	reset()
	refresh_trophies()
	place_parts()

func reset() -> void:
	if game==null: return
	game.special_cargo.clear()
	_reveal_hidden()
	if abyss!=null: abyss.reset()
	boss.dismiss()
	dangers.reset()
	_lit.clear()
	event=Event.NONE
	_event_at=-1.0
	if not налаштування.власна_погода: storm=0.0
	streak=0.0
	bait_left=0.0
	baits=0
	lantern=false
	_lantern_glow=0.0
	notice_age=NOTICE_SECONDS
	_bubbles.clear()
	for i in range(valuables.size()-1,-1,-1):
		if valuables[i].berth!=Vector3.INF: valuables.remove_at(i)
	queue_redraw()

func refresh_trophies() -> void:
	if game!=null and game.is_ocean_region(): game.renderer.surface_view.boat_3d.show_trophies(game.ledger.logbook)

func begin_dive() -> void:
	reset()
	if not game.is_hunting_region(): return
	baits=налаштування.приманок_на_занурення+int(game.ledger.logbook.claimed.has("captain"))
	_boss_rolled=false
	_dive_age=0.0
	if _rng.randf()<налаштування.шанс_події:
		_event_at=game.dive_budget*_rng.randf_range(налаштування.початок_події.x,налаштування.початок_події.y)
	_scatter_valuables()
	_stock_labyrinth()
	_stock_places()
	place_parts()

func diving() -> bool:
	return game.mode==State.DIVING and game.hook.y>=State.SURFACE

## While she speaks the dive holds its breath; only light and bubbles go on.
func idle(dt: float) -> void:
	_time+=dt
	dangers.idle(dt)
	_move_bubbles(dt)
	for i in range(game.special_cargo.size()): _hold_find(game.special_cargo[i],i,dt)

const SHOAL_STEP := 1.0/70.0
var _shoal_wait := 0.0

func tick(dt: float, axis: float) -> void:
	if game==null or not game.is_hunting_region(): return
	_time+=dt
	dangers.idle(dt)
	notice_age=minf(NOTICE_SECONDS,notice_age+dt)
	_lantern_glow=move_toward(_lantern_glow,float(lantern and game.mode==State.DIVING),dt*4.0)
	if налаштування.власна_погода: _advance_weather(dt)
	else: storm=move_toward(storm,float(event==Event.STORM and event_age<налаштування.тривалість_шторму),dt*.55)
	_move_bubbles(dt)
	for item in valuables:
		# Finds lie still on the wreck and start tumbling once they are free.
		if item.berth==Vector3.INF: _turn_find(item,dt)
	_move_fallen(dt)
	for i in range(game.special_cargo.size()): _hold_find(game.special_cargo[i],i,dt)
	if game.mode==State.DIVING: _dive(dt)
	elif event!=Event.NONE: _end_event()
	if bait_left>0.0: _move_bait(dt)
	if event!=Event.NONE: _advance_event(dt)
	# A slow frame has several steps of the simulation; the crowd needs only one.
	_shoal_wait+=dt
	if _shoal_wait>=SHOAL_STEP:
		shoal.advance(_shoal_wait,_shoal_pos,Vector2(_shoal_side*налаштування.швидкість_косяка,0),game.hook,game.vel,game.collision_region,event!=Event.SHOAL)
		_shoal_wait=0.0
	if abyss!=null: abyss.tick(dt,axis)
	boss.tick(dt,axis)

## The open sea has weather of its own: long calm, a warning, then a storm that
## goes on above the boat and below it whatever the player is doing.
var _weather_left := -1.0
var _stormy := false
const BOLT_EVERY := 7.3
var _last_stroke := 0

## Where along the horizon this stroke falls, from 0 to 1.
func bolt_place() -> float:
	return fposmod(sin(floorf(_time/BOLT_EVERY)*12.9898)*437.585,1.0)

func _advance_weather(dt: float) -> void:
	if _weather_left<0.0: _weather_left=_rng.randf_range(налаштування.перший_шторм.x,налаштування.перший_шторм.y)
	# The story and the books hold the weather, not the waves.
	if not game.dialogue.visible and not game.dock_panel_open(): _weather_left-=dt
	if _weather_left<=0.0: set_weather(not _stormy)
	storm=move_toward(storm,float(_stormy),dt/налаштування.наростання_шторму)
	# Thunder follows its flash across the water.
	var stroke:=int((_time-1.4)/BOLT_EVERY)
	if stroke!=_last_stroke and storm>.55: game.sfx.cue("thunder")
	_last_stroke=stroke

func set_weather(stormy: bool) -> void:
	_stormy=stormy
	var span: Vector2=налаштування.шторм_триває if stormy else налаштування.штиль_триває
	_weather_left=_rng.randf_range(span.x,span.y)
	announce("A storm is coming up! Big waves ahead" if stormy else "The storm is passing")
	if stormy: game.sfx.cue("line_limit")

## 0..1: the flash of lightning now, shared by the sky, the sea and the thunder.
func lightning() -> float:
	if storm<.35: return 0.0
	var beat:=fposmod(_time,BOLT_EVERY)
	var second:=fposmod(_time,11.9)
	return smoothstep(.35,.8,storm)*maxf(exp(-beat*9.0)+.7*exp(-absf(beat-.17)*22.0),exp(-second*7.0)*.8)

func _dive(dt: float) -> void:
	_dive_age+=dt
	var depth: float=game.hook.y-State.SURFACE
	if depth>=налаштування.глибина_серії and not game.lifting: streak+=dt
	if storm>0.0 and (event==Event.STORM or налаштування.власна_погода):
		# Swell runs down the line and swings the magnet from side to side.
		var push:=sin(_time*1.75)+.45*sin(_time*3.1+1.2)
		game.vel+=Vector2(push,.30*sin(_time*2.3))*налаштування.сила_шторму*storm*dt*(1.0-налаштування.затишок_глибини*smoothstep(0.0,900.0,depth))
	dangers.tick(dt)
	if game.mode!=State.DIVING or boss.active(): return
	if not _boss_rolled and game.is_wreck_region() and depth>=налаштування.глибина_боса and event==Event.NONE and not game.debug_predators_off():
		_boss_rolled=true
		_roll_boss()
	elif _event_at>=0.0 and _dive_age>=_event_at and depth>40.0 and not game.lifting:
		_event_at=-1.0
		# Out at sea the storm keeps its own hours and there is nothing to sink.
		start_event(Event.SHOAL if налаштування.власна_погода else _rng.randi_range(Event.SHOAL,Event.WRECK))

func _roll_boss() -> void:
	var book=game.ledger.logbook
	if book.boss_misses+1>=налаштування.гарантія_боса or _rng.randf()<налаштування.шанс_боса:
		book.boss_misses=0
		boss.summon()
		announce("Ironjaw is rising! Shake: A / D. Freeze when its eye flares")
		game.sfx.cue("line_limit")
	else: book.boss_misses+=1

func announce(text: String) -> void:
	notice=text
	notice_age=0.0

# --- Gear -----------------------------------------------------------------
func throw_bait() -> bool:
	if not diving() or baits<=0 or bait_left>0.0: return false
	baits-=1
	var axis: float=game._steering_axis()
	var span: Vector2=game.ocean_water_span(game.hook.y,14.0)
	var side:=signf(axis) if absf(axis)>.2 else (1.0 if span.y-game.hook.x>game.hook.x-span.x else -1.0)
	bait_pos=game.hook
	_bait_vel=Vector2(side*налаштування.швидкість_кидка,-60.0)
	bait_left=налаштування.час_приманки
	game.sfx.cue("water_entry")
	puff(bait_pos,5,34.0)
	return true

func toggle_lantern() -> void:
	if game.mode!=State.DIVING: return
	lantern=not lantern
	game.sfx.cue("shop_click")

func bait_active() -> bool:
	return bait_left>0.0

func _move_bait(dt: float) -> void:
	bait_left-=dt
	_bait_vel=_bait_vel.lerp(Vector2(0,9),1.0-exp(-dt*2.2))
	bait_pos=game.constrain_salvage(bait_pos+_bait_vel*dt,10.0)
	if bait_left<=0.0: puff(bait_pos,7,30.0)

func lures(one: Hunter) -> bool:
	return bait_active() and one.pos.distance_to(bait_pos)<налаштування.радіус_приманки

func scares(one: Hunter) -> bool:
	return lantern and int(one.data.get("light",0))<0 and diving() and one.pos.distance_to(game.hook)<налаштування.радіус_ліхтаря

func attracts(one: Hunter) -> bool:
	return lantern and int(one.data.get("light",0))>0 and diving()

## Porcelain survives a fall into the water, but not a blow against the rock.
func break_fragile() -> void:
	for i in range(game.special_cargo.size()-1,-1,-1):
		if game.special_cargo[i].kind!=Kind.VASE: continue
		puff(_carried_at(i),12,58.0)
		game.special_cargo.remove_at(i)
		announce("The vase shattered!")
		game.sfx.cue("snap")

# --- Streak ---------------------------------------------------------------
func streak_multiplier() -> float:
	return minf(налаштування.межа_серії,1.0+streak*налаштування.приріст_серії)

func hunger() -> float:
	return налаштування.голод_серії*(streak_multiplier()-1.0)/maxf(.01,налаштування.межа_серії-1.0)

func reel_factor() -> float:
	for item in game.special_cargo:
		if item.kind==Kind.SAFE: return налаштування.підйом_із_сейфом
	return 1.0

func drain_factor() -> float:
	return налаштування.витрата_заряду_в_бою if rival()!=null or (abyss!=null and abyss.held>=0) else 1.0

## Whoever is fought now: the boss of the place or one of the eels; or null.
func rival():
	if boss.fighting(): return boss
	return abyss.rival() if abyss!=null else null

## The music of this fight.
func duel_score() -> int:
	if abyss==null: return Sound.Score.IRONJAW
	return Sound.Score.BATTLE if abyss.shark.fighting() else Sound.Score.EEL

func gripping() -> bool:
	return abyss.gripping() if abyss!=null else boss.gripping()

func shocked() -> void:
	if abyss!=null: abyss.shocked()
	else: boss.shocked()

func drove_off(kind: int) -> void:
	var id:=Log.fish_id(kind)
	if id.is_empty(): return
	if not game.ledger.logbook.has(id): announce("New in the log: "+id.capitalize())
	game.ledger.logbook.discover(id)

# --- Special finds --------------------------------------------------------
func _scatter_valuables() -> void:
	var boat: Vector2=game.pulley_anchor
	for i in range(valuables.size()-1,-1,-1):
		if _set_aside(valuables[i]) and not valuables[i].lost: continue
		if valuables[i].lost or absf(valuables[i].pos.x-boat.x)>NEARBY: valuables.remove_at(i)
	var top: float=State.SURFACE+130.0
	# The bed of the open sea is hilly: its valleys hold treasures too.
	var bed: float=game.collision_region.deepest_floor() if game.is_open_sea() else game.collision_region.shallowest_floor()
	var bottom:=minf(State.SURFACE+game.cable_limit*.95,bed-30.0)
	for attempt in range(80):
		if valuables.size()-_apart_in_water()>=налаштування.цінностей_у_воді: return
		var at:=Vector2(boat.x+_rng.randf_range(-NEARBY,NEARBY)*.8,_rng.randf_range(top,maxf(top,bottom)))
		if not game.collision_region.contains_water(at,18.0) or not game.collision_region.decor_clear(at,Vector2(16,16)): continue
		var clear:=true
		for other in valuables: clear=clear and other.pos.distance_to(at)>90.0
		if clear: _place(_rng.randi_range(Kind.VASE,Kind.BELL),at)

# --- Parts of the storm compass --------------------------------------------
func _is_part(item: Valuable) -> bool:
	return item.kind>=Kind.CARD and item.kind<=Kind.BOWL

## Neither the parts nor the finds of the labyrinth belong to the open water.
func _set_aside(item: Valuable) -> bool:
	return _is_part(item) or item.kind>=FIRST_SEA or game.in_labyrinth(item.pos)

func _apart_in_water() -> int:
	var count:=0
	for item in valuables: count+=int(_set_aside(item))
	return count

## Blind passages are worth a look: some of them hide something every dive.
func _stock_labyrinth() -> void:
	var maze=game.cave_line.labyrinth
	if maze==null: return
	var ends: Array=Array(maze.blind_ends)
	var held:=0
	for i in range(valuables.size()-1,-1,-1):
		if not game.in_labyrinth(valuables[i].pos): continue
		held+=1
		for end in ends.duplicate():
			if maze.center(end).distance_to(valuables[i].pos)<70.0: ends.erase(end)
	while held<налаштування.цінностей_у_печерах and not ends.is_empty():
		var end: int=ends.pop_at(_rng.randi_range(0,ends.size()-1))
		var shell:=FIRST_SEA+Log.OPEN_SEA.size()-1
		var chance:=1.0 if _wanted(shell) else налаштування.шанс_мушлі
		_place(shell if not _in_water(shell) and _rng.randf()<chance else _rng.randi_range(Kind.VASE,Kind.BELL),maze.center(end))
		held+=1

# --- Finds of the open sea --------------------------------------------------
func find_price(index: int) -> int:
	return налаштування.ціни_знахідок_моря[index]*maxi(1,int(game.rules.effective("value",game.ledger.upgrade_level("value"))))

## Places Ostap may ask about: the open sea is known and the line gets there.
func places_in_reach() -> Array[int]:
	var open: Array[int]=[]
	if not game.compass_story.arrival_seen: return open
	var reach: float=State.SURFACE+game.cable_limit
	for place in range(налаштування.місця_знахідок.size()):
		if reach>=налаштування.місця_знахідок[place].w: open.append(place)
	if reach>=налаштування.глибина_печер: open.append(Log.Place.CAVES)
	return open

func _in_water(kind: int) -> bool:
	for item in valuables:
		if item.kind==kind and not item.lost: return true
	return false

## Ostap waits for it and it is not at home yet.
func _wanted(kind: int) -> bool:
	var index:=kind-FIRST_SEA
	return game.ledger.orders.wants_find(index)>int(game.ledger.logbook.kept.get(Log.OPEN_SEA[index],0))

## Every landmark keeps its own finds: the first dive fills it, each next one
## adds a single find. What Ostap asked for is always among them.
func _stock_places() -> void:
	if game.current_region_id!=State.REGION_OPEN: return
	for place in range(налаштування.місця_знахідок.size()):
		var spot: Vector4=налаштування.місця_знахідок[place]
		var free: Array[int]=[]
		var held:=0
		for index in range(Log.OPEN_SEA.size()):
			if Log.OPEN_SEA_PLACES[index]!=place: continue
			if _in_water(FIRST_SEA+index): held+=1
			elif _wanted(FIRST_SEA+index): free.push_front(FIRST_SEA+index)
			else: free.insert(_rng.randi_range(mini(free.size(),_count_wanted(free)),free.size()),FIRST_SEA+index)
		var missing:=налаштування.знахідок_у_місці-held
		if _count_wanted(free)>0: missing=maxi(1,missing)
		if _places_filled: missing=mini(1,missing)
		for i in range(mini(missing,free.size())):
			var at:=_berth_at(spot)
			if at!=Vector2.INF: _place(free[i],at)
	_places_filled=true

func _count_wanted(kinds: Array[int]) -> int:
	var count:=0
	for kind in kinds: count+=int(_wanted(kind))
	return count

## Free water a little above the ground of the landmark.
func _berth_at(spot: Vector4) -> Vector2:
	for attempt in range(60):
		var x:=spot.x+_rng.randf_range(-spot.y,spot.y)
		var ground:=spot.z
		while ground<spot.w+160.0 and game.collision_region.contains_water(Vector2(x,ground),4.0): ground+=6.0
		var at:=Vector2(x,ground-_rng.randf_range(20.0,74.0))
		if at.y<spot.z or not game.collision_region.contains_water(at,16.0): continue
		var clear:=true
		for other in valuables: clear=clear and other.pos.distance_to(at)>PLACE_GAP
		if clear: return at
	return Vector2.INF

# --- The mermaid's pearl ----------------------------------------------------
func give_pearl(from: Vector2) -> void:
	if game.pearl_on_magnet(): return
	var item:=_place(Kind.PEARL,from)
	valuables.erase(item)
	_attach(item)
	# A gift with the pearl: whoever got here can always get home again.
	game.dive_left=maxf(game.dive_left,game.dive_budget)
	announce(game.mermaid.tuning.перлина_на_магніті)
	game.sfx.cue("level_up")

## Rendered once: a sphere under soft light with the colours of its skin.
static var _pearl: ImageTexture
static func pearl_art() -> ImageTexture:
	if _pearl!=null: return _pearl
	var size:=36
	var picture:=Image.create_empty(size,size,false,Image.FORMAT_RGBA8)
	var light:=Vector3(-.45,.62,.64).normalized()
	for y in range(size):
		for x in range(size):
			var at:=(Vector2(x+.5,y+.5)/size*2.0-Vector2.ONE)*1.06
			var out:=at.length()
			if out>1.05: continue
			var n:=Vector3(at.x,-at.y,sqrt(maxf(0.0,1.0-out*out)))
			var lit:=maxf(0.0,n.dot(light))
			var rim:=pow(1.0-n.z,2.0)
			var ink:=Color(.60,.63,.72).lerp(Color(.99,.96,.92),smoothstep(-.1,.95,lit))
			ink=ink.lerp(Color.from_hsv(fposmod(.48+.42*n.y+.18*n.x,1.0),.28,.96),.34*rim+.10)
			ink=ink.lerp(Color.WHITE,pow(maxf(0.0,(2.0*n.dot(light)*n-light).z),26.0))
			ink.a=1.0-smoothstep(.95,1.05,out)
			picture.set_pixel(x,y,ink)
	_pearl=ImageTexture.create_from_image(picture)
	return _pearl

func soft_spot() -> Texture2D:
	return _glow

func pearl_at() -> Vector2:
	for i in range(game.special_cargo.size()):
		if game.special_cargo[i].kind==Kind.PEARL: return _carried_at(i)
	return game.hook+Vector2(0,12) if game.plunging else Vector2.INF

func draw_texture_on(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_texture_rect(pearl_art(),Rect2(at-Vector2.ONE*10.0,Vector2.ONE*20.0),false)

func _draw_pearl(at: Vector2, opacity: float=1.0) -> void:
	draw_texture_rect(pearl_art(),Rect2(at-Vector2.ONE*9.0,Vector2.ONE*18.0),false,Color(1,1,1,opacity))

func part_name(item: Valuable) -> String:
	return game.діалоги_компаса.назви_деталей[item.kind-Kind.CARD]

## Every part not yet raised lies at its own depth. A line still too short for
## it lifts the part within reach, so the story can never lock itself.
func place_parts() -> void:
	if not game.is_wreck_region() or not game.compass_story.searching(): return
	var text=game.діалоги_компаса
	for index in range(game.compass_story.PARTS):
		if game.compass_story.raised[index] or _has_part(index): continue
		var deepest:=minf(State.SURFACE+game.cable_limit*text.частка_ліски[index],game.collision_region.shallowest_floor()-40.0)
		var y: float=minf(State.SURFACE+text.глибини_деталей[index],deepest)
		for attempt in range(120):
			# Look around the chosen place in ever wider steps.
			var step:=float(attempt)*(1.0 if attempt%2 else -1.0)
			var level:=y-float(attempt/8)*9.0
			var span: Vector2=game.ocean_water_span(level,24.0)
			var at:=Vector2(clampf(lerpf(span.x,span.y,text.місця_деталей[index])+step*7.0,span.x,span.y),level)
			if game.collision_region.contains_water(at,22.0) and game.collision_region.decor_clear(at,Vector2(20,20)):
				_place(Kind.CARD+index,at)
				break

func _has_part(index: int) -> bool:
	for item in valuables+game.special_cargo:
		if item.kind==Kind.CARD+index and not item.lost: return true
	return false

## The highest part still in the water, which the objective plate describes.
func nearest_part() -> Valuable:
	var best: Valuable=null
	for item in valuables:
		if _is_part(item) and not item.lost and (best==null or item.pos.y<best.pos.y): best=item
	return best

func part_banked(index: int) -> void:
	var text=game.діалоги_компаса
	announce(text.деталь_на_борту % [text.назви_деталей[index],game.compass_story.raised_count(),game.compass_story.PARTS])

func _place(kind: int, at: Vector2) -> Valuable:
	var item:=Valuable.new()
	item.kind=kind
	item.pos=at
	item.phase=_rng.randf_range(0.0,TAU)
	item.turn=_rng.randf()
	item.spin=(1.0 if _rng.randf()<.5 else -1.0)*_rng.randf_range(.88,1.12)
	valuables.append(item)
	return item

func _turn_find(item: Valuable, dt: float) -> void:
	# A slow swell in the pace keeps the turn from looking mechanical.
	item.turn+=item.spin*dt/TURN_SECONDS[item.kind]*(1.0+.35*sin(_time*.5+item.phase))

## On the magnet a find stops tumbling and settles on its nearest upright pose.
func _hold_find(item: Valuable, slot: int, dt: float) -> void:
	item.turn=lerpf(item.turn,roundf(item.turn),1.0-exp(-dt*9.0))
	item.seat=item.seat.lerp(_seat(slot),1.0-exp(-dt*12.0))

func _loose_at(item: Valuable) -> Vector2:
	if item.berth!=Vector3.INF: return item.pos
	# A fallen find starts exactly where it hung and only then begins to sway.
	return item.pos+Vector2(sin(_time*.7+item.phase)*2.0,sin(_time*1.1+item.phase)*2.6)*smoothstep(0.0,1.2,game.phase-item.loose_at)

## Newest find the magnet may lose, or -1. The boss's tooth and the parts of
## the compass are wedged in tight.
func _held_fast(item: Valuable) -> bool:
	return item.kind in [Kind.TOOTH,Kind.PEARL] or _is_part(item)

func droppable() -> int:
	for i in range(game.special_cargo.size()-1,-1,-1):
		if not _held_fast(game.special_cargo[i]): return i
	return -1

func droppable_count() -> int:
	var count:=0
	for item in game.special_cargo: count+=int(not _held_fast(item))
	return count

## A bite or a strong current shakes a find off, exactly like ordinary salvage.
func drop_find(slot: int, flow: float) -> void:
	var item:=_let_fall(slot,Vector2(clampf(flow*.8,-80.0,80.0)+_rng.randf_range(-34.0,34.0),_rng.randf_range(48.0,74.0)))
	item.pickup_after=game.phase+FALL_GRACE
	game.special_cargo.remove_at(slot)

func _let_fall(slot: int, push: Vector2) -> Valuable:
	var item: Valuable=game.special_cargo[slot]
	item.pos=_carried_at(slot)
	item.fall=push
	item.loose_at=game.phase
	valuables.append(item)
	return item

func _move_fallen(dt: float) -> void:
	for i in range(valuables.size()-1,-1,-1):
		var item:=valuables[i]
		if item.fall==Vector2.ZERO: continue
		item.pos=game.constrain_salvage(item.pos+item.fall*dt,12.0)
		if item.lost:
			if game.phase-item.loose_at>SINK_SECONDS: valuables.remove_at(i)
			continue
		# Water brakes it until it hangs still and can be picked up again.
		item.fall*=exp(-dt*1.5)
		if item.fall.length()<3.0: item.fall=Vector2.ZERO

func _fade(item: Valuable) -> float:
	return 1.0-smoothstep(SINK_SECONDS*.45,SINK_SECONDS,game.phase-item.loose_at) if item.lost else 1.0

func collect() -> void:
	for i in range(valuables.size()-1,-1,-1):
		if game.cargo_count()>=game.capacity_limit: return
		var item:=valuables[i]
		if item.lost or game.phase<item.pickup_after: continue
		# A falling piece is snatched on the move and forgives a wider reach.
		var reach: float=game.pickup_radius_effective()+(12.0 if item.berth!=Vector3.INF else 4.0)
		if _loose_at(item).distance_to(game.hook)>reach: continue
		valuables.remove_at(i)
		_attach(item)
		if item.kind==Kind.VASE: announce("Porcelain vase: keep it off the rocks")
		elif _is_part(item):
			announce(game.діалоги_компаса.деталь_на_магніті % part_name(item))
			game.sfx.cue("level_up")
		elif item.kind==Kind.SAFE: announce("Heavy safe: the reel is slow")
		elif item.kind>=FIRST_SEA: announce(Log.OPEN_SEA_NAMES[item.kind-FIRST_SEA]+(": Ostap is waiting for it" if _wanted(item.kind) else ""))

func _attach(item: Valuable) -> void:
	item.caught_from=_loose_at(item)
	item.caught_at=game.phase
	item.berth=Vector3.INF
	item.fall=Vector2.ZERO
	item.seat=_seat(game.special_cargo.size())
	game.special_cargo.append(item)
	game.pickup_pos=item.caught_from
	game.pickup_time=game.tuning.pickup_seconds
	game.sfx.cue("pickup")

## Valuables are clamped to the magnet itself: first both flanks, then below.
func _seat(slot: int) -> Vector2:
	if slot<SEATS.size(): return SEATS[slot]
	return SEATS[2+(slot-2)%(SEATS.size()-2)]+Vector2(0,6.0*floorf((slot-2)/float(SEATS.size()-2)))

func _carried_at(slot: int) -> Vector2:
	var item: Valuable=game.special_cargo[slot]
	# The whole bunch leans together with the magnet, as one solid piece.
	var held: Vector2=game.renderer._close_carry_pose(game.hook+item.seat.rotated(deg_to_rad(game.tilt)*.85))
	var age: float=game.phase-item.caught_at
	var at:=item.caught_from.lerp(held,smoothstep(0.0,.20,age))
	# A short clank when it hits the iron.
	return game.renderer._close_carry_pose(at+Vector2(0,sin(maxf(0.0,age-.18)*34.0)*exp(-maxf(0.0,age-.18)*11.0)*1.6))

## The line broke or the charge ran out: carried valuables sink out of reach.
func lose_cargo() -> void:
	for i in range(game.special_cargo.size()):
		puff(_carried_at(i),6,34.0)
		_let_fall(i,Vector2(_rng.randf_range(-16.0,16.0),_rng.randf_range(34.0,52.0))).lost=true
		if game.special_cargo[i].kind==Kind.TOOTH:
			game.ledger.logbook.boss_misses=налаштування.гарантія_боса
			announce("The tooth sank. Ironjaw will be back")
		elif game.special_cargo[i].kind==Kind.PEARL: announce(game.mermaid.tuning.перлина_втрачена)
		elif _is_part(game.special_cargo[i]): announce(game.діалоги_компаса.деталь_втрачено % part_name(game.special_cargo[i]))
	game.special_cargo.clear()

## Everything that came home. Changes only the album; harbor.gd saves it.
func bank(cargo: Array[int], prices: PackedInt64Array) -> Dictionary:
	var book=game.ledger.logbook
	var multiplier:=streak_multiplier()
	var income:=0.0
	var tooth:=false
	var set_aside:=""
	var parts: Array[int]=[]
	for kind in cargo: income+=float(prices[kind])*(multiplier-1.0)
	var value:=maxi(1,int(game.rules.effective("value",game.ledger.upgrade_level("value"))))
	var pearl: bool=game.pearl_on_magnet()
	var count: int=game.special_cargo.size()-int(pearl)
	for item in game.special_cargo:
		if item.kind==Kind.TOOTH:
			book.discover(Log.TOOTH)
			tooth=not book.trophy_raised
			book.trophy_raised=true
			income+=налаштування.нагорода_за_боса
			continue
		if item.kind==Kind.PEARL: continue
		if _is_part(item):
			parts.append(item.kind-Kind.CARD)
			continue
		if item.kind>=FIRST_SEA:
			var index: int=item.kind-FIRST_SEA
			var price:=float(find_price(index))
			book.discover(Log.OPEN_SEA[index])
			# Ostap pays for the thing itself, the streak is paid as for any catch.
			if _wanted(item.kind):
				book.keep(Log.OPEN_SEA[index])
				set_aside=Log.OPEN_SEA_NAMES[index]
				income+=price*(multiplier-1.0)
			else: income+=price*multiplier
			continue
		book.discover(Log.VALUABLES[item.kind])
		income+=float(налаштування.ціни_цінностей[item.kind]*value)*multiplier
	var gained:=roundi(income)
	book.add_to_purse(gained)
	game.special_cargo.clear()
	if not set_aside.is_empty(): announce("%s is set aside for Ostap  [O]" % set_aside)
	elif gained>0: announce("+%d coins in the Log  [L]" % gained)
	return {"count":count,"income":gained,"tooth":tooth,"parts":parts,"pearl":pearl}

# --- Boss outcomes --------------------------------------------------------
func boss_phase_won(phase: int) -> void:
	announce("It lets go! Now it heads for the rocks" if phase==1 else "Ironjaw is furious. Once more!")
	game.sfx.cue("line_limit")

func boss_beaten() -> void:
	var item:=Valuable.new()
	item.kind=Kind.TOOTH
	item.pos=boss.body.mouth()
	_attach(item)
	# Enough charge for the way home; the tooth counts only on the boat.
	var climb: float=game.hook.distance_to(game.home_anchor)/maxf(20.0,game.rig.physics.lift_speed*game.rig.physics.minimum_loaded_speed)
	game.dive_left=minf(game.dive_budget,maxf(game.dive_left,climb+6.0))
	# Its death throes scare the smaller hunters off, and a line worn to a
	# thread still holds for the climb.
	var hunters=game.renderer.line_hunters
	hunters.integrity=maxf(hunters.integrity,налаштування.запас_ліски_після_боса)
	hunters.scatter(налаштування.спокій_після_боса)
	announce("Ironjaw's tooth! Bring it to the boat")
	game.sfx.cue("level_up")

# --- Events ---------------------------------------------------------------
func start_event(which: int) -> void:
	event=which
	event_age=0.0
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW))
	match which:
		Event.SHOAL:
			_shoal_side=1.0 if _rng.randf()<.5 else -1.0
			_shoal_pos=Vector2(view.get_center().x-_shoal_side*(State.VIEW.x*.5+Shoal.REACH.x+30.0),game.hook.y+70.0)
			shoal.start(_shoal_pos,_shoal_side,налаштування.швидкість_косяка,_rng)
			_hide_predators(view)
			announce("A shoal is passing. Something hides in it")
		Event.STORM: announce("Storm above! Hold the line steady")
		Event.WRECK:
			var span: Vector2=game.ocean_water_span(game.hook.y,60.0)
			var side:=1.0 if span.y-game.hook.x>game.hook.x-span.x else -1.0
			_wreck_pos=Vector2(clampf(game.hook.x+side*_rng.randf_range(70.0,120.0),span.x,maxf(span.x,span.y)),view.position.y-50.0)
			for i in range(3):
				var item:=_place(_rng.randi_range(Kind.VASE,Kind.BELL),_wreck_pos)
				item.berth=WRECK_BERTHS[i]
				item.turn=0.0
			announce("Falling wreck! Grab what you can")
			game.sfx.cue("line_limit")

func _advance_event(dt: float) -> void:
	event_age+=dt
	match event:
		Event.SHOAL:
			_shoal_pos.x+=_shoal_side*налаштування.швидкість_косяка*dt
			_shoal_pos.y=lerpf(_shoal_pos.y,game.hook.y+34.0,1.0-exp(-dt*.5))
			if _hidden.size()>0 and _shoal_pos.distance_to(game.hook)<AMBUSH_DISTANCE: _reveal_hidden()
			if (_shoal_pos.x-game.hook.x)*_shoal_side>State.VIEW.x*.5+Shoal.REACH.x+60.0: _end_event()
		Event.STORM:
			if event_age>налаштування.тривалість_шторму and storm<=0.0: _end_event()
		Event.WRECK:
			_wreck_pos+=Vector2(sin(event_age*1.3)*13.0,налаштування.швидкість_уламка)*dt
			var rock:=Models.wreck_pose(_wreck_frame()/float(Models.WRECK_FRAMES))
			for item in valuables:
				if item.berth!=Vector3.INF: item.pos=_wreck_pos+_on_wreck(rock,item.berth)
			if event_age>WRECK_LIMIT or _wreck_pos.y>_wreck_floor()-40.0 or _wreck_pos.y>game.camera_offset.y+State.VIEW.y+70.0: _end_event()

func _wreck_floor() -> float:
	return float(game.collision_region.floor_height(_wreck_pos.x)) if game.is_open_sea() else game.collision_region.shallowest_floor()

func _wreck_frame() -> int:
	return int(event_age/WRECK_ROCK_SECONDS*Models.WRECK_FRAMES)%Models.WRECK_FRAMES

func _on_wreck(rock: Basis, berth: Vector3) -> Vector2:
	var at:=rock*berth
	return Vector2(at.x,-at.y)*Models.WRECK_SCALE

func _end_event() -> void:
	_reveal_hidden()
	if event==Event.WRECK:
		for i in range(valuables.size()-1,-1,-1):
			if valuables[i].berth==Vector3.INF: continue
			puff(valuables[i].pos,4,30.0)
			valuables.remove_at(i)
	event=Event.NONE

## Up to two resting hunters the player cannot see join the shoal.
func _hide_predators(view: Rect2) -> void:
	for one in game.renderer.line_hunters.fish:
		if _hidden.size()>=2: return
		if one.state!=Hunter.PATROL or view.grow(60.0).has_point(one.pos): continue
		one.hidden=true
		one.pos=game.constrain_salvage(_shoal_pos+Vector2(0,18.0*float(_hidden.size())-9.0),one.data.radius)
		one.vel=Vector2(_shoal_side*налаштування.швидкість_косяка,0)
		one.room=0.0
		one.rebuild()
		_hidden.append(one)

func _reveal_hidden() -> void:
	for one in _hidden:
		one.hidden=false
		one.cooldown=0.0
		one.interest=.6
	_hidden.clear()

## Where a hidden hunter swims inside the shoal.
func hiding_place(one: Hunter) -> Vector2:
	return _shoal_pos+Vector2(sin(_time*.8+one.seed_phase)*46.0,cos(_time*1.1+one.seed_phase)*20.0)

# --- Drawing --------------------------------------------------------------
func puff(at: Vector2, count: int, speed: float) -> void:
	for i in range(count):
		if _bubbles.size()>=70: return
		_bubbles.append({"p":at,"v":Vector2.from_angle(_rng.randf_range(0,TAU))*_rng.randf_range(.3,1.0)*speed,"life":_rng.randf_range(.5,1.2),"big":_rng.randf()<.35})

func _move_bubbles(dt: float) -> void:
	for i in range(_bubbles.size()-1,-1,-1):
		var b:=_bubbles[i]
		b.life-=dt
		b.v=b.v.lerp(Vector2(0,-28),1.0-exp(-dt*3.0))
		b.p+=b.v*dt
		if b.life<=0.0: _bubbles.remove_at(i)

func present() -> void:
	var seen: bool=game.crossing.moving() or not valuables.is_empty() or not game.special_cargo.is_empty() or not _bubbles.is_empty() or event!=Event.NONE or not shoal.gone() or boss.active() or bait_left>0.0 or _lantern_glow>0.0 or storm>0.0 or not dangers.mines.is_empty()
	if seen or _was_drawn: queue_redraw()
	_creatures.visible=abyss!=null
	if abyss!=null: _creatures.queue_redraw()
	_present_light()
	_was_drawn=seen

func lantern_glow() -> float:
	return _lantern_glow

## The lantern hangs on the 3D magnet and swings there.
func lamp_at() -> Vector2:
	var magnet=game.rig.magnet_3d
	return game.hook+(magnet.lamp_offset() if magnet!=null and magnet.visible else Vector2(0,-14))

## 0 near the surface, 1 where no daylight is left.
func gloom(y: float) -> float:
	return smoothstep(налаштування.початок_темряви,maxf(налаштування.початок_темряви+1.0,налаштування.повна_темрява),y-State.SURFACE)

## In the open sea nothing shines by itself: crystals, lures, finds and the
## mermaid wake when the lantern falls on them, or when the magnet is beside them.
func _revealed(key: Variant, at: Vector2, reach: float, by_touch: bool=true) -> float:
	var gap: float=at.distance_to(game.hook)
	var goal: float=_lantern_glow*(1.0-smoothstep(reach*.6,reach,gap))
	if by_touch and game.mode==State.DIVING: goal=maxf(goal,.7*(1.0-smoothstep(28.0,78.0,gap)))
	if goal>0.0 and not _in_sight(at,gap): goal=0.0
	var now: Array=_lit.get(key,[0.0,_time])
	var shine:=move_toward(float(now[0]),goal,maxf(0.0,_time-float(now[1]))*2.6)
	_lit[key]=[shine,_time]
	return shine

func _in_sight(at: Vector2, gap: float) -> bool:
	var maze=game.cave_line.labyrinth
	var steps:=ceili(gap/16.0)
	for i in range(1,steps):
		var spot: Vector2=game.hook.lerp(at,float(i)/steps)
		# What grows on a wall is seen though its root is in the rock.
		if spot.distance_to(at)<34.0: return true
		if maze!=null and maze.roughly_open(spot): continue
		if not game.collision_region.contains_water(spot,0.0): return false
	return true

func lure_shine(one: Hunter) -> float:
	return _revealed(one,one.pos,налаштування.радіус_світла) if game.is_open_sea() else 1.0

## How strongly a find answers the lantern from afar.
func _sparkle(at: Vector2) -> float:
	if game.is_open_sea(): return _revealed(at,at,налаштування.радіус_світла,false)
	var reach: float=налаштування.дальність_блиску
	return _lantern_glow*(1.0-smoothstep(reach*.55,reach,at.distance_to(game.hook)))

func _present_light() -> void:
	var light=game.renderer.depth_light
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW))
	var wanted: bool=_lantern_glow>0.0 or gloom(view.end.y)>0.0 or game.plunging
	light.get_node("Shine").expedition=self
	light.get_node("Shine").queue_redraw()
	if wanted:
		light.configure(game.collision_region)
		light.set_depths(налаштування.початок_темряви,налаштування.повна_темрява,налаштування.сила_темряви)
		light.clear()
		var flicker:=1.0+.035*sin(_time*7.3)+.025*sin(_time*17.1+1.0)
		var magnet=game.rig.magnet_3d
		light.set_lamp(lamp_at(),1.5*_lantern_glow*flicker,налаштування.радіус_світла,magnet.lamp_swing() if magnet!=null else 0.0)
		if game.mode==State.DIVING or game.mode==State.SNAPPED:
			# The magnet's own lamps: enough to find it, not to see the way.
			light.add_light(game.hook,46.0,.34,Color(.45,1.0,.88))
		if boss.active():
			var fade: float=_boss_tint().a
			boss.add_lights(light,fade)
		if abyss!=null: abyss.add_lights(light,view)
		# Most crystals are far above or below: one comparison each is enough.
		var sites: PackedVector4Array=game.collision_region.glow_sites
		var middle:=view.get_center()
		for i in range(sites.size()):
			var site:=sites[i]
			if absf(site.y-middle.y)>view.size.y*.5+site.z or absf(site.x-middle.x)>view.size.x*.5+site.z: continue
			var breath:=.82+.18*sin(_time*(.9 if site.w<.5 else 2.3)+i*1.7)
			if game.is_open_sea(): breath*=_revealed(i,Vector2(site.x,site.y),налаштування.радіус_світла)
			light.add_light(Vector2(site.x,site.y),site.z,(.62 if site.w<.5 else .46)*breath,Color(.36,.95,.86) if site.w<.5 else Color(1.0,.50,.20))
		if game.mermaid.here() and view.grow(150.0).has_point(game.mermaid.place()):
			light.add_light(game.mermaid.place()+Vector2(0,-14),132.0,(.34+.03*sin(_time*1.3))*_revealed("mermaid",game.mermaid.place(),налаштування.радіус_світла),Color(.86,.98,.92))
		var pearl:=pearl_at()
		if game.plunging:
			var burn: float=game.crossing.glow()
			light.add_light(pearl,150.0+70.0*burn,.55*burn+.05*sin(_time*3.1),Color(.86,.97,1.0))
			light.add_light(game.crossing.hull_middle(),120.0,.62*game.crossing.cabin_light(),Color(1.0,.72,.40))
		elif pearl!=Vector2.INF: light.add_light(pearl,74.0,.30+.05*sin(_time*3.1),Color(.86,.97,1.0))
		if bait_left>0.0: light.add_light(bait_pos,40.0,.5,Color(.95,.50,.38))
		for item in valuables:
			var at:=_loose_at(item)
			if view.grow(60.0).has_point(at): light.add_light(at,44.0,.95*_sparkle(at)*_fade(item),GOLD)
		dangers.add_lights(light)
		var hunters=game.renderer.line_hunters
		for one in hunters.fish:
			if one.data.has("lure") and view.grow(60.0).has_point(one.pos): light.add_light(hunters.lure_at(one),58.0,.6*lure_shine(one),Color(.50,1.0,.86))
			if one.shock_flash>0.0: light.add_light(one.pos,110.0,one.shock_flash*1.6,Color(.45,.85,1.0))
	light.present(wanted,_time)
	light.cover_camera(game.camera_offset)

## Called by the Shine node above the darkness.
func draw_shine(canvas: CanvasItem) -> void:
	if game==null or not game.is_hunting_region(): return
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(70.0)
	for item in valuables:
		var at:=_loose_at(item)
		if not view.has_point(at): continue
		# Daylight still gives a find away nearby; in the dark only the lantern does.
		var spark:=_sparkle(at)*_fade(item)
		var day:=0.0 if game.is_open_sea() else (1.0-gloom(at.y))*_fade(item)
		_draw_glow(canvas,at,24.0+3.0*sin(_time*2.0+item.phase),Color(GOLD,.18*day+.22*spark))
		if spark>.01: _draw_glint(canvas,at+Vector2(4,-5),spark*pow(maxf(0.0,sin(_time*1.7+item.phase)),6.0))
	var pearl:=pearl_at()
	if pearl!=Vector2.INF:
		var beat:=1.0+.10*sin(_time*3.1)
		if game.plunging:
			var burn: float=game.crossing.glow()
			_draw_glow(canvas,pearl,(34.0+52.0*burn)*beat,Color(.72,.93,1.0,minf(.55,.24*burn)))
			_draw_glow(canvas,pearl,(12.0+10.0*burn)*beat,Color(.95,1.0,1.0,minf(.95,.55*burn)))
			_draw_glow(canvas,game.crossing.hull_middle()+Vector2(0,-8),44.0,Color(1.0,.70,.34,.26*game.crossing.cabin_light()))
		else: _draw_glow(canvas,pearl,28.0*beat,Color(.80,.95,1.0,.20))
	if bait_left>0.0: _draw_glow(canvas,bait_pos,26.0,Color(.95,.45,.35,.24))
	if _lantern_glow>0.0:
		var lamp:=lamp_at()
		_draw_glow(canvas,lamp,30.0,Color(1.0,.74,.36,.34*_lantern_glow))
		_draw_glow(canvas,lamp,9.0,Color(1.0,.93,.74,.75*_lantern_glow))
	dangers.draw_shine(self,canvas)
	if abyss!=null: abyss.draw_shine(canvas,view)
	if boss.active(): boss.draw_shine(canvas,_boss_tint())
	game.renderer.line_hunters.draw_shine(canvas)

## A four-pointed star that flares and dies, like light on wet metal.
func _draw_glint(canvas: CanvasItem, at: Vector2, power: float) -> void:
	if power<.03: return
	var arm:=2.0+7.0*power
	for way in [Vector2(arm,0),Vector2(0,arm)]:
		canvas.draw_line(at-way,at+way,Color(1.0,.92,.68,.55*power),1.0)
		canvas.draw_line(at-way*.45,at+way*.45,Color(1.0,.98,.90,power),1.0)

## The same fade into blue as the four baked depth rows of the ordinary salvage.
func _water_tint(y: float) -> Color:
	return Color.WHITE.lerp(Color(.69,.77,.90),clampf((y-State.SURFACE)/(State.DEPTH_BAND_PX*3.0),0.0,1.0))

func _draw_find(sheet: Texture2D, tile: int, kind: int, at: Vector2, turn: float, opacity: float=1.0) -> void:
	var frame:=floori(fposmod(turn,1.0)*Models.FRAMES)
	if kind>=FIRST_SEA:
		sheet=SEA_MOTION if sheet==MOTION else SEA_CARRIED
		kind-=FIRST_SEA
	elif kind>=Kind.CARD:
		sheet=PART_MOTION if sheet==MOTION else PART_CARRIED
		kind-=Kind.CARD
	draw_texture_rect_region(sheet,Rect2(at-Vector2.ONE*tile*.5,Vector2.ONE*tile),Rect2(frame*tile,kind*tile,tile,tile),Color(_water_tint(at.y),opacity))

func _draw_cell(sheet: Texture2D, cell: Vector2, frame: int, at: Vector2) -> void:
	draw_texture_rect_region(sheet,Rect2((at-cell*.5).round(),cell),Rect2(Vector2(frame%SHEET_COLUMNS,frame/SHEET_COLUMNS)*cell,cell),_water_tint(at.y))

func _draw_glow(canvas: CanvasItem, at: Vector2, radius: float, ink: Color) -> void:
	canvas.draw_texture_rect(_glow,Rect2(at-Vector2.ONE*radius,Vector2.ONE*radius*2.0),false,ink)

func _draw() -> void:
	if game==null or not game.is_hunting_region(): return
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(70.0)
	if storm>0.0 and not налаштування.власна_погода: _draw_storm(view)
	shoal.draw(self,_water_tint,Rect2(game.camera_offset,Vector2(State.VIEW)))
	if event==Event.WRECK:
		_draw_cell(WRECK_SHEET,Vector2(176,128),_wreck_frame(),_wreck_pos)
	for item in valuables:
		var at:=_loose_at(item)
		if not view.has_point(at): continue
		if item.kind==Kind.PEARL:
			_draw_pearl(at,_fade(item))
			continue
		_draw_find(MOTION,TILE,item.kind,at,item.turn,_fade(item))
	if bait_left>0.0:
		_draw_find(CARRIED,CARRIED_TILE,Kind.BAIT,bait_pos,_time/TURN_SECONDS[Kind.BAIT])
	if boss.active(): boss.pose_and_draw(self,_boss_tint())
	# Lower pieces first, so each one is overlapped by what holds it.
	for i in range(game.special_cargo.size()-1,-1,-1):
		var item: Valuable=game.special_cargo[i]
		if item.kind==Kind.PEARL: _draw_pearl(_carried_at(i))
		else: _draw_find(CARRIED,CARRIED_TILE,item.kind,_carried_at(i),item.turn)
	if game.plunging: _draw_pearl(pearl_at())
	dangers.draw(self,view)
	game.crossing.draw(self)
	for b in _bubbles:
		var ink:=Color(.72,.88,.85,clampf(b.life*1.3,0.0,.75))
		var at: Vector2=b.p.round()
		if b.big: draw_rect(Rect2(at,Vector2(2,2)),ink,false,1.0)
		else: draw_rect(Rect2(at,Vector2.ONE),ink)

func _boss_tint() -> Color:
	var depth:=clampf((boss.body.pos.y-State.SURFACE)/float(game.world_extent().y),0.0,1.0)
	var tint:=Color(.92,.97,.98).lerp(Color(.62,.76,.88),depth)
	# It emerges from the murk and fades back into it.
	tint.a=smoothstep(0.0,1.6,boss.fight) if boss.fighting() else 1.0-smoothstep(2.4,4.3,boss.clock)
	if boss.phase==boss.phases-1 and boss.fighting(): tint=tint.lerp(Color(1.12,.70,.60,tint.a),.35+.15*sin(_time*6.0))
	if boss.body.shock_flash>0.0: tint=tint.lerp(Color(1.45,1.8,2.0,tint.a),boss.body.shock_flash)
	return tint

func _draw_storm(view: Rect2) -> void:
	var sea:=Rect2(view.position.x,maxf(view.position.y,State.SURFACE+6.0),view.size.x,0.0)
	sea.size.y=view.end.y-sea.position.y
	if sea.size.y>0.0: draw_rect(sea,Color(.02,.05,.12,.30*storm))
	if view.position.y<State.SURFACE:
		draw_rect(Rect2(view.position,Vector2(view.size.x,State.SURFACE+6.0-view.position.y)),Color(.09,.12,.20,.46*storm))
	var flash:=pow(maxf(0.0,sin(_time*1.13)*sin(_time*2.71+.6)),18.0)
	if flash>.02: draw_rect(view,Color(.75,.86,1.0,.26*flash*storm))
	# Rain above the water, long surge streaks below it.
	for i in range(70):
		var seed:=float(i)*61.803
		var x:=view.position.x+fposmod(seed*7.3-_time*70.0,view.size.x)
		var y:=view.position.y+fposmod(seed*3.7+_time*430.0,view.size.y)
		if y<State.SURFACE-4.0: draw_line(Vector2(x,y),Vector2(x-3,y+10),Color(.76,.85,.92,.42*storm),1.0)
	var push:=sin(_time*1.75)
	for i in range(26):
		var seed:=float(i)*37.719
		var at:=view.position+Vector2(fposmod(seed*11.0+cos(_time*1.75)*-95.0,view.size.x),fposmod(seed*17.0,view.size.y))
		if at.y<State.SURFACE+12.0: continue
		draw_line(at,at+Vector2(push*(24.0+fposmod(seed,20.0)),0),Color(.70,.88,.92,.26*storm*absf(push)),1.0)
