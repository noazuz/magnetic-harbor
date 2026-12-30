extends TextureRect
## The speaker of the dialogue card as a living 3D bust. The card keeps its own
## acting (gestures, breath, blinking, syllables); this node only turns those
## values into a pose and draws it in a small viewport of its own.
const PAINT := preload("res://scripts/dialogue_portrait.gdshader")
const KINDS := {"skin":0,"hair":1,"brows":1,"scarf":2,"coat":3,"cap":3,"vest":3,"shirt":3,"trim":3,"buttons":4}
## Opening, half width and smile for: closed, small, mid, wide, round.
const MOUTHS := [Vector3(0.0,.178,.75),Vector3(.040,.142,.35),Vector3(.062,.150,.35),Vector3(.100,.176,.55),Vector3(.104,.092,0.0)]
const NECK := Vector3(0,-.78,-.12)

## Scale of the picture: pixels of the card in one unit of the model.
@export_range(20.0,80.0,0.5) var пікселів_на_одиницю: float = 40.0
## How strongly the acting moves the bust.
@export_range(0.0,3.0,0.05) var сила_жестів: float = 1.0
@export_range(0.0,40.0,1.0) var плавність_рота: float = 26.0

var _view: SubViewport
var _camera: Camera3D
var _busts: Dictionary = {}
var _now: Dictionary = {}
var _mouth := Vector3(0.0,.178,.75)
var _blink := 0.0
var _head := Vector2.ZERO
var _sway := Vector2.ZERO
var _look := Vector2.ZERO
var _look_goal := Vector2.ZERO
var _look_wait := 1.5
var _time := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_view=SubViewport.new()
	_view.own_world_3d=true
	_view.transparent_bg=true
	_view.msaa_3d=Viewport.MSAA_2X
	_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera=Camera3D.new()
	_camera.position=Vector3(0,-.36,15.0)
	_camera.near=8.0
	_camera.far=22.0
	var air:=Environment.new()
	air.background_mode=Environment.BG_CLEAR_COLOR
	air.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color=Color(.60,.72,.82)
	air.ambient_light_energy=.42
	_camera.environment=air
	_view.add_child(_camera)
	_lamp(Vector3(-.75,.85,1.0),Color(1.0,.91,.79),.92,true)
	_lamp(Vector3(1.0,.15,.45),Color(.52,.74,.86),.24,false)
	_lamp(Vector3(.7,.7,-1.0),Color(1.0,.78,.55),.42,false)
	texture=_view.get_texture()
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE

func _lamp(from: Vector3, ink: Color, energy: float, shadow: bool) -> void:
	var lamp:=DirectionalLight3D.new()
	lamp.light_color=ink
	lamp.light_energy=energy
	lamp.shadow_enabled=shadow
	lamp.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	lamp.directional_shadow_max_distance=20.0
	lamp.shadow_bias=.04
	lamp.shadow_blur=2.5
	_view.add_child(lamp)
	lamp.look_at_from_position(from,Vector3.ZERO)

## Returns false when this speaker has no model: the card keeps its painting.
func show_speaker(cast) -> bool:
	for id in _busts: _busts[id].root.hide()
	_now={}
	var scene: PackedScene=cast.portrait_model
	if scene==null:
		hide()
		return false
	var id:=scene.resource_path
	if not _busts.has(id): _busts[id]=_build(scene,cast)
	_now=_busts[id]
	_now.root.show()
	show()
	return true

func _build(scene: PackedScene, cast) -> Dictionary:
	var root:=scene.instantiate() as Node3D
	_view.add_child(root)
	var paints: Array[ShaderMaterial]=[]
	for node in root.find_children("*","MeshInstance3D",true,false):
		var part:=node as MeshInstance3D
		var paint:=ShaderMaterial.new()
		paint.shader=PAINT
		paint.set_shader_parameter("kind",KINDS.get(String(part.name).to_lower(),3))
		paint.set_shader_parameter("lip",cast.lip_color)
		part.material_override=paint
		if part.name in ["Skin","Hair"]: paints.append(paint)
	var head:=root.find_child("Head",true,false) as Node3D
	var ball:=SphereMesh.new()
	ball.radius=1.0
	ball.height=2.0
	ball.radial_segments=32
	ball.rings=20
	var eyes: Array[ShaderMaterial]=[]
	for side in [-1.0,1.0]:
		var eye:=MeshInstance3D.new()
		eye.mesh=ball
		eye.position=cast.eye_place*Vector3(side,1,1)
		eye.scale=Vector3.ONE*cast.eye_size
		var paint:=ShaderMaterial.new()
		paint.shader=PAINT
		paint.set_shader_parameter("kind",5)
		paint.set_shader_parameter("iris",cast.iris_color)
		paint.set_shader_parameter("lid",cast.lid_color)
		eye.material_override=paint
		head.add_child(eye)
		eyes.append(paint)
	return {"root":root,"head":head,"body":root.find_child("Body",true,false),"brows":root.find_child("Brows",true,false),"mouth":paints,"eyes":eyes,"turn":cast.head_turn}

## head, torso: offsets in the units of the old portrait, about -1..1.
func act(delta: float, mouth: int, eye: int, head: Vector2, shoulders: Vector2, torso: Vector2) -> void:
	if _now.is_empty() or not visible: return
	_time+=delta
	var ease:=1.0-exp(-delta*плавність_рота)
	_mouth=_mouth.lerp(MOUTHS[clampi(mouth,0,4)],ease)
	_blink=lerpf(_blink,[0.0,.5,1.0][clampi(eye,0,2)],1.0-exp(-delta*38.0))
	_head=_head.lerp(head,1.0-exp(-delta*11.0))
	_sway=_sway.lerp(torso,1.0-exp(-delta*9.0))
	_glance(delta)
	for paint in _now.mouth:
		paint.set_shader_parameter("mouth_open",_mouth.x)
		paint.set_shader_parameter("mouth_width",_mouth.y)
		paint.set_shader_parameter("smile",_mouth.z)
	var turn: Vector3=_now.turn
	for paint in _now.eyes:
		paint.set_shader_parameter("blink",clampf(_blink,0.0,1.0))
		paint.set_shader_parameter("look",Vector2(-sin(turn.y)*.75,sin(turn.x)*.6)+_look)
	var k:=сила_жестів
	var idle:=Vector3(.012*sin(_time*.61),.022*sin(_time*.43+1.0),.009*sin(_time*.37))
	var angle:=turn+idle+Vector3(_head.y*.105+_look.y*-.10,_head.x*.13+_look.x*.16,-_head.x*.055)*k
	var basis:=Basis.from_euler(angle)
	_now.head.transform=Transform3D(basis,NECK-basis*NECK+Vector3(_head.x*.035,-_head.y*.030,_head.y*.03)*k)
	# One shoulder may rise more than the other; breath lifts the whole chest.
	var lift:=-(shoulders.x+shoulders.y)*.5
	var lean:=(shoulders.x-shoulders.y)*.030
	_now.body.transform=Transform3D(Basis.from_euler(Vector3(-lift*.012,turn.y*.30+_sway.x*.05,lean)*k),Vector3(_sway.x*.03,lift*.030,0)*k+Vector3(0,.17,0)).scaled_local(Vector3.ONE*(1.0+lift*.006))
	_now.root.position=Vector3(_sway.x*.045,-_sway.y*.025,0)*k
	if _now.brows!=null: _now.brows.position.y=.018*maxf(0.0,-_head.y)+.012*_mouth.x*6.0-.016*_blink
	_frame()

## Small, rare movements of the eyes keep the look alive.
func _glance(delta: float) -> void:
	_look_wait-=delta
	if _look_wait<=0.0:
		_look_wait=_rng.randf_range(1.1,3.4)
		_look_goal=Vector2.ZERO if _rng.randf()<.55 else Vector2(_rng.randf_range(-.20,.20),_rng.randf_range(-.07,.06))
	_look=_look.lerp(_look_goal,1.0-exp(-delta*16.0))

func _frame() -> void:
	var zoom:=2.0 if DisplayServer.get_name()=="headless" else maxf(1.0,get_viewport().get_final_transform().get_scale().x)
	var wanted:=Vector2i((size*minf(zoom*1.25,5.0)).round())
	if _view.size!=wanted: _view.size=wanted
	_camera.fov=rad_to_deg(2.0*atan(size.y/пікселів_на_одиницю*.5/_camera.position.z))
	_view.render_target_update_mode=SubViewport.UPDATE_ONCE
