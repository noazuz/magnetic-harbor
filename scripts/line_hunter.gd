extends RefCounted
## One predator body: motion state plus a flexible spine. The head leads, every
## following joint inherits its yaw and pitch late, so turns and lunges flow
## down to the tail. Texture coordinates match tools/predator_fish_art.py.
## After Ironjaw come the hunters of the open sea (tools/open_sea_fish.mjs).
enum Kind {PIKE, SNAPPER, ANGLER, IRONJAW, BARRACUDA, SWORDFISH, TIGER_SHARK, HAMMERHEAD, VIPERFISH, CHAINED}
enum {PATROL, STALK, WINDUP, LUNGE, HOLD, RECOVER, RETREAT, STUNNED}
const CELL := Vector2(96,48)
const ATLAS_SIZE := Vector2(288,144)
const SPINE_Y := 24.0
const JOINTS := 14
const VIEW_YAW := .24
## Roles: the long pike saws through the line, the yellow snapper grabs it and
## drags the magnet to the bottom, the violet angler bites like a pike but faster.
## "haul" is that downward speed, "grit" how hard the jaws are to shake off.
## "light": 1 comes to the lantern, -1 flees from it. "lure": its own lamp.
const ROVER_SHEET := Vector2(288,240)
const SPECIES := [
	{"nose":88.0,"mid":50.0,"tail":2.0,"hinge":Vector2(71,26),"mouth":Vector2(85,25),"eye":Vector2(70,22),"pec":Vector2(48,25),"gape":.42,"radius":13.0,"girth":9.0,
		"cruise":34.0,"chase":118.0,"lunge":345.0,"sight":215.0,"standoff":92.0,"stalk":1.5,"hold":2.4,"tug":175.0,"haul":0.0,"grit":1.0,"bite":.15,"gnaw":.10,"beat":7.5,
		"range":255.0,"windup":.80,"tries":2,"feint":.12},
	{"nose":75.0,"mid":48.0,"tail":12.0,"hinge":Vector2(63,28),"mouth":Vector2(73,25),"eye":Vector2(63,21),"pec":Vector2(52,27),"gape":.55,"radius":15.0,"girth":12.0,
		"cruise":27.0,"chase":98.0,"lunge":265.0,"sight":180.0,"standoff":72.0,"stalk":1.9,"hold":3.6,"tug":70.0,"haul":130.0,"grit":1.3,"bite":.05,"gnaw":.025,"beat":8.5,
		"range":185.0,"windup":.75,"tries":2,"feint":.38,"light":-1},
	{"nose":77.0,"mid":47.0,"tail":8.0,"hinge":Vector2(56,32),"mouth":Vector2(74,24),"eye":Vector2(62,18),"pec":Vector2(47,29),"gape":.62,"radius":17.0,"girth":14.0,
		"cruise":36.0,"chase":165.0,"lunge":430.0,"sight":165.0,"standoff":66.0,"stalk":1.2,"hold":2.4,"tug":190.0,"haul":0.0,"grit":1.15,"bite":.15,"gnaw":.10,"beat":5.0,
		"range":255.0,"windup":.75,"tries":2,"feint":0.0,"light":1,"lure":Vector2(72,9)},
	# The boss has its own single-row atlas and is driven by scripts/ironjaw.gd.
	# "lip" and "gum" are its edges of the mouth; the flesh is stretched between.
	{"nose":88.0,"mid":52.0,"tail":2.0,"hinge":Vector2(55,33),"mouth":Vector2(80,29),"eye":Vector2(70,17.6),"pec":Vector2(50,31),"gape":.72,"chase":190.0,"beat":3.2,"row":0,"sheet":Vector2(384,48),
		"jaw_box":Rect2(46,7,50,41),"fin_box":Rect2(26,19,28,24),
		"lip":[Vector2(51,31),Vector2(57,31),Vector2(63,30.5),Vector2(69,28),Vector2(76,26),Vector2(83,25),Vector2(87,23)],
		"gum":[Vector2(51,35),Vector2(57,34.5),Vector2(64,34.5),Vector2(71,33),Vector2(78,31.5),Vector2(85,30),Vector2(90,27)]},
	# Barracuda: a quick thin blade, three strikes in a row, weak jaws.
	{"row":0,"sheet":ROVER_SHEET,"size":1.12,"nose":90.0,"mid":50.0,"tail":2.0,"hinge":Vector2(68,26.4),"mouth":Vector2(86,25),"eye":Vector2(71.5,22.2),"pec":Vector2(48,25),"gape":.40,"radius":14.0,"girth":9.0,
		"cruise":46.0,"chase":165.0,"lunge":470.0,"sight":250.0,"standoff":96.0,"stalk":1.0,"hold":1.5,"tug":190.0,"haul":0.0,"grit":.75,"bite":.10,"gnaw":.08,"beat":9.0,
		"range":285.0,"windup":.55,"tries":3,"feint":.25,"light":1},
	# Swordfish: one long charge that nearly cuts the line, then it is gone.
	{"row":1,"sheet":ROVER_SHEET,"size":1.55,"nose":95.0,"mid":50.0,"tail":1.5,"hinge":Vector2(63,28),"mouth":Vector2(84,24),"eye":Vector2(61.5,22.2),"pec":Vector2(48,28),"gape":.30,"radius":19.0,"girth":14.0,
		"jaw_box":Rect2(56,16,20,20),"fin_box":Rect2(26,26,25,16),
		"cruise":54.0,"chase":190.0,"lunge":640.0,"sight":300.0,"standoff":150.0,"stalk":1.6,"hold":.75,"tug":230.0,"haul":0.0,"grit":.6,"bite":.24,"gnaw":.02,"beat":7.0,
		"range":360.0,"windup":1.05,"tries":1,"feint":0.0},
	# Tiger shark: slow to start, then it hangs on and drags the magnet down.
	{"row":2,"sheet":ROVER_SHEET,"size":1.85,"nose":88.0,"mid":48.0,"tail":1.5,"hinge":Vector2(66,28.6),"mouth":Vector2(83,26.5),"eye":Vector2(75.5,21.4),"pec":Vector2(48,29),"gape":.46,"radius":27.0,"girth":21.0,
		"jaw_box":Rect2(60,18,33,24),"fin_box":Rect2(27,26,26,20),
		"cruise":30.0,"chase":120.0,"lunge":350.0,"sight":240.0,"standoff":120.0,"stalk":2.2,"hold":4.2,"tug":120.0,"haul":150.0,"grit":1.7,"bite":.10,"gnaw":.055,"beat":4.4,
		"range":250.0,"windup":.95,"tries":2,"feint":.20},
	# Hammerhead: hunts in pairs and swings the line from side to side.
	{"row":3,"sheet":ROVER_SHEET,"size":1.6,"nose":89.0,"mid":48.0,"tail":1.5,"hinge":Vector2(66,28.2),"mouth":Vector2(80,27),"eye":Vector2(86.6,29.6),"pec":Vector2(49,28),"gape":.40,"radius":23.0,"girth":17.0,
		"jaw_box":Rect2(60,18,26,20),"fin_box":Rect2(30,25,24,19),
		"cruise":38.0,"chase":140.0,"lunge":400.0,"sight":260.0,"standoff":105.0,"stalk":1.8,"hold":2.8,"tug":265.0,"haul":0.0,"grit":1.25,"bite":.09,"gnaw":.06,"beat":5.4,
		"range":260.0,"windup":.80,"tries":2,"feint":.35,"light":-1},
	# Viperfish: waits in the dark below, drawn to any light.
	{"row":4,"sheet":ROVER_SHEET,"size":1.2,"nose":84.0,"mid":47.0,"tail":2.0,"hinge":Vector2(60,28.6),"mouth":Vector2(80,25.5),"eye":Vector2(70.4,20.6),"pec":Vector2(47,27),"gape":.72,"radius":17.0,"girth":14.0,
		"jaw_box":Rect2(54,12,34,28),"fin_box":Rect2(28,23,21,14),
		"cruise":28.0,"chase":175.0,"lunge":455.0,"sight":175.0,"standoff":64.0,"stalk":1.0,"hold":3.0,"tug":175.0,"haul":45.0,"grit":1.35,"bite":.16,"gnaw":.09,"beat":5.6,
		"range":265.0,"windup":.65,"tries":2,"feint":0.0,"light":1,"lure":Vector2(77,8.4)},
	# The chained guard of the last sea: scripts/abyss_shark.gd, seven pixels a texel.
	{"row":0,"sheet":Vector2(384,96),"nose":83.0,"mid":47.0,"tail":1.5,"hinge":Vector2(48.4,29.6),"mouth":Vector2(74,29),"eye":Vector2(65,18.5),"pec":Vector2(43.3,29.6),"gape":.40,"chase":210.0,"beat":2.5,
		"jaw_box":Rect2(43,22,35,18),"fin_box":Rect2(25,28,22,20),
		"lip":[Vector2(48,27.9),Vector2(54.9,26.4),Vector2(59.6,25.5),Vector2(64.3,24.4),Vector2(70.3,23.9),Vector2(76.3,23.6),Vector2(81.4,22.7)],
		"gum":[Vector2(48,29.6),Vector2(54,29.8),Vector2(59,30.3),Vector2(64,30.6),Vector2(69,30.2),Vector2(73,28.6),Vector2(76,27.2)]},
]
var kind: int = Kind.PIKE
## Drawn scale of the authored texels.
var size := 1.0
var data: Dictionary
var pack := -1
var seed_phase := 0.0
var home := Vector2.ZERO
var waypoint := Vector2.ZERO
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var state: int = PATROL
var clock := 0.0
var age := 0.0
var cooldown := 0.0
var interest := 0.0
## Each failed attack teaches caution: longer stalking from a wider circle.
var wariness := 0.0
var side := 1.0
var aim := Vector2.ZERO
var look := Vector2.RIGHT
var hold_left := 0.0
var shake := 0.0
var last_axis := 0.0
var last_whip := 0.0
var grip: Dictionary = {}
## The place in the water where this fish means to cut the line. The line runs
## through it even while the magnet races on below.
var anchor := Vector2.ZERO
## Seconds of circling before the strike, strikes left in this hunt.
var wait := 0.0
var tries := 0
var feint := false
## How long the fish has been out of the player's sight during a hunt.
var unseen := 0.0
## Cached perception; rock and line queries are refreshed a few times a second.
var spot := -1.0
var sees := false
var sense_left := 0.0
var lean := Vector2.ZERO
var lean_left := 0.0
## A circle of proven open water: no rock query is needed inside it.
var room_at := Vector2.ZERO
var room := 0.0
var room_retry := 0.0
## One solid knock per pass of the magnet, never one per frame.
var knock_left := 0.0
## Travelling unseen inside a shoal (scripts/expedition.gd).
var hidden := false
## Raised in the caves: never waits long, never rests long.
var wild := false
# Shock injury is local to this predator, never part of the player's line damage.
var vitality := 1.0
var shock_flash := 0.0
var stun_duration := 1.05
var jaw := 0.0
var jaw_goal := 0.0
var glint := 0.0
## Glow of the throat, 0..1; only the boss burns.
var heat := 0.0
var yaw := 0.0
var yaw_rate := 0.0
var pitch := 0.0
var spin := 0.0
var swim := 0.0
var effort := .4
var joint_yaw := PackedFloat32Array()
var joint_pitch := PackedFloat32Array()
var spine := PackedVector2Array()
var normals := PackedVector2Array()
var shades := PackedFloat32Array()

func setup(which:int,at:Vector2,facing:float,phase:float) -> void:
	kind=which
	data=SPECIES[which]
	size=float(data.get("size",1.0))
	home=at
	waypoint=at
	pos=at
	seed_phase=phase
	swim=phase
	yaw=0.0 if facing>0.0 else PI
	look=Vector2(facing,0)
	joint_yaw.resize(JOINTS)
	joint_pitch.resize(JOINTS)
	spine.resize(JOINTS+1)
	normals.resize(JOINTS+1)
	shades.resize(JOINTS+1)
	joint_yaw.fill(yaw)
	joint_pitch.fill(0.0)
	rebuild()

func enter(next:int) -> void:
	state=next
	clock=0.0

func forward() -> Vector2:
	return Vector2(cos(yaw)*cos(pitch),sin(pitch))

## Smooth turn, posture, tail beat and jaw. Frame-rate independent.
func animate(dt:float) -> void:
	if state!=STUNNED:
		if look.x>3.0: spin=0.0
		elif look.x<-3.0: spin=PI
	var agility:=19.0 if state in [WINDUP,LUNGE,RETREAT] else 11.0
	yaw_rate+=((spin-yaw)*agility*agility-yaw_rate*agility*2.0)*dt
	yaw+=yaw_rate*dt
	var steep:=1.15 if state in [WINDUP,LUNGE,HOLD] else .62
	var wanted:=clampf(atan2(look.y,maxf(absf(look.x),12.0)),-steep,steep)
	if state==STUNNED:
		wanted=sin(clock*(22.0 if shock_flash>0.0 else 9.0))*.55*exp(-clock*1.4)
	pitch=lerpf(pitch,wanted,1.0-exp(-dt*(13.0 if state in [WINDUP,LUNGE] else 6.0)))
	var speed:=vel.length()
	var drive:=clampf(speed/float(data.chase),.16,1.35)
	if state==HOLD: drive=1.45
	elif state==WINDUP: drive=.28
	elif state==STUNNED: drive=.08
	effort=lerpf(effort,drive,1.0-exp(-dt*7.0))
	swim+=dt*float(data.beat)*(.45+effort*1.55)
	jaw=lerpf(jaw,jaw_goal,1.0-exp(-dt*(30.0 if jaw_goal<jaw else 13.0)))
	glint=maxf(0.0,glint-dt*2.2)
	shock_flash=maxf(0.0,shock_flash-dt)
	var follow:=1.0-exp(-dt*(46.0+speed*.32))
	joint_yaw[0]=yaw
	joint_pitch[0]=pitch
	for i in range(1,JOINTS):
		joint_yaw[i]=lerpf(joint_yaw[i],joint_yaw[i-1],follow)
		joint_pitch[i]=lerpf(joint_pitch[i],joint_pitch[i-1],follow)
	rebuild()

func rebuild() -> void:
	var nose:float=data.nose
	var step:=(nose-float(data.tail))/JOINTS
	var head:float=(nose-data.hinge.x)/step
	var point:=Vector2.ZERO
	var middle:=Vector2.ZERO
	var mid_joint:=(nose-float(data.mid))/step
	for i in range(JOINTS+1):
		var j:=mini(i,JOINTS-1)
		# The skull stays rigid; the wave grows quadratically toward the tail.
		var limber:=clampf((float(i)-head)/(float(JOINTS)-head),0.0,1.0)
		var wave:=sin(swim-limber*3.5)
		var sway:=wave*limber*(.35+limber*.65)*(.34+effort*.52)
		var facing:float=joint_yaw[j]+VIEW_YAW*cos(joint_yaw[j])+sway-sin(swim)*.07*effort
		var rise:float=joint_pitch[j]+cos(swim-limber*3.5)*limber*.13*effort
		var along:=Vector2(cos(facing)*cos(rise),sin(rise))
		var up:=Vector2(sin(rise)*cos(facing),-cos(rise)).normalized()
		normals[i]=up
		shades[i]=1.0-.20*absf(sin(facing))+.13*sin(facing-VIEW_YAW)*limber
		spine[i]=point
		if float(i)<=mid_joint: middle=point-along*step*size*minf(1.0,mid_joint-float(i))
		point-=along*step*size
	for i in range(JOINTS+1): spine[i]+=pos-middle

## Any texel of the straight authored fish, on the current bent body.
func map(texel:Vector2) -> Vector2:
	var step:=(float(data.nose)-float(data.tail))/JOINTS
	var at:=(float(data.nose)-texel.x)/step
	var i:=clampi(floori(at),0,JOINTS-1)
	var f:=at-float(i)
	return spine[i].lerp(spine[i+1],f)+normals[i].lerp(normals[i+1],clampf(f,0.0,1.0))*(SPINE_Y-texel.y)*size

func mouth() -> Vector2:
	return map(data.mouth)

func place_mouth(at:Vector2) -> void:
	var shift:=at-mouth()
	pos+=shift
	for i in range(spine.size()): spine[i]+=shift

## Fixed topology per species: body strip (tail first), throat, jaw, fin.
static var _meshes: Dictionary = {}
var points := PackedVector2Array()
var colors := PackedColorArray()

func mesh() -> Dictionary:
	if _meshes.has(kind): return _meshes[kind]
	var step:=(float(data.nose)-float(data.tail))/JOINTS
	var row:=float(data.get("row",kind))*CELL.y
	var sheet:Vector2=data.get("sheet",ATLAS_SIZE)
	var uvs:=PackedVector2Array()
	var order:=PackedInt32Array()
	for i in range(JOINTS+2):
		var x:=float(data.nose)-step*float(i-1)
		uvs.append(Vector2(x,row)/sheet)
		uvs.append(Vector2(x,row+CELL.y)/sheet)
	for i in range(JOINTS,-1,-1):
		var k:=i*2
		order.append_array(PackedInt32Array([k,k+2,k+3,k,k+3,k+1]))
	var base:=uvs.size()
	for i in range(3): uvs.append(Vector2(sheet.x-2.0,2)/sheet)
	order.append_array(PackedInt32Array([base,base+1,base+2]))
	var hinge:Vector2=data.hinge
	var root:Vector2=data.pec
	var parts:=[data.get("jaw_box",Rect2(hinge.x-3.0,hinge.y-14.0,float(data.nose)-hinge.x+8.0,CELL.y-hinge.y+14.0)),data.get("fin_box",Rect2(root.x-20.0,root.y-9.0,22.0,20.0))]
	for n in range(2):
		var box:Rect2=parts[n]
		var origin:=Vector2(CELL.x*float(n+1),row)
		base=uvs.size()
		for corner:Vector2 in [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]: uvs.append((corner+origin)/sheet)
		order.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))
	if data.has("lip"):
		# The inside of the mouth: three rows from palate to tongue, drawn first
		# so the head, both rows of fangs and the jaw always lie in front of it.
		base=uvs.size()
		var columns:int=data.lip.size()
		var maw:=PackedInt32Array()
		for level in range(3):
			for i in range(columns): uvs.append((Vector2(CELL.x*3.0,row)+Vector2(.5+float(i)/(columns-1)*(CELL.x-1.0),.5+level*.5*(CELL.y-1.0)))/sheet)
		for level in range(2):
			for i in range(columns-1):
				var k:=base+level*columns+i
				maw.append_array(PackedInt32Array([k,k+1,k+columns+1,k,k+columns+1,k+columns]))
		order=maw+order
	_meshes[kind]={"uvs":uvs,"order":order,"jaw":parts[0],"fin":parts[1]}
	return _meshes[kind]

## Current vertices and lighting. Buffers are reused between frames.
func pose(tint:Color) -> void:
	var shape:=mesh()
	if points.size()!=shape.uvs.size():
		points.resize(shape.uvs.size())
		colors.resize(shape.uvs.size())
	for i in range(JOINTS+2):
		var j:=maxi(i-1,0)
		var at:=spine[j] if i>0 else spine[0]*2.0-spine[1]
		var reach:=normals[j]*SPINE_Y*size
		points[i*2]=at+reach
		points[i*2+1]=at-reach
		var light:=shades[j]
		var ink:=Color(tint.r*light,tint.g*light,tint.b*light,tint.a)
		colors[i*2]=ink
		colors[i*2+1]=ink
	var base:=(JOINTS+2)*2
	var angle:float=jaw*float(data.gape)
	var hinge:Vector2=data.hinge
	# Dark throat between the lips; collapses when the mouth is closed.
	var lip:Vector2=data.mouth-Vector2(4,0)
	points[base]=map(hinge+Vector2(-1,-1))
	points[base+1]=map(lip)
	points[base+2]=map(hinge+(lip-hinge).rotated(angle)) if jaw>.04 and not data.has("lip") else points[base+1]
	var dark:=Color(.34*tint.r,.10*tint.g,.13*tint.b,tint.a)
	for k in range(3): colors[base+k]=dark
	_part(base+3,shape.jaw,hinge,angle,1.0,colors[0])
	var flap:=sin(swim*.62+seed_phase)*(.20+.22*effort)-.12
	if state in [LUNGE,RECOVER]: flap=.05
	elif state==WINDUP: flap=.62
	_part(base+7,shape.fin,data.pec,-flap,.80+.20*cos(swim*.62+seed_phase),tint)
	if data.has("lip"): _maw(base+11,hinge,angle,colors[0])

## Flesh between the lips at any opening angle: there is never a gap.
func _maw(at:int,hinge:Vector2,angle:float,ink:Color) -> void:
	var columns:int=data.lip.size()
	for i in range(columns):
		var far:=float(i)/(columns-1)
		var upper:Vector2=data.lip[i]
		var lower:Vector2=hinge+(data.gum[i]-hinge).rotated(angle)
		# The open front curves back toward the throat instead of a flat wall.
		var middle:=upper.lerp(lower,.5).lerp(hinge,.30*far*far*jaw)
		points[at+i]=map(upper)
		points[at+columns+i]=map(middle)
		points[at+columns*2+i]=map(lower)
		var burn:=heat*(1.0-far*.6)
		var glow:=Color(ink.r*(1.0+burn*2.6),ink.g*(1.0+burn*1.5),ink.b*(1.0+burn*.5),ink.a)
		for level in range(3): colors[at+columns*level+i]=glow

func _part(at:int,box:Rect2,pivot:Vector2,angle:float,squash:float,ink:Color) -> void:
	var low:=box.position-pivot
	var high:=box.end-pivot
	var turn:=Transform2D(angle,Vector2(1,squash),0.0,pivot)
	points[at]=map(turn*low)
	points[at+1]=map(turn*Vector2(high.x,low.y))
	points[at+2]=map(turn*high)
	points[at+3]=map(turn*Vector2(low.x,high.y))
	for k in range(4): colors[at+k]=ink
