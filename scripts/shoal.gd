extends RefCounted
## A friendly shoal crossing the view. Every fish keeps its own place in the
## crowd, steers there with some inertia and flows around the magnet in good
## time. Bodies bend along a short spine, like those of the hunters.
const ATLAS := preload("res://art/scene/wreckwater-shoal.png")
const COUNT := 30
const KINDS := 3
const CELL := Vector2(34,22)
## Texel columns of the nose and the tail, and the row of the spine.
const NOSE := 34.0
const MIDDLE := 19.0
const ROW := 11.0
const JOINTS := 7
const REACH := Vector2(150,62)
## Fish start to turn aside this far from the magnet and never come closer than SHY.
const NOTICE := 118.0
const SHY := 48.0
const SPACE := 25.0
const TOP_SPEED := 175.0
## Neighbours and rock are looked up in turns, a part of the shoal per step.
const TURNS := 4

class Fish:
	var kind := 0
	var size := 1.0
	var place := Vector2.ZERO
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var phase := 0.0
	var swim := 0.0
	var pitch := 0.0
	var face := 1.0
	var seen := 0.0
	## Side on which it decided to pass the magnet, and cached surroundings.
	var way := 0.0
	var push := Vector2.ZERO
	var open := true

var fish: Array[Fish] = []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _order := PackedInt32Array()
var _age := 0.0
var _beat := 0

func start(center: Vector2, side: float, speed: float, rng: RandomNumberGenerator) -> void:
	fish.clear()
	_age=0.0
	for i in range(COUNT):
		var one:=Fish.new()
		var a:=float(i)*2.399963
		one.place=Vector2(cos(a),sin(a))*sqrt((float(i)+.5)/COUNT)*REACH+Vector2(rng.randf_range(-7,7),rng.randf_range(-5,5))
		one.pos=center+one.place
		one.vel=Vector2(side*speed,0)
		one.face=side
		one.phase=rng.randf_range(0.0,TAU)
		one.swim=one.phase
		one.size=rng.randf_range(.72,1.06)
		# Small groups of one kind keep together inside the crowd.
		one.kind=(int(i/4)+int(rng.randf()<.2))%KINDS
		fish.append(one)
	# The smaller, farther ones are drawn first.
	fish.sort_custom(func(a: Fish,b: Fish) -> bool: return a.size<b.size)
	_topology()

func gone() -> bool:
	return fish.is_empty()

func clear() -> void:
	fish.clear()

func _topology() -> void:
	_uvs.clear()
	_order.clear()
	var sheet:=Vector2(CELL.x*KINDS,CELL.y)
	for n in range(fish.size()):
		var base:=n*(JOINTS+1)*2
		var from:=fish[n].kind*CELL.x
		for i in range(JOINTS+1):
			var x:=from+clampf(NOSE*(1.0-float(i)/JOINTS),.02,CELL.x-.02)
			_uvs.append(Vector2(x,0)/sheet)
			_uvs.append(Vector2(x,CELL.y)/sheet)
		for i in range(JOINTS):
			var k:=base+i*2
			_order.append_array(PackedInt32Array([k,k+1,k+3,k,k+3,k+2]))
	_points.resize(_uvs.size())
	_colors.resize(_uvs.size())

## `leaving` lets the last fish fade out once the event is over.
func advance(dt: float, center: Vector2, drift: Vector2, magnet: Vector2, magnet_vel: Vector2, region, leaving: bool) -> void:
	if fish.is_empty(): return
	_age+=dt
	_beat=(_beat+1)%TURNS
	var course:=drift.normalized()
	var visible:=false
	for n in range(fish.size()):
		var one:=fish[n]
		if n%TURNS==_beat: _look_around(one,region)
		# Places breathe slowly, so the crowd never looks like a rigid grid.
		var goal:=center+one.place+Vector2(sin(_age*.43+one.phase)*13.0,sin(_age*.61+one.phase*1.7)*8.0)
		var wish:=drift+((goal-one.pos)*.85).limit_length(70.0)
		wish+=one.push
		# Look a little ahead and slide past the magnet on the nearer side.
		var ahead:=one.pos+one.vel*.45-(magnet+magnet_vel*.25)
		var far:=ahead.length()
		if far>=NOTICE: one.way=0.0
		else:
			var out:=ahead/maxf(far,1.0)
			if one.way==0.0: one.way=1.0 if out.orthogonal().dot(course)>=0.0 else -1.0
			# Once the magnet is behind, the fish simply returns to its place.
			var before:=1.0-smoothstep(-.1,.75,out.dot(course))
			var press:=(1.0-smoothstep(SHY,NOTICE,far))*.9
			var along:=out.orthogonal()*one.way
			wish=wish.lerp(along*maxf(drift.length(),70.0)*1.25*before+drift*(1.0-before)+out*95.0,press)
		one.vel=one.vel.lerp(wish.limit_length(TOP_SPEED),1.0-exp(-dt*2.6))
		one.pos+=one.vel*dt
		# The turn of the body follows even more softly than the course.
		var speed:=one.vel.length()
		one.face=move_toward(one.face,signf(one.vel.x) if absf(one.vel.x)>12.0 else signf(one.face),dt*3.2)
		one.pitch=lerpf(one.pitch,clampf(atan2(one.vel.y,maxf(absf(one.vel.x),30.0)),-.65,.65),1.0-exp(-dt*4.0))
		one.swim+=dt*(4.2+speed*.045)
		one.seen=move_toward(one.seen,float(one.open and not leaving),dt*2.6)
		visible=visible or one.seen>0.0
	if leaving and not visible: fish.clear()

func _look_around(one: Fish, region) -> void:
	var push:=Vector2.ZERO
	for other in fish:
		var gap:=one.pos-other.pos
		if absf(gap.x)>SPACE or absf(gap.y)>SPACE: continue
		var near:=gap.length()
		if near>.1 and near<SPACE: push+=gap*((SPACE/near-1.0)*1.1)
	one.push=push
	one.open=region.contains_water(one.pos+one.vel*.35,12.0) and region.contains_water(one.pos,10.0)

## Fish outside the view are folded into a point; a crowd out of sight costs nothing.
func draw(canvas: CanvasItem, tint: Callable, view: Rect2) -> void:
	var near:=view.grow(44.0)
	if not fish.any(func(one: Fish) -> bool: return one.seen>0.0 and near.has_point(one.pos)): return
	for n in range(fish.size()):
		var one:=fish[n]
		if one.seen<=0.0 or not near.has_point(one.pos):
			for k in range(n*(JOINTS+1)*2,(n+1)*(JOINTS+1)*2): _points[k]=one.pos
			continue
		var ink: Color=tint.call(one.pos.y)
		# Smaller means farther: a touch of the water's own blue.
		ink=ink.lerp(Color(.52,.72,.80),clampf((1.06-one.size)*1.1,0.0,.42))
		ink.a=one.seen
		var side:=one.face if absf(one.face)>.16 else .16*(1.0 if one.face>=0.0 else -1.0)
		var turn:=one.pitch*signf(side)
		var forward:=Vector2(cos(turn),sin(turn))
		var up:=Vector2(-forward.y,forward.x)
		var base:=n*(JOINTS+1)*2
		for i in range(JOINTS+1):
			var back:=float(i)/JOINTS
			var limber:=back*back
			# The tail sweeps away from the viewer: shorter and barely lifted.
			var beat:=sin(one.swim-back*2.7)
			var x:=(NOSE*(1.0-back)-MIDDLE)*(1.0-.13*limber*(beat*.5+.5))*side
			var middle:=one.pos+forward*x*one.size+up*(beat*limber*1.9-sin(one.swim)*.35)*one.size
			var reach:=up*ROW*one.size*(1.0-.05*limber*beat)
			_points[base+i*2]=middle-reach
			_points[base+i*2+1]=middle+reach
			var shade:=1.0+.13*beat*limber
			var lit:=Color(ink.r*shade,ink.g*shade,ink.b*shade,ink.a)
			_colors[base+i*2]=lit
			_colors[base+i*2+1]=lit
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),_order,_points,_colors,_uvs,PackedInt32Array(),PackedFloat32Array(),ATLAS.get_rid())
