extends RefCounted
## The expedition's finds as real 3D models. tools/expedition_models.gd bakes
## them into the turning atlases used under water; the boat shows the same
## models as trophies. One model fits a sphere with a radius of about 1.
const SURFACE_SHADER := preload("res://scripts/find_surface.gdshader")
enum Kind {VASE, SAFE, SEXTANT, BELL, TOOTH, BAIT, LANTERN, WRECK, CARD, GIMBAL, BOWL}
enum Pattern {PLAIN, PORCELAIN, WOOD, GLOW}
## Frames in one full turn, shared by the baking tool and the game.
const FRAMES := 120
const WRECK_FRAMES := 60
## Native pixels in one model unit of the falling wreck.
const WRECK_SCALE := 50.0

## A closed trajectory that changes yaw, pitch and roll together.
static func tumble(t: float, kind: int) -> Basis:
	var a:=TAU*t
	var shift:=float(kind)*1.7
	return Basis.from_euler(Vector3(.22+.72*sin(a+shift)-.72*sin(shift)+.22*sin(2.0*a),a+.55,.34*sin(a+shift*.6)-.34*sin(shift*.6)+.20*sin(3.0*a)))

## Something that hangs turns on its cord and swings, but stays upright.
static func hang(t: float) -> Basis:
	var a:=TAU*t
	return Basis.from_euler(Vector3(.20+.10*sin(a),a+.4,.13*sin(2.0*a)))

static func wreck_pose(t: float) -> Basis:
	var a:=TAU*t
	return Basis.from_euler(Vector3(.34+.26*sin(a+.9),.62*sin(a),-.12+.17*sin(a+2.2)))

static func pose(kind: int, t: float) -> Basis:
	if kind==Kind.WRECK: return wreck_pose(t)
	return hang(t) if kind==Kind.LANTERN else tumble(t,kind)

static func build(kind: int) -> Node3D:
	var root:=Node3D.new()
	match kind:
		Kind.VASE: _vase(root)
		Kind.SAFE: _safe(root)
		Kind.SEXTANT: _sextant(root)
		Kind.BELL: _bell(root)
		Kind.TOOTH: _tooth(root)
		Kind.BAIT: _bait(root)
		Kind.LANTERN: _lantern(root)
		Kind.WRECK: _wreck(root)
		Kind.CARD: _card(root)
		Kind.GIMBAL: _gimbal(root)
		Kind.BOWL: _bowl(root)
	return root

# --- Models ---------------------------------------------------------------
static func _vase(root: Node3D) -> void:
	var glaze:=_finish(Color("#b9bfb2"),Color("#77765a"),.75,.30,0.0,Pattern.PORCELAIN)
	_add(root,_lathe([Vector2(0,-.90),Vector2(.30,-.90),Vector2(.33,-.84),Vector2(.24,-.74),Vector2(.34,-.55),Vector2(.52,-.25),Vector2(.60,.05),Vector2(.55,.30),Vector2(.36,.50),Vector2(.22,.62),Vector2(.21,.74),Vector2(.32,.88),Vector2(.35,.91),Vector2(.28,.88),Vector2(.15,.72),Vector2(.14,.45)],28),glaze)
	for side in [-1.0,1.0]:
		_add(root,_tube([Vector3(side*.20,.72,0),Vector3(side*.40,.76,0),Vector3(side*.60,.62,0),Vector3(side*.63,.42,0),Vector3(side*.50,.26,0)],[.055,.055,.055,.055,.055]),glaze)

static func _safe(root: Node3D) -> void:
	var iron:=_finish(Color("#4b5d60"),Color("#7a4a30"),.55,.62,.25)
	var panel:=_finish(Color("#65797a"),Color("#7a4a30"),.45,.55,.25)
	var brass:=_brass()
	_add(root,_box(1.16,1.16,.96),iron)
	# Raised edges catch the light, so the box keeps its volume at any angle.
	for x in [-.56,.56]:
		for z in [-.46,.46]: _add(root,_box(.12,1.24,.12),panel,Vector3(x,0,z))
	for y in [-.56,.56]:
		for z in [-.46,.46]: _add(root,_box(1.24,.12,.12),panel,Vector3(0,y,z))
		for x in [-.56,.56]: _add(root,_box(.12,.12,1.04),panel,Vector3(x,y,0))
	_add(root,_box(.90,.90,.07),_finish(Color("#34484c"),Color("#7a4a30"),.45,.55,.25),Vector3(0,0,.50))
	# A spoked wheel big enough to read at the size of the catch.
	_add(root,_ring(.25,.055),brass,Vector3(-.06,0,.66),Vector3(PI*.5,0,0))
	for turn in [0.0,PI/3.0,PI*2.0/3.0]: _add(root,_box(.62,.055,.055),brass,Vector3(-.06,0,.66),Vector3(0,0,turn+.2))
	_add(root,_drum(.09,.09,.22),brass,Vector3(-.06,0,.60),Vector3(PI*.5,0,0))
	for y in [-.28,.28]: _add(root,_drum(.055,.055,.24),brass,Vector3(.47,y,.54))
	for x in [-.42,.42]:
		for z in [-.32,.32]: _add(root,_box(.20,.14,.20),iron,Vector3(x,-.67,z))

static func _sextant(root: Node3D) -> void:
	var brass:=_brass()
	var bright:=_finish(Color("#d3ab62"),Color("#6b7f5c"),.35,.35,.35)
	var arc: Array=[]
	var widths: Array=[]
	for i in range(15):
		var a:=lerpf(-PI*.5-.66,-PI*.5+.66,i/14.0)
		arc.append(Vector3(cos(a)*1.32,.62+sin(a)*1.32,0))
		widths.append(.085)
	_add(root,_tube(arc,widths),bright)
	for side in [0,14]: _add(root,_tube([Vector3(0,.66,0),arc[side]],[.07,.07]),brass)
	_add(root,_tube([Vector3(-.42,-.18,0),Vector3(.42,-.18,0)],[.05,.05]),brass)
	# Index arm, mirrors, telescope and the wooden grip behind the frame.
	_add(root,_tube([Vector3(0,.68,.10),Vector3(.24,-.74,.10)],[.055,.075]),bright)
	_add(root,_drum(.15,.15,.12),bright,Vector3(0,.66,.06),Vector3(PI*.5,0,0))
	_add(root,_box(.30,.26,.05),_finish(Color("#a9c6c4"),Color("#5f7f78"),.3,.12,.1),Vector3(.02,.78,.16),Vector3(0,.7,0))
	_add(root,_box(.20,.22,.05),_finish(Color("#7f3f35"),Color("#50302b"),.3,.2,.1),Vector3(-.40,.16,.12),Vector3(0,-.6,0))
	_add(root,_drum(.12,.09,.62),brass,Vector3(.36,.22,.18),Vector3(0,0,PI*.5-.12))
	_add(root,_drum(.145,.145,.10),bright,Vector3(.66,.255,.18),Vector3(0,0,PI*.5-.12))
	_add(root,_tube([Vector3(-.16,.12,-.10),Vector3(-.16,.12,-.26),Vector3(.12,-.32,-.26),Vector3(.12,-.32,-.10)],[.07,.095,.095,.07]),_wood())

static func _bell(root: Node3D) -> void:
	var brass:=_finish(Color("#bd8d45"),Color("#5d8470"),.85,.42,.35)
	_add(root,_lathe([Vector2(0,.62),Vector2(.20,.62),Vector2(.35,.55),Vector2(.42,.38),Vector2(.46,.05),Vector2(.53,-.28),Vector2(.66,-.52),Vector2(.78,-.64),Vector2(.78,-.71),Vector2(.68,-.70),Vector2(.54,-.46),Vector2(.42,-.15),Vector2(.36,.30),Vector2(0,.44)],30),brass)
	var rim:=_finish(Color("#d6a85a"),Color("#6f8d6d"),.5,.38,.35)
	_add(root,_ring(.74,.045),rim,Vector3(0,-.62,0))
	_add(root,_ring(.485,.03),rim,Vector3(0,-.04,0))
	_add(root,_ring(.445,.03),rim,Vector3(0,.30,0))
	_add(root,_ring(.17,.06),rim,Vector3(0,.78,0),Vector3(PI*.5,0,0))
	var iron:=_finish(Color("#4a4039"),Color("#7c482c"),.8,.7,.2)
	_add(root,_tube([Vector3(0,.42,0),Vector3(.05,-.66,0)],[.04,.05]),iron)
	_add(root,_ball(.13),iron,Vector3(.055,-.74,0))

static func _tooth(root: Node3D) -> void:
	# A broad flattened fang, not a cone: the blade is thinner than it is wide.
	var points: Array=[]
	var widths: Array=[]
	for i in range(13):
		var t:=i/12.0
		points.append(Vector3(-.16+.56*t*t,.34-1.28*t,0))
		widths.append(maxf(.012,.52*pow(1.0-t,.80)))
	_add(root,_tube(points,widths,18),_finish(Color("#ddd1aa"),Color("#8a6a43"),.75,.38),Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.58))
	# Two forked roots of old bone with a torn, dark gum line between them.
	var bone:=_finish(Color("#8d7657"),Color("#4f4433"),.8,.85)
	for side in [-1.0,1.0]: _add(root,_tube([Vector3(-.17+side*.20,.22,0),Vector3(-.17+side*.33,.52,0),Vector3(-.17+side*.42,.80,0),Vector3(-.17+side*.40,.96,0)],[.33,.31,.22,.09],12),bone,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,.66))
	_add(root,_tube([Vector3(-.68,.30,0),Vector3(-.42,.16,0),Vector3(-.16,.24,0),Vector3(.10,.16,0),Vector3(.36,.30,0)],[.05,.12,.09,.12,.05],10),_finish(Color("#6b3631"),Color("#3f2523"),.6,.6),Vector3.ZERO,Vector3.ZERO,Vector3(1,1,2.5))

static func _bait(root: Node3D) -> void:
	var tin:=_finish(Color("#8b9a97"),Color("#9a5a36"),.85,.45,.3)
	_add(root,_lathe([Vector2(0,-.74),Vector2(.42,-.74),Vector2(.46,-.70),Vector2(.60,.08),Vector2(.65,.12),Vector2(.61,.15),Vector2(.55,.10),Vector2(.42,-.62)],24),tin)
	_add(root,_ring(.50,.035),tin,Vector3(0,-.42,0))
	_add(root,_ring(.56,.035),tin,Vector3(0,-.14,0))
	var meat:=_finish(Color("#8f4038"),Color("#b98472"),.7,.5)
	for at in [Vector3(-.26,.08,.18),Vector3(.22,.10,.22),Vector3(.02,.14,-.22),Vector3(.30,.05,-.12),Vector3(-.30,.06,-.16)]: _add(root,_ball(.24),meat,at)
	# A herring stands tail up among the chunks.
	var scales:=_finish(Color("#7b9698"),Color("#a9b2a4"),.7,.3,.15)
	_add(root,_tube([Vector3(-.06,.05,0),Vector3(-.10,.36,0),Vector3(-.02,.62,0),Vector3(.10,.78,0)],[.20,.17,.10,.05]),scales)
	for turn in [-.55,.75]:
		var fin:=PrismMesh.new()
		fin.size=Vector3(.17,.36,.05)
		_add(root,fin,scales,Vector3(.13+sin(-turn)*.16+.02,.90,0),Vector3(0,0,turn+PI))
	var iron:=_finish(Color("#5b5148"),Color("#8a5131"),.7,.6,.2)
	_add(root,_tube([Vector3(0,.10,.62),Vector3(-.30,.30,.62),Vector3(-.56,.34,.34),Vector3(-.64,.34,0),Vector3(-.56,.34,-.34),Vector3(-.30,.30,-.62),Vector3(0,.10,-.62)],[.03,.03,.03,.03,.03,.03,.03]),iron)

## A ship's storm lantern: ribbed glass between brass caps inside an iron cage.
static func _lantern(root: Node3D) -> void:
	var brass:=_brass()
	var iron:=_finish(Color("#4c5557"),Color("#7d4a2e"),.7,.6,.3)
	_add(root,_lathe([Vector2(0,-.92),Vector2(.40,-.92),Vector2(.52,-.86),Vector2(.54,-.74),Vector2(.46,-.68),Vector2(.46,-.60),Vector2(.38,-.55),Vector2(0,-.54)],24),brass)
	# The lens: stacked ridges that swell towards the middle.
	var ribs: Array=[]
	for i in range(13):
		var y:=lerpf(-.55,.18,i/12.0)
		ribs.append(Vector2(.27+.10*sin(PI*i/12.0)+(.028 if i%2 else 0.0),y))
	var glass:=_finish(Color("#ffd58a"),Color("#e08a38"),.35,.12,0.0,Pattern.GLOW)
	var lens:=MeshInstance3D.new()
	lens.name="Lens"
	lens.mesh=_lathe(ribs,24)
	lens.material_override=glass
	root.add_child(lens)
	_add(root,_lathe([Vector2(.36,.16),Vector2(.50,.20),Vector2(.52,.28),Vector2(.40,.36),Vector2(.30,.50),Vector2(.30,.56),Vector2(.36,.60),Vector2(.24,.72),Vector2(.08,.78),Vector2(0,.78)],24),brass)
	for i in range(6):
		var a:=TAU*i/6.0+.3
		_add(root,_tube([Vector3(cos(a)*.48,-.78,sin(a)*.48),Vector3(cos(a)*.52,-.20,sin(a)*.52),Vector3(cos(a)*.46,.26,sin(a)*.46)],[.032,.032,.032],8),iron)
	for y in [-.42,-.02]: _add(root,_ring(.515,.026),iron,Vector3(0,y,0))
	_add(root,_ring(.13,.035),iron,Vector3(0,.88,0),Vector3(PI*.5,0,0))

## The dial of the storm compass: an ivory disc with the eight-pointed rose.
static func _card(root: Node3D) -> void:
	var ivory:=_finish(Color("#e3d6b0"),Color("#a08a5c"),.55,.55)
	var navy:=_finish(Color("#27485c"),Color("#4d6a6a"),.35,.5)
	var red:=_finish(Color("#a8402f"),Color("#6f3a2c"),.35,.5)
	var flat:=Vector3(PI*.5,0,0)
	_add(root,_drum(.88,.88,.10),ivory,Vector3.ZERO,flat)
	_add(root,_ring(.90,.075),_brass(),Vector3.ZERO,flat)
	for face in [-1.0,1.0]:
		_add(root,_ring(.66,.022),navy,Vector3(0,0,face*.055),flat)
		for i in range(8):
			var ray:=PrismMesh.new()
			ray.size=Vector3(.20 if i%2==0 else .13,.60 if i%2==0 else .40,.05)
			var a:=TAU*i/8.0
			_add(root,ray,red if i==0 else navy,Vector3(-sin(a),cos(a),0)*ray.size.y*.5+Vector3(0,0,face*.065),Vector3(0,0,a))
		_add(root,_ball(.10),_brass(),Vector3(0,0,face*.07))

## Three nested rings on crossed pivots: they keep the compass level.
static func _gimbal(root: Node3D) -> void:
	var brass:=_brass()
	var bright:=_finish(Color("#d3ab62"),Color("#6b7f5c"),.35,.35,.35)
	_add(root,_ring(.92,.085),brass,Vector3.ZERO,Vector3(PI*.5,0,0))
	_add(root,_ring(.68,.07),bright,Vector3.ZERO,Vector3(PI*.5-.55,0,0))
	_add(root,_ring(.45,.06),brass,Vector3.ZERO,Vector3(PI*.5-.55,.75,0))
	for side in [-1.0,1.0]:
		_add(root,_drum(.06,.06,.30),bright,Vector3(side*.80,0,0),Vector3(0,0,PI*.5))
		_add(root,_ball(.095),bright,Vector3(side*1.01,0,0))
		_add(root,_drum(.05,.05,.26),brass,Vector3(0,side*.49,side*.30),Vector3(.55,0,0))

## The round housing with its thick glass.
static func _bowl(root: Node3D) -> void:
	var brass:=_brass()
	_add(root,_lathe([Vector2(0,-.72),Vector2(.30,-.70),Vector2(.58,-.52),Vector2(.76,-.22),Vector2(.82,.06),Vector2(.90,.08),Vector2(.90,.20),Vector2(.80,.22),Vector2(.74,.10),Vector2(0,.02)],28),brass)
	var glass:=_finish(Color("#a9d6d2"),Color("#dff3ec"),.35,.08,.15)
	_add(root,_lathe([Vector2(.78,.18),Vector2(.70,.34),Vector2(.52,.48),Vector2(.28,.57),Vector2(0,.60)],28),glass)
	for i in range(6):
		var a:=TAU*i/6.0
		_add(root,_ball(.07),_finish(Color("#d3ab62"),Color("#6b7f5c"),.35,.35,.35),Vector3(cos(a)*.87,.17,sin(a)*.87))
	_add(root,_drum(.16,.22,.16),brass,Vector3(0,-.76,0))
	# A bright fleck of sky on the dome keeps it reading as glass.
	_add(root,_ball(.10),_finish(Color("#f2fff8"),Color("#f2fff8"),0.0,.2),Vector3(-.30,.44,.34),Vector3.ZERO,Vector3(1.4,.6,.6))

## An iron arm bolted to the magnet's neck; the lantern hangs from its tip.
const BRACKET_TIP := Vector3(1.38,1.02,0)
static func bracket() -> Node3D:
	var root:=Node3D.new()
	var iron:=_finish(Color("#4c5557"),Color("#7d4a2e"),.7,.6,.3)
	_add(root,_ring(.20,.075),iron,Vector3(0,.50,0))
	_add(root,_tube([Vector3(.14,.50,0),Vector3(.52,.66,0),Vector3(.92,1.0,0),Vector3(1.22,1.15,0),BRACKET_TIP+Vector3(0,.05,0),BRACKET_TIP],[.07,.065,.055,.05,.045,.035],10),iron)
	_add(root,_tube([Vector3(.20,.40,0),Vector3(.66,.54,0),Vector3(.90,.94,0)],[.035,.035,.035],8),iron)
	return root

## A broken length of hull: bent planks on ribs, a stump of deck and a porthole.
static func _wreck(root: Node3D) -> void:
	var planks:=[_wood(),_finish(Color("#6d4a35"),Color("#4c5a48"),.7,.9,0.0,Pattern.WOOD),_finish(Color("#82573a"),Color("#56634c"),.6,.9,0.0,Pattern.WOOD)]
	var left:=[-1.12,-1.34,-1.22,-1.42,-1.08,-1.26,-.92]
	var right:=[1.02,1.28,1.44,1.18,1.36,1.10,.74]
	for row in range(7):
		if row==2:
			# This plank is stove in: two splintered halves with a gap.
			_plank(root,planks[row%3],row,left[row],-.12)
			_plank(root,planks[(row+1)%3],row,.34,right[row])
		else: _plank(root,planks[row%3],row,left[row],right[row])
	var dark:=_finish(Color("#54392b"),Color("#45503f"),.7,.95,0.0,Pattern.WOOD)
	for x in [-.98,-.42,.16,.74]:
		var rib: Array=[]
		var widths: Array=[]
		for row in range(8):
			var at:=_hull(row-.3)
			rib.append(Vector3(x,at.x,at.y+.12))
			widths.append(.075)
		_add(root,_tube(rib,widths,6),dark)
	_add(root,_box(1.9,.10,.40),planks[2],Vector3(-.05,.58,.42),Vector3(.05,0,.02))
	_add(root,_box(1.3,.09,.26),planks[0],Vector3(-.28,.57,.76),Vector3(.08,.03,0))
	_add(root,_tube([Vector3(.52,.56,.36),Vector3(.56,.98,.34),Vector3(.52,1.12,.33)],[.075,.07,.02],7),dark)
	var iron:=_finish(Color("#4d5553"),Color("#8d4f2d"),.95,.7,.2)
	for x in [-.98,-.42,.16,.74]:
		for row in [0,3,5]:
			var at:=_hull(row+.5)
			_add(root,_ball(.045),iron,Vector3(x,at.x,at.y+.20))
	var brass:=_brass()
	var hole:=_hull(4.6)
	_add(root,_ring(.20,.05),brass,Vector3(-.70,hole.x,hole.y+.10),Vector3(PI*.5-.25,0,0))
	_add(root,_drum(.19,.19,.05),_finish(Color("#254550"),Color("#5f8a86"),.5,.15),Vector3(-.70,hole.x,hole.y+.08),Vector3(PI*.5-.25,0,0))

## The hull section: height and depth of plank row 0..7, bulging away.
static func _hull(row: float) -> Vector2:
	var a:=lerpf(-1.15,.55,row/7.0)
	return Vector2(-.02+sin(a)*.82,.55-cos(a)*.82)

static func _plank(root: Node3D, wood: Material, row: int, from: float, to: float) -> void:
	var low:=_hull(row)
	var high:=_hull(row+1)
	var side:=high-low
	_add(root,_box(to-from,side.length()*.93,.085),wood,Vector3((from+to)*.5,(low.x+high.x)*.5,(low.y+high.y)*.5),Vector3(atan2(side.y,side.x),0,sin(row*2.3)*.012))
	for end in [from,to]:
		var splinter:=PrismMesh.new()
		var out:=-1.0 if end==from else 1.0
		splinter.size=Vector3(side.length()*.6,.20+.06*sin(row*4.1),.07)
		_add(root,splinter,wood,Vector3(end+out*.07,(low.x+high.x)*.5+.03*sin(row*3.0),(low.y+high.y)*.5),Vector3(atan2(side.y,side.x),0,-out*PI*.5))

# --- Building blocks ------------------------------------------------------
static func _brass() -> ShaderMaterial:
	return _finish(Color("#b48a4a"),Color("#567a69"),.75,.42,.35)

static func _wood() -> ShaderMaterial:
	return _finish(Color("#77502f"),Color("#4e5a43"),.5,.85,0.0,Pattern.WOOD)

static func _finish(base: Color, wear_color: Color, wear: float, rough: float, metal: float=0.0, pattern: int=Pattern.PLAIN) -> ShaderMaterial:
	var paint:=ShaderMaterial.new()
	paint.shader=SURFACE_SHADER
	paint.set_shader_parameter("base",base)
	paint.set_shader_parameter("wear_color",wear_color)
	paint.set_shader_parameter("wear",wear)
	paint.set_shader_parameter("rough",rough)
	paint.set_shader_parameter("metal",metal)
	paint.set_shader_parameter("pattern",pattern)
	return paint

static func _add(root: Node3D, mesh: Mesh, paint: Material, at: Vector3=Vector3.ZERO, turn: Vector3=Vector3.ZERO, stretch: Vector3=Vector3.ONE) -> void:
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.material_override=paint
	part.position=at
	part.rotation=turn
	part.scale=stretch
	root.add_child(part)

static func _box(x: float, y: float, z: float) -> BoxMesh:
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(x,y,z)
	return mesh

static func _drum(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=top
	mesh.bottom_radius=bottom
	mesh.height=height
	mesh.radial_segments=20
	mesh.rings=1
	return mesh

static func _ball(radius: float) -> SphereMesh:
	var mesh:=SphereMesh.new()
	mesh.radius=radius
	mesh.height=radius*2.0
	mesh.radial_segments=14
	mesh.rings=8
	return mesh

static func _ring(radius: float, thickness: float) -> TorusMesh:
	var mesh:=TorusMesh.new()
	mesh.inner_radius=radius-thickness
	mesh.outer_radius=radius+thickness
	mesh.rings=24
	mesh.ring_segments=8
	return mesh

## Rows of equal length become one smooth surface, closed around each row.
static func _skin(rows: Array, sides: int) -> ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for row in rows:
		for point in row: tool.add_vertex(point)
	for r in range(rows.size()-1):
		for s in range(sides):
			var a:=r*sides+s
			var b:=r*sides+(s+1)%sides
			for index in [a,b,a+sides,b,b+sides,a+sides]: tool.add_index(index)
	tool.generate_normals()
	return tool.commit()

static func _lathe(profile: Array, sides: int) -> ArrayMesh:
	var rows: Array=[]
	for point in profile:
		var row: Array=[]
		for s in range(sides):
			var a:=TAU*s/sides
			row.append(Vector3(cos(a)*point.x,point.y,sin(a)*point.x))
		rows.append(row)
	return _skin(rows,sides)

static func _tube(points: Array, radii: Array, sides: int=10) -> ArrayMesh:
	var rows: Array=[]
	var across:=Vector3.ZERO
	for i in range(points.size()):
		var along: Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		# Carry the previous frame forward so the tube never twists.
		if across==Vector3.ZERO: across=along.cross(Vector3.RIGHT if absf(along.x)<.8 else Vector3.UP).normalized()
		across=(across-along*across.dot(along)).normalized()
		var up:=along.cross(across)
		var row: Array=[]
		for s in range(sides):
			var a:=TAU*s/sides
			row.append(points[i]+(across*cos(a)+up*sin(a))*radii[i])
		if i==0: rows.append(_repeat(points[i],sides))
		rows.append(row)
		if i==points.size()-1: rows.append(_repeat(points[i],sides))
	return _skin(rows,sides)

static func _repeat(point: Vector3, count: int) -> Array:
	var row: Array=[]
	for i in range(count): row.append(point)
	return row
