extends RefCounted
## Ironjaw, the rare boss of deep Wreckwater. It bites the magnet itself and
## drags it: first into a current, then against the rocks, then down. Shaking
## it off with A/D (or the shock talent) ends a phase; the third one wins.
## When its eye flares the jaws clench: pulling then only sinks the fangs
## deeper, so the player has to freeze. A miss may turn into another charge;
## every miss tires it, and enough of them end the phase too.
const Hunter = preload("res://scripts/line_hunter.gd")
const ATLAS := preload("res://art/scene/wreckwater-ironjaw.png")
enum {AWAY, APPROACH, WINDUP, CHARGE, GRIP, STAGGER, LEAVE}
const PHASES := 3
const SIZE := 2.9
const BITE_REACH := 24.0
const RING := 205.0
const APPROACH_SPEED := 190.0
const SHOCK_SHAKES := 3.0
## Free water the body needs around its middle.
const BODY := 38.0
## Pause before a repeated charge, long enough to change direction.
const COMBO_WINDUP := .42
## Dull lights along the flank, in texels of the body.
const LIGHTS := [Vector2(24,24.6),Vector2(28,26.6),Vector2(46,33.4),Vector2(50.5,34.2),Vector2(55,35.6),Vector2(60,37.4),Vector2(66,39.8)]
const CRASH_PAUSE := 1.1
## Above this depth it no longer follows the magnet.
const CEILING := 80.0
## Seconds up there before it gives up; a dodge on a fast reel is not an escape.
const PATIENCE := 2.5
var expedition
## The chained guard of the last sea (abyss_shark.gd) is fought by the same
## rules with its own numbers, size, number of phases and words.
var tune
var phases := PHASES
var size := SIZE
var room := BODY
var title := "Ironjaw"
var game
var body: Hunter
var state: int = AWAY
var phase := 0
var clock := 0.0
var fight := 0.0
var shakes := 0.0
var _wait := 0.0
var _side := 1.0
var _last_axis := 0.0
var _last_whip := -1.0
var _last_crash := -10.0
var _course := Vector2.DOWN
var _combo := 0
var _shallow := 0.0
## Charges dodged in this phase.
var _missed := 0
## Counts down to the next clench; below zero the jaws are shut tight.
var _clench := 0.0
var _warned := false

func _init(owner_expedition) -> void:
	expedition=owner_expedition
	game=owner_expedition.game
	tune=owner_expedition.налаштування

func active() -> bool:
	return state!=AWAY

## True only while it still contests the magnet.
func fighting() -> bool:
	return state in [APPROACH,WINDUP,CHARGE,GRIP,STAGGER]

func gripping() -> bool:
	return state==GRIP

func summon() -> void:
	phase=0
	_missed=0
	_shallow=0.0
	fight=0.0
	_side=1.0 if game.hook.x<game.world_extent().x*.5 else -1.0
	body=Hunter.new()
	var start:=Vector2(game.hook.x+_side*540.0,game.hook.y+90.0)
	body.setup(species(),game.constrain_salvage(start,room),-_side,1.7)
	body.size=size
	body.rebuild()
	_enter(APPROACH)
	_wait=2.2

func species() -> int:
	return Hunter.Kind.IRONJAW

func dismiss() -> void:
	state=AWAY
	body=null

func _enter(next: int) -> void:
	state=next
	clock=0.0
	body.enter({APPROACH:Hunter.STALK,WINDUP:Hunter.WINDUP,CHARGE:Hunter.LUNGE,GRIP:Hunter.HOLD,STAGGER:Hunter.STUNNED,LEAVE:Hunter.RETREAT}[next])

func tick(dt: float, axis: float) -> void:
	if state==AWAY: return
	clock+=dt
	body.clock+=dt
	body.age+=dt
	if fighting():
		fight+=dt
		_shallow=_shallow+dt if state!=GRIP and game.hook.y<game.SURFACE+CEILING else 0.0
		if game.mode!=game.DIVING or _shallow>PATIENCE or fight>tune.терпіння_боса:
			_leave()
	match state:
		APPROACH: _approach(dt)
		WINDUP: _windup(dt)
		CHARGE: _charge(dt)
		GRIP: _grip(dt,axis)
		STAGGER:
			body.vel*=exp(-dt*1.8)
			if clock>1.7:
				_wait=[1.5,1.1,.7][mini(phase,2)]
				_enter(APPROACH)
		LEAVE:
			body.jaw_goal=0.0
			_swim_to(Vector2(_side,.35).normalized()*250.0,2.5,dt)
			if clock>4.5:
				dismiss()
				return
	if state!=GRIP: body.pos=game.constrain_salvage(body.pos+body.vel*dt,room)
	var burning:=1.0 if state in [WINDUP,CHARGE] or clenching() else (.35 if phase>=2 else 0.0)
	body.heat=lerpf(body.heat,burning,1.0-exp(-dt*7.0))
	body.animate(dt)
	if state==GRIP: body.place_mouth(game.hook)

func _leave() -> void:
	_side=1.0 if body.pos.x>game.hook.x else -1.0
	_enter(LEAVE)

func _swim_to(wish: Vector2, response: float, dt: float) -> void:
	body.vel=body.vel.lerp(wish,1.0-exp(-response*dt))
	body.look=body.vel

func _approach(dt: float) -> void:
	body.jaw_goal=.12
	var prey: Vector2=game.hook
	if expedition.bait_active() and body.pos.distance_to(expedition.bait_pos)<tune.радіус_приманки:
		# A thrown bait buys time: it circles that instead of the magnet.
		_swim_to((expedition.bait_pos-body.mouth()).limit_length(APPROACH_SPEED),3.0,dt)
		_wait=maxf(_wait,clock+.7)
		return
	var post:=prey+Vector2(_side*RING,sin(body.age*1.3)*34.0)
	var span: Vector2=game.ocean_water_span(post.y,room)
	post.x=clampf(post.x,span.x,span.y)
	_swim_to(((post-body.pos)*1.8).limit_length(APPROACH_SPEED*(1.0+.15*phase)),3.2,dt)
	body.look=prey-body.pos
	if clock>_wait and body.mouth().distance_to(prey)<RING*1.6:
		body.glint=1.0
		_wait=[.72,.58,.46][mini(phase,2)]
		_combo=tune.повторних_кидків[phase]
		game.sfx.cue("line_limit")
		_enter(WINDUP)

func _windup(dt: float) -> void:
	body.jaw_goal=smoothstep(0.0,1.0,clock/_wait)
	body.look=game.hook-body.pos
	body.vel=body.vel.lerp(-body.look.normalized()*46.0,1.0-exp(-dt*6.0))
	if clock>=_wait:
		var speed: float=tune.кидок_за_фазу[phase]
		var gap: Vector2=_target(speed)-body.mouth()
		_wait=gap.length()/speed+.45
		body.vel=gap.normalized()*speed*.6
		_enter(CHARGE)

## Where the magnet will be when the jaws arrive.
func _target(speed: float) -> Vector2:
	var reach: float=game.hook.distance_to(body.mouth())/speed
	return game.hook+game.vel*minf(reach,.7)*float(tune.випередження_кидка[phase])

func _charge(dt: float) -> void:
	body.jaw_goal=1.0
	var speed: float=tune.кидок_за_фазу[phase]
	var gap: Vector2=game.hook-body.mouth()
	# Aim is taken before the charge; now it can only bend its course a little,
	# so a sidestep or a tug on the reel makes it shoot past the magnet.
	var bend: float=tune.доворот_кидка[phase]*dt
	var heading:=body.vel.angle()
	heading+=clampf(angle_difference(heading,gap.angle()),-bend,bend)
	body.vel=Vector2.from_angle(heading)*lerpf(body.vel.length(),speed,1.0-exp(-dt*9.0))
	body.look=body.vel
	if body.mouth().distance_to(game.hook)<bite_reach(): _bite()
	elif clock>_wait:
		_side=1.0 if body.pos.x>game.hook.x else -1.0
		_missed+=1
		if _missed>=int(tune.промахів_за_фазу):
			_shaken_off()
			return
		if _combo>0:
			# Turns on the spot and comes again without circling.
			_combo-=1
			body.glint=1.0
			_wait=COMBO_WINDUP
			game.sfx.cue("line_limit")
			_enter(WINDUP)
			return
		expedition.announce("It missed! %s is tiring" % title)
		_wait=1.1
		_enter(APPROACH)

func _bite() -> void:
	shakes=0.0
	_last_axis=0.0
	_last_whip=-1.0
	_last_crash=-10.0
	_clench=tune.пауза_між_зціпленнями[phase]
	_warned=false
	_course=Vector2(signf(body.vel.x),.2)
	body.jaw_goal=.2
	_enter(GRIP)
	_hurt(tune.шкода_укусу_боса)
	expedition.puff(game.hook,14,64.0)
	game.sfx.cue("line_bite")

func bite_reach() -> float:
	return BITE_REACH

## The eye has flared: let go of the keys.
func warning() -> bool:
	return state==GRIP and _clench<=float(tune.попередження_зціплення)

func clenching() -> bool:
	return state==GRIP and _clench<=0.0

func _bite_down(dt: float) -> void:
	var tuning=tune
	_clench-=dt
	if warning() and not _warned:
		_warned=true
		body.glint=1.0
		game.sfx.cue("line_limit")
	if _clench<=-float(tuning.тривалість_зціплення):
		_clench=tuning.пауза_між_зціпленнями[phase]
		_warned=false
	body.jaw_goal=0.0 if clenching() else (.45 if warning() else .24)

func _hurt(amount: float) -> void:
	game.renderer.line_hunters._wear(amount)

func _grip(dt: float, axis: float) -> void:
	var tuning=tune
	_course=_course.lerp(_goal(),1.0-exp(-dt*3.0))
	game.vel=game.vel.lerp(_course.normalized()*float(tuning.тяга_за_фазу[phase]),1.0-exp(-dt*9.0))
	body.vel=game.vel
	body.look=_course*60.0+Vector2(0,sin(clock*13.0)*16.0)
	_hurt(tuning.шкода_хватки_боса*dt)
	# A bitten-through line has already ended the dive.
	if game.mode!=game.DIVING: return
	if drags_to_rock(): _scrape_rock()
	if game.mode!=game.DIVING: return
	_bite_down(dt)
	if not warning(): shakes=maxf(0.0,shakes-.7*dt)
	if absf(axis)>.4:
		var direction:=signf(axis)
		if _last_axis!=0.0 and direction!=_last_axis and clock-_last_whip>=.1:
			_last_whip=clock
			if clenching():
				shakes=maxf(0.0,shakes-float(tuning.покарання_за_ривок))
				_hurt(tuning.шкода_укусу_боса*.2)
				body.shake=1.0
				game.sfx.cue("line_bite")
			else: shakes+=1.0
			if game.mode!=game.DIVING: return
			expedition.puff(body.mouth(),3,36.0)
		_last_axis=direction
	if shakes>=grit(): _shaken_off()
	elif clock>float(tuning.час_хватки_боса):
		_side=1.0 if body.pos.x>game.hook.x else -1.0
		_wait=1.6
		_enter(APPROACH)

## Tugs needed to break free; a tired boss holds on less.
func grit() -> float:
	var tuning=tune
	return maxf(2.0,float(tuning.ривків_за_фазу[phase])-_missed*float(tuning.полегшення_за_промах))

func escape_progress() -> float:
	return clampf(shakes/grit(),0.0,1.0) if state==GRIP else 0.0

func drags_to_rock() -> bool:
	return phase==1

## Where this phase wants the magnet.
func _goal() -> Vector2:
	var hook: Vector2=game.hook
	if phase==0:
		var flow: float=game.water.current_field.flow_at(hook)
		if absf(flow)>30.0: return Vector2(signf(flow),0.0)
		var best:=620.0
		var goal:=Vector2(-_side,.25)
		for zone in game.water.current_field.zones:
			var gap:=Vector2(zone.x,zone.y)-hook
			if gap.length()<best:
				best=gap.length()
				goal=gap.normalized()
		return goal
	if phase==1:
		# Never hauls the magnet up along a slope and out of its own depth.
		var dig:=.12 if hook.y>game.SURFACE+CEILING*2.0 else .9
		var span: Vector2=game.ocean_water_span(hook.y,game.tuning.puck_radius)
		return Vector2(-1.0 if hook.x-span.x<span.y-hook.x else 1.0,dig)
	return Vector2(sin(clock*2.7)*.85,1.0)

func _scrape_rock() -> void:
	var span: Vector2=game.ocean_water_span(game.hook.y,game.tuning.puck_radius)
	var gap:=minf(game.hook.x-span.x,span.y-game.hook.x)
	if gap>3.0 or clock-_last_crash<CRASH_PAUSE: return
	_last_crash=clock
	var away:=1.0 if game.hook.x-span.x<span.y-game.hook.x else -1.0
	expedition.puff(game.hook,12,70.0)
	expedition.break_fragile()
	game._drop_hazard_cargo(game.FISH_DROP_RATIO,0.0)
	game.sfx.cue("line_limit")
	game.vel=Vector2(away*120.0,-30.0)
	_hurt(tune.шкода_удару_об_скелю)

func shocked() -> void:
	if state!=GRIP: return
	body.shock_flash=.72
	shakes+=SHOCK_SHAKES
	if shakes>=grit(): _shaken_off()

func _shaken_off() -> void:
	phase+=1
	_missed=0
	expedition.puff(body.mouth(),16,80.0)
	_side=1.0 if body.pos.x>game.hook.x else -1.0
	body.vel=Vector2(_side*190.0,-20.0)
	if phase<phases:
		_enter(STAGGER)
		_phase_won()
		return
	_enter(LEAVE)
	_beaten()

func _phase_won() -> void:
	expedition.boss_phase_won(phase)

func _beaten() -> void:
	expedition.boss_beaten()

func pose_and_draw(canvas: CanvasItem, tint: Color) -> void:
	body.pose(tint)
	var shape:=body.mesh()
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),shape.order,body.points,body.colors,shape.uvs,PackedInt32Array(),PackedFloat32Array(),ATLAS.get_rid())

func add_lights(light, fade: float) -> void:
	light.add_light(body.map(body.data.eye),62.0,.75*fade,Color(1.0,.34,.14))
	light.add_light(body.map(Vector2(68,31)),120.0,1.3*body.heat*maxf(.25,body.jaw)*fade,Color(1.0,.36,.14))

## Its eye, flank lights and burning throat are all one sees of it in the dark.
func draw_shine(canvas: CanvasItem, tint: Color) -> void:
	var anger:=.28+.24*phase+(.5 if warning() or state==WINDUP else 0.0)
	for i in range(LIGHTS.size()):
		var pulse: float=.55+.45*sin(body.age*(2.0+phase*1.6)-i*.8)
		var at: Vector2=body.map(LIGHTS[i])
		expedition._draw_glow(canvas,at,9.0+3.0*pulse,Color(1.0,.24,.12,anger*pulse*tint.a))
		canvas.draw_rect(Rect2(at.round()-Vector2.ONE,Vector2(2,2)),Color(1.0,.62,.38,pulse*tint.a))
	expedition._draw_glow(canvas,body.map(body.data.eye),16.0+16.0*anger,Color(1.0,.36,.12,(.22+.40*anger)*tint.a))
	if body.heat>.05: expedition._draw_glow(canvas,body.map(Vector2(66,31)),44.0,Color(1.0,.22,.08,.40*body.heat*body.jaw*tint.a))
	if body.glint>0.0:
		var eye:=body.map(body.data.eye)
		var flash:=sin(body.glint*PI)
		var arm:=4.0+13.0*flash
		var ink:=Color(1.0,.80,.45,flash)
		canvas.draw_rect(Rect2(eye-Vector2(arm,1),Vector2(arm*2.0,2)),ink)
		canvas.draw_rect(Rect2(eye-Vector2(1,arm),Vector2(2,arm*2.0)),ink)
