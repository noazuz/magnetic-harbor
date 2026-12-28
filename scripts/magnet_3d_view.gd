extends Node2D
## Live 3D magnet for Wreckwater, matching the 3D vessel. Presentation only:
## the hook, pickup radius, cable length and collisions are untouched.
## A damped spring carries the lean, so it eases, overshoots a little and
## settles instead of stepping through drawn poses.
const State = preload("res://scripts/dive_state.gd")
const Vessel3D = preload("res://scripts/boat_3d_view.gd")
const SHADER = preload("res://scripts/smooth_model.gdshader")
const MODEL_PATH := "res://art/models/salvage_magnet.glb"
const PX := 0.1
const FRAME := Vector2(40,44)
const DETAIL := 5
const DISTANCE := 14.0
const CENTER := Vector3(0.0,-0.1,0.0)
const EYE := Vector3(0.0,0.78,0.0)
const LEAN_STIFFNESS := 46.0
const LEAN_DAMPING := 5.2

var _view: SubViewport
var _camera_pose := Transform3D.IDENTITY
var _body: Node3D
var _ring: Node3D
var _sun: DirectionalLight3D
var _environment: Environment
var _lamps: Array[StandardMaterial3D] = []
var _picture: Sprite2D
var _spare: Sprite2D
var _paint: ShaderMaterial
var _spare_paint: ShaderMaterial
var _last_time := -1.0
var _lean := 0.0
var _lean_speed := 0.0
var _nod := 0.0
var _nod_speed := 0.0
var _turn := 0.4
var _turn_speed := 0.0
var _last_mode := -1
var _last_cargo := 0
var _flash := 0.0

func _init() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR

func build() -> bool:
	if _view!=null: return true
	if not ResourceLoader.exists(MODEL_PATH): return false
	var scene:=load(MODEL_PATH) as PackedScene
	if scene==null: return false
	_view=SubViewport.new()
	_view.size=Vector2i(FRAME)*DETAIL
	_view.own_world_3d=true
	_view.transparent_bg=true
	_view.msaa_3d=Viewport.MSAA_4X
	add_child(_view)
	_camera_pose=Transform3D(Basis(Vector3.RIGHT,-deg_to_rad(12.0)),Vector3.ZERO)
	_camera_pose.origin=CENTER+_camera_pose.basis.z*DISTANCE
	var camera:=Camera3D.new()
	camera.fov=rad_to_deg(2.0*atan(FRAME.y*PX*.5/DISTANCE))
	camera.near=DISTANCE*.5
	camera.far=DISTANCE*1.6
	camera.transform=_camera_pose
	_environment=Environment.new()
	_environment.background_mode=Environment.BG_CLEAR_COLOR
	_environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment=_environment
	_view.add_child(camera)
	camera.make_current()
	_sun=DirectionalLight3D.new()
	_sun.shadow_enabled=true
	_sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance=DISTANCE*1.5
	_view.add_child(_sun)
	var model:=scene.instantiate() as Node3D
	_view.add_child(model)
	_body=model.find_child("Body",true,false)
	_ring=model.find_child("Ring",true,false)
	_lamps=Vessel3D.dress(model)
	for lamp in _lamps: lamp.emission=Color(.45,1.0,.88)
	_paint=ShaderMaterial.new()
	_paint.shader=SHADER
	_spare_paint=_paint.duplicate()
	_picture=_screen(_paint)
	_spare=_screen(_spare_paint)
	return true

func _screen(paint: ShaderMaterial) -> Sprite2D:
	var screen:=Sprite2D.new()
	screen.texture=_view.get_texture()
	screen.scale=Vector2.ONE/float(DETAIL)
	screen.material=paint
	add_child(screen)
	return screen

func suspend() -> void:
	hide()
	_last_time=-1.0
	if _view!=null: _view.render_target_update_mode=SubViewport.UPDATE_DISABLED

func _project(point: Vector3) -> Vector2:
	var seen:=_camera_pose.affine_inverse()*point
	return Vector2(seen.x,-seen.y)*(DISTANCE/(PX*-seen.z))

## Offset from the hook to the visible ring; the cable is tied here.
func eye_offset() -> Vector2:
	return _project(_posture()*EYE)-_project(Vector3.ZERO)

func _posture() -> Basis:
	return Basis(Vector3.BACK,_lean)*Basis(Vector3.RIGHT,_nod)

func advance(state: State) -> void:
	var step:=state.phase-_last_time
	var fresh:=_last_time<0.0 or step<0.0 or step>.5
	_last_time=state.phase
	var target:=deg_to_rad(state.tilt)*.85
	if fresh:
		_lean=target
		_lean_speed=0.0
		_last_mode=state.mode
		_last_cargo=state.cargo_count()
		return
	# A splash and a clank of new cargo nudge the spring; they never move the hook.
	if state.mode!=_last_mode:
		if state.mode==State.DESCENDING: _nod_speed-=2.6
		_last_mode=state.mode
	var cargo:=state.cargo_count()
	if cargo>_last_cargo:
		_nod_speed+=1.8
		_lean_speed+=1.1 if _lean<=0.0 else -1.1
		_flash=1.0
	_last_cargo=cargo
	_flash*=exp(-2.4*step)
	var left:=step
	while left>0.0:
		var dt:=minf(left,1.0/120.0)
		left-=dt
		_lean_speed+=((target-_lean)*LEAN_STIFFNESS-_lean_speed*LEAN_DAMPING*1.6)*dt
		_lean+=_lean_speed*dt
		_nod_speed+=(-_nod*30.0-_nod_speed*4.2)*dt
		_nod+=_nod_speed*dt
		# The cable slowly winds and unwinds the magnet, faster when it is towed.
		var twist:=.30*sin(state.phase*.43)+.16*sin(state.phase*.97+1.3)+_lean*2.2
		_turn_speed+=(twist-_turn_speed)*1.6*dt
		_turn=fposmod(_turn+_turn_speed*dt,TAU)

func present(state: State, clock_phase: float, main_alpha: float, spare_alpha: float) -> void:
	show()
	_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var posture:=_posture()
	_body.basis=posture*Basis(Vector3.UP,_turn)
	_ring.basis=posture*Basis(Vector3.UP,.32*sin(_turn))
	Vessel3D.light(_sun,_environment,clock_phase)
	for lamp in _lamps: lamp.emission_energy_multiplier=.12+2.2*_flash
	var seat:=-_project(Vector3.ZERO)
	_picture.position=state.hook+seat
	_picture.visible=main_alpha>.001
	_paint.set_shader_parameter("fade",main_alpha)
	_spare.position=state.home_anchor+seat
	_spare.visible=spare_alpha>.001
	_spare_paint.set_shader_parameter("fade",spare_alpha)
