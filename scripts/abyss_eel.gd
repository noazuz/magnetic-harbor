extends RefCounted
## A giant eel of the chasm, rooted in its lair. The head hunts within reach,
## the body is drawn out of the hole behind it. Three of them, each with its own
## habit: one plain strike; a blind one that only feels movement; a double strike.
const SHEETS := [preload("res://art/scene/abyss-eel-moray.png"),preload("res://art/scene/abyss-eel-ghost.png"),preload("res://art/scene/abyss-eel-wreck.png")]
const LAIR := preload("res://art/scene/abyss-lair.png")
enum {SLEEP, WATCH, WINDUP, STRIKE, GRIP, RECOIL, GONE}
enum {BANDED, BLIND, IRON}
## The sheet: rows of 180 pixels, the neck at x = 1010.
const NECK := 1010.0
const BODY_MIDDLE := 108.0
const HEAD_MIDDLE := 68.0
const HINGE := Vector2(-4,26)
const MOUTH := Vector2(150,22)
const EYE := Vector2(84,-26)
const SHUT := -.30
const JOINTS := 26
## The blind one gropes this long, then bites at random: who holds still wins.
const PATIENCE := 2.8
## The voices of the three: the last one is the largest.
const VOICE := [1.12,1.3,.84]
var abyss
var game
var index := 0
var title := ""
var phases := 3
var phase := 0
var state := SLEEP
var clock := 0.0
var age := 0.0
var den := Vector2.ZERO
var out := Vector2.RIGHT
var head := Vector2.ZERO
var vel := Vector2.ZERO
var look := Vector2.RIGHT
var side := 1.0
var jaw := 0.0
var glint := 0.0
var shakes := 0.0
var shock_flash := 0.0
var _wait := 1.0
var _again := 0
var _last_axis := 0.0
var _last_whip := -1.0
var _met := false
var _path := PackedVector2Array()
## How strongly the blind one feels the magnet.
var _felt := 0.0

func _init(owner_abyss, which: int) -> void:
	abyss=owner_abyss
	game=abyss.game
	index=which
	var place: Vector3=abyss.tuning.лігва[which]
	den=Vector2(place.x,place.y)
	out=Vector2(place.z,0)
	title=abyss.tuning.назви[which]
	phases=abyss.tuning.витривалість[which]
	side=place.z
	age=which*2.3
	rest()

func rest() -> void:
	state=GONE if abyss.story.eel_beaten(index) else SLEEP
	phase=0
	head=den-out*60.0
	look=out
	vel=Vector2.ZERO
	_met=false
	_thread()

func fighting() -> bool:
	return state in [WATCH,WINDUP,STRIKE,GRIP,RECOIL] and _met

func gripping() -> bool:
	return state==GRIP

func warning() -> bool:
	return false

func scale() -> float:
	return abyss.tuning.розмір_вугра[index]

func reach() -> float:
	return abyss.tuning.сягає[index]

func escape_progress() -> float:
	return clampf(shakes/float(abyss.tuning.ривків_вугра[index]),0.0,1.0) if state==GRIP else 0.0

func mouth() -> Vector2:
	return _place(MOUTH)

## A point of the head picture, measured from the neck.
func _place(at: Vector2) -> Vector2:
	return head+Vector2(at.x,at.y*side).rotated(look.angle())*scale()

func tick(dt: float, axis: float) -> void:
	age+=dt
	clock+=dt
	glint=maxf(0.0,glint-dt*2.0)
	shock_flash=maxf(0.0,shock_flash-dt)
	if state==GONE: return
	var prey: Vector2=game.hook
	var gap:=prey.distance_to(den)
	var diving: bool=game.mode==game.DIVING and not abyss.scene.active()
	if state!=SLEEP and not diving and state!=RECOIL: _enter(SLEEP)
	_felt=lerpf(_felt,smoothstep(26.0,90.0,game.vel.length()),1.0-exp(-dt*(4.0 if game.vel.length()>60.0 else 1.6)))
	match state:
		SLEEP:
			_go(den-out*70.0,2.4,dt)
			look=_turn(look,out,3.0,dt)
			jaw=move_toward(jaw,0.0,dt*2.0)
			if diving and clock>1.0 and gap<reach()*.95:
				_enter(WATCH)
				_wait=1.5
				if not _met:
					_met=true
					game.expedition.announce(abyss.tuning.підказки[index])
					game.sfx.cue("eel_hiss",true,VOICE[index])
		WATCH: _watch(prey,gap,dt)
		WINDUP:
			jaw=smoothstep(0.0,1.0,clock/_wait)
			look=_turn(look,prey-head,9.0,dt)
			_go(head-look*26.0,5.0,dt)
			if clock>=_wait: _strike(prey)
		STRIKE:
			jaw=1.0
			head+=vel*dt
			look=_turn(look,vel,10.0,dt)
			if mouth().distance_to(prey)<30.0 and diving: _bite()
			elif clock>_wait or head.distance_to(den)>reach() or not game.collision_region.contains_water(mouth(),4.0): _miss()
		GRIP: _grip(dt,axis)
		RECOIL:
			vel*=exp(-dt*3.0)
			head+=vel*dt
			_go(den+out*150.0+Vector2(0,46.0*sin(age*3.0)),1.1,dt)
			look=_turn(look,out.rotated(.5*sin(age*7.0)*exp(-clock)),4.0,dt)
			jaw=lerpf(jaw,.35,1.0-exp(-dt*4.0))
			if clock>_wait:
				if phase>=phases: _give_up()
				else:
					_enter(WATCH)
					_wait=maxf(.55,1.3-.2*phase)
	side=lerpf(side,1.0 if look.x>=0.0 else -1.0,1.0-exp(-dt*9.0))
	_thread()

func _enter(next: int) -> void:
	state=next
	clock=0.0

func _go(goal: Vector2, response: float, dt: float) -> void:
	var step:=(goal-head)*(1.0-exp(-response*dt))
	head+=step
	vel=step/maxf(.001,dt)

func _turn(from: Vector2, to: Vector2, rate: float, dt: float) -> Vector2:
	return Vector2.from_angle(lerp_angle(from.angle(),to.angle(),1.0-exp(-rate*dt)))

func _watch(prey: Vector2, gap: float, dt: float) -> void:
	jaw=lerpf(jaw,.12+.08*sin(age*2.0),1.0-exp(-dt*5.0))
	var toward:=prey-den
	if index==BLIND and _felt<.35:
		# It has lost the magnet and gropes about in the water.
		toward=out.rotated(sin(age*.9)*.9)*240.0
		_wait=maxf(_wait,clock+.45) if clock<PATIENCE else clock-.01
	var goal:=den+out*70.0+toward.limit_length(reach()*.42)+Vector2(0,24.0*sin(age*1.6))
	_go(goal,2.2,dt)
	look=_turn(look,prey-head if index!=BLIND or _felt>=.35 else toward,4.5,dt)
	if gap>reach()*1.35: _enter(SLEEP)
	elif clock>_wait and gap<reach()*1.02: _ready(.78-.06*phase)

func _ready(pause: float) -> void:
	_enter(WINDUP)
	_wait=pause
	_again=1 if index==IRON and _again==0 else _again
	glint=1.0
	game.sfx.cue("line_limit")
	game.sfx.cue("eel_hiss",true,VOICE[index]*1.25)

func _strike(prey: Vector2) -> void:
	var speed: float=abyss.tuning.кидок_вугра[index]
	if index==BLIND and _felt<.35: prey+=Vector2(out.x*40.0,130.0 if sin(age*5.0)>0.0 else -130.0)
	var way: Vector2=prey+game.vel*minf(.55,mouth().distance_to(prey)/speed)*.7-mouth()
	vel=way.normalized()*speed
	_wait=way.length()/speed+.16
	_enter(STRIKE)
	game.sfx.cue("eel_lunge",true,VOICE[index])

func _miss() -> void:
	if index==IRON and _again>0:
		_again=-1
		_ready(.40)
		return
	_again=0
	phase+=1
	_tired()

func _tired() -> void:
	_enter(RECOIL)
	_wait=1.5
	game.expedition.puff(mouth(),8,46.0)
	if phase>=phases: _wait=2.0

func _bite() -> void:
	_enter(GRIP)
	shakes=0.0
	_again=0
	_last_axis=0.0
	_last_whip=-1.0
	jaw=.2
	game.expedition.puff(game.hook,14,64.0)
	game.sfx.cue("line_bite")
	game.sfx.cue("eel_bite",true,VOICE[index])
	_hurt(abyss.tuning.шкода_вугра)

func _hurt(amount: float) -> void:
	game.renderer.line_hunters._wear(amount)

func _grip(dt: float, axis: float) -> void:
	var home: Vector2=den+out*80.0-game.hook
	game.vel=game.vel.lerp(home.limit_length(1.0)*150.0+Vector2(sin(clock*11.0),cos(clock*9.0))*60.0,1.0-exp(-dt*8.0))
	look=_turn(look,(game.hook-den).normalized().rotated(.35*sin(clock*12.0)),14.0,dt)
	jaw=.22+.12*sin(clock*16.0)
	head+=game.hook-mouth()
	shakes=maxf(0.0,shakes-.6*dt)
	_hurt(abyss.tuning.шкода_хватки_вугра*dt)
	if game.mode!=game.DIVING: return
	if absf(axis)>.4:
		var way:=signf(axis)
		if _last_axis!=0.0 and way!=_last_axis and clock-_last_whip>.1:
			_last_whip=clock
			shakes+=1.0
			game.expedition.puff(mouth(),3,36.0)
		_last_axis=way
	if shakes>=float(abyss.tuning.ривків_вугра[index]): _let_go(2)
	elif home.length()<40.0 or clock>7.0:
		# Dragged to the hole: the last crunch, then it has to open its jaws.
		_hurt(abyss.tuning.шкода_вугра)
		_let_go(0)

func _let_go(won: int) -> void:
	phase=mini(phases,phase+won)
	game.vel=out*170.0
	_tired()

func shocked() -> void:
	if state!=GRIP: return
	shock_flash=.72
	shakes+=3.0

func _give_up() -> void:
	_enter(GONE)
	game.sfx.cue("eel_dies",true,VOICE[index])
	abyss.eel_beaten(self)

# --- The picture ------------------------------------------------------------
## The body from the head back into the hole.
func _thread() -> void:
	_path.resize(JOINTS)
	var gap:=head.distance_to(den)
	var root:=den-out*80.0
	var a:=root+out*(60.0+gap*.45)
	var b:=head-look*(40.0+gap*.38)
	for i in range(JOINTS):
		var t:=float(i)/(JOINTS-1)
		var at:=root.bezier_interpolate(a,b,head,t)
		var along:=root.bezier_derivative(a,b,head,t).normalized()
		var wave:=sin(age*2.6-t*7.0)*sin(t*PI)*(9.0+gap*.045)
		_path[i]=at+along.orthogonal()*wave

func seen(view: Rect2) -> bool:
	return view.grow(460.0).has_point(den)

func draw_lair(canvas: CanvasItem, tint: Color) -> void:
	canvas.draw_set_transform(den,0.0 if out.x>0.0 else PI,Vector2(.62,.66))
	canvas.draw_texture(LAIR,Vector2(-250,-180),tint)
	canvas.draw_set_transform(Vector2.ZERO)

func draw_on(canvas: CanvasItem, tint: Color) -> void:
	if state==GONE or (state==SLEEP and head.distance_to(den-out*70.0)<8.0): return
	if shock_flash>0.0: tint=tint.lerp(Color(1.45,1.8,2.0),shock_flash)
	var sheet: Texture2D=SHEETS[index]
	var k:=scale()
	var size:=Vector2(sheet.get_size())
	var points:=PackedVector2Array()
	var inks:=PackedColorArray()
	var uvs:=PackedVector2Array()
	var order:=PackedInt32Array()
	var x:=NECK
	var run:=PackedFloat32Array()
	run.resize(JOINTS)
	run[JOINTS-1]=NECK
	for i in range(JOINTS-2,-1,-1): run[i]=maxf(24.0,run[i+1]-_path[i].distance_to(_path[i+1])/k)
	for i in range(JOINTS):
		var along:=(_path[mini(i+1,JOINTS-1)]-_path[maxi(i-1,0)]).normalized() if i<JOINTS-1 else look
		var across:=along.orthogonal()*-side*k
		points.append(_path[i]-across*BODY_MIDDLE)
		points.append(_path[i]+across*(180.0-BODY_MIDDLE))
		uvs.append(Vector2(run[i],0)/size)
		uvs.append(Vector2(run[i],180)/size)
		# Out of the blackness of the hole.
		var lit:=smoothstep(-36.0,64.0,(_path[i]-den).dot(out))
		var ink:=Color(tint.r*lit,tint.g*lit,tint.b*lit,tint.a*smoothstep(-78.0,-40.0,(_path[i]-den).dot(out)))
		inks.append(ink)
		inks.append(ink)
		if i>0: order.append_array(PackedInt32Array([i*2-2,i*2,i*2+1,i*2-2,i*2+1,i*2-1]))
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),order,points,inks,uvs,PackedInt32Array(),PackedFloat32Array(),sheet.get_rid())
	var lit:=smoothstep(-60.0,40.0,(head-den).dot(out))
	var ink:=Color(tint.r*lit,tint.g*lit,tint.b*lit,tint.a*smoothstep(-70.0,-20.0,(head-den).dot(out)))
	var turn:=SHUT*(1.0-jaw)
	_part(canvas,sheet,Rect2(NECK,0,70,180),Vector2(0,-BODY_MIDDLE),0.0,ink)
	if jaw>.06:
		canvas.draw_set_transform_matrix(_frame()*Transform2D(turn*.5,Vector2(1,clampf(jaw*1.1,.1,1.0)),0.0,HINGE))
		canvas.draw_texture_rect_region(sheet,Rect2(Vector2(-10,-HEAD_MIDDLE)-HINGE,Vector2(200,180)),Rect2(NECK-10,360,200,180),ink)
	_part(canvas,sheet,Rect2(NECK-34,180,214,180),Vector2(-34,-HEAD_MIDDLE),turn,ink)
	_part(canvas,sheet,Rect2(NECK-34,540,230,180),Vector2(-34,-HEAD_MIDDLE),0.0,ink)
	canvas.draw_set_transform(Vector2.ZERO)

func _frame() -> Transform2D:
	return Transform2D(look.angle(),Vector2(scale(),scale()*side),0.0,head)

func _part(canvas: CanvasItem, sheet: Texture2D, from: Rect2, at: Vector2, turn: float, ink: Color) -> void:
	canvas.draw_set_transform_matrix(_frame()*Transform2D(turn,HINGE))
	canvas.draw_texture_rect_region(sheet,Rect2(at-HINGE,from.size),from,ink)

func add_lights(light) -> void:
	if state in [GONE,SLEEP]: return
	light.add_light(head+look*30.0,150.0,.42,Color(.70,.86,.92))
	light.add_light(_path[JOINTS/2],130.0,.26,Color(.62,.80,.90))

func draw_shine(canvas: CanvasItem) -> void:
	if state==GONE: return
	# Before anything else one sees two sparks in the hole.
	var eye:=_place(EYE)
	var near: float=1.0-smoothstep(reach()*.9,reach()*1.3,game.hook.distance_to(den))
	if state==SLEEP: canvas.draw_circle(den+Vector2(out.x*6.0,-8.0+2.0*sin(age)),1.8,Color(.95,.86,.55,near*.8*clampf(sin(age*.8)*6.0+5.0,0.0,1.0)))
	elif index!=BLIND: canvas.draw_circle(eye,2.0,Color(1.0,.90,.58,.7))
	if glint>0.0:
		var flash:=sin(glint*PI)
		var arm:=5.0+15.0*flash
		game.expedition._draw_glow(canvas,eye,26.0,Color(1.0,.90,.62,.5*flash))
		canvas.draw_line(eye-Vector2(arm,0),eye+Vector2(arm,0),Color(1,.95,.8,flash),1.5)
		canvas.draw_line(eye-Vector2(0,arm),eye+Vector2(0,arm),Color(1,.95,.8,flash),1.5)
