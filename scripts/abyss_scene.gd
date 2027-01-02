extends RefCounted
## The directed part of the last sea. RELEASE: the chains are off, the islet
## opens its eye and swims away. HUSH: a light rises from below. PULL: the pearl
## bites into the magnet and tears it down through the rock. HELD: the magnet
## clamps on to the sunken lighthouse. abyss_finale.gd shows what is behind it.
enum Phase { NONE, RELEASE, HUSH, PULL, HELD, FINALE }
const State = preload("res://scripts/dive_state.gd")
const Sound = preload("res://scripts/harbor_sound.gd")
# Beats of RELEASE in seconds.
const AWAY := 1.5
const LOOK := 4.4
const WAKE := 5.6
const SWIM := 8.0
const BACK := 15.4
const RELEASED := 16.1
const HUSHED := 3.4
const KICK := 1.3
const HOLD := 6.4
## The winding way under the guard's hall, to the gallery of the lighthouse.
const WAY := [Vector2(4435,7940),Vector2(4436,8060),Vector2(4444,8270),Vector2(4235,8480),Vector2(4016,8675),Vector2(4170,8815),Vector2(4610,8930),Vector2(4806,9085),Vector2(4665,9228),Vector2(4400,9368),Vector2(4300,9520),Vector2(4330,9700),Vector2(4452,9806)]
var abyss
var game
var phase: int = Phase.NONE
var age := 0.0
var pearl := Vector2.INF
var _line: Curve2D
var _gone := 0.0
var _at := Vector2.ZERO
var _way := Vector2.DOWN
var _speed := 0.0
var _camera := Vector2.ZERO
var _hush_from := Vector2.ZERO
var _said := {}
var _broken := 0.0
var _rng := RandomNumberGenerator.new()

func _init(owner_abyss) -> void:
	abyss=owner_abyss
	game=abyss.game

func active() -> bool:
	return phase!=Phase.NONE

func begin(next: int) -> void:
	phase=next
	age=0.0
	_said.clear()
	_at=game.hook
	_camera=game.camera_offset
	game.vel=Vector2.ZERO
	match next:
		Phase.RELEASE:
			_broken=0.0
			game.sfx.cue("islet_wakes")
			game.sfx.play_piece(Sound.Score.WONDER,.6)
		Phase.HUSH:
			pearl=Vector2(4435,8420)
			game.sfx.cue("pearl_rise")
			game.sfx.play_piece(Sound.Score.CHASE,1.0)
		Phase.PULL:
			_line=Curve2D.new()
			_gone=0.0
			var points: Array=[_at]+WAY
			if points[0].distance_to(points[1])<60.0: points.remove_at(1)
			for i in range(points.size()):
				var tangent:=Vector2.ZERO
				if i>0 and i<points.size()-1: tangent=(points[i+1]-points[i-1])*.17
				_line.add_point(points[i],-tangent,tangent)
			game.sfx.cue("abyss_pull")
		Phase.FINALE: game.show_finale()

func stop() -> void:
	phase=Phase.NONE
	pearl=Vector2.INF
	_broken=0.0

func advance(dt: float) -> void:
	age+=dt
	if _broken>0.0: _broken+=dt
	match phase:
		Phase.RELEASE:
			_at+=Vector2(sin(age*41.0),cos(age*37.0))*.25*_rumble()
			if _once("eye",WAKE): game.sfx.cue("whale_call")
			if _once("swims",SWIM): game.sfx.cue("whale_leaves")
			if age>=RELEASED: begin(Phase.HUSH)
		Phase.HUSH:
			var rise:=smoothstep(.6,HUSHED,age)
			pearl=Vector2(4435,8420).lerp(_at+Vector2(0,26),rise*rise)+Vector2(sin(age*2.3)*26.0*(1.0-rise),0)
			if pearl.y<8260.0 and _broken==0.0: _break_plug()
			if age>=HUSHED: begin(Phase.PULL)
		Phase.PULL: _pull(dt)
		Phase.HELD:
			if _once("holder",1.8): game.sfx.cue("kraken_groan")
			_at=_at.lerp(WAY[-1]+Vector2(sin(age*43.0),cos(age*39.0))*1.5*maxf(0.0,1.0-age),1.0-exp(-dt*12.0))
			pearl=_at+Vector2(10,14)
			if age>=HOLD: begin(Phase.FINALE)
	game.hook=_at
	game.camera_offset=_follow(dt)

func _break_plug() -> void:
	_broken=.001
	game.sfx.cue("rock_break")
	for i in range(5): abyss.expedition.puff(Vector2(4435+_rng.randf_range(-130,130),8060),12,150.0)

func _pull(dt: float) -> void:
	var total:=_line.get_baked_length()
	var part:=_gone/total
	var beat:=fposmod(age-.75,KICK)
	# Jerk after jerk; a breath before the last one, when the light shows.
	_speed=0.0 if age<.75 else 190.0+760.0*exp(-beat*2.3)
	if part>.80: _speed*=lerpf(.35,1.5,smoothstep(.86,.90,part))
	var before:=_at
	_gone=minf(total,_gone+_speed*dt)
	var on:=_line.sample_baked(_gone,true)
	var ahead:=_line.sample_baked(minf(total,_gone+14.0),true)
	_way=(ahead-on).normalized() if ahead.distance_to(on)>.5 else _way
	# It thrashes from side to side on the way.
	var swing:=sin(age*8.3)*15.0*exp(-beat*1.2)*smoothstep(0.0,.05,part)*smoothstep(1.0,.93,part)
	_at=on+_way.orthogonal()*swing
	if age<.75: _at+=Vector2(sin(age*71.0),cos(age*63.0))*2.2*age
	pearl=_at+_way*19.0
	var turn:=int((age-.75)/KICK)
	if age>.75 and not _said.has(turn):
		_said[turn]=true
		abyss.expedition.puff(_at,16,170.0)
		# The first ten seconds are written into the sound of the pull itself.
		if turn>7: game.sfx.cue("abyss_jerk",true,1.0+.06*sin(turn*2.3))
	if _speed>300.0 and _rng.randf()<dt*60.0: abyss.expedition.puff(_at-_way*12.0,1,60.0)
	game.tilt=lerpf(game.tilt,clampf((_at.x-before.x)/maxf(.001,dt)*.12,-62.0,62.0),1.0-exp(-dt*9.0))
	if _gone>=total-1.0:
		game.sfx.cue("lighthouse_clang")
		game.sfx.fade_out(4.5)
		abyss.expedition.puff(_at,26,140.0)
		begin(Phase.HELD)

func _once(what: String, moment: float) -> bool:
	if age<moment or _said.has(what): return false
	_said[what]=true
	return true

func broken() -> float:
	return _broken if active() else 0.0

func at_surface() -> bool:
	return phase==Phase.RELEASE and age>AWAY and age<BACK

func _rumble() -> float:
	return smoothstep(0.0,.5,age)*(1.0-smoothstep(AWAY,AWAY+.1,age))

# --- The islet --------------------------------------------------------------
## 1 when the lid is up.
func eye() -> float:
	if phase!=Phase.RELEASE: return float(abyss.story.islet_free())
	var blink:=1.0-.9*exp(-pow((age-WAKE-1.5)*9.0,2.0))
	return smoothstep(WAKE,WAKE+.9,age)*blink

## Where it is now: how far along, how deep, and its tilt and roll.
func islet_pose() -> Transform3D:
	var base: Vector3=abyss.ISLET
	if phase!=Phase.RELEASE:
		return Transform3D(Basis.IDENTITY,base)
	var t:=maxf(0.0,age-SWIM)
	var stir:=smoothstep(AWAY,WAKE,age)*(1.0-smoothstep(SWIM,SWIM+2.0,age))
	var run:=1.7*t*t
	var dive:=-.34*t*t-5.0*smoothstep(0.0,2.0,t)
	var roll:=.045*sin(age*2.3)*stir-.10*smoothstep(WAKE,WAKE+1.4,age)+.14*sin(t*1.2)*smoothstep(0.0,1.0,t)
	var nose:=.05*sin(age*1.7)*stir-.24*smoothstep(0.0,2.2,t)
	var turn:=Basis(Vector3.BACK,nose)*Basis(Vector3.RIGHT,roll)
	return Transform3D(turn,base+Vector3(run,.5*sin(age*2.1)*stir+dive,0.0))

## The tail beats only once it swims.
func swimming() -> float:
	return smoothstep(SWIM-.6,SWIM+1.0,age) if phase==Phase.RELEASE else 0.0

func islet_seen() -> bool:
	return not abyss.story.islet_free() or (phase==Phase.RELEASE and age<BACK)

# --- The camera and the lens -------------------------------------------------
func _follow(dt: float) -> Vector2:
	var view:=Vector2(State.VIEW)
	var room:=Vector2(game.world_extent())-view
	if at_surface():
		var t:=maxf(0.0,age-SWIM)
		var place:=Vector2(abyss.ISLET.x*10.0-view.x*.5+lerpf(0.0,330.0,smoothstep(.5,6.5,t)),-96.0+190.0*smoothstep(.6,5.0,t))
		return Vector2(clampf(place.x,0.0,room.x),place.y)+_jolt()*.5
	var goal:=_at-view*Vector2(.5,.48)
	if phase==Phase.PULL: goal+=_way*_speed*.13
	if phase==Phase.HUSH: goal+=Vector2(0,70.0*smoothstep(.3,2.0,age))
	if phase==Phase.HELD: goal=Vector2(4474,lerpf(9935.0,9868.0,smoothstep(1.2,4.2,age)))-view*.5
	if phase==Phase.RELEASE and age>=BACK and not _said.has("back"):
		_said.back=true
		_camera=goal
	_camera=_camera.lerp(goal,1.0-exp(-dt*(6.5 if phase==Phase.PULL else 1.8)))
	return _camera.clamp(Vector2(0,game.SURFACE),room)+_jolt()

func shake() -> float:
	match phase:
		Phase.RELEASE: return 2.4*_rumble()+1.3*smoothstep(AWAY,LOOK,age)*(1.0-smoothstep(LOOK,WAKE,age))+2.6*exp(-pow((age-SWIM-.5)*1.1,2.0))
		Phase.HUSH: return .5*smoothstep(1.5,HUSHED,age)
		Phase.PULL: return 1.6+(7.5*exp(-fposmod(age-.75,KICK)*3.4) if age>.75 else age*2.0)
		Phase.HELD: return 8.0*exp(-age*3.0)+1.2*smoothstep(2.4,HOLD,age)
	return 0.0

func _jolt() -> Vector2:
	return Vector2(sin(age*47.0)+.6*sin(age*83.0+2.0),sin(age*53.0+1.0)+.6*sin(age*71.0))*shake()*.8*abyss.tuning.сила_тряски

## The cuts between the deep and the surface.
func darkness() -> float:
	if phase!=Phase.RELEASE: return 0.0
	return maxf(smoothstep(AWAY-.5,AWAY-.05,age)*(1.0-smoothstep(AWAY+.1,AWAY+.8,age)),smoothstep(BACK-.7,BACK-.05,age)*(1.0-smoothstep(BACK+.05,RELEASED,age)))

func hides_hud() -> float:
	if phase==Phase.RELEASE: return smoothstep(0.0,.5,age)
	return float(active())

func hull_middle() -> Vector2:
	if at_surface(): return game.renderer.wreck_3d.on_screen(islet_pose()*Vector3(16.6,-5.5,8.7))
	return _at

func direction() -> Vector2:
	return _way

func lens() -> Dictionary:
	var glass:={"zoom":1.0,"roll":0.0,"bars":hides_hud()*.8,"blur":Vector2.ZERO,"rush":0.0,"streaks":0.0,"split":0.0,"flash":0.0,"vignette":.3,"dark":0.0,"focus":hull_middle()}
	match phase:
		Phase.RELEASE:
			if at_surface(): glass.zoom=1.0+1.9*smoothstep(LOOK,WAKE+.3,age)*(1.0-smoothstep(SWIM-.7,SWIM+.9,age))
		Phase.HUSH: glass.zoom=1.0+.22*smoothstep(0.0,HUSHED,age)
		Phase.PULL:
			var beat:=fposmod(age-.75,KICK)
			var hit:=exp(-beat*4.0) if age>.75 else 0.0
			var fast:=clampf(_speed/800.0,0.0,1.0)
			glass.zoom=1.22+.16*hit-.10*fast+.12*exp(-age*5.0)
			glass.roll=deg_to_rad(9.0*sin(age*2.9)*fast+6.0*hit*signf(_way.x+.01))
			glass.blur=_way*.018*fast
			glass.streaks=fast*.9
			glass.split=.9*hit
			glass.flash=.65*exp(-age*6.0)+.12*hit
			glass.rush=.05*hit
			glass.vignette=.65
		Phase.HELD:
			glass.zoom=1.0+.16*exp(-age*4.0)+.6*pow(smoothstep(2.4,HOLD,age),2.0)
			glass.flash=.5*exp(-age*5.0)+1.0*smoothstep(HOLD-1.0,HOLD-.05,age)
			glass.split=.8*exp(-age*5.0)
			glass.focus=_at.lerp(lamp(),smoothstep(.6,2.5,age))
		Phase.FINALE: glass.flash=1.0
	return glass

# --- The lighthouse and what holds it ----------------------------------------
func lamp() -> Vector2:
	return game.renderer.wreck_3d.on_screen(Vector3(450.5,-967.8,-8.5))

func lamp_power() -> float:
	if phase==Phase.HELD: return .6+1.6*smoothstep(1.0,HOLD,age)
	return .85+.1*sin(age*2.0) if abyss.story.told() or phase==Phase.PULL else .55

func burn() -> float:
	match phase:
		Phase.HUSH: return .5+1.3*smoothstep(.3,HUSHED,age)
		Phase.PULL: return 1.5+1.1*exp(-fposmod(age-.75,KICK)*3.0)
		Phase.HELD: return 1.5*(1.0-.7*smoothstep(0.0,3.0,age))
	return 0.0

func add_lights(light, view: Rect2) -> void:
	if pearl!=Vector2.INF and active():
		light.add_light(pearl,190.0+110.0*burn(),.5*burn(),Color(.86,.97,1.0))
	var at:=lamp()
	if view.grow(420.0).has_point(at):
		light.add_light(at,300.0,lamp_power(),Color(1.0,.80,.48))
		light.add_light(at+Vector2(-26,190),260.0,.42*lamp_power(),Color(1.0,.84,.62))

func draw_on(canvas: CanvasItem) -> void:
	if phase in [Phase.HUSH,Phase.PULL,Phase.HELD]: abyss.expedition.draw_texture_on(canvas,pearl)
	var base: Vector2=game.renderer.wreck_3d.on_screen(Vector3(446.5,-1006.0,-8.5))
	if not Rect2(game.camera_offset,Vector2(State.VIEW)).grow(560.0).has_point(base.lerp(lamp(),.5)): return
	_draw_arms(canvas,base,lamp())

## Coils about the tower: root side, where it starts, how many turns, how high
## it climbs, its thickness. The half behind the tower is not drawn.
const COILS := [[1.0,.10,.60,.36,1.0],[-1.0,.02,1.10,.58,.92],[1.0,.16,1.15,.80,.74],[-1.0,.34,1.10,1.00,.60],[1.0,.50,.62,1.10,.46]]

func _draw_arms(canvas: CanvasItem, foot: Vector2, top: Vector2) -> void:
	var clock: float=game.phase
	var grip:=smoothstep(.4,2.2,age) if phase==Phase.HELD else 0.0
	var axis:=top-foot
	var across:=axis.normalized().orthogonal()
	var ink:=Color(.62,.66,.78)
	for k in range(COILS.size()):
		var coil: Array=COILS[k]
		var points: Array[Vector2]=[]
		var depth:=PackedFloat32Array()
		var steps:=46
		for i in range(steps+1):
			var s:=float(i)/steps
			var at: Vector2
			var near:=.9
			if s<.34:
				# Out of the dark along the floor and up to the wall.
				var u:=s/.34
				var start:=foot+Vector2(-coil[0]*(300.0+45.0*k),90.0-14.0*k)
				var join: Vector2=foot+axis*coil[1]-across*coil[0]*-58.0
				at=start.bezier_interpolate(start+Vector2(coil[0]*120.0,-90.0-40.0*k),join+Vector2(-coil[0]*70.0,50.0),join,u)
				at+=Vector2(0,10.0*sin(clock*.8+u*5.0+k))*sin(u*PI)
			else:
				var u:=(s-.34)/.66
				var climb: float=coil[1]+(coil[3]-coil[1])*u
				var wide:=lerpf(50.0,31.0,clampf(climb,0.0,1.0))+8.0
				var turn: float=PI+u*coil[2]*TAU
				at=foot+axis*climb-across*coil[0]*cos(turn)*wide*(1.0-.07*grip)
				near=sin(turn)*-1.0
				at+=across*3.0*sin(clock*1.1+u*9.0+k)*(1.0-grip)
				if u>.86:
					# The tip feels the air of the lamp room.
					var free:=(u-.86)/.14
					at+=Vector2(coil[0]*26.0*free*free,-18.0*free*sin(clock*1.3+k))
					near=maxf(near,free*2.0-.6)
			points.append(at)
			depth.append(near)
		_strip(canvas,points,depth,float(coil[4]),-coil[0],ink)

func _strip(canvas: CanvasItem, points: Array[Vector2], depth: PackedFloat32Array, thick: float, side: float, ink: Color) -> void:
	var size:=Vector2(abyss.ARM.get_size())
	var spots:=PackedVector2Array()
	var inks:=PackedColorArray()
	var uvs:=PackedVector2Array()
	var order:=PackedInt32Array()
	var last:=points.size()-1
	for i in range(last+1):
		var along:=(points[mini(i+1,last)]-points[maxi(i-1,0)]).normalized()
		var out:=along.orthogonal()*side*size.y*.5*thick
		spots.append(points[i]+out)
		spots.append(points[i]-out)
		var u:=float(i)/last
		uvs.append(Vector2(u,0))
		uvs.append(Vector2(u,1))
		var front:=smoothstep(-.10,.30,depth[i])
		var shade:=ink*(.45+.55*clampf(depth[i],0.0,1.0))
		shade.a=front*smoothstep(0.0,.12,u)
		inks.append(shade)
		inks.append(shade)
		if i>0 and (front>0.0 or depth[i-1]>-.10): order.append_array(PackedInt32Array([i*2-2,i*2,i*2+1,i*2-2,i*2+1,i*2-1]))
	if not order.is_empty(): RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),order,spots,inks,uvs,PackedInt32Array(),PackedFloat32Array(),abyss.ARM.get_rid())

func draw_shine(canvas: CanvasItem) -> void:
	var at:=lamp()
	if Rect2(game.camera_offset,Vector2(State.VIEW)).grow(200.0).has_point(at):
		var power:=lamp_power()
		abyss.expedition._draw_glow(canvas,at,58.0+60.0*power,Color(1.0,.78,.42,minf(.8,.34*power)))
		abyss.expedition._draw_glow(canvas,at,20.0+10.0*power,Color(1.0,.95,.80,minf(1.0,.7*power)))
	if pearl==Vector2.INF or not active(): return
	var beat:=1.0+.1*sin(age*9.0)
	abyss.expedition._draw_glow(canvas,pearl,(38.0+56.0*burn())*beat,Color(.72,.93,1.0,minf(.6,.24*burn())))
	abyss.expedition._draw_glow(canvas,pearl,(13.0+8.0*burn())*beat,Color(.95,1.0,1.0,minf(.7,.36*burn())))
