extends Node2D
## Wreckwater predators. They are solid bodies in the same water as the magnet:
## rock stops them, they push each other and the magnet, and they hunt the line.
## harbor.gd advances the simulation; the renderer only asks for a redraw.
const State = preload("res://scripts/dive_state.gd")
const Hunter = preload("res://scripts/line_hunter.gd")
const HunterTuning = preload("res://scripts/line_hunter_tuning.gd")
const ATLAS := preload("res://art/scene/wreckwater-line-hunters.png")
const ACTIVE_MARGIN := 110.0
const BITE_REACH := 7.5
const GRIP_LIMIT := 26.0
## Fish are heavy: the magnet nudges them and slips past, it cannot carry them.
const KNOCK_SPEED := 42.0
const NUDGE_SPEED := 48.0
const KNOCK_LIFT := .35
## Species, depth fraction of the open water, side of the corridor, pack size.
const HABITATS := [
	[Hunter.Kind.PIKE,.14,.70,1],[Hunter.Kind.SNAPPER,.30,.32,2],[Hunter.Kind.ANGLER,.45,.30,1],
	[Hunter.Kind.PIKE,.59,.48,1],[Hunter.Kind.SNAPPER,.74,.64,2],[Hunter.Kind.ANGLER,.90,.48,1],
]
@export var налаштування: HunterTuning = preload("res://balance/line_hunters.tres")
var game
var fish: Array[Hunter] = []
## Bends of the visible line: back = distance from the magnet, offset = pull.
var grips: Array[Dictionary] = []
var integrity := 1.0
var alert := 0.0
var bites := 0
var _active: Array[Hunter] = []
var _line := PackedVector2Array()
var _line_length := 0.0
var _line_stale := true
var _was_drawn := false
var _pause := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _bubbles: Array[Dictionary] = []

func bind(owner_game) -> void:
	game=owner_game

func populate() -> void:
	fish.clear()
	grips.clear()
	_bubbles.clear()
	integrity=1.0
	alert=0.0
	if game==null or not game.is_ocean_region(): return
	_rng.seed=940217
	var low:float=State.SURFACE+налаштування.безпечна_глибина+60.0
	var high:float=game.collision_region.floor_height(game.world_extent().x*.5)-60.0
	for i in range(HABITATS.size()):
		var entry:Array=HABITATS[i]
		var y:=lerpf(low,high,entry[1])
		var span:Vector2=game.ocean_water_span(y,30.0)
		var center:=Vector2(lerpf(span.x,span.y,entry[2]),y)
		for member in range(int(entry[3])):
			var one:=Hunter.new()
			var at:=center+Vector2(member*66.0,(member%2)*24.0-12.0*int(entry[3]>1))
			at=game.constrain_salvage(at,Hunter.SPECIES[entry[0]].radius)
			one.setup(entry[0],at,1.0 if _rng.randf()<.5 else -1.0,_rng.randf_range(0.0,TAU))
			one.home=center
			one.pack=i if int(entry[3])>1 else -1
			one.cooldown=_rng.randf_range(0.0,2.0)
			fish.append(one)

## A fresh cast carries a sound line and calms everybody down.
func begin_dive() -> void:
	integrity=1.0
	alert=0.0
	_pause=1.2
	grips.clear()
	for one in fish:
		one.grip={}
		one.interest=0.0
		one.jaw_goal=0.0
		one.cooldown=minf(one.cooldown,2.0)
		if one.state!=Hunter.PATROL: one.enter(Hunter.PATROL)

func holding() -> bool:
	for one in fish:
		if one.state==Hunter.HOLD: return true
	return false

func reel_factor() -> float:
	return налаштування.котушка_під_час_укусу if holding() else 1.0

func _hunting() -> bool:
	return налаштування.нападають and _line_exists()

func tick(dt:float,axis:float) -> void:
	if game==null or dt<=0.0 or not game.is_ocean_region(): return
	visible=not game.debug_predators_off()
	if not visible: return
	_time+=dt
	_line_stale=true
	_pause=maxf(0.0,_pause-dt)
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(ACTIVE_MARGIN)
	var threat:=0.0
	_active.clear()
	for one in fish:
		if one.state!=Hunter.PATROL or view.has_point(one.pos): _active.append(one)
	if _active.is_empty() and grips.is_empty():
		alert=move_toward(alert,0.0,dt*.7)
		return
	for one in _active:
		one.clock+=dt
		one.age+=dt
		one.cooldown=maxf(0.0,one.cooldown-dt)
		_think(one,dt,axis)
		if one.state!=Hunter.HOLD: _swim(one,dt)
		one.animate(dt)
		if one.state==Hunter.HOLD: _settle_grip(one)
		if one.state in [Hunter.WINDUP,Hunter.LUNGE,Hunter.HOLD]: threat=1.0
	_separate()
	_touch_magnet(dt)
	_relax_grips(dt)
	alert=move_toward(alert,threat,dt*(5.0 if threat>alert else .7))
	for i in range(_bubbles.size()-1,-1,-1):
		var b:=_bubbles[i]
		b.life-=dt
		b.v=b.v.lerp(Vector2(sin(_time*4.0+b.seed)*7.0,-26.0),1.0-exp(-dt*3.0))
		b.p+=b.v*dt
		if b.life<=0.0: _bubbles.remove_at(i)

# --- The line -------------------------------------------------------------
## Most of the time every fish is resting, so the visible line is solved only
## when something asks for it, at most once per simulation step.
func _line_exists() -> bool:
	return game.mode==State.DIVING and game.hook.y>=State.SURFACE

func _line_now() -> PackedVector2Array:
	if _line_stale: _measure_line()
	return _line

func _line_reach() -> float:
	if _line_stale: _measure_line()
	return _line_length

func _measure_line() -> void:
	_line_stale=false
	_line=PackedVector2Array()
	_line_length=0.0
	if not _line_exists(): return
	_line=game.rig.visible_line_path(game)
	for i in range(1,_line.size()): _line_length+=_line[i].distance_to(_line[i-1])

func line_point(back:float) -> Vector2:
	var path:=_line_now()
	if path.is_empty(): return game.hook
	var left:=back
	for i in range(path.size()-1,0,-1):
		var part:=path[i].distance_to(path[i-1])
		if left<=part: return path[i].lerp(path[i-1],left/maxf(.001,part))
		left-=part
	return path[0]

## x = distance from the magnet, y = separation from the given point.
func _nearest_on_line(at:Vector2) -> Vector2:
	var best:=Vector2(0,INF)
	var back:=0.0
	var path:=_line_now()
	for i in range(path.size()-1,0,-1):
		var near:=Geometry2D.get_closest_point_to_segment(at,path[i],path[i-1])
		var gap:=near.distance_to(at)
		if gap<best.y: best=Vector2(back+near.distance_to(path[i]),gap)
		back+=path[i].distance_to(path[i-1])
	return best

func _reachable(back:float) -> bool:
	if back<22.0 or back>_line_reach()-12.0: return false
	var at:=line_point(back)
	if at.y<State.SURFACE+налаштування.безпечна_глибина: return false
	var span:Vector2=game.ocean_water_span(at.y,10.0)
	return at.x>span.x and at.x<span.y

## A weak spot above the magnet: beyond its reach, still inside the view.
func _choose_spot(one:Hunter) -> float:
	var chosen:=-1.0
	var cost:=INF
	for k in range(7):
		var back:=34.0+float(k)*17.0
		if not _reachable(back): continue
		var score:=one.pos.distance_to(line_point(back))+absf(back-66.0)*.9
		if score<cost:
			cost=score
			chosen=back
	return chosen

func _sense(one:Hunter,dt:float,period:float) -> void:
	one.sense_left-=dt
	if one.sense_left>0.0: return
	one.sense_left=period
	one.spot=_choose_spot(one) if _hunting() else -1.0
	one.sees=false
	if one.spot<0.0: return
	var at:=line_point(one.spot)
	# A reeling, loaded or fast magnet is easier to notice than a still one.
	var noise:float=1.0+.10*float(game.lifting)+.07*minf(6.0,game.cargo_count())+clampf(game.vel.length()/220.0,0.0,.4)
	one.sees=one.pos.distance_to(at)<float(one.data.sight)*налаштування.дальність_помічання*noise and _clear_path(one.pos,at)

func _clear_path(from:Vector2,to:Vector2) -> bool:
	for k in range(1,6):
		if not game.collision_region.contains_water(from.lerp(to,k/6.0),6.0): return false
	return true

# --- Decisions ------------------------------------------------------------
func _attackers() -> int:
	var count:=0
	for one in fish:
		if one.state in [Hunter.WINDUP,Hunter.LUNGE,Hunter.HOLD]: count+=1
	return count

func _think(one:Hunter,dt:float,axis:float) -> void:
	if not _hunting() and one.state not in [Hunter.PATROL,Hunter.STUNNED,Hunter.RETREAT]:
		_let_go(one)
		one.enter(Hunter.RETREAT)
	match one.state:
		Hunter.PATROL: _patrol(one,dt)
		Hunter.STALK: _stalk(one,dt)
		Hunter.WINDUP: _windup(one,dt)
		Hunter.LUNGE: _lunge(one,dt)
		Hunter.HOLD: _hold(one,dt,axis)
		Hunter.RECOVER:
			one.jaw_goal=0.0
			one.vel*=exp(-dt*2.6)
			# One lunge per hunt: a dodged fish gives up and rests.
			if one.clock>.65: _retire(one)
		Hunter.RETREAT:
			one.jaw_goal=0.0
			var away:=(one.pos-one.aim).normalized()
			if away==Vector2.ZERO: away=Vector2(one.side,0)
			_steer(one,(away+Vector2(0,sin(one.seed_phase)*.45)).normalized()*float(one.data.chase)*1.25,5.0,dt)
			one.look=one.vel
			if one.clock>1.35:
				one.waypoint=one.pos
				one.enter(Hunter.PATROL)
		Hunter.STUNNED:
			one.jaw_goal=.28
			one.vel*=exp(-dt*2.2)
			one.vel.y-=9.0*dt
			if one.clock>1.05: _retire(one)

func _patrol(one:Hunter,dt:float) -> void:
	one.jaw_goal=.07+.07*sin(one.age*2.3+one.seed_phase)
	var gap:=one.waypoint-one.pos
	if gap.length()<26.0 or one.clock>9.0:
		one.clock=0.0
		one.waypoint=_wander_point(one)
		gap=one.waypoint-one.pos
	# Burst and glide, like a real cruising predator, never a constant slide.
	var stroke:=.62+.55*pow(maxf(0.0,sin(one.age*.9+one.seed_phase)),2.0)
	var wish:=gap.normalized()*float(one.data.cruise)*stroke*(1.35 if one.pos.distance_to(one.home)>320.0 else 1.0)
	if one.pack>=0: wish+=_school(one)
	_steer(one,wish,1.6,dt)
	one.look=one.vel
	if not _hunting() or one.cooldown>0.0:
		one.interest=maxf(0.0,one.interest-dt)
		return
	_sense(one,dt,.16)
	if one.sees and one.interest>.45: one.look=line_point(one.spot)-one.pos
	one.interest=clampf(one.interest+(dt*1.35 if one.sees else -dt*.6),0.0,1.0)
	if one.interest>=1.0 and one.spot>=0.0:
		one.side=1.0 if one.pos.x>line_point(one.spot).x else -1.0
		one.enter(Hunter.STALK)

func _wander_point(one:Hunter) -> Vector2:
	var reach:=Vector2(230,70) if one.kind!=Hunter.Kind.ANGLER else Vector2(95,45)
	for attempt in range(8):
		var at:=one.home+Vector2(_rng.randf_range(-reach.x,reach.x),_rng.randf_range(-reach.y,reach.y))
		at.y=maxf(at.y,_ceiling())
		at=game.constrain_salvage(at,float(one.data.radius)+12.0)
		if at.distance_to(one.pos)>55.0 and _clear_path(one.pos,at): return at
	return one.home

func _school(one:Hunter) -> Vector2:
	var pull:=Vector2.ZERO
	for other in fish:
		if other==one or other.pack!=one.pack: continue
		var gap:=other.pos-one.pos
		if gap.length()>105.0: pull+=gap.normalized()*7.0
		pull+=(other.vel-one.vel)*.10
	return pull

## Always beyond the farthest distance _sense can notice from (noise up to 1.92),
## or a fish that spots the line early would give up at once.
func _chase_limit(one:Hunter) -> float:
	return float(one.data.sight)*maxf(1.25,налаштування.дальність_помічання*2.0)

## Circle the weak spot from the flank, keeping out of the magnet's way.
func _stalk(one:Hunter,dt:float) -> void:
	_sense(one,dt,.10)
	var spot:=one.spot
	if spot<0.0:
		one.interest-=dt*1.6
		one.vel*=exp(-dt*2.0)
		if one.interest<=0.0: _retire(one)
		return
	var target:=line_point(spot)
	# Patience, distance and territory all end the pursuit: moving away works.
	if one.clock>float(one.data.stalk)+налаштування.терпіння or one.pos.distance_to(target)>_chase_limit(one) or one.pos.distance_to(one.home)>налаштування.межа_території:
		_retire(one)
		return
	one.interest=1.0
	one.aim=target
	one.jaw_goal=.12
	var ring:float=float(one.data.standoff)*(1.0+.22*one.wariness)
	var post:=target+Vector2(one.side*ring,sin(one.age*1.15+one.seed_phase)*24.0-6.0)
	if one.sense_left>.09:
		var span:Vector2=game.ocean_water_span(post.y,float(one.data.radius)+4.0)
		if post.x<span.x or post.x>span.y: one.side=-one.side
	# Match a moving magnet instead of chasing where it used to be.
	var wish:Vector2=((post-one.pos)*1.9).limit_length(float(one.data.chase)*налаштування.швидкість_погоні*.75)+game.vel*.15
	# Slip aside when the magnet itself comes straight at the fish.
	var from_magnet:Vector2=one.pos-game.hook
	if from_magnet.length()<62.0 and game.vel.dot(from_magnet)>0.0:
		wish+=from_magnet.normalized()*95.0
	_steer(one,wish,4.2,dt)
	one.look=target-one.pos
	var ready:=one.clock>float(one.data.stalk)+.7*one.wariness and one.pos.distance_to(post)<44.0
	if ready and _pause<=0.0 and _attackers()<налаштування.одночасних_нападників and one.sees:
		one.glint=1.0
		one.enter(Hunter.WINDUP)

func _windup(one:Hunter,dt:float) -> void:
	var length:float=налаштування.попередження_перед_кидком
	_sense(one,dt,.10)
	var spot:=one.spot
	if spot<0.0:
		one.enter(Hunter.STALK)
		return
	var target:=line_point(spot)
	# The wind-up is the player's chance: a line that got away is let go.
	if one.pos.distance_to(target)>float(one.data.standoff)*(1.0+.22*one.wariness)*налаштування.відрив_від_замаху+12.0:
		_retire(one)
		return
	var arrival:=one.mouth().distance_to(target)/(float(one.data.lunge)*налаштування.швидкість_погоні)
	one.aim=target+game.vel*arrival*.5
	one.look=one.aim-one.pos
	one.jaw_goal=smoothstep(.15,1.0,one.clock/length)
	_steer(one,-one.look.normalized()*34.0+game.vel*.15,6.0,dt)
	if one.clock>=length:
		one.enter(Hunter.LUNGE)
		one.vel=(one.aim-one.mouth()).normalized()*float(one.data.lunge)*налаштування.швидкість_погоні*.55
		_puff(one.map(Vector2(one.data.tail,24)),5,28.0)

func _lunge(one:Hunter,dt:float) -> void:
	one.jaw_goal=1.0
	var mouth:=one.mouth()
	var near:=_nearest_on_line(mouth)
	if near.y<BITE_REACH and _reachable(near.x):
		_bite(one,near.x,mouth)
		return
	# Limited homing: a late sidestep makes the fish shoot past the line.
	var heading:=one.vel.angle()
	var desired:=(line_point(near.x)-mouth).angle()
	heading+=clampf(angle_difference(heading,desired),-налаштування.доворот_у_кидку*dt,налаштування.доворот_у_кидку*dt)
	var speed:=lerpf(one.vel.length(),float(one.data.lunge)*налаштування.швидкість_погоні,1.0-exp(-dt*12.0))
	one.vel=Vector2.from_angle(heading)*speed
	one.look=one.vel
	if one.clock>.45:
		one.wariness=minf(3.0,one.wariness+.5)
		_pause=налаштування.пауза_між_нападами*.6
		one.enter(Hunter.RECOVER)

func _bite(one:Hunter,back:float,mouth:Vector2) -> void:
	bites+=1
	one.enter(Hunter.HOLD)
	one.hold_left=float(one.data.hold)
	one.shake=0.0
	one.last_axis=0.0
	one.jaw_goal=.12
	one.side=-1.0 if one.vel.x>0.0 else 1.0
	one.grip={"back":back,"offset":mouth-line_point(back),"speed":one.vel*.30,"held":true}
	grips.append(one.grip)
	_wear(float(one.data.bite))
	_puff(mouth,8,46.0)
	game.sfx.cue("line_bite")

func _hold(one:Hunter,dt:float,axis:float) -> void:
	one.hold_left-=dt
	var back:float=one.grip.back
	if not _reachable(back):
		_release(one,false)
		return
	# The fish leans away from the line and throws its head left and right.
	var thrash:=sin(one.clock*15.0+one.seed_phase)
	var pull:=Vector2(one.side,.34+.36*sin(one.clock*5.2+one.seed_phase)).normalized()
	var force:=pull*(1500.0+650.0*thrash)*налаштування.сила_ривка
	var offset:Vector2=one.grip.offset
	var speed:Vector2=one.grip.speed
	speed+=(force-offset*115.0-speed*13.0)*dt
	offset=(offset+speed*dt).limit_length(GRIP_LIMIT)
	one.grip.offset=offset
	one.grip.speed=speed
	one.vel=game.vel
	one.look=Vector2(-one.side*30.0,-pull.y*16.0+thrash*8.0)
	game.vel+=pull*float(one.data.tug)*(.8+.35*thrash)*налаштування.сила_ривка*dt
	_wear(float(one.data.gnaw)*dt)
	if game.mode!=State.DIVING: return
	# Reversing the steering whips the line; steady reeling helps a little.
	if absf(axis)>.4:
		var direction:=signf(axis)
		if one.last_axis!=0.0 and direction!=one.last_axis:
			one.shake+=1.0
			one.grip.speed+=Vector2(direction*190.0,-40.0)
			_puff(one.mouth(),3,30.0)
		one.last_axis=direction
	if one.shake>=float(налаштування.ривків_щоб_струсити): _release(one,true)
	elif one.hold_left<=0.0: _release(one,false)

func _settle_grip(one:Hunter) -> void:
	if one.grip.is_empty() or _line_now().size()<2: return
	one.place_mouth(line_point(one.grip.back)+one.grip.offset)

func _release(one:Hunter,shaken:bool) -> void:
	_let_go(one)
	_puff(one.mouth(),6,40.0)
	if shaken:
		one.wariness=minf(3.0,one.wariness+1.0)
		one.vel=Vector2(one.side*150.0,-30.0)
		one.enter(Hunter.STUNNED)
	else: _retire(one)

func _let_go(one:Hunter) -> void:
	if not one.grip.is_empty(): one.grip.held=false
	one.grip={}
	one.jaw_goal=0.0

func _retire(one:Hunter) -> void:
	_let_go(one)
	if _line_now().size()>1: one.aim=line_point(minf(60.0,_line_reach()))
	one.interest=0.0
	one.cooldown=налаштування.відпочинок_риби*_rng.randf_range(.75,1.3)
	_pause=maxf(_pause,налаштування.пауза_між_нападами)
	one.enter(Hunter.RETREAT)

func _wear(amount:float) -> void:
	if game.debug_line_enabled(): return
	integrity=maxf(0.0,integrity-amount*налаштування.шкода_лісці*game.progression.bite_damage_factor())
	if integrity<=0.0 and game.mode==State.DIVING:
		game.line_bitten_through()

# --- Solid bodies ---------------------------------------------------------
func _ceiling() -> float:
	return State.SURFACE+налаштування.безпечна_глибина*.75

func _steer(one:Hunter,wish:Vector2,response:float,dt:float) -> void:
	# Look ahead along the course and lean away from rock before touching it.
	var radius:float=one.data.radius
	var ahead:=one.pos+one.vel*.55
	one.lean_left-=dt
	if one.lean_left<=0.0:
		one.lean_left=.07
		one.lean=(_solid(one,ahead,radius+10.0)-ahead).limit_length(50.0)*2.6
	wish+=one.lean
	if ahead.y<_ceiling(): wish.y+=(_ceiling()-ahead.y)*2.0
	one.vel=one.vel.lerp(wish,1.0-exp(-response*dt))

## Same exact terrain answer as constrain_salvage, skipped in proven water.
func _solid(one:Hunter,at:Vector2,radius:float) -> Vector2:
	if at.distance_to(one.room_at)+radius<=one.room: return at
	if one.age>=one.room_retry:
		one.room_retry=one.age+.12
		var wide:float=float(one.data.radius)+48.0
		one.room_at=at
		one.room=wide if game.constrain_salvage(at,wide)==at else 0.0
		if radius<=one.room: return at
	return game.constrain_salvage(at,radius)

func _swim(one:Hunter,dt:float) -> void:
	var next:=one.pos+one.vel*dt
	var solid:=_solid(one,next,one.data.radius)
	var push:=solid-next
	if push.length_squared()>.0004:
		var normal:=push.normalized()
		one.vel-=normal*minf(0.0,one.vel.dot(normal))
		if one.state==Hunter.PATROL and one.clock>.8: one.clock=10.0
		elif one.state==Hunter.LUNGE: one.enter(Hunter.RECOVER)
	one.pos=solid

func _shove(one:Hunter,by:Vector2) -> void:
	one.pos=_solid(one,one.pos+by,one.data.radius)

func _separate() -> void:
	for i in range(_active.size()):
		var a:=_active[i]
		for j in range(i+1,_active.size()):
			var b:=_active[j]
			var gap:=b.pos-a.pos
			var reach:=(float(a.data.radius)+float(b.data.radius))*(2.1 if a.pack>=0 and a.pack==b.pack else 1.4)
			var distance:=gap.length()
			if distance>=reach or distance<.01: continue
			var by:=gap/distance*(reach-distance)*.05
			if a.state!=Hunter.HOLD: _shove(a,-by)
			if b.state!=Hunter.HOLD: _shove(b,by)

## Magnet against three circles of the flexible body. A hard hit stuns.
func _touch_magnet(dt:float) -> void:
	if game.mode!=State.DIVING: return
	var magnet:Vector2=game.hook
	for one in _active:
		if one.pos.distance_squared_to(magnet)>5200.0: continue
		var girth:float=one.data.girth
		one.knock_left-=dt
		for part in [Vector2(float(one.data.nose)-8.0,girth*.62),Vector2(float(one.data.nose)-24.0,girth*.9),Vector2(float(one.data.mid)+2.0,girth),Vector2(float(one.data.mid)-14.0,girth*.66)]:
			var gap:Vector2=one.map(Vector2(part.x,24))-magnet
			var reach:float=part.y+game.tuning.puck_radius
			var distance:=gap.length()
			if distance>=reach or distance<.01: continue
			var normal:=gap/distance
			var closing:float=(game.vel-one.vel).dot(normal)
			# Mostly sideways: a rising magnet must not lift the fish with it.
			var away:=normal
			if absf(away.x)<.35: away.x=.35*(signf(away.x) if absf(away.x)>.02 else one.side)
			away=away.normalized()*Vector2(1.0,KNOCK_LIFT)
			if one.state!=Hunter.HOLD: _shove(one,away*minf(reach-distance,NUDGE_SPEED*dt))
			if closing<=0.0: continue
			# The magnet pays for the contact with speed while it squeezes by.
			game.vel-=normal*closing*(1.0-exp(-dt*3.0))
			if closing>62.0 and one.state!=Hunter.STUNNED and one.knock_left<=0.0:
				_let_go(one)
				one.knock_left=1.8
				one.vel=one.vel.limit_length(30.0)+away*KNOCK_SPEED
				one.wariness=minf(3.0,one.wariness+1.0)
				one.enter(Hunter.STUNNED)
				_puff(magnet+normal*game.tuning.puck_radius,7,44.0)
				game.sfx.cue("line_limit")
			break

## Released bends ring like a plucked string, then disappear.
func _relax_grips(dt:float) -> void:
	for i in range(grips.size()-1,-1,-1):
		var grip:=grips[i]
		if grip.held: continue
		grip.speed+=(-grip.offset*620.0-grip.speed*8.5)*dt
		grip.offset+=grip.speed*dt
		if (grip.offset.length()<.25 and grip.speed.length()<7.0) or game.mode!=State.DIVING: grips.remove_at(i)

# --- Drawing --------------------------------------------------------------
func _puff(at:Vector2,count:int,speed:float) -> void:
	for i in range(count):
		if _bubbles.size()>=48: return
		_bubbles.append({"p":at,"v":Vector2.from_angle(_rng.randf_range(0,TAU))*_rng.randf_range(.3,1.0)*speed,"life":_rng.randf_range(.5,1.15),"seed":_rng.randf_range(0,TAU),"big":_rng.randf()<.35})

func present() -> void:
	# An empty view needs one last clearing redraw and then nothing at all.
	var seen:=not _bubbles.is_empty()
	if not seen:
		var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(70.0)
		for one in fish:
			if view.has_point(one.pos):
				seen=true
				break
	if seen or _was_drawn: queue_redraw()
	_was_drawn=seen

func _tint(one:Hunter) -> Color:
	var depth:=clampf((one.pos.y-State.SURFACE)/float(game.world_extent().y),0.0,1.0)
	return Color(.90,.96,.98).lerp(Color(.60,.74,.88),depth)

func _draw() -> void:
	if game==null or not game.is_ocean_region(): return
	var view:=Rect2(game.camera_offset,Vector2(State.VIEW)).grow(70.0)
	for one in fish:
		if not view.has_point(one.pos): continue
		one.pose(_tint(one))
		var shape:=one.mesh()
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),shape.order,one.points,one.colors,shape.uvs,PackedInt32Array(),PackedFloat32Array(),ATLAS.get_rid())
	for one in fish:
		if not view.has_point(one.pos): continue
		if one.kind==Hunter.Kind.ANGLER:
			var lure:=one.map(Vector2(72,9))
			var glow:=.75+.25*sin(one.age*3.1+one.seed_phase)+one.jaw*.5
			for ring in [[15.0,.035],[9.0,.06],[4.5,.13]]:
				draw_circle(lure,ring[0],Color(.55,.95,.86,ring[1]*glow))
		if one.glint>0.0:
			var eye:=one.map(one.data.eye)
			var flash:=sin(one.glint*PI)
			var arm:=2.0+6.0*flash
			var ink:=Color(1.0,.93,.70,flash)
			draw_rect(Rect2(eye-Vector2(arm,.5),Vector2(arm*2.0,1.0)),ink)
			draw_rect(Rect2(eye-Vector2(.5,arm),Vector2(1.0,arm*2.0)),ink)
	for b in _bubbles:
		var ink:=Color(.72,.88,.85,clampf(b.life*1.3,0.0,.75))
		var at:Vector2=b.p.round()
		if b.big: draw_rect(Rect2(at,Vector2(2,2)),ink,false,1.0)
		else: draw_rect(Rect2(at,Vector2.ONE),ink)
