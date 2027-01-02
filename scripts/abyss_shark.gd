extends "res://scripts/ironjaw.gd"
## The guard of the last sea: an ordinary shark, only gigantic, wrapped in the
## chains of old anchors. It fights like Ironjaw, but for five phases and never
## tires of waiting. The anchors it drags are as dangerous as its jaws; with
## every second phase one of them tears off and it grows faster.
const Tuning = preload("res://scripts/abyss_tuning.gd")
const SHEET := preload("res://art/scene/abyss-shark.png")
## Far fin and anchors in the lower row of the sheet, in its pixels.
const FAR_FIN := Rect2(300,561,54,104)
const LINK := Rect2(722,336,32,44)
const ANCHOR := [Rect2(672,336,108,206),Rect2(812,336,78,159)]
## Where the chain of each anchor picture begins.
const HANG := [Vector2(66,3),Vector2(41,3)]
## Two links, then the chain with the anchor as one heavy piece.
const SPANS := [36.0,36.0,140.0]
## Where the chains leave the body, in texels.
const ROOTS := [Vector2(26,32),Vector2(42,34)]
const ANCHOR_REACH := 34.0
var abyss
var _ropes: Array[PackedVector2Array] = []
var _was: Array[PackedVector2Array] = []
## Anchors already torn off: where they fall and turn.
var _fallen: Array[Dictionary] = []
var _hit_left := 0.0
var _rattle := 1.0
var _announced := false

func _init(owner_expedition, owner_abyss) -> void:
	super(owner_expedition)
	abyss=owner_abyss
	tune=owner_abyss.tuning
	phases=5
	size=tune.розмір
	room=92.0
	title="Chained shark"

func species() -> int:
	return Hunter.Kind.CHAINED

func bite_reach() -> float:
	return 34.0

func summon() -> void:
	var before:=phase if phase<phases else 0
	super()
	phase=before
	body.pos=game.constrain_salvage(Vector2(game.hook.x+_side*620.0,maxf(game.hook.y+160.0,tune.межа_охорони+420.0)),room)
	body.rebuild()
	_wait=2.8
	_ropes.clear()
	_was.clear()
	_fallen.clear()
	for root: Vector2 in ROOTS:
		var line:=PackedVector2Array()
		for drop: float in [0.0,36.0,72.0,212.0]: line.append(body.map(root)+Vector2(0,drop))
		_ropes.append(line)
		_was.append(line.duplicate())
	while _ropes.size()>chains_left():
		_ropes.pop_back()
		_was.pop_back()

func chains_left() -> int:
	return 2-int(phase>=2)-int(phase>=4)

func forget() -> void:
	dismiss()
	phase=0

func tick(dt: float, axis: float) -> void:
	super(dt,axis)
	if state==AWAY: return
	# It guards one place: whoever climbs out of it is left alone.
	if fighting() and state!=GRIP and game.hook.y<float(tune.стеля_охорони): _leave()
	_swing(dt)
	# While it circles one hears what it drags.
	_rattle-=dt
	if _rattle<=0.0 and state in [APPROACH,STAGGER] and not _ropes.is_empty():
		_rattle=randf_range(2.6,4.2)
		game.sfx.cue("chain_drag",true,randf_range(.9,1.1))

func _leave() -> void:
	super()

func _enter(next: int) -> void:
	super(next)
	match next:
		WINDUP: game.sfx.cue("shark_growl",true,1.0+.05*phase)
		CHARGE: game.sfx.cue("shark_rush",true,1.0+.06*phase)

func _scrape_rock() -> void:
	var before:=_last_crash
	super()
	if _last_crash!=before: game.sfx.cue("rock_slam")

func _swing(dt: float) -> void:
	_hit_left-=dt
	for k in range(_ropes.size()):
		var line:=_ropes[k]
		var was:=_was[k]
		for i in range(1,4):
			var now:=line[i]
			line[i]+=(now-was[i])*exp(-dt*1.6)+Vector2(0,210.0)*dt*dt
			was[i]=now
		for turn in range(6):
			line[0]=body.map(ROOTS[k])
			for i in range(3):
				var gap:=line[i+1]-line[i]
				var push: Vector2=gap*(1.0-SPANS[i]/maxf(1.0,gap.length()))
				if i==0: line[1]-=push
				else:
					line[i]+=push*.5
					line[i+1]-=push*.5
		_ropes[k]=line
		_was[k]=was
		var iron:=_anchor_at(k)
		if _hit_left<=0.0 and fighting() and state!=GRIP and game.mode==game.DIVING and iron.distance_to(game.hook)<ANCHOR_REACH:
			_hit_left=1.3
			var away: Vector2=(game.hook-iron).normalized()
			game.vel=away*210.0+(line[-1]-was[-1])/maxf(.001,dt)*.3
			expedition.puff(game.hook,12,80.0)
			game.sfx.cue("chain_hit")
			_hurt(tune.шкода_якоря)
			if game.mode!=game.DIVING: return
	for one in _fallen:
		one.v=Vector2(one.v.x*exp(-dt*1.5),minf(150.0,one.v.y+190.0*dt))
		one.p+=one.v*dt
		one.turn+=one.spin*dt
		var floor_y: float=8004.0-170.0
		if one.p.y>floor_y:
			if one.spin!=0.0: expedition.puff(one.p,14,60.0)
			one.p.y=floor_y
			one.v=Vector2.ZERO
			one.spin=0.0

func _anchor_at(k: int) -> Vector2:
	return _ropes[k][-1]

func _tear_off() -> void:
	while _ropes.size()>chains_left():
		var line: PackedVector2Array=_ropes.pop_back()
		_was.pop_back()
		_fallen.append({"p":line[-2],"v":Vector2(-_side*40.0,-30.0),"turn":0.0,"spin":1.1*_side,"k":_ropes.size()})
		game.sfx.cue("chain_snap")

func drags_to_rock() -> bool:
	return phase in [1,3]

func _goal() -> Vector2:
	var hook: Vector2=game.hook
	if drags_to_rock(): return super()
	if phase==0:
		# In a wide circle round the middle of its hall.
		var turn:=(hook-Vector2(4500,7480)).angle()+_side*1.35
		return Vector2.from_angle(turn)
	return Vector2(sin(clock*(2.1+.3*phase))*1.1,cos(clock*1.3)*.9)

func _phase_won() -> void:
	# A breath between two rounds: the line is wound off the chafed end.
	var hunters=game.renderer.line_hunters
	hunters.integrity=minf(1.0,hunters.integrity+float(tune.перепочинок))
	_tear_off()
	expedition.announce(["","It lets go! Watch the anchors","A chain has snapped. It is faster now","It rams you into the rock. Hold on!","The last chain is off. It is furious!"][phase])
	game.sfx.cue("shark_roar")

func _beaten() -> void:
	_tear_off()
	game.sfx.cue("shark_dies")
	game.sfx.cue("abyss_victory")
	abyss.guard_beaten()

func _swim_to(wish: Vector2, response: float, dt: float) -> void:
	super(wish*(1.25+.10*phase),response,dt)

func _bite() -> void:
	super()
	game.sfx.cue("shark_bite")
	game.sfx.cue("shark_roar")

func add_lights(light, fade: float) -> void:
	# No light of its own, only what the water gives back from so huge a body.
	for spot: Vector2 in [Vector2(70,24),Vector2(46,24),Vector2(20,25)]:
		light.add_light(body.map(spot),165.0,.34*fade,Color(.62,.80,.90))

func pose_and_draw(_canvas: CanvasItem, _tint: Color) -> void:
	pass

func draw_on(canvas: CanvasItem, tint: Color) -> void:
	body.pose(tint)
	var turn:=cos(body.yaw)
	var flap:=sin(body.swim*.62+1.2)*.16
	# The far fin and the far chain lie behind the body.
	_sprite(canvas,FAR_FIN,body.map(Vector2(46.5,33.4)),Vector2(30,9),flap+body.pitch*signf(turn),size/7.0,tint.darkened(.25),turn)
	if _ropes.size()>1: _draw_chain(canvas,1,tint.darkened(.18))
	var shape:=body.mesh()
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),shape.order,body.points,body.colors,shape.uvs,PackedInt32Array(),PackedFloat32Array(),SHEET.get_rid())
	if not _ropes.is_empty(): _draw_chain(canvas,0,tint)
	for one in _fallen: _sprite(canvas,ANCHOR[one.k],one.p,HANG[one.k],one.turn,size/7.0,tint,1.0)

func _draw_chain(canvas: CanvasItem, k: int, tint: Color) -> void:
	var line:=_ropes[k]
	for i in range(2): _sprite(canvas,LINK,line[i],Vector2(16,3),(line[i+1]-line[i]).angle()-PI*.5,size/7.0,tint,1.0)
	_sprite(canvas,ANCHOR[k],line[2],HANG[k],(line[3]-line[2]).angle()-PI*.5,size/7.0,tint,1.0)

func _sprite(canvas: CanvasItem, from: Rect2, at: Vector2, pivot: Vector2, turn: float, scale: float, ink: Color, side: float) -> void:
	canvas.draw_set_transform(at,turn,Vector2(scale*(1.0 if side>=0.0 else -1.0),scale))
	canvas.draw_texture_rect_region(SHEET,Rect2(-pivot,from.size),from,ink)
	canvas.draw_set_transform(Vector2.ZERO)

## It does not shine: only a glint of the eye before it charges.
func draw_shine(canvas: CanvasItem, tint: Color) -> void:
	var eye:=body.map(body.data.eye)
	canvas.draw_circle(eye,2.2,Color(.86,.92,.84,.55*tint.a))
	if body.glint<=0.0: return
	var flash:=sin(body.glint*PI)
	var arm:=6.0+20.0*flash
	expedition._draw_glow(canvas,eye,34.0,Color(1.0,.93,.74,.5*flash))
	canvas.draw_line(eye-Vector2(arm,0),eye+Vector2(arm,0),Color(1.0,.95,.80,flash),1.5)
	canvas.draw_line(eye-Vector2(0,arm),eye+Vector2(0,arm),Color(1.0,.95,.80,flash),1.5)
