extends RefCounted
## The moving 3D things of the last sea: the living islet, the three chains that
## hold it, their shackles on the floor of the chasm and the rubble in its neck.
const ISLET := "res://art/models/living_islet.glb"
const Mine = preload("res://scripts/open_sea_3d_view.gd").Mine
const Build = preload("res://scripts/bay_3d_models.gd")
const METAL = preload("res://scripts/open_sea_mine.gdshader")
const PX := .1
const PIECES := 16
## One piece of the great chain, in units.
const PIECE := 17.0
var _view
var _islet: Node3D
var _lid: Node3D
var _eye: Node3D
var _look: ShaderMaterial
## Where the eye sits on the flank, and how much larger than it was modelled.
const EYE := Vector3(16.6,-5.5,8.7)
const EYE_SIZE := 1.55
var _skins: Array[ShaderMaterial] = []
var _links: Array[MeshInstance3D] = []
var _shackles: Array[MeshInstance3D] = []
var _pins: Array[MeshInstance3D] = []
var _plug: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _routes: Array[PackedVector3Array] = []

func build(owner_view, land: Node, abyss) -> void:
	_view=owner_view
	for node in land.find_children("Plug_*","Node3D",true,false):
		_plug.append(node)
		_rest.append(node.transform)
	if ResourceLoader.exists(ISLET):
		_islet=(load(ISLET) as PackedScene).instantiate()
		_view.stage().add_child(_islet)
		_skins=_view.paint_land(_islet,true)
		_lid=_islet.find_child("Lid*",true,false)
		_eye=_islet.find_child("Eye*",true,false)
		_skins.append_array(_view.paint_back(_islet))
		_look=ShaderMaterial.new()
		_look.shader=preload("res://scripts/abyss_eye.gdshader")
		_look.render_priority=5
		(_eye as MeshInstance3D).set_surface_override_material(0,_look)
	var metal:=ShaderMaterial.new()
	metal.shader=METAL
	metal.set_shader_parameter("dull",.42)
	metal.render_priority=5
	var link:=_great_chain()
	for i in range(PIECES): _links.append(_piece(link,metal))
	for i in range(abyss.tuning.кайдани.size()):
		_shackles.append(_piece(_shackle(),metal))
		_pins.append(_piece(_pin(),metal))
		_routes.append(_route(abyss,i))

func _piece(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var one:=MeshInstance3D.new()
	one.mesh=mesh
	one.material_override=paint
	one.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	one.hide()
	_view.stage().add_child(one)
	return one

static func _great_chain() -> ArrayMesh:
	var b=Build.Builder.new()
	var ring:=TorusMesh.new()
	ring.inner_radius=.62
	ring.outer_radius=1.12
	ring.rings=14
	ring.ring_segments=8
	var count:=7
	for i in range(count):
		var tone:=Color("6f5a46").lerp(Color("8a5334"),fposmod(i*.618,1.0))
		b.add(ring,tone,.3,Vector3(0,PIECE*(i+.5)/count,0),Vector3(PI*.5,PI*.5*(i%2),0),Vector3(1,1,1.55))
	return b.finish()

static func _shackle() -> ArrayMesh:
	var b=Build.Builder.new()
	var base:=BoxMesh.new()
	base.size=Vector3(7.0,1.0,5.0)
	b.add(base,Color("54504a"),.3,Vector3(0,.3,0))
	for x in [-2.7,2.7]:
		for z in [-1.8,1.8]: b.add(_drum(.42,.5,.7),Color("7c7366"),.5,Vector3(x,1.0,z))
	for x in [-1.25,1.25]:
		var cheek:=BoxMesh.new()
		cheek.size=Vector3(.6,3.2,2.4)
		b.add(cheek,Color("6a5f54"),.35,Vector3(x,2.2,0))
		b.add(_drum(1.2,1.2,.6),Color("6a5f54"),.35,Vector3(x,3.8,0),Vector3(0,0,PI*.5))
	return b.finish()

static func _pin() -> ArrayMesh:
	var b=Build.Builder.new()
	b.add(_drum(.5,.5,4.2),Color("a5793f"),.7,Vector3.ZERO,Vector3(0,0,PI*.5))
	b.add(_drum(.85,.85,.5),Color("c69249"),.8,Vector3(2.2,0,0),Vector3(0,0,PI*.5))
	return b.finish()

static func _drum(top: float, bottom: float, height: float) -> CylinderMesh:
	var drum:=CylinderMesh.new()
	drum.top_radius=top
	drum.bottom_radius=bottom
	drum.height=height
	drum.radial_segments=14
	drum.rings=1
	return drum

## From the shackle up through the widest water of the chasm to the islet.
func _route(abyss, index: int) -> PackedVector3Array:
	var way:=PackedVector3Array()
	var foot: Vector2=abyss.tuning.кайдани[index]
	way.append(Vector3(foot.x*PX,(92.0-foot.y)*PX+4.2,-4.0))
	var y:=foot.y-260.0
	while y>2150.0:
		var span: Vector2=abyss.game.ocean_water_span(y,70.0)
		var lane:=lerpf(span.x,span.y,[.30,.52,.72][index])
		way.append(Vector3(lerpf(foot.x,lane,clampf((foot.y-y)/900.0,0.0,1.0))*PX,(92.0-y)*PX,-9.0))
		y-=420.0
	way.append(Vector3(abyss.ISLET.x+[-16.0,2.0,18.0][index],-60.0,-20.0))
	way.append(Vector3(abyss.ISLET.x+[-15.0,2.0,15.0][index],-8.0,abyss.ISLET.z))
	# Smooth, and walked in steps of one piece.
	var curve:=Curve3D.new()
	for i in range(way.size()):
		var tangent:=(way[mini(i+1,way.size()-1)]-way[maxi(i-1,0)])*.16
		curve.add_point(way[i],-tangent,tangent)
	curve.bake_interval=2.0
	var steps:=PackedVector3Array()
	var run:=0.0
	while run<curve.get_baked_length():
		steps.append(curve.sample_baked(run))
		run+=PIECE
	return steps

func present(camera: Vector2, time: float, abyss) -> void:
	var middle:=Vector2(camera.x+352.0,camera.y+198.0)
	_present_islet(camera,abyss)
	_present_plug(abyss)
	var used:=0
	for i in range(_routes.size()):
		var at: Vector2=abyss.tuning.кайдани[i]
		var near:=absf(at.x-middle.x)<560.0 and absf(at.y-middle.y)<330.0
		_shackles[i].visible=near
		_pins[i].visible=near and abyss.open[i]<1.0
		if near:
			var base:=Vector3(at.x*PX,(92.0-at.y)*PX-.4,-4.0)
			var pull: float=abyss.open[i]
			_shackles[i].transform=Transform3D(Basis(Vector3.UP,.35-.3*i),base)
			_pins[i].transform=Transform3D(Basis(Vector3.UP,.35-.3*i)*Basis(Vector3.RIGHT,pull*9.0),base+Vector3(pull*2.6+.12*sin(time*60.0)*float(abyss.held==i),3.8,pull*1.6))
		# A loose chain runs up after the islet.
		var loose: float=abyss.freed[i]
		if loose>9.0: continue
		var gone:=loose*loose*26.0+loose*8.0 if loose>0.0 else 0.0
		var sway:=minf(1.0,loose)*3.0
		# A route climbs steadily, so only a short part of it can be in the view.
		var steps:=_routes[i]
		for k in range(steps.size()-1):
			if used==PIECES: break
			var a:=steps[k]
			var low:=7.0-a.y*10.0-middle.y
			if low>330.0: continue
			if low<-330.0: break
			var b:=steps[k+1]
			if (k+1)*PIECE<gone: continue
			var tremble:=Vector3(sin(time*1.1+k*.7+i)*.35+sin(time*8.0+k)*sway,0,0)
			a+=tremble
			b+=tremble
			var way:=b-a
			_links[used].visible=true
			_links[used].transform=Transform3D(Basis(Quaternion(Vector3.UP,way.normalized())).scaled_local(Vector3(1,way.length()/PIECE,1)),a)
			used+=1
	for i in range(used,PIECES): _links[i].hide()

func _present_islet(camera: Vector2, abyss) -> void:
	if _islet==null: return
	_islet.visible=abyss.scene.islet_seen() and camera.y<700.0
	if not _islet.visible: return
	_islet.transform=abyss.scene.islet_pose()
	if _lid!=null:
		# The lid slides up and back under the brow.
		var wide:=Basis.IDENTITY.scaled(Vector3.ONE*EYE_SIZE)
		var seat:=EYE+Vector3(0,0,.30)
		_eye.transform=Transform3D(wide,seat)
		_eye.visible=abyss.scene.eye()>.02
		_lid.transform=Transform3D(wide,seat+Vector3(0,2.3,-.9)*abyss.scene.eye())
		_look.set_shader_parameter("open",abyss.scene.eye())
	for skin in _skins: skin.set_shader_parameter("swim",abyss.scene.swimming())

func _present_plug(abyss) -> void:
	var fallen: float=abyss.plug_fallen()
	for i in range(_plug.size()):
		var t:=maxf(0.0,fallen-.05*(i%6)-.12*(3-i/6))
		_plug[i].visible=t<4.0
		if not _plug[i].visible: continue
		var push:=float(i%6)-2.5
		_plug[i].transform=Transform3D(Basis(Vector3(.4,.2,1).normalized(),t*(1.2+.3*(i%3))*signf(push))*_rest[i].basis,_rest[i].origin+Vector3(push*t*.7,3.5*t*(1.0-t*.5)*float(t>0.0)-9.0*t*t,t*2.0))
