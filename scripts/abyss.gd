extends RefCounted
## Everything that lives and happens in the chasm of the last sea: three eels,
## the chained guard, the shackles of the islet, the pearl's return and the
## road to the lighthouse. Owned by expedition.gd while the boat is there.
const Story = preload("res://scripts/abyss_story.gd")
const Tuning = preload("res://scripts/abyss_tuning.gd")
const Eel = preload("res://scripts/abyss_eel.gd")
const Shark = preload("res://scripts/abyss_shark.gd")
const Scene = preload("res://scripts/abyss_scene.gd")
const ARM := preload("res://art/scene/abyss-arm.png")
## The floor of the guard's hall; below it the rubble stops the way.
const FLOOR := 8022.0
const SHACKLE_REACH := 54.0
## The islet: middle of the living body over the chasm, in units of the 3D view.
const ISLET := Vector3(440,2.0,-31)
var expedition
var game
var story: Story
var tuning: Tuning = preload("res://balance/abyss.tres")
var eels: Array[Eel] = []
var shark: Shark
var scene: Scene
## How far each shackle has been pulled open, 0..1, and which one is held now.
var open := PackedFloat32Array([0,0,0])
var held := -1
## Since each chain came loose, in seconds.
var _deep := false
var _fury := 0.0
var _groan_left := 9.0
var freed := PackedFloat32Array([0,0,0])
var _clank := 0.0
var _hinted := false
var _time := 0.0

func _init(owner_expedition) -> void:
	expedition=owner_expedition
	game=owner_expedition.game
	story=game.abyss_story
	shark=Shark.new(expedition,self)
	scene=Scene.new(self)
	for i in range(Story.LAIRS): eels.append(Eel.new(self,i))
	for i in range(Story.SHACKLES): freed[i]=100.0 if story.is_open(i) else 0.0

func reset() -> void:
	shark.forget()
	scene.stop()
	held=-1
	_hinted=false
	for i in range(open.size()): open[i]=float(story.is_open(i))
	for eel in eels: eel.rest()

func tick(dt: float, axis: float) -> void:
	_time+=dt
	for i in range(freed.size()):
		if story.is_open(i): freed[i]+=dt
	for eel in eels: eel.tick(dt,axis)
	held=-1
	_sound(dt)
	if game.mode!=game.DIVING or scene.active(): return
	var depth: float=game.hook.y
	if story.guard_due():
		if not shark.active() and depth>tuning.межа_охорони and not game.debug_predators_off():
			shark.summon()
			expedition.announce("Something huge drags its chains in the dark")
			game.sfx.cue("shark_roar")
	elif story.can_open(): _work_shackles(dt)
	elif story.pearl_due() and depth>tuning.межа_охорони: scene.begin(Scene.Phase.HUSH)

## The chasm is heard: its water, its own music, and now and then something far off.
func _sound(dt: float) -> void:
	var sfx=game.sfx
	var depth: float=game.hook.y-game.SURFACE if game.mode==game.DIVING and not scene.at_surface() else 0.0
	_deep=depth>(900.0 if _deep else 1200.0)
	sfx.set_abyss(_deep,snappedf(smoothstep(300.0,2600.0,depth),.01))
	_fury=move_toward(_fury,clampf(shark.phase/3.0,0.0,1.0) if shark.fighting() else 0.0,dt*.5)
	sfx.set_fury(_fury)
	_groan_left-=dt
	if _deep and _groan_left<=0.0 and not scene.active():
		_groan_left=randf_range(14.0,30.0)
		if rival()==null: sfx.cue("deep_groan",true,randf_range(.8,1.2))

## The magnet bites into the pin of a shackle; the reel tears it out.
func _work_shackles(dt: float) -> void:
	if not _hinted and game.hook.y>tuning.межа_охорони and shark.state==shark.AWAY:
		_hinted=true
		expedition.announce("Three chains are bolted to the rock. Hold the reel to tear the pins out")
	for i in range(Story.SHACKLES):
		if story.is_open(i): continue
		var gap: Vector2=tuning.кайдани[i]-Vector2(0,30)-game.hook
		if gap.length()>SHACKLE_REACH or not game.lifting:
			open[i]=maxf(0.0,open[i]-dt*.12)
			continue
		held=i
		open[i]+=dt/tuning.час_розкриття
		game.vel=gap*6.0+Vector2(sin(_time*57.0),cos(_time*49.0))*34.0*open[i]
		_clank-=dt
		if _clank<=0.0:
			_clank=.42-.2*open[i]
			expedition.puff(game.hook,3,40.0)
			game.sfx.cue("pin_grind",true,.85+.4*open[i])
		if open[i]>=1.0: _tear_out(i)
		return

func _tear_out(index: int) -> void:
	story.open_shackle(index)
	freed[index]=0.0
	held=-1
	game.vel=Vector2(0,-120)
	expedition.puff(game.hook,22,120.0)
	game.sfx.cue("shackle_break")
	game.save_story()
	if story.pearl_due(): scene.begin(Scene.Phase.RELEASE)
	else:
		var left:=Story.SHACKLES-int(story.is_open(0))-int(story.is_open(1))-int(story.is_open(2))
		expedition.announce("The chain flies up! %d more" % left)

func guard_beaten() -> void:
	story.beat_guard()
	_reward(tuning.нагорода_за_акулу)
	expedition.announce("It is gone. The chains are free to reach  +%d coins" % tuning.нагорода_за_акулу)
	game.save_story()

func eel_beaten(eel: Eel) -> void:
	story.beat_eel(eel.index)
	var coins: int=tuning.нагорода_за_вугра[eel.index]
	_reward(coins)
	expedition.announce("%s will not come out again  +%d coins" % [eel.title,coins])
	game.save_story()

## Coins go to the collector's purse; the long way down is not begun anew.
func _reward(coins: int) -> void:
	game.ledger.logbook.add_to_purse(coins)
	game.dive_left=game.dive_budget
	game.renderer.line_hunters.integrity=1.0
	game.sfx.cue("level_up")

## Whoever is fought now, for the plate, the music and the shock.
func rival():
	if shark.fighting(): return shark
	for eel in eels:
		if eel.fighting(): return eel
	return null

func gripping() -> bool:
	if shark.gripping(): return true
	for eel in eels:
		if eel.gripping(): return true
	return false

func shocked() -> void:
	shark.shocked()
	for eel in eels: eel.shocked()

## The rubble holds until the pearl breaks through it.
func bottom() -> float:
	return INF if story.told() or scene.active() else FLOOR

func plug_fallen() -> float:
	return 100.0 if story.told() else scene.broken()

func shackle_glow(i: int) -> float:
	return 0.0 if story.is_open(i) or not story.can_open() else .55+.25*sin(_time*2.2+i*2.0)

func add_lights(light, view: Rect2) -> void:
	for eel in eels:
		if eel.seen(view): eel.add_lights(light)
	for i in range(Story.SHACKLES):
		var at: Vector2=tuning.кайдани[i]
		if view.grow(140.0).has_point(at):
			light.add_light(at-Vector2(0,24),120.0,shackle_glow(i)+.5*open[i]*float(held==i),Color(1.0,.72,.40))
	scene.add_lights(light,view)

func _tint(y: float, a: float=1.0) -> Color:
	var t:=Color(.92,.97,.98).lerp(Color(.66,.78,.90),clampf((y-game.SURFACE)/8000.0,0.0,1.0))
	t.a=a
	return t

func draw_on(canvas: CanvasItem, view: Rect2) -> void:
	for eel in eels:
		if not eel.seen(view): continue
		eel.draw_lair(canvas,_tint(eel.den.y))
		eel.draw_on(canvas,_tint(eel.head.y))
	if shark.active(): shark.draw_on(canvas,expedition._boss_tint())
	scene.draw_on(canvas)

func draw_shine(canvas: CanvasItem, view: Rect2) -> void:
	for eel in eels:
		if eel.seen(view): eel.draw_shine(canvas)
	if held>=0:
		# How much of the pin is out already.
		var at: Vector2=game.hook
		canvas.draw_arc(at,23.0,-PI*.5,PI*1.5,40,Color(0,.05,.08,.6),4.0,true)
		canvas.draw_arc(at,23.0,-PI*.5,-PI*.5+TAU*open[held],40,Color(1.0,.78,.42,.95),3.0,true)
	scene.draw_shine(canvas)
