extends Node2D
## Wreckwater vessel as a live 3D model: the wooden skiff in service, and the
## salvage tug kept in reserve.
## The model is rendered to its own small viewport and shown at world scale.
## Game rules stay 2D: this node only reports where the crane wheel and the
## hull ends appear, so the cable leaves the wheel that is actually visible.
const State = preload("res://scripts/dive_state.gd")
const BoatSeaMotion = preload("res://scripts/boat_sea_motion.gd")
const CONTACT_SHADER = preload("res://scripts/boat_3d_contact.gdshader")
## Model units are metres; ten world pixels make one metre.
const PX := 0.1
const FRAME := Vector2(250,150)
## Room for the hull standing on end, while the pearl drags it down.
const TALL_FRAME := Vector2(250,250)
## Waterline centre of the hull inside the boat frame.
const HULL_PIVOT := Vector2(86,92)
enum Vessel {SKIFF, TUG}
## wheel: where the cable leaves the crane. bow/stern: hull ends that casts
## must clear. Radii turn the winch and wheel at the real cable speed.
const VESSELS := {
	Vessel.SKIFF: {
		"model": "res://art/models/wooden_skiff.glb",
		"target": Vector3(.3,1.4,0.0), "wheel": Vector3(5.8,2.82,0.0),
		"bow": Vector3(-5.2,0.0,0.0), "stern": Vector3(5.2,0.0,0.0),
		"lantern": Vector3(-2.9,1.3,1.35), "lamp_range": 3.4, "lamp": 1.3, "grid": 2.0, "seat": 0.5, "sunk": 9.0, "drum": .38, "sheave": .27,
	},
	Vessel.TUG: {
		"model": "res://art/models/salvage_tug.glb",
		"target": Vector3(.4,3.6,0.0), "wheel": Vector3(9.82,5.4,0.0),
		"bow": Vector3(-8.6,0.0,0.0), "stern": Vector3(8.8,0.0,0.0),
		"lantern": Vector3(-5.9,2.8,1.2), "lamp_range": 7.0, "lamp": 3.0, "grid": 1.0, "seat": 3.0, "sunk": 15.0, "drum": .57, "sheave": .42,
	},
}
## Water samples along the hull; the weight is the sum of their squares.
const HULL_SAMPLES := 9
const HULL_REACH := 46.0
const SLOPE_WEIGHT := 3.75
## Heave, pitch, roll, heading: relative pace and damping of each spring.
const SPRING_PACE := [1.0,.95,.80,.62]
const SPRING_DAMP := [.95,.90,.78,1.0]
const HOME_DROP := Vector2(0,17)

@export_group("3D-корабель")
## Дерев'яний човен або відкладений рятувальний буксир.
@export_enum("Дерев'яний човен","Рятувальний буксир") var корабель: int = Vessel.SKIFF
## Піксельний вигляд. Вимкнено — гладке 3D без перескоків пікселів.
@export var піксельний: bool = false
## Множник роздільності пікселів корабля: 1 — звичайна, 2 — удвічі дрібніші.
@export_range(0.5,2.0,0.5) var роздільність: float = 1.0
## Кількість зразків на піксель гри. Для піксельного вигляду залиште 4.
@export_range(1,6,1) var деталізація: int = 4
@export_range(-45.0,45.0,0.5,"suffix:°") var поворот: float = -14.0
@export_range(0.0,30.0,0.5,"suffix:°") var поворот_у_русі: float = 4.0
## За скільки секунд човен розвертається носом в інший бік.
@export_range(0.8,5.0,0.1,"suffix:с") var час_розвороту: float = 2.0
@export_range(0.0,25.0,0.5,"suffix:°") var погляд_згори: float = 9.0
@export_range(20.0,120.0,1.0,"suffix:м") var відстань_камери: float = 40.0
@export_range(0.0,8.0,0.1,"suffix:°") var бортова_хитавиця: float = 4.0
## Наскільки корпус підіймається й нахиляється разом із хвилею.
@export_range(0.0,3.0,0.05) var хід_на_хвилі: float = 1.1
@export_range(0.0,3.0,0.05) var нахил_на_хвилі: float = 1.1
## Наскільки поверхня моря стоїть вище намальованої ватерлінії.
@export_range(1.0,8.0,0.25,"suffix: px") var рівень_води: float = 4.0
## Менше значення — важчий і повільніший корпус.
@export_range(0.5,6.0,0.1) var жвавість_ходу: float = 2.8
## Додатково підняти або опустити корпус відносно його ватерлінії.
@export_range(-6.0,10.0,0.5,"suffix: px") var посадка: float = 0.0

var active := false
var _vessel: Dictionary:
	get: return VESSELS[корабель]
## Empty frame for the shared sprite; the hull is drawn by this node.
var blank: Texture2D = ImageTexture.create_from_image(Image.create_empty(154,110,false,Image.FORMAT_RGBA8))
var _view: SubViewport
var _camera: Camera3D
var _ship: Node3D
var _parts: Dictionary = {}
var _rest: Dictionary = {}
var _sun: DirectionalLight3D
var _lamp: OmniLight3D
var _environment: Environment
var _glow: Array[StandardMaterial3D] = []
var _picture: Sprite2D
var _contact: ShaderMaterial
var _eye := Transform3D.IDENTITY
var _origin := Vector2.ZERO
var _frame := FRAME
var _pose := Basis.IDENTITY
var _motion := PackedFloat64Array([0.0,0.0,0.0,0.0])
var _speed := PackedFloat64Array([0.0,0.0,0.0,0.0])
var _last_heading := 0.0
## Turn about the mast: 0 looks left, as the model was built; a full turn
## leads the crane past the viewer until the bow looks right.
var _turn := 0.0
var _turn_speed := 0.0
var _looks_right := false
var _crane_speed := 0.0
var _swing := 0.0
var _sea_lift := 0.0
## Set while the pearl drags the hull down: lean towards the crane, and how
## clearly the hull is still seen under water.
var _plunge_tilt := 0.0
var _plunge_roll := 0.0
var _swing_speed := 0.0
var _last_time := -1.0
var _rope_length := -1.0
var _drum_angle := 0.0
var _screw_angle := 0.0

## Build and draw the model once at start-up, so shaders are ready before the
## first voyage instead of stalling its arrival.
func _ready() -> void:
	if _build(): _view.render_target_update_mode=SubViewport.UPDATE_ONCE

func set_active(value: bool) -> void:
	active=value and _build()
	visible=active
	_last_time=-1.0
	_rope_length=-1.0
	_last_heading=0.0
	_turn=0.0
	_turn_speed=0.0
	_crane_speed=0.0
	_looks_right=false
	rest_magnet()
	_refresh_rendering()

func _notification(what: int) -> void:
	if what==NOTIFICATION_VISIBILITY_CHANGED: _refresh_rendering()

## The model costs nothing in the harbor or while the camera is far below.
func _refresh_rendering() -> void:
	if _view==null: return
	_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS if active and is_visible_in_tree() else SubViewport.UPDATE_DISABLED

func _build() -> bool:
	if _view!=null: return true
	var scene:=load(_vessel.model) as PackedScene
	if scene==null: return false
	_view=SubViewport.new()
	_view.own_world_3d=true
	_view.transparent_bg=true
	_view.msaa_3d=Viewport.MSAA_4X if деталізація>1 else Viewport.MSAA_DISABLED
	add_child(_view)
	_eye=Transform3D(Basis(Vector3.RIGHT,-deg_to_rad(погляд_згори)),Vector3.ZERO)
	_eye.origin=_vessel.target+_eye.basis.z*відстань_камери
	_camera=Camera3D.new()
	_camera.near=відстань_камери*.4
	_camera.far=відстань_камери*1.8
	_camera.transform=_eye
	_environment=Environment.new()
	_environment.background_mode=Environment.BG_CLEAR_COLOR
	_environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_camera.environment=_environment
	_view.add_child(_camera)
	_camera.make_current()
	_sun=DirectionalLight3D.new()
	_sun.shadow_enabled=true
	_sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance=відстань_камери*1.6
	_view.add_child(_sun)
	_ship=scene.instantiate() as Node3D
	_view.add_child(_ship)
	for part in ["WinchDrum","Sheave","Propeller","Pennant","Magnet"]:
		var node:=_ship.find_child(part,true,false) as Node3D
		if node!=null:
			_parts[part]=node
			_rest[part]=node.transform
	# The game draws its own live magnet on its own cable.
	if _parts.has("Magnet"): _parts["Magnet"].hide()
	_lamp=OmniLight3D.new()
	_lamp.position=_vessel.lantern
	_lamp.light_color=Color(1.0,.67,.31)
	_lamp.omni_range=_vessel.lamp_range
	_ship.add_child(_lamp)
	_glow=dress(_ship)
	_picture=Sprite2D.new()
	_picture.centered=false
	_picture.texture=_view.get_texture()
	_picture.scale=Vector2.ONE/float(деталізація)
	_picture.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR if деталізація>1 else CanvasItem.TEXTURE_FILTER_NEAREST
	_contact=ShaderMaterial.new()
	_contact.shader=CONTACT_SHADER
	_contact.set_shader_parameter("pixel_art",піксельний)
	_contact.set_shader_parameter("sunk_depth",_vessel.sunk)
	_contact.set_shader_parameter("grid",_grid())
	_picture.material=_contact
	add_child(_picture)
	_fit_frame(FRAME)
	return true

func _fit_frame(frame: Vector2) -> void:
	_frame=frame
	_view.size=Vector2i(frame)*деталізація
	_camera.fov=rad_to_deg(2.0*atan(frame.y*PX*.5/відстань_камери))
	_origin=Vector2.ZERO
	_origin=HULL_PIVOT-Vector2(0,_vessel.seat+посадка)-_project(Vector3.ZERO)
	_picture.position=_origin

## Vertex colours are stored as sRGB in this GLB, as the Compatibility renderer
## expects. Only the finish of each material is set here.
static func dress(root: Node) -> Array[StandardMaterial3D]:
	var glow: Array[StandardMaterial3D] = []
	var finishes := {}
	for item in root.find_children("*","MeshInstance3D",true,false):
		var mesh_node:=item as MeshInstance3D
		for surface in range(mesh_node.mesh.get_surface_count()):
			var source:=mesh_node.mesh.surface_get_material(surface)
			var kind:=source.resource_name if source!=null else "paint"
			if not finishes.has(kind):
				var finish:=StandardMaterial3D.new()
				finish.vertex_color_use_as_albedo=true
				finish.cull_mode=BaseMaterial3D.CULL_DISABLED
				finish.roughness=.8
				if kind=="metal" or kind=="iron":
					finish.metallic=.25
					finish.roughness=.42
				elif kind=="glass" or kind=="lamp":
					finish.roughness=.2
					finish.emission_enabled=true
					finish.emission=Color(1.0,.70,.32)
					finish.emission_energy_multiplier=0.0
					glow.append(finish)
				finishes[kind]=finish
			mesh_node.set_surface_override_material(surface,finishes[kind])
	return glow

## Ship pixels per game pixel, never finer than the rendered picture.
func _grid() -> float:
	return clampf(roundf(_vessel.grid*роздільність),1.0,maxf(1.0,float(деталізація)))

func _project(point: Vector3) -> Vector2:
	var seen:=_eye.affine_inverse()*point
	return _origin+_frame*.5+Vector2(seen.x,-seen.y)*(відстань_камери/(PX*-seen.z))

func wheel_point() -> Vector2:
	return _project(_pose*_vessel.wheel)

func hull_span() -> Vector2:
	var bow:=_project(_pose*_vessel.bow).x
	var stern:=_project(_pose*_vessel.stern).x
	return Vector2(minf(bow,stern),maxf(bow,stern))

## Orders the bow to the side of travel; the hull comes round by itself.
func steer(axis: float) -> void:
	if axis!=0.0: _looks_right=axis>0.0

func turning() -> bool:
	return active and _turn!=_turn_goal()

## -1 while the bow looks left, 1 when it looks right, smooth in between.
func facing() -> float:
	return -cos(PI*_turn/_full_turn())

## The mirrored view shows the hull at the same three-quarter angle.
func _full_turn() -> float:
	return -PI-2.0*deg_to_rad(поворот)

func _turn_goal() -> float:
	return _full_turn() if _looks_right else 0.0

## Gathers way, swings and settles; a change of mind midway is just as smooth.
func _advance_turn(dt: float) -> void:
	var left:=_turn_goal()-_turn
	var third:=час_розвороту/3.0
	var fastest:=absf(_full_turn())/(third*2.0)
	var grip:=fastest/third
	if absf(left)<.004 and absf(_turn_speed)<grip*dt*2.0:
		_turn=_turn_goal()
		_turn_speed=0.0
		return
	_turn_speed=move_toward(_turn_speed,signf(left)*minf(fastest,sqrt(2.0*grip*.92*absf(left))),grip*dt)
	_turn+=_turn_speed*dt

## Called by the simulation, so the cable and the picture share one pose.
## The hull rides the mean height and slope of the water along its whole
## length, through a heavy damped spring: ripples pass beneath it, swells
## lift it, and nothing in its motion can start or stop abruptly.
func follow_sea(time: float, center: float, wave: Vector2, heading: float) -> void:
	var sea:=BoatSeaMotion.field(time)
	var level:=0.0
	var slope:=0.0
	var crown:=INF
	for i in range(HULL_SAMPLES):
		var along:=float(i)/float(HULL_SAMPLES-1)*2.0-1.0
		var y:=_sea_at(center+along*HULL_REACH,time,wave,sea)
		level+=y/HULL_SAMPLES
		if absf(along)<.7: crown=minf(crown,y)
		slope+=y*along
	slope/=HULL_REACH*SLOPE_WEIGHT
	# In a heavy sea a crest amidships lifts the hull instead of flooding it.
	level-=maxf(0.0,level-crown-3.0)*.8*smoothstep(3.4,5.0,wave.y)
	# The swell also reaches the far side a little later, rolling the hull.
	var beam:=_sea_at(center-26.0,time-.9,wave,sea)-level
	var goal:=PackedFloat64Array([level*хід_на_хвилі,atan(slope)*нахил_на_хвилі-.028*heading,deg_to_rad(бортова_хитавиця)*tanh(beam*.4)-.030*_turn_speed,heading])
	var step:=time-_last_time
	var settled:=_last_time<0.0 or step<0.0 or step>.5
	_last_time=time
	if settled:
		_motion=goal
		_speed=PackedFloat64Array([0.0,0.0,0.0,0.0])
	else:
		_screw_angle=fposmod(_screw_angle+heading*step*14.0*cos(_turn),TAU)
		var left:=step
		while left>0.0:
			var dt:=minf(left,1.0/60.0)
			left-=dt
			for i in range(4):
				var rate:=жвавість_ходу*float(SPRING_PACE[i])
				_speed[i]+=((goal[i]-_motion[i])*rate*rate-2.0*float(SPRING_DAMP[i])*rate*_speed[i])*dt
				_motion[i]+=_speed[i]*dt
			_advance_turn(dt)
			_swing_magnet(dt,heading)
	var yaw:=deg_to_rad(поворот-поворот_у_русі*_motion[3])
	# The sea tilts the hull the same way on whatever course it lies.
	_pose=Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,-_motion[1]+_plunge_tilt)*Basis(Vector3.RIGHT,_motion[2]+_plunge_roll)*Basis(Vector3.UP,_turn)

func set_plunge(tilt: float, roll: float, seen_below: bool) -> void:
	_plunge_tilt=tilt
	_plunge_roll=roll
	if _view!=null:
		var frame:=TALL_FRAME if seen_below or absf(tilt)>.2 else FRAME
		if frame!=_frame: _fit_frame(frame)
		_contact.set_shader_parameter("sea_tint",.42 if seen_below else .72)
	if _contact!=null: _contact.set_shader_parameter("sunk_depth",5000.0 if seen_below else float(_vessel.sunk))

func heave() -> float:
	return _motion[0]-_sea_lift

func set_sea_lift(lift: float) -> void:
	_sea_lift=lift
	if _contact!=null: _contact.set_shader_parameter("sea_lift",lift)

## Water height around its own mean, exactly as the sea surface is drawn.
func _sea_at(x: float, time: float, wave: Vector2, sea: Vector4) -> float:
	var y:=BoatSeaMotion.height(x,time,wave.x,wave.y,sea)
	return y if _sea_lift<=0.0 else BoatSeaMotion.sea_line(y,_sea_lift)+_sea_lift

## The docked magnet is a small pendulum: it lags when the boat sets off,
## swings through when it stops and is stirred gently by the pitching hull.
func _swing_magnet(dt: float, heading: float) -> void:
	var push:=clampf((heading-_last_heading)/maxf(dt,.0001),-3.0,3.0)
	_last_heading=heading
	var crane:=-sin(deg_to_rad(поворот)+_turn)*_turn_speed*float(_vessel.wheel.x)/PX
	_swing_speed+=(-_swing*7.6-_swing_speed*1.15-push*13.0-_speed[1]*62.0)*dt-(crane-_crane_speed)*.16
	_crane_speed=crane
	_swing=clampf(_swing+_swing_speed*dt,-9.0,9.0)

func magnet_swing() -> Vector2:
	return Vector2(_swing,-_swing*_swing/34.0)

func rest_magnet() -> void:
	_swing=0.0
	_swing_speed=0.0

func present(state: State, clock_phase: float, time: float, wave: Vector2, motion: Vector4) -> void:
	if not active: return
	# Deep dives leave the hull far above the frame: stop drawing it there.
	_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS if state.camera_offset.y<State.SURFACE+40.0 or state.plunging else SubViewport.UPDATE_DISABLED
	_ship.basis=_pose
	var rig=state.get("rig")
	if is_instance_valid(rig):
		var length:float=rig.rope_length_for(state)
		if _rope_length>=0.0 and state.mode in [State.CASTING,State.DESCENDING,State.DIVING,State.RETURNING]:
			_drum_angle+=(length-_rope_length)*PX/_vessel.drum
		_rope_length=length
	_spin("WinchDrum",Vector3.RIGHT,_drum_angle)
	_spin("Sheave",Vector3.BACK,-_drum_angle*_vessel.drum/_vessel.sheave)
	_spin("Propeller",Vector3.RIGHT,_screw_angle)
	_spin("Pennant",Vector3.UP,.2*sin(time*2.1)+.12*sin(time*3.7+1.0))
	_light(clock_phase,time)
	_contact.set_shader_parameter("frame_size",_frame)
	_contact.set_shader_parameter("world_origin",(get_parent() as Node2D).position+_origin)
	_contact.set_shader_parameter("phase_seconds",time)
	_contact.set_shader_parameter("ocean_motion",motion)
	_contact.set_shader_parameter("travel_speed",wave.x)
	_contact.set_shader_parameter("crest_amplitude",wave.y)

func _spin(part: String, axis: Vector3, angle: float) -> void:
	if not _parts.has(part): return
	var rest:Transform3D=_rest[part]
	_parts[part].transform=Transform3D(rest.basis*Basis(axis,angle),rest.origin)

## Follows the shared clock. The world layer already tints everything it owns,
## so only the light's angle, softness and the lamps change here.
static func light(sun: DirectionalLight3D, environment: Environment, clock_phase: float) -> void:
	var altitude:=sin(TAU*clock_phase)
	var day:=smoothstep(-.16,.30,altitude)
	var from:=Vector3(-.75*cos(TAU*clock_phase),.55+.45*absf(altitude),.8).normalized()
	sun.basis=Basis.looking_at(-from)
	sun.light_color=Color(.62,.74,1.0).lerp(Color(1.0,.94,.84),day)
	sun.light_energy=lerpf(.26,.68,day)
	environment.ambient_light_color=Color(.42,.52,.74).lerp(Color(.80,.84,.94),day)
	environment.ambient_light_energy=lerpf(.58,.62,day)

func _light(clock_phase: float, time: float) -> void:
	light(_sun,_environment,clock_phase)
	var night:=smoothstep(.04,.52,-sin(TAU*clock_phase))
	var flame:=night*BoatSeaMotion.lamp(time)
	_lamp.visible=night>.001
	_lamp.light_energy=_vessel.lamp*flame
	for material in _glow: material.emission_energy_multiplier=1.5*flame

# --- Trophies ---------------------------------------------------------------
## Finds from the expedition log stand on the skiff as real 3D parts, so they
## roll, catch light and cast shadows with the hull. Positions are in metres.
const FindModels = preload("res://scripts/find_models.gd")
var _trophies: Node3D

func show_trophies(book) -> void:
	if not _build() or корабель!=Vessel.SKIFF: return
	if _trophies!=null: _trophies.free()
	_trophies=Node3D.new()
	_ship.add_child(_trophies)
	# The very models baked for the water; sizes are half-heights in metres.
	if book.has("porcelain_vase"): _stand(FindModels.Kind.VASE,Vector3(-.15,1.80,1.05),.56)
	if book.has("ship_safe"): _stand(FindModels.Kind.SAFE,Vector3(4.05,1.42,.45),.66,Vector3(0,-.35,0))
	if book.has("ship_bell"):
		var wood:=_finish(Color(.42,.25,.15),0.0,.85)
		for x in [-4.55,-3.65]: _solid(_block(Vector3(.09,1.35,.09)),wood,Vector3(x,1.80,0))
		_solid(_block(Vector3(1.02,.09,.12)),wood,Vector3(-4.1,2.48,0))
		_stand(FindModels.Kind.BELL,Vector3(-4.1,2.02,0),.48)
	if book.has("brass_sextant"): _stand(FindModels.Kind.SEXTANT,Vector3(-1.1,2.80,.55),.48)
	if book.has("ironjaw_tooth"): _stand(FindModels.Kind.TOOTH,Vector3(-4.98,2.02,0),.72,Vector3(0,0,PI-.25))
	_hang_flags(book.claimed.size())

func _stand(kind: int, at: Vector3, size: float, turn: Vector3=Vector3.ZERO) -> void:
	var model:=FindModels.build(kind)
	model.position=at
	model.rotation=turn
	model.scale=Vector3.ONE*size
	_trophies.add_child(model)

## One flag for every completed set, from the cabin to the head of the crane.
func _hang_flags(count: int) -> void:
	if count<=0: return
	var from:=Vector3(-1.0,2.52,0)
	var to:=Vector3(5.1,3.05,0)
	var inks:=[Color(.74,.24,.19),Color(.92,.74,.36),Color(.22,.47,.60),Color(.90,.88,.76),Color(.32,.55,.38)]
	var cord:=_solid(_drum(.02,.02,from.distance_to(to)),_finish(Color(.75,.66,.48),0.0,.9),(from+to)*.5)
	cord.rotation.z=-PI*.5+atan2(to.y-from.y,to.x-from.x)
	for i in range(mini(count,inks.size())):
		var flag:=PrismMesh.new()
		flag.size=Vector3(.42,.55,.04)
		_solid(flag,_finish(inks[i],0.0,.9),from.lerp(to,(i+.7)/5.4)+Vector3(0,-.29,0),Vector3(0,0,PI))

func _finish(ink: Color, metal: float, rough: float) -> StandardMaterial3D:
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=ink
	paint.metallic=metal
	paint.roughness=rough
	return paint

func _solid(mesh: Mesh, paint: Material, at: Vector3, turn: Vector3=Vector3.ZERO) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.material_override=paint
	part.position=at
	part.rotation=turn
	_trophies.add_child(part)
	return part

func _drum(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=top
	mesh.bottom_radius=bottom
	mesh.height=height
	mesh.radial_segments=20
	return mesh

func _block(size: Vector3) -> BoxMesh:
	var mesh:=BoxMesh.new()
	mesh.size=size
	return mesh
