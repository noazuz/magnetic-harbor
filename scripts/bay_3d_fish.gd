extends RefCounted
## Peaceful schools of the 3D bay. Every fish decides for itself: it keeps near
## its school, minds its neighbours, kicks and glides, and flees the magnet.
## Scenery only: nothing here touches finds, the line or saves.
const State = preload("res://scripts/dive_state.gd")
## Pixels per unit of depth, so that all three axes share one measure.
const DEPTH := 10.0
const EDGE_LEFT := 205.0
const EDGE_RIGHT := 930.0
## Usual depth of every school below the water line, in pixels.
const LANES := [48.0,84.0,112.0,150.0,205.0,255.0]
const HOMES := [-16.0,17.0,-11.0,22.0,-20.0,24.0]
## Fish let the magnet come this near, in pixels, before they move aside.
const CALM := 85.0
const STEP := 1.0/30.0

class Fish:
	var group := 0
	var stout := false
	## x and y as in the flat game, z in the same pixels towards the viewer.
	var at := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var spin := 0.0
	var speed := 10.0
	var pace := 20.0
	var size := 1.0
	## Its own wish inside the school, renewed at its own moments.
	var wish := Vector3.ZERO
	var wish_left := 0.0
	var stray := 0.0
	var kicking := true
	var kick_left := 0.0
	var beat := 0.0
	var effort := 1.0
	var fright := 0.0

class School:
	var goal := Vector2.ZERO
	var roaming := false
	var left := 0.0
	var members: Array[Fish] = []

var all: Array[Fish] = []
var _schools: Array[School] = []
var _state: State
var _sizes: Array = []
var _stout: Array = []
var _luck := RandomNumberGenerator.new()

func setup(state: State, sizes: Array, stout: Array) -> void:
	_state=state
	_sizes=sizes
	_stout=stout
	_luck.randomize()

## The sea bed is known only once the game has started.
func _settle() -> void:
	var sizes:=_sizes
	var stout:=_stout
	for group in range(sizes.size()):
		var school:=School.new()
		var span:=(EDGE_RIGHT-EDGE_LEFT)/sizes.size()
		school.goal=_spot(group,EDGE_LEFT+span*(float((group*5+2)%sizes.size())+_luck.randf()))
		school.left=_luck.randf_range(1.0,9.0)
		for i in range(int(sizes[group])):
			var fish:=Fish.new()
			fish.group=group
			fish.stout=group in stout
			fish.at=Vector3(school.goal.x+_luck.randf_range(-34,34),school.goal.y+_luck.randf_range(-14,14),HOMES[group]+_luck.randf_range(-6,6))
			fish.yaw=_luck.randf_range(-.4,.4)+(PI if _luck.randf()<.5 else 0.0)
			fish.pace=_luck.randf_range(15.0,21.0) if fish.stout else _luck.randf_range(20.0,29.0)
			fish.speed=fish.pace*.6
			fish.size=_luck.randf_range(.80,1.12)
			fish.beat=_luck.randf()*TAU
			fish.kick_left=_luck.randf()
			school.members.append(fish)
			all.append(fish)
		_schools.append(school)

func _spot(group: int, x: float) -> Vector2:
	var y: float=State.SURFACE+LANES[group]+_luck.randf_range(-30.0,38.0)
	return Vector2(x,clampf(y,State.SURFACE+30.0,maxf(State.SURFACE+30.0,_state._bed(x)-48.0)))

func magnet_in_water() -> bool:
	return _state.mode!=State.SURFACE_AIM and _state.hook.y>State.SURFACE

func advance(delta: float) -> void:
	if all.is_empty():
		if _state.floor_points.is_empty(): return
		_settle()
	var steps:=ceili(delta/STEP)
	for i in range(steps): _advance(delta/steps)

func _advance(dt: float) -> void:
	for group in range(_schools.size()):
		var school:=_schools[group]
		var middle:=Vector3.ZERO
		for fish in school.members: middle+=fish.at
		middle/=school.members.size()
		school.left-=dt
		if school.left<=0.0 or (school.roaming and absf(middle.x-school.goal.x)<30.0):
			school.roaming=not school.roaming
			if school.roaming:
				var way:=_luck.randf_range(130.0,380.0)*(1.0 if _luck.randf()<.5 else -1.0)
				if middle.x+way<EDGE_LEFT or middle.x+way>EDGE_RIGHT: way=-way
				school.goal=_spot(group,clampf(middle.x+way,EDGE_LEFT,EDGE_RIGHT))
				school.left=40.0
			else:
				school.goal=Vector2(middle.x,middle.y)
				school.left=_luck.randf_range(5.0,15.0)
			# The news reaches one fish sooner than another.
			for fish in school.members: fish.wish_left=minf(fish.wish_left,_luck.randf_range(.1,1.6))
		for fish in school.members: _swim(fish,school,middle,dt)

func _swim(fish: Fish, school: School, middle: Vector3, dt: float) -> void:
	fish.wish_left-=dt
	if fish.wish_left<=0.0:
		fish.wish_left=_luck.randf_range(1.8,6.5)
		var wide:=1.0 if school.roaming else 1.5
		var heart:=Vector3(school.goal.x,school.goal.y,HOMES[fish.group])
		fish.wish=heart+Vector3(_luck.randf_range(-36,36)*wide,_luck.randf_range(-15,15)*wide,_luck.randf_range(-8,8))
		fish.stray=_luck.randf_range(-.35,.35)
	var to:=fish.wish-fish.at
	var gap:=to.length()
	if gap<12.0: fish.wish_left=minf(fish.wish_left,.4)
	var want:=to/maxf(gap,1.0)*clampf(gap/24.0,.2,1.0)
	# Nobody likes to be left behind.
	var back:=middle-fish.at
	want+=back/60.0*smoothstep(38.0,90.0,back.length())
	var room:=30.0 if fish.stout else 20.0
	for mate in school.members:
		if mate==fish: continue
		var away:=fish.at-mate.at
		# A body is long and low, so a neighbour above is less of a crowd.
		away.y*=1.7
		var near:=away.length()
		if near<room and near>.01: want+=away/near*(1.0-near/room)*1.7
	var nose:=fish.at.x+cos(fish.yaw)*20.0
	var bed:=minf(_state._bed(fish.at.x),_state._bed(nose))-20.0
	want.y-=clampf((fish.at.y-bed+18.0)/18.0,0.0,1.5)
	want.y+=clampf((State.SURFACE+30.0-fish.at.y)/14.0,0.0,1.5)
	want.z-=clampf((fish.at.z-HOMES[fish.group])/9.0,-1.2,1.2)*.8
	fish.fright=maxf(0.0,fish.fright-dt*.9)
	if magnet_in_water():
		var threat:=fish.at-Vector3(_state.hook.x,_state.hook.y,0.0)
		var fear:=1.0-smoothstep(CALM*.35,CALM,threat.length())
		if fear>0.0:
			# It slips aside rather than up or down; one right above or below
			# the magnet leaves the way it already looks.
			var side:=signf(threat.x) if absf(threat.x)>8.0 else signf(cos(fish.yaw))
			if side==0.0: side=1.0
			var away:=Vector3(side*maxf(absf(threat.x),18.0),threat.y*.45,threat.z*.6).normalized()
			want=want*(1.0-fear*.8)+away*fear*2.6
			fish.fright=maxf(fish.fright,fear*.45)
			if fear>.35:
				fish.wish=fish.at+away*70.0
				fish.wish.x=clampf(fish.wish.x,EDGE_LEFT-20.0,EDGE_RIGHT+20.0)
				fish.wish_left=maxf(fish.wish_left,1.6)
	# A fish cannot slide sideways: it turns, then swims where it looks.
	var flat:=Vector2(want.x,want.z*.7)
	var turn:=0.0
	if flat.length()>.12: turn=angle_difference(fish.yaw,atan2(-flat.y,flat.x)+fish.stray)
	var agility:=1.0+fish.fright*1.6
	fish.spin=lerpf(fish.spin,clampf(turn*1.9,-1.9,1.9)*agility,1.0-exp(-3.6*agility*dt))
	fish.yaw=wrapf(fish.yaw+fish.spin*dt,-PI,PI)
	fish.pitch=lerpf(fish.pitch,clampf(atan2(-want.y,maxf(flat.length(),.7)),-.42,.42),1.0-exp(-1.9*dt))
	# A few strokes of the tail, then a glide.
	fish.kick_left-=dt
	if fish.kick_left<=0.0:
		fish.kicking=not fish.kicking
		var calm:=1.0 if school.roaming else 1.7
		fish.kick_left=_luck.randf_range(.6,1.9) if fish.kicking else _luck.randf_range(.3,1.2)*calm
	var pushing:=fish.kicking or fish.fright>.15
	var top:=fish.pace*(1.25 if school.roaming else .72)*(1.0+fish.fright*2.4)
	if pushing: fish.speed+=(top-fish.speed)*(1.0-exp(-(1.5+4.0*fish.fright)*dt))
	else: fish.speed+=(top*.3-fish.speed)*(1.0-exp(-.7*dt))
	var ahead:=Vector3(cos(fish.yaw)*cos(fish.pitch),-sin(fish.pitch),-sin(fish.yaw)*cos(fish.pitch))
	fish.at+=ahead*fish.speed*dt
	fish.at.y=clampf(fish.at.y,State.SURFACE+14.0,maxf(State.SURFACE+14.0,_state._bed(fish.at.x)-13.0))
	var labour:=(1.0 if pushing else .22)+minf(.35,absf(fish.spin)*.2)
	fish.effort=lerpf(fish.effort,labour,1.0-exp(-5.0*dt))
	fish.beat=fposmod(fish.beat+dt*(3.2+fish.speed*(.20 if fish.stout else .24))*(.55+.45*fish.effort),TAU)
