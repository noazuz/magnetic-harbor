extends RefCounted
## Everything that moves in the 3D bay, as real models: the sixteen ordinary
## finds, the chest, fish, gulls, crabs and clouds. Each model is one mesh with
## vertex colours, so it costs a single draw call. COLOR.a stores the shine.
## Finds fit a sphere with a radius of about one unit (ten pixels).
const Shapes = preload("res://scripts/find_models.gd")
const Catalog = preload("res://scripts/salvage_catalog.gd")

const RUST := Color("9a6242")
const IRON := Color("6d7577")
const STEEL := Color("a9b5b3")
const BRASS := Color("c79a50")
const LEATHER := Color("7d573c")
const TEAL := Color("5e8c89")

## Collects primitives into one mesh.
class Builder:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	## `ink` is a Color, or a Callable that colours a point of the finished model.
	func add(mesh: Mesh, ink: Variant, shine: float=.2, at: Vector3=Vector3.ZERO, turn: Vector3=Vector3.ZERO, stretch: Vector3=Vector3.ONE) -> void:
		var basis:=Basis.from_euler(turn)*Basis.from_scale(stretch)
		var bend:=basis.inverse().transposed()
		var data:=mesh.surface_get_arrays(0)
		var first:=points.size()
		var from: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
		var facing: PackedVector3Array=data[Mesh.ARRAY_NORMAL]
		for i in range(from.size()):
			var point:=basis*from[i]+at
			var tint: Color=ink if ink is Color else ink.call(point)
			tint.a=shine
			points.append(point)
			normals.append((bend*facing[i]).normalized())
			colors.append(tint)
		var order=data[Mesh.ARRAY_INDEX]
		if order==null or order.is_empty():
			for i in range(from.size()): indices.append(first+i)
		else:
			for index in order: indices.append(first+index)

	func finish() -> ArrayMesh:
		var data:=[]
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=points
		data[Mesh.ARRAY_NORMAL]=normals
		data[Mesh.ARRAY_COLOR]=colors
		data[Mesh.ARRAY_INDEX]=indices
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		return mesh

static func _pipe(points: Array, radius: float, sides: int=8) -> ArrayMesh:
	var widths: Array=[]
	for i in range(points.size()): widths.append(radius)
	return Shapes._tube(points,widths,sides)

## An arc in the plane z = 0, from one angle to the other.
static func _arc(center: Vector3, radius: Vector2, from: float, to: float, steps: int=10) -> Array:
	var row: Array=[]
	for i in range(steps+1):
		var a:=lerpf(from,to,float(i)/steps)
		row.append(center+Vector3(cos(a)*radius.x,sin(a)*radius.y,0))
	return row

# --- Ordinary finds ---------------------------------------------------------
static func find(kind: int) -> ArrayMesh:
	var b:=Builder.new()
	match Catalog.IDS[kind]:
		"rusty_nails": _nails(b)
		"torn_boot": _boot(b)
		"crushed_can": _can(b)
		"bent_fork": _fork(b)
		"tangled_wire": _wire(b)
		"bottle_shard": _shard(b)
		"rusty_kettle": _kettle(b)
		"cast_iron_pan": _pan(b)
		"metal_lunch_box": _lunch_box(b)
		"ceramic_jug_basket": _jug(b)
		"rusty_padlock": _padlock(b)
		"steel_mug": _mug(b)
		"manual_typewriter": _typewriter(b)
		"steel_pocket_watch": _watch(b)
		"cast_iron_iron": _iron(b)
		_: _tin(b)
	return b.finish()

## How a find lies on the sea bed: upright things stand, flat ones lie down.
static func rest_pose(kind: int) -> Basis:
	match Catalog.IDS[kind]:
		"bent_fork","cast_iron_pan": return Basis.from_euler(Vector3(.12,.5,.10))
		"rusty_nails","bottle_shard": return Basis.from_euler(Vector3(-.9,.4,.35))
		"tangled_wire": return Basis.from_euler(Vector3(.25,.3,0))
		"crushed_can","steel_mug": return Basis.from_euler(Vector3(.2,.5,1.25))
		"steel_pocket_watch","rusty_padlock": return Basis.from_euler(Vector3(-.75,.35,.2))
	return Basis.from_euler(Vector3(.05,.45,.06))

static func _nails(b: Builder) -> void:
	for nail in [[Vector3(0,0,.12),.55,1.0],[Vector3(.05,0,-.12),-.75,1.05],[Vector3(-.12,-.12,0),1.65,.85]]:
		var turn:=Vector3(.12,0,nail[1])
		var up:=Basis.from_euler(turn)*Vector3.UP
		var length: float=nail[2]
		b.add(Shapes._drum(.125,.09,length*1.5),RUST,.35,nail[0],turn)
		b.add(Shapes._drum(.27,.25,.12),RUST.lightened(.16),.4,nail[0]+up*length*.78,turn)
		b.add(Shapes._drum(.09,.0,.34),RUST.darkened(.15),.35,nail[0]-up*length*.92,turn)

static func _boot(b: Builder) -> void:
	var hide:=func(p: Vector3) -> Color: return LEATHER.lerp(Color("4c3a30"),smoothstep(.1,-.6,p.y)*.6+.18*sin(p.x*7.0+p.y*5.0))
	b.add(Shapes._tube([Vector3(-.36,-.42,0),Vector3(-.38,.0,0),Vector3(-.40,.42,0),Vector3(-.48,.86,0)],[.36,.33,.36,.40],14),hide,.12,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.88))
	b.add(Shapes._tube([Vector3(-.60,-.38,0),Vector3(-.15,-.34,0),Vector3(.30,-.42,0),Vector3(.66,-.48,0),Vector3(.86,-.50,0)],[.33,.36,.31,.29,.17],14),hide,.12)
	# The torn top is dark inside; the toe has come away from the sole.
	b.add(Shapes._drum(.33,.30,.05),Color("2b221f"),.0,Vector3(-.48,.86,0),Vector3(0,0,.12))
	b.add(Shapes._box(.98,.12,.62),Color("41342c"),.1,Vector3(.36,-.80,0),Vector3(0,0,-.07))
	b.add(Shapes._box(.48,.25,.60),Color("362c27"),.1,Vector3(-.46,-.76,0))
	for i in range(4):
		var y:=.56-.24*i
		b.add(_pipe([Vector3(-.10+.05*i,y,-.20),Vector3(-.02+.05*i,y-.05,0),Vector3(-.10+.05*i,y,.20)],.035,6),Color("c2ab84"),.0)
	b.add(_pipe([Vector3(-.02,.52,.12),Vector3(.24,.60,.26),Vector3(.34,.36,.34)],.03,6),Color("c2ab84"),.0)

static func _can(b: Builder) -> void:
	var rows: Array=[]
	for level in [[-.82,.56],[-.76,.60],[-.45,.57],[-.12,.44],[.10,.50],[.45,.57],[.76,.60],[.82,.56]]:
		var row: Array=[]
		for s in range(22):
			var a:=TAU*s/22.0
			var dent:=1.0-.22*exp(-pow((level[0]+.05)/.32,2.0))*maxf(0.0,sin(a*2.0+.6))
			row.append(Vector3(cos(a)*level[1]*dent+.12*level[0],level[0]+.10*cos(a)*signf(level[0]),sin(a)*level[1]*dent))
		rows.append(row)
	var label:=func(p: Vector3) -> Color:
		var tin:=Color("a5a89e").lerp(RUST,clampf(.35+.5*sin(p.x*5.0+p.y*3.0),0.0,.7))
		return tin.lerp(Color("b7472f"),.72 if absf(p.y)<.50 else 0.0)
	b.add(Shapes._skin(rows,22),label,.65)
	b.add(Shapes._drum(.54,.54,.03),Color("30312f"),.1,Vector3(.10,.70,0),Vector3(0,0,.17))
	b.add(Shapes._drum(.54,.54,.03),IRON,.6,Vector3(-.10,-.80,0),Vector3(0,0,-.17))
	b.add(Shapes._ring(.57,.045),STEEL,.7,Vector3(.10,.80,0),Vector3(0,0,.17))
	b.add(Shapes._drum(.50,.50,.04),STEEL,.7,Vector3(-.40,1.10,0),Vector3(0,0,1.15))

static func _fork(b: Builder) -> void:
	var metal:=STEEL.lightened(.12)
	b.add(Shapes._tube([Vector3(-.92,-.66,0),Vector3(-.55,-.44,.05),Vector3(-.18,-.02,.10),Vector3(.14,.22,.02)],[.15,.12,.075,.09],10),metal,.9,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.7))
	b.add(Shapes._ball(.23),metal,.9,Vector3(.28,.34,0),Vector3(0,0,.72),Vector3(1.0,1.05,.4))
	for i in range(4):
		var side:=(i-1.5)*.125
		var across:=Vector3(-.66,.75,0)*side
		var bend:=.16*(i-1.5) if i!=3 else .34
		b.add(Shapes._tube([Vector3(.34,.40,0)+across,Vector3(.62,.62,.08)+across,Vector3(.92,.84,.05+bend*.3)+across*(1.0+absf(bend))],[.055,.05,.02],7),metal,.9)

static func _wire(b: Builder) -> void:
	var colors:=[Color("7a6d5b"),Color("5b6362"),Color("94664a")]
	for i in range(7):
		b.add(Shapes._ring(.50+.05*(i%4),.055),colors[i%3],.45,Vector3(.05*sin(i*2.1),.05*cos(i*3.3),(i-3)*.06),Vector3(PI*.5+.30*sin(i*1.7),.32*cos(i*2.3),0),Vector3(1.0,1.0,.80+.05*(i%3)))
	b.add(_pipe([Vector3(.42,-.22,.1),Vector3(.80,-.36,.2),Vector3(.96,-.10,.05),Vector3(.86,.18,-.1)],.045,6),RUST,.4)
	b.add(_pipe([Vector3(-.40,.32,0),Vector3(-.66,.70,.12),Vector3(-.40,.92,.18),Vector3(-.18,.74,.1)],.045,6),colors[1],.4)

static func _shard(b: Builder) -> void:
	var rows: Array=[]
	for level in [[.94,.19],[.88,.24],[.80,.24],[.76,.18],[.42,.20],[.18,.38],[-.05,.50]]:
		var row: Array=[]
		for s in range(20):
			var a:=TAU*s/20.0
			row.append(Vector3(cos(a)*level[1],level[0],sin(a)*level[1]))
		rows.append(row)
	var edge: Array=[]
	for s in range(20):
		var a:=TAU*s/20.0
		edge.append(Vector3(cos(a)*.52,-.30-.36*absf(sin(a*1.5+.4))-(.17 if s%3==0 else 0.0),sin(a)*.52))
	rows.append(edge)
	var glass:=func(p: Vector3) -> Color: return Color("2f9070").lerp(Color("8fe0b0"),smoothstep(-.2,-.85,p.y)*.8+smoothstep(.7,.95,p.y)*.35)
	b.add(Shapes._skin(rows,20),glass,1.0)

static func _kettle(b: Builder) -> void:
	var skin:=func(p: Vector3) -> Color: return Color("8f8272").lerp(RUST,clampf(.32+.42*sin(p.x*4.0+p.y*6.0+p.z*3.0),0.0,.8))
	b.add(Shapes._lathe([Vector2(0,-.62),Vector2(.52,-.62),Vector2(.66,-.50),Vector2(.68,-.24),Vector2(.56,.08),Vector2(.36,.26),Vector2(.32,.30),Vector2(0,.36)],22),skin,.5)
	b.add(Shapes._tube([Vector3(-.48,-.34,0),Vector3(-.80,-.14,0),Vector3(-.92,.16,0),Vector3(-1.06,.24,0)],[.19,.14,.10,.09],10),skin,.5)
	b.add(_pipe(_arc(Vector3(0,.20,0),Vector2(.52,.66),.12,PI-.12,12),.07),RUST.darkened(.2),.4)
	b.add(Shapes._drum(.05,.14,.10),IRON,.5,Vector3(0,.39,0))
	b.add(Shapes._ball(.09),Color("4a3a30"),.3,Vector3(0,.48,0))
	b.add(Shapes._ring(.35,.035),STEEL.darkened(.2),.6,Vector3(0,.28,0))

static func _pan(b: Builder) -> void:
	var black:=func(p: Vector3) -> Color: return Color("545f63").lerp(RUST,clampf(sin(p.x*6.0+p.z*4.0)*.45,0.0,.5))
	b.add(Shapes._lathe([Vector2(0,-.16),Vector2(.52,-.16),Vector2(.68,.12),Vector2(.73,.14),Vector2(.70,.17),Vector2(.62,.10),Vector2(.48,-.08),Vector2(0,-.08)],26),black,.55,Vector3(-.26,0,0))
	b.add(Shapes._tube([Vector3(.38,.06,0),Vector3(.72,.12,0),Vector3(1.06,.14,0)],[.10,.085,.11],8),black,.5,Vector3.ZERO,Vector3.ZERO,Vector3(1,.7,1.25))
	b.add(Shapes._ring(.10,.04),IRON,.6,Vector3(1.16,.10,0))

static func _lunch_box(b: Builder) -> void:
	var paint:=func(p: Vector3) -> Color: return TEAL.lerp(RUST,clampf(sin(p.x*5.0+p.y*7.0+p.z*2.0)*.7-.25,0.0,.6))
	b.add(Shapes._box(1.55,.72,.78),paint,.4,Vector3(0,-.26,0))
	b.add(Shapes._drum(.39,.39,1.55),paint,.4,Vector3(0,.10,0),Vector3(0,0,PI*.5),Vector3(.95,1,1))
	for x in [-.77,.77]: b.add(Shapes._ring(.36,.035),IRON,.6,Vector3(x,.10,0),Vector3(0,0,PI*.5))
	b.add(Shapes._box(1.60,.06,.83),TEAL.darkened(.35),.4,Vector3(0,.09,0))
	b.add(_pipe(_arc(Vector3(0,.44,0),Vector2(.32,.30),0,PI,8),.055),Color("7a5038"),.2)
	for x in [-.45,.45]: b.add(Shapes._box(.16,.26,.06),BRASS,.8,Vector3(x,.05,.42))
	for x in [-.70,.70]:
		for y in [-.55]: b.add(Shapes._box(.14,.14,.82),IRON,.5,Vector3(x,y,0))

static func _jug(b: Builder) -> void:
	b.add(Shapes._lathe([Vector2(0,-.5),Vector2(.50,-.40),Vector2(.60,.05),Vector2(.50,.34),Vector2(.24,.54),Vector2(.20,.72),Vector2(.27,.80),Vector2(.24,.84),Vector2(.15,.80),Vector2(.14,.6)],22),Color("ddd2b2"),.55)
	var straw:=func(p: Vector3) -> Color: return Color("a87c46").lerp(Color("6d4c2c"),.5+.5*sin(atan2(p.z,p.x)*13.0+floorf(p.y*9.0)*PI))
	b.add(Shapes._lathe([Vector2(0,-.80),Vector2(.48,-.80),Vector2(.60,-.55),Vector2(.67,-.20),Vector2(.65,.12),Vector2(.60,.12)],26),straw,.05)
	for i in range(5): b.add(Shapes._ring(.565+.095*sin(PI*(i+.6)/5.4),.05),Color("8a6236") if i%2 else Color("c09455"),.05,Vector3(0,-.70+.20*i,0))
	b.add(_pipe([Vector3(.20,.70,0),Vector3(.46,.72,0),Vector3(.56,.46,0),Vector3(.48,.24,0)],.055),Color("ddd2b2"),.5)

static func _padlock(b: Builder) -> void:
	var old:=func(p: Vector3) -> Color: return BRASS.lerp(RUST,clampf(.3+.6*sin(p.x*6.0+p.y*5.0),0.0,.75))
	b.add(Shapes._box(1.10,.92,.40),old,.65,Vector3(0,-.36,0))
	for x in [-.55,.55]: b.add(Shapes._drum(.20,.20,.92),old,.65,Vector3(x,-.36,0))
	b.add(_pipe([Vector3(-.38,.08,0)]+_arc(Vector3(0,.42,0),Vector2(.38,.42),PI,0,10)+[Vector3(.38,.08,0)],.105,10),STEEL,.8)
	b.add(Shapes._drum(.20,.20,.05),BRASS.lightened(.2),.8,Vector3(0,-.32,.22),Vector3(PI*.5,0,0))
	b.add(Shapes._drum(.075,.075,.06),Color("201d1b"),.0,Vector3(0,-.28,.235),Vector3(PI*.5,0,0))
	b.add(Shapes._box(.065,.22,.05),Color("201d1b"),.0,Vector3(0,-.40,.235))
	for x in [-.44,.44]:
		for y in [-.70,-.02]: b.add(Shapes._ball(.06),BRASS.lightened(.15),.8,Vector3(x,y,.21))

static func _mug(b: Builder) -> void:
	b.add(Shapes._lathe([Vector2(0,-.70),Vector2(.50,-.70),Vector2(.53,-.66),Vector2(.55,.62),Vector2(.60,.68),Vector2(.55,.72),Vector2(.50,.64),Vector2(.48,-.60),Vector2(0,-.60)],24),STEEL,.95)
	b.add(_pipe([Vector3(.52,.46,0),Vector3(.86,.44,0),Vector3(.98,.10,0),Vector3(.86,-.26,0),Vector3(.52,-.34,0)],.075),STEEL.darkened(.1),.9)
	b.add(Shapes._ring(.555,.03),STEEL.darkened(.25),.8,Vector3(0,-.42,0))

static func _typewriter(b: Builder) -> void:
	var black:=Color("43565f")
	b.add(Shapes._box(1.60,.28,1.30),black,.55,Vector3(0,-.46,0))
	b.add(Shapes._box(1.50,.55,.62),black.lightened(.08),.55,Vector3(0,-.12,-.28))
	b.add(Shapes._box(1.36,.10,.62),black.darkened(.35),.4,Vector3(0,-.24,.32),Vector3(.32,0,0))
	for row in range(3):
		for key in range(7): b.add(Shapes._drum(.075,.075,.09),Color("e0d6bb"),.3,Vector3((key-3)*.195+.05*row,-.13-.085*row,.18+.18*row),Vector3(.32,0,0))
	b.add(Shapes._drum(.17,.17,1.66),Color("2a3135"),.35,Vector3(0,.34,-.30),Vector3(0,0,PI*.5))
	for x in [-.92,.92]: b.add(Shapes._drum(.13,.13,.16),BRASS,.8,Vector3(x,.34,-.30),Vector3(0,0,PI*.5))
	b.add(Shapes._box(1.10,.62,.03),Color("d8cfb4"),.05,Vector3(0,.60,-.42),Vector3(-.22,0,0))
	b.add(_pipe([Vector3(-.80,.36,-.26),Vector3(-1.0,.50,.0),Vector3(-1.04,.46,.18)],.035,6),STEEL,.9)
	for x in [-.46,.46]: b.add(Shapes._drum(.19,.19,.07),BRASS.darkened(.1),.75,Vector3(x,.19,-.10))

static func _watch(b: Builder) -> void:
	var gold:=BRASS.lightened(.10)
	b.add(Shapes._drum(.74,.74,.20),gold,.95,Vector3(0,-.14,0),Vector3(PI*.5,0,0))
	b.add(Shapes._ring(.71,.075),gold.lightened(.15),1.0,Vector3(0,-.14,.09),Vector3(PI*.5,0,0))
	b.add(Shapes._drum(.65,.65,.03),Color("ece7d2"),.35,Vector3(0,-.14,.105),Vector3(PI*.5,0,0))
	for i in range(12):
		var a:=TAU*i/12.0
		b.add(Shapes._box(.045,.13 if i%3==0 else .07,.02),Color("3a3f45"),.1,Vector3(sin(a)*.53,-.14+cos(a)*.53,.13),Vector3(0,0,-a))
	b.add(Shapes._box(.06,.40,.02),Color("25303a"),.3,Vector3(-.10,.01,.14),Vector3(0,0,.62))
	b.add(Shapes._box(.045,.52,.02),Color("25303a"),.3,Vector3(.16,.03,.15),Vector3(0,0,-.75))
	b.add(Shapes._drum(.10,.10,.18),gold,.9,Vector3(0,.68,0))
	b.add(Shapes._ring(.17,.045),gold,.9,Vector3(0,.88,0),Vector3(PI*.5,0,0))

static func _iron(b: Builder) -> void:
	var rows: Array=[]
	for level in [[-.52,1.0],[-.42,1.02],[-.36,.94],[-.02,.80],[.02,.70]]:
		var row: Array=[]
		for s in range(20):
			var u:=s/20.0*TAU
			# A square heel and one pointed nose.
			var x:=cos(u)
			var wide:=sin(u)*(.50 if x<.0 else .50*pow(maxf(0.0,1.0-x*x*.35),.5))
			row.append(Vector3((x*.92+(.14 if x>.55 else 0.0))*level[1],level[0],wide*level[1]))
		rows.append(row)
	var metal:=func(p: Vector3) -> Color: return Color("6b7274").lerp(RUST,clampf(.2+.55*sin(p.x*5.0+p.z*6.0),0.0,.65))
	b.add(Shapes._skin(rows,20),metal,.65)
	b.add(Shapes._drum(.66,.66,.03),metal,.6,Vector3(0,.01,0),Vector3.ZERO,Vector3(1,1,.52))
	for x in [-.50,.42]: b.add(_pipe([Vector3(x,.0,0),Vector3(x*1.08,.30,0),Vector3(x,.56,0)],.075),IRON,.6)
	b.add(Shapes._tube([Vector3(-.62,.56,0),Vector3(-.3,.62,0),Vector3(.2,.62,0),Vector3(.54,.56,0)],[.11,.14,.14,.11],10),Color("8a5a38"),.2)

static func _tin(b: Builder) -> void:
	var paint:=func(p: Vector3) -> Color: return Color("73a09a").lerp(RUST,clampf(sin(p.x*4.0-p.y*8.0+p.z*5.0)*.7-.3,0.0,.6))
	b.add(Shapes._box(1.60,.78,1.0),paint,.5,Vector3(0,-.20,0))
	b.add(Shapes._box(1.70,.26,1.10),paint,.5,Vector3(0,.26,0))
	b.add(Shapes._box(1.40,.06,.82),Color("8fbab0"),.5,Vector3(0,.41,0))
	b.add(Shapes._box(1.73,.045,1.13),Color("d0b878"),.7,Vector3(0,.14,0))
	b.add(Shapes._box(.22,.26,.05),BRASS,.8,Vector3(0,.06,.55))
	b.add(Shapes._ball(.17),Color("d9c68e"),.3,Vector3(0,-.24,.50),Vector3.ZERO,Vector3(1.5,1,.2))

# --- The chest --------------------------------------------------------------
static func chest() -> ArrayMesh:
	var b:=Builder.new()
	var wood:=func(p: Vector3) -> Color: return Color("80532f").lerp(Color("553621"),.5+.5*sin(floorf((p.y+3.0)*5.0)*2.4+p.x*.8))
	b.add(Shapes._box(2.50,1.10,1.40),wood,.1,Vector3(0,-.45,0))
	b.add(Shapes._drum(.70,.70,2.50),wood,.1,Vector3(0,.12,0),Vector3(0,0,PI*.5),Vector3(.95,1,1))
	b.add(Shapes._box(2.58,.13,1.48),Color("3b2a20"),.1,Vector3(0,.12,0))
	for x in [-1.08,-.40,.40,1.08]:
		b.add(Shapes._drum(.735,.735,.20),BRASS.darkened(.08),.75,Vector3(x,.12,0),Vector3(0,0,PI*.5),Vector3(.95,1,1))
		b.add(Shapes._box(.20,1.14,1.47),BRASS.darkened(.08),.75,Vector3(x,-.45,0))
		for y in [-.85,-.45,-.08]: b.add(Shapes._ball(.055),BRASS.lightened(.25),.9,Vector3(x,y,.745))
	b.add(Shapes._box(2.56,.16,1.46),BRASS.darkened(.2),.7,Vector3(0,-.94,0))
	b.add(Shapes._box(.46,.52,.12),BRASS.lightened(.12),.9,Vector3(0,.06,.76))
	b.add(Shapes._drum(.085,.085,.05),Color("201812"),.0,Vector3(0,.12,.83),Vector3(PI*.5,0,0))
	b.add(Shapes._box(.07,.20,.05),Color("201812"),.0,Vector3(0,.01,.83))
	for x in [-1.32,1.32]: b.add(Shapes._ring(.20,.045),IRON,.7,Vector3(x,-.36,0),Vector3(0,0,PI*.5))
	b.add(Shapes._ring(.17,.05),IRON,.7,Vector3(0,.90,0),Vector3(PI*.5,0,0))
	return b.finish()

static func chain() -> ArrayMesh:
	var b:=Builder.new()
	for i in range(5): b.add(Shapes._ring(.10,.032),IRON.lightened(.1),.8,Vector3(0,-.5+(i+.5)*.2,0),Vector3(PI*.5,(i%2)*PI*.5,0),Vector3(.75,1,1.25))
	return b.finish()

# --- Animals ----------------------------------------------------------------
## Nose to +X, one unit from nose to tail; the shader bends it as it swims.
static func fish(slim: bool) -> ArrayMesh:
	var b:=Builder.new()
	var back:=Color("3f7480") if slim else Color("4d8587")
	var side:=Color("6fa3a8") if slim else Color("7faea4")
	var belly:=Color("b9d2c8") if slim else Color("d8c79a")
	var tall:=.095 if slim else .165
	var skin:=func(p: Vector3) -> Color:
		var v:=p.y/tall
		var base:=belly.lerp(side,smoothstep(-.75,-.1,v)).lerp(back,smoothstep(.10,.65,v))
		return base.lerp(back,.35*smoothstep(.4,.9,sin(p.x*46.0))*smoothstep(-.1,.4,v)) if not slim else base
	var rows: Array=[]
	for i in range(13):
		var t:=i/12.0
		var girth:=pow(sin(PI*pow(1.0-t,.72)*.93+.10),.85)
		var row: Array=[]
		for s in range(12):
			var a:=TAU*s/12.0
			row.append(Vector3(.5-t*.80,sin(a)*tall*girth,cos(a)*tall*.62*girth))
		rows.append(row)
	b.add(Shapes._skin(rows,12),skin,.75)
	var fin:=back.lerp(side,.35)
	for y in [-1.0,1.0]:
		b.add(_leaf([Vector3(-.27,0,0),Vector3(-.50,y*tall*1.35,0),Vector3(-.40,y*.01,0)]),fin,.3)
	b.add(_leaf([Vector3(.16,tall*.85,0),Vector3(-.10,tall*1.65,0),Vector3(-.16,tall*.62,0)]),fin,.3)
	b.add(_leaf([Vector3(-.02,-tall*.8,0),Vector3(-.16,-tall*1.40,0),Vector3(-.17,-tall*.5,0)]),fin,.3)
	for z in [-1.0,1.0]:
		b.add(_leaf([Vector3(.19,-tall*.15,z*tall*.56),Vector3(.02,-tall*.65,z*tall*1.15),Vector3(.06,-tall*.05,z*tall*.62)]),fin.lightened(.15),.3)
		b.add(Shapes._ball(tall*.20),Color("f4eed2"),.5,Vector3(.35,tall*.22,z*tall*.40))
		b.add(Shapes._ball(tall*.13),Color("16242b"),1.0,Vector3(.36,tall*.22,z*tall*.50))
	return b.finish()

## One flat triangle with a hair of thickness, so it is lit from both sides.
static func _leaf(corners: Array) -> ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in corners: tool.add_vertex(corner)
	tool.generate_normals()
	return tool.commit()

## Beak to +X, wings along Z; the shader lifts them by their distance.
static func gull() -> ArrayMesh:
	var b:=Builder.new()
	b.add(Shapes._tube([Vector3(-.42,.04,0),Vector3(-.18,.0,0),Vector3(.12,.02,0),Vector3(.34,.10,0),Vector3(.46,.10,0)],[.03,.12,.14,.09,.05],8),Color("f3f0ea"),.1)
	b.add(Shapes._drum(.0,.035,.14),Color("e3a54a"),.2,Vector3(.54,.09,0),Vector3(0,0,-PI*.5))
	for z in [-1.0,1.0]:
		var ink:=func(p: Vector3) -> Color: return Color("d3d8de").lerp(Color("4b5563"),smoothstep(.72,.95,absf(p.z)))
		var rows:=[Vector3(.18,.05,z*.08),Vector3(.22,.05,z*.45),Vector3(.02,.05,z*1.05)]
		var rear:=[Vector3(-.12,.05,z*.08),Vector3(-.06,.05,z*.45),Vector3(-.04,.05,z*1.05)]
		for i in range(2):
			b.add(_leaf([rows[i],rows[i+1],rear[i]]),ink,.1)
			b.add(_leaf([rows[i+1],rear[i+1],rear[i]]),ink,.1)
	b.add(_leaf([Vector3(-.36,.05,0),Vector3(-.62,.05,.13),Vector3(-.62,.05,-.13)]),Color("e6e6e4"),.1)
	return b.finish()

static func crab() -> ArrayMesh:
	var b:=Builder.new()
	var shell:=func(p: Vector3) -> Color: return Color("c2603f").lerp(Color("e9a878"),smoothstep(.05,-.18,p.y))
	b.add(Shapes._ball(.42),shell,.45,Vector3.ZERO,Vector3.ZERO,Vector3(1.15,.55,.85))
	for side in [-1.0,1.0]:
		for i in range(3):
			var z:=(i-1)*.24
			b.add(Shapes._tube([Vector3(side*.36,-.02,z),Vector3(side*.68,.12,z*1.5),Vector3(side*.86,-.30,z*1.8)],[.06,.05,.02],6),Color("b4563a"),.3)
		b.add(Shapes._tube([Vector3(side*.34,.02,.26),Vector3(side*.58,.12,.48),Vector3(side*.50,.26,.62)],[.07,.07,.08],6),Color("b4563a"),.3)
		b.add(Shapes._ball(.16),Color("d9734d"),.4,Vector3(side*.45,.36,.66),Vector3(0,0,side*.4),Vector3(.8,1.25,.6))
		b.add(Shapes._drum(.02,.03,.18),Color("b4563a"),.2,Vector3(side*.14,.26,.24))
		b.add(Shapes._ball(.055),Color("16201f"),1.0,Vector3(side*.14,.36,.24))
	return b.finish()

## A long low bank of round puffs, two units wide.
static func cloud(form: int) -> ArrayMesh:
	var b:=Builder.new()
	var seed:=form*17+5
	for i in range(11):
		var u:=(i+.5)/11.0*2.0-1.0
		var h:=1.0-u*u
		var n:=fposmod(sin(float(seed+i)*12.9898)*43758.5,1.0)
		b.add(Shapes._ball(.11+.13*h*(.55+n*.6)),Color.WHITE,1.0,Vector3(u,.05*h+.05*n*h,(n-.5)*.22),Vector3.ZERO,Vector3(1.75,.72,1.0))
	return b.finish()

# --- Fittings ---------------------------------------------------------------
## The mark that shows where the magnet will be cast.
static func plumb() -> ArrayMesh:
	var b:=Builder.new()
	var copper:=Color("e2a868")
	b.add(Shapes._drum(.40,.03,.74),copper,.9,Vector3(0,.37,0))
	b.add(Shapes._drum(.40,.40,.10),copper.lightened(.25),1.0,Vector3(0,.79,0))
	b.add(Shapes._drum(.15,.22,.14),Color("5d6f73"),.7,Vector3(0,.91,0))
	b.add(Shapes._ring(.13,.04),Color("5d6f73"),.8,Vector3(0,1.08,0),Vector3(PI*.5,0,0))
	return b.finish()

static func hand_wheel() -> ArrayMesh:
	var b:=Builder.new()
	b.add(Shapes._ring(.42,.05),Color("c0764a"),.8,Vector3.ZERO,Vector3(PI*.5,0,0))
	for i in range(3): b.add(Shapes._box(.80,.055,.055),IRON,.7,Vector3.ZERO,Vector3(0,0,i*PI/3.0))
	b.add(Shapes._drum(.10,.10,.18),IRON,.7,Vector3.ZERO,Vector3(PI*.5,0,0))
	b.add(Shapes._drum(.05,.05,.30),Color("8a5a38"),.2,Vector3(.42,0,.16),Vector3(PI*.5,0,0))
	return b.finish()
