extends Node3D
## Everything alive or loose in the 3D bay: finds, the chest, fish, crabs,
## gulls, clouds, the sun, waves, bubbles and splashes. It reads the game and
## draws it; positions, pickup and money are decided exactly where they were.
const State = preload("res://scripts/dive_state.gd")
const Models = preload("res://scripts/bay_3d_models.gd")
const Shapes = preload("res://scripts/find_models.gd")
const Schools = preload("res://scripts/bay_3d_fish.gd")
const Catalog = preload("res://scripts/salvage_catalog.gd")
const OBJECT = preload("res://scripts/bay_3d_object.gdshader")
const SEA = preload("res://scripts/bay_3d_sea.gdshader")
const SKY = preload("res://scripts/bay_3d_sky.gdshader")
const ORB = preload("res://scripts/bay_3d_orb.gdshader")
const PUFF = preload("res://scripts/bay_3d_puff.gdshader")
const CLOUD = preload("res://scripts/bay_3d_cloud.gdshader")
const RING = preload("res://scripts/bay_3d_ring.gdshader")
const Vessel3D = preload("res://scripts/boat_3d_view.gd")
const Magnet3D = preload("res://scripts/magnet_3d_view.gd")
const PX := .1
## Tip of the crane in pixels, and the short cable seen on the title screen.
const PULLEY := Vector2(143,64)
const CABLE := 1.5
const FIND_SIZE := 1.06
const CARRIED_SIZE := .86
const FIND_DEPTH := .7
const FISH_LENGTH := [2.3,1.45]
const STOUT_SCHOOLS := [1,4]
const CRABS := [Vector2(318,338),Vector2(566,588),Vector2(622,650)]
const GULLS := 6
const GULL_MARGIN := 60.0
const GULL_HEIGHTS := [38.0,30.0,45.0,40.0,27.0,49.0]
const PUFFS := 220
const SEA_TOP := .16
const CLEAR := Color(0,0,0,0)

var _renderer: Node2D
var _state: State
var _camera: Camera3D
## Paints that follow the clock of the sea.
var _clocks: Array[ShaderMaterial] = []
var _solid: ShaderMaterial
var _find_meshes: Array[ArrayMesh] = []
var _rest_basis: Array[Basis] = []
var _rest_drop: PackedFloat32Array = []
var _finds: Array[MeshInstance3D] = []
var _chest: MeshInstance3D
var _chest_paint: ShaderMaterial
var _chain: MeshInstance3D
var _schools: Array[MultiMesh] = []
var _shoals := Schools.new()
var _crabs: Array[MeshInstance3D] = []
var _gulls: MultiMesh
## How many times faster the gulls fly than those of the painted bay.
var gull_pace := 6.0
## How far the sky has gone along with the camera, in pixels. Zero pins the sun,
## the clouds and the stars to the map.
var sky_shift := 0.0
## Rows by which the gulls fly higher than over the harbor.
var gull_rise := 0.0
## Width of the location in units of the bay.
var _width := 96.0
var _cloud_paint: ShaderMaterial
var _puffs: MultiMesh
var _smoke: MultiMesh
var _puff_count := 0
var _smoke_count := 0
var _rings: Array[MeshInstance3D] = []
var _plumb: MeshInstance3D
var _still_magnet: Node3D
var _halo: MeshInstance3D
var _wheel: MeshInstance3D
var _wheel_turn := 0.0
var _sea: MeshInstance3D
var _sea_paint: ShaderMaterial
var _sky_paint: ShaderMaterial
## Nodes that show each crowd, and everything seen only above the water.
var _hosts: Dictionary = {}
var _heaven: Array[Node3D] = []
var _wall: ShaderMaterial
var _sun: MeshInstance3D
var _moon: MeshInstance3D
var _last := -1.0
var _step := 0.0

func build(renderer: Node2D, state: State, camera: Camera3D) -> void:
	_renderer=renderer
	_state=state
	_camera=camera
	_solid=_object({})
	for kind in range(Catalog.COUNT):
		var mesh:=Models.find(kind)
		var pose:=Models.rest_pose(kind)
		var low:=INF
		var points: PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for point in points: low=minf(low,(pose*point).y)
		_find_meshes.append(mesh)
		_rest_basis.append(pose)
		_rest_drop.append(-low)
	_chest_paint=_object({"grime":.8})
	_chest=_piece(Models.chest(),_chest_paint)
	_chain=_piece(Models.chain(),_solid)
	for slim in [false,true]:
		var count:=0
		for group in range(_renderer.FISH_GROUP_MEMBERS.size()):
			if (group in STOUT_SCHOOLS)!=slim: count+=_renderer.FISH_GROUP_MEMBERS[group]
		_schools.append(_crowd(Models.fish(slim),_object({"swim":.13,"grime":.35}),count,true))
	_shoals.setup(state,_renderer.FISH_GROUP_MEMBERS,STOUT_SCHOOLS)
	var shell:=Models.crab()
	for i in range(CRABS.size()): _crabs.append(_piece(shell,_solid))
	var ball:=SphereMesh.new()
	ball.radius=1.0
	ball.height=2.0
	ball.radial_segments=10
	ball.rings=6
	_puffs=_crowd(ball,_paint(PUFF),PUFFS,false)
	var soft:=_paint(PUFF)
	soft.set_shader_parameter("sharp",0.0)
	_smoke=_crowd(ball,soft,14,false)
	for i in range(3):
		var ring:=_piece(Shapes._ring(1.0,.045),_paint(RING),false)
		_rings.append(ring)
	_plumb=_piece(Models.plumb(),_object({"grime":.2,"drown":0.0}),false)
	_halo=_piece(Shapes._ring(.85,.07),_paint(RING),false)
	_wheel=_piece(Models.hand_wheel(),_object({"grime":.6,"drown":0.0}))
	_build_weather()
	_heaven.append(_hosts[_smoke])
	_build_far_water()

## Sea, sky, clouds and gulls: everything both open locations share.
func _build_weather(width: float = 96.0) -> void:
	_width=width
	_gulls=_crowd(Models.gull(),_object({"flap":.55,"grime":0.0,"drown":0.0}),GULLS,false)
	_build_sea(width)
	_build_sky()

func _paint(shader: Shader) -> ShaderMaterial:
	var paint:=ShaderMaterial.new()
	paint.shader=shader
	if shader in [OBJECT,SEA,SKY,CLOUD]: _clocks.append(paint)
	return paint

func _object(settings: Dictionary) -> ShaderMaterial:
	var paint:=_paint(OBJECT)
	for key in settings: paint.set_shader_parameter(key,settings[key])
	return paint

func _piece(mesh: Mesh, paint: Material, shadow: bool=true) -> MeshInstance3D:
	var piece:=MeshInstance3D.new()
	piece.mesh=mesh
	piece.material_override=paint
	if not shadow: piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	return piece

func _crowd(mesh: Mesh, paint: Material, count: int, shadow: bool) -> MultiMesh:
	var crowd:=MultiMesh.new()
	crowd.transform_format=MultiMesh.TRANSFORM_3D
	crowd.use_colors=true
	crowd.use_custom_data=true
	crowd.mesh=mesh
	crowd.instance_count=count
	# The crowd is always near the camera; one fixed box spares a recount.
	crowd.custom_aabb=AABB(Vector3(-200,-80,-1400),Vector3(500,400,1420))
	for i in range(count): crowd.set_instance_color(i,Color.WHITE)
	var host:=MultiMeshInstance3D.new()
	host.multimesh=crowd
	host.material_override=paint
	if not shadow: host.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(host)
	_hosts[crowd]=host
	return crowd

func _build_sea(width: float) -> void:
	_sea_paint=_paint(SEA)
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns:=ceili((width + 16.0) * 230.0 / 112.0)
	var depths:=[.0,-.35,-.8,-1.4,-2.1,-3.0,-4.1,-5.4,-7.0,-9.0,-11.5,-14.5,-18.0,-22.0,-26.0]
	# The first row hangs below the edge: the glassy lip of the cut sea.
	for row in range(depths.size()+1):
		for i in range(columns+1):
			tool.set_uv(Vector2(0,1.0 if row==0 else 0.0))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(-8.0+(width+16.0)*i/columns,-.46 if row==0 else 0.0,depths[maxi(0,row-1)]))
	var wide:=columns+1
	for row in range(depths.size()):
		for i in range(columns):
			var a:=row*wide+i
			for index in [a,a+wide,a+1,a+1,a+wide,a+wide+1]: tool.add_index(index)
	_sea=_piece(tool.commit(),_sea_paint,false)
	_sea.position=Vector3(0,SEA_TOP,0)

func _build_sky() -> void:
	_sky_paint=_paint(SKY)
	var sheet:=QuadMesh.new()
	sheet.size=Vector2(6000,3000)
	var sky:=_piece(sheet,_sky_paint,false)
	sky.position=Vector3(50,0,-1550)
	var ball:=SphereMesh.new()
	ball.radius=1.0
	ball.height=2.0
	ball.radial_segments=40
	ball.rings=20
	_sun=_piece(ball,_paint(ORB),false)
	var stone:=_paint(ORB)
	stone.set_shader_parameter("is_moon",true)
	_moon=_piece(ball,stone,false)
	_heaven=[sky,_hosts[_gulls]]
	_cloud_paint=_paint(CLOUD)
	_cloud_paint.set_shader_parameter("billows",_billows())
	var veil:=QuadMesh.new()
	veil.size=Vector2(maxf(3400.0,_width*13.0+800.0),1700)
	var clouds:=_piece(veil,_cloud_paint,false)
	# It ends at the horizon, so a dive never pays for it.
	clouds.position=Vector3(_width*.5,829,-700)
	_heaven.append(clouds)

## Seamless cloudy noise, the raw matter of every cloud.
func _billows() -> Texture2D:
	var noise:=FastNoiseLite.new()
	noise.seed=41
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency=.012
	noise.fractal_octaves=5
	noise.fractal_gain=.52
	return ImageTexture.create_from_image(noise.get_seamless_image(384,384))

## Open sea behind the whole bed: it closes the gaps between far slopes.
func _build_far_water() -> void:
	var paint:=_paint(preload("res://scripts/bay_3d_surface.gdshader"))
	var sheet:=QuadMesh.new()
	sheet.size=Vector2(900,90)
	var wall:=_piece(sheet,paint,false)
	wall.position=Vector3(48,-45.6,-92)
	_wall=paint

## The point at this depth that covers a given pixel of the flat game.
func at(px: Vector2, z: float) -> Vector3:
	var flat:=Vector2(px.x*PX,(State.SURFACE-px.y)*PX)
	var eye:=_camera.position
	var k:=(eye.z-z)/eye.z
	return Vector3(eye.x+(flat.x-eye.x)*k,eye.y+(flat.y-eye.y)*k,z)

## How much larger a thing must be there to keep its size on the screen.
func grow(z: float) -> float:
	return (_camera.position.z-z)/_camera.position.z

## The title screen looks at the same harbor through its own camera: no catch,
## no aim, only scenery and the magnet at rest under the crane.
func present_title(view: Rect2, camera: Camera3D, phase: float, now: float, swing: float) -> void:
	var usual:=_camera
	_camera=camera
	_start(now)
	for item in _finds+_crabs+_rings+[_chest,_chain,_plumb,_halo]: item.hide()
	_present_fish(view)
	for thing in _heaven: thing.show()
	_present_sky(phase,now)
	_present_smoke(now)
	_sea.show()
	_puffs.visible_instance_count=0
	_smoke.visible_instance_count=_smoke_count
	_wheel.transform=Transform3D(Basis(Vector3.BACK,_wheel_turn),at(Vector2(101.5,74.0),1.05))
	_hang_magnet(swing)
	_camera=usual

func _hang_magnet(swing: float) -> void:
	if _still_magnet==null:
		_still_magnet=Node3D.new()
		add_child(_still_magnet)
		var model:=(load(Magnet3D.MODEL_PATH) as PackedScene).instantiate() as Node3D
		Vessel3D.dress(model)
		model.position.y=-CABLE-Magnet3D.EYE.y
		_still_magnet.add_child(model)
		var rope:=CylinderMesh.new()
		rope.top_radius=.05
		rope.bottom_radius=.05
		rope.height=CABLE
		var hemp:=StandardMaterial3D.new()
		hemp.albedo_color=Color("4a4d4c")
		var line:=_piece(rope,hemp,false)
		line.reparent(_still_magnet,false)
		line.position=Vector3(0,-CABLE*.5,0)
	_still_magnet.show()
	_still_magnet.transform=Transform3D(Basis(Vector3.BACK,swing),at(PULLEY,0.0))

func _start(now: float) -> void:
	_step=clampf(now-_last,0.0,.1) if _last>=0.0 else 0.0
	_last=now
	for paint in _clocks: paint.set_shader_parameter("sea_time",now)
	_sky_paint.set_shader_parameter("eye",_camera.position)
	_cloud_paint.set_shader_parameter("eye",_camera.position)
	_wall.set_shader_parameter("eye",_camera.position)
	_puff_count=0
	_smoke_count=0

func present(view: Rect2, phase: float) -> void:
	var now:=_state.phase
	_start(now)
	if _still_magnet!=null: _still_magnet.hide()
	var above:=view.position.y<State.SURFACE+20.0
	_present_finds(view)
	_present_chest()
	_present_fish(view)
	_present_crabs(view)
	for thing in _heaven: thing.visible=above
	if above:
		_present_sky(phase,now)
		_present_smoke(now)
	else:
		_sun.hide()
		_moon.hide()
	_present_bubbles(view)
	_present_action(now)
	_sea.visible=above and _camera.position.y>.45
	_puffs.visible_instance_count=_puff_count
	_smoke.visible_instance_count=_smoke_count

# --- Finds ------------------------------------------------------------------
func _present_finds(view: Rect2) -> void:
	var water:=_state.water
	var near:=view.grow(44.0)
	while _finds.size()<water.sites.size():
		var find:=_piece(_find_meshes[0],_solid)
		_finds.append(find)
	for i in range(_finds.size()):
		var item:=_finds[i]
		var held:=_state.carry.find(i)
		if i>=water.sites.size() or (held<0 and water.visibility(i)<=.01):
			item.hide()
			continue
		if held<0 and water.sites[i].stage==State.WaterStock.Stage.LOOSE and not near.has_point(water.sites[i].anchor):
			# A resting find off the screen needs neither a pose nor a place.
			item.hide()
			continue
		var kind: int=water.kind(i)
		if item.mesh!=_find_meshes[kind]: item.mesh=_find_meshes[kind]
		if held>=0:
			_present_held(item,i,held,kind)
			continue
		var spot: Vector2=_state._item_pos(i)
		item.visible=near.has_point(spot)
		if not item.visible: continue
		var size: float=FIND_SIZE*lerpf(.15,1.0,water.visibility(i))*grow(FIND_DEPTH)
		if water.is_grounded(i):
			var slope:=atan2(float(_state._bed(spot.x-6.0)-_state._bed(spot.x+6.0)),12.0)
			var lying:=Basis(Vector3.BACK,slope)*Basis(Vector3.UP,_seed(i,kind)*1.4-.7)*_rest_basis[kind]
			var place:=at(spot,FIND_DEPTH)
			# It touches the sand with its lowest point, never hovering above it.
			var sand:=at(Vector2(spot.x,_state._bed(spot.x)),FIND_DEPTH).y+_rest_drop[kind]*size*cos(slope)-.06
			place.y=clampf(sand,place.y-.8,place.y+.8)
			item.transform=Transform3D(lying.scaled(Vector3.ONE*size),place)
		else:
			item.transform=Transform3D(_tumble(i,kind,water.elapsed).scaled(Vector3.ONE*size),at(spot,FIND_DEPTH))

func _seed(site: int, kind: int) -> float:
	return fposmod(sin(float(site)*25.731+float(kind)*47.119+2.0)*23984.36,1.0)

## The same slow drifting turn as before, only without steps between frames.
func _tumble(site: int, kind: int, elapsed: float) -> Basis:
	var seed:=_seed(site,kind)
	var direction:=-1.0 if seed<.5 else 1.0
	var wobble:=.095*sin(elapsed*.31+seed*TAU)+.046*sin(elapsed*.17+seed*TAU*2.1)
	return Shapes.tumble(seed+direction*(elapsed/_renderer.mesh_period(kind,site)+wobble),kind)

func _present_held(item: MeshInstance3D, site: int, slot: int, kind: int) -> void:
	item.show()
	var handoff:=1.0
	if _state.mode==State.DIVING and _state.lifting and _state.hook.y<State.SURFACE:
		handoff=smoothstep(0.0,12.0,_state.hook.distance_to(_state.home_anchor))
	if _state.mode==State.SNAPPED: handoff=0.0
	item.visible=handoff>.02
	if not item.visible: return
	var z:=.9+.35*(slot%3)
	var age: float=maxf(0.0,_state.phase-float(_state.caught_at.get(site,_state.phase)))
	var size:=lerpf(FIND_SIZE,CARRIED_SIZE,smoothstep(0.0,.24,age))*grow(z)*handoff
	var turn:=Basis(Vector3.BACK,deg_to_rad(-_state.tilt)*.5)*_tumble(site,kind,_renderer._held_time(site))
	item.transform=Transform3D(turn.scaled(Vector3.ONE*size),at(_renderer._attachment(site,slot),z))

func _present_chest() -> void:
	var shown: bool=not _state.treasure_recovered or _state.treasure_on_dock()
	_chest.visible=shown
	_chain.visible=shown and _state.treasure_attached and _state.phase-_state.treasure_attach_time>=.10
	if not shown: return
	var spot:=_state.treasure_pose()
	var z:=2.3 if _state.treasure_recovered else .9
	var turn:=Basis(Vector3.BACK,-_state.treasure_rotation())
	var yaw:=.42+(.28*sin(_state.phase*1.3) if _state.treasure_attached else 0.0)
	_chest.transform=Transform3D((turn*Basis(Vector3.RIGHT,.10)*Basis(Vector3.UP,yaw)).scaled(Vector3.ONE*grow(z)),at(spot,z))
	var flash:=0.0
	if _state.treasure_attached: flash=maxf(0.0,1.0-(_state.phase-_state.treasure_attach_time)/.6)*.48
	_chest_paint.set_shader_parameter("flash",Color(1.0,.86,.55,flash))
	if _chain.visible:
		var top:=at(_state.hook+_state.cargo_attachment_offset,z)
		var bottom:=at(spot+Vector2(0,-9).rotated(_state.treasure_rotation()),z)
		_stretch(_chain,top,bottom)

func _stretch(link: MeshInstance3D, top: Vector3, bottom: Vector3) -> void:
	var along:=top-bottom
	var angle:=atan2(-along.x,along.y)
	link.transform=Transform3D(Basis(Vector3.BACK,angle)*Basis.from_scale(Vector3(1.0,maxf(.05,along.length()),1.0)),(top+bottom)*.5)

# --- Animals ----------------------------------------------------------------
func _present_fish(view: Rect2) -> void:
	# The same moment may be drawn twice; then no time has passed for them.
	_shoals.advance(_step)
	var filled:=[0,0]
	var near:=view.grow(40.0)
	for fish in _shoals.all:
		var kind:=0 if fish.stout else 1
		var index: int=filled[kind]
		filled[kind]+=1
		var spot:=Vector2(fish.at.x,fish.at.y)
		if not near.has_point(spot):
			_schools[kind].set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE*.001),Vector3(0,-90,0)))
			continue
		var z:=fish.at.z/Schools.DEPTH
		var turn:=Basis(Vector3.UP,fish.yaw)*Basis(Vector3.BACK,fish.pitch)*Basis(Vector3.RIGHT,fish.spin*.10)
		_schools[kind].set_instance_transform(index,Transform3D(turn.scaled(Vector3.ONE*FISH_LENGTH[kind]*fish.size*grow(z)),at(spot,z)))
		_schools[kind].set_instance_custom_data(index,Color(fish.beat,fish.effort,fish.spin*.20,0))

func _present_crabs(view: Rect2) -> void:
	for i in range(_crabs.size()):
		var crab:=_crabs[i]
		var route: Vector2=CRABS[i]
		# Walk, wait at the end, walk back: the sine is cut flat at both sides.
		var beat:=_state.phase*.16+i*2.1
		var u:=clampf(sin(beat)*1.9,-1.0,1.0)*.5+.5
		var walking:=absf(sin(beat)*1.9)<1.0
		var x:=lerpf(route.x,route.y,smoothstep(0.0,1.0,u))
		var ground:=Vector2(x,_state._bed(x))
		crab.visible=view.grow(20.0).has_point(ground)
		if not crab.visible: continue
		var z:=1.5
		var slope:=atan2(float(_state._bed(x-5.0)-_state._bed(x+5.0)),10.0)
		var jig:=sin(_state.phase*13.0)*.07 if walking else sin(_state.phase*1.7+i)*.02
		var place:=at(ground,z)
		place.y+=.26+absf(jig)*.6
		crab.transform=Transform3D((Basis(Vector3.BACK,slope+jig)*Basis(Vector3.UP,.25*sin(_state.phase*.4+i))).scaled(Vector3.ONE*.92),place)

# --- Sky --------------------------------------------------------------------
## The clock of whichever location is open now.
func day_clock() -> Node2D:
	return _renderer.surface_view.get_node("DayNightCycle")

func _present_sky(phase: float, now: float) -> void:
	var clock=day_clock()
	var altitude:=sin(TAU*phase)
	var day:=smoothstep(-.16,.30,altitude)
	var dusk:=1.0-smoothstep(0.0,.26,absf(altitude))
	var tint: Color=clock.sky.self_modulate
	var sun_fade: float=clock.sun.self_modulate.a
	var moon_fade: float=clock.moon.self_modulate.a
	var along:=Vector2(sky_shift,0)
	_orb(_sun,clock.sun.position+along,13.5,sun_fade)
	_orb(_moon,clock.moon.position+along,9.5,moon_fade)
	_sky_paint.set_shader_parameter("shift",sky_shift)
	_cloud_paint.set_shader_parameter("shift",sky_shift)
	# It only rocks a little: the same lit face always looks at the bay.
	_moon.rotation.y=.22*sin(now*.01)
	_sky_paint.set_shader_parameter("tint",tint)
	_sky_paint.set_shader_parameter("stars",clock.stars.self_modulate.a)
	_sky_paint.set_shader_parameter("sun_at",clock.sun.position)
	_sky_paint.set_shader_parameter("moon_at",clock.moon.position)
	_sky_paint.set_shader_parameter("sun",sun_fade)
	_sky_paint.set_shader_parameter("moon",moon_fade)
	var by_sun:=sun_fade>=moon_fade
	_cloud_paint.set_shader_parameter("tint",tint.lerp(Color(1.0,.80,.70),dusk*.35))
	_cloud_paint.set_shader_parameter("light_at",clock.sun.position if by_sun else clock.moon.position)
	_cloud_paint.set_shader_parameter("glow",sun_fade if by_sun else moon_fade*.25)
	_present_gulls(now)
	# The lane of light on the sea lies under whichever body is up.
	var lane:=Color("ffcf94",sun_fade*.85)
	var lane_x: float=(clock.sun.position.x+sky_shift)*PX
	if moon_fade>sun_fade:
		lane=Color("b5d3ee",moon_fade*.55)
		lane_x=(clock.moon.position.x+sky_shift)*PX
	for paint in [_sea_paint]+_far_water:
		paint.set_shader_parameter("light_x",lane_x)
		paint.set_shader_parameter("light_ink",lane)
	var waves:=clampf(_renderer.амплітуда_хвиль/1.2,0.0,2.5) if _renderer.кількість_хвиль>0 else 0.0
	_sea_paint.set_shader_parameter("strength",waves)

## Half of the gulls cross the bay one way, half the other. Each has its own
## pace and height; strokes swell and fade into a glide without a jolt.
func _present_gulls(now: float) -> void:
	var sky:=_width/PX
	var span:=sky+2.0*GULL_MARGIN
	for i in range(GULLS):
		var way:=1.0 if i%2==0 else -1.0
		var pace:=3.5*gull_pace*(.82+.09*float((i*5+1)%6))
		var along:=fposmod(span*(i*.382+.16)+now*pace,span)-GULL_MARGIN
		var x:=(along if way>0.0 else sky-along)+sky_shift*.5
		var slow:=now*.23+i*1.7
		var quick:=now*.41+i*2.9
		var climb:=(5.0*.23*cos(slow)+2.0*.41*cos(quick))/pace
		var effort:=lerpf(.10,1.0,smoothstep(-.45,.75,sin(now*.52+i*1.9)+.4*sin(now*.21+i*2.6)))
		# Kept small on purpose: big numbers lose their precision on the way to the GPU.
		var beat:=fposmod(now*(5.6+i*.33)+i*2.0,TAU)
		var y: float=GULL_HEIGHTS[i]-gull_rise+5.0*sin(slow)+2.0*sin(quick)+.45*effort*sin(beat)
		var z:=-14.0-5.0*i
		var turn:=Basis(Vector3.UP,(0.0 if way>0.0 else PI)-way*(.50+.10*sin(now*.17+i*2.0)))
		turn*=Basis(Vector3.BACK,-atan(climb))*Basis(Vector3.RIGHT,way*(.28+.10*sin(now*.31+i)))
		_gulls.set_instance_transform(i,Transform3D(turn.scaled(Vector3.ONE*.78*grow(z)),at(Vector2(x,y),z)))
		_gulls.set_instance_custom_data(i,Color(beat,effort,.16*(1.0-effort),0))

## Materials of the far flat sea, owned by the bay itself.
var _far_water: Array = []
func share_water(paints: Array) -> void:
	_far_water=paints

## On the pier only the scenery moves; during a dive the catch follows the hook.
func at_rest() -> bool:
	return _state.mode==State.SURFACE_AIM

func set_air(air: Color) -> void:
	_sea_paint.set_shader_parameter("air",air)

func _orb(orb: MeshInstance3D, spot: Vector2, radius: float, fade: float) -> void:
	orb.visible=fade>.004
	if not orb.visible: return
	var z:=-1380.0
	orb.position=at(spot,z)
	orb.scale=Vector3.ONE*radius*PX*grow(z)
	(orb.material_override as ShaderMaterial).set_shader_parameter("fade",fade)

func _present_smoke(now: float) -> void:
	for i in range(12):
		var q:=fposmod(now*.11+float(i)/12.0,1.0)
		var spot: Vector2=Vector2(35,40)+Vector2(q*(17.0+q*11.0)+sin(now*.40+q*5.7)*q*3.0,-q*31.0)
		var ink:=Color("c9bdc4",smoothstep(0.0,.12,q)*pow(1.0-q,1.4)*.42)
		_smoke.set_instance_transform(_smoke_count,Transform3D(Basis.from_scale(Vector3.ONE*(.16+.62*q)),at(spot,.3)))
		_smoke.set_instance_color(_smoke_count,ink)
		_smoke.set_instance_custom_data(_smoke_count,CLEAR)
		_smoke_count+=1

# --- Small effects ----------------------------------------------------------
func _puff(px: Vector2, z: float, radius: float, ink: Color, hollow: float=0.0) -> void:
	if _puff_count>=PUFFS or ink.a<.01: return
	_puffs.set_instance_transform(_puff_count,Transform3D(Basis.from_scale(Vector3.ONE*radius*PX*grow(z)),at(px,z)))
	_puffs.set_instance_color(_puff_count,ink)
	_puffs.set_instance_custom_data(_puff_count,Color(hollow,0,0,0))
	_puff_count+=1

func _present_bubbles(view: Rect2) -> void:
	var now:=_state.phase
	var near:=view.grow(20.0)
	var open: Array[bool]=[]
	for vent: int in _renderer.VENTS: open.append(near.intersects(Rect2(vent-16,_state._bed(vent)-122,48,124)))
	for i in range(_renderer.кількість_бульбашок):
		if not open[i%8]: continue
		var vent: int=_renderer.VENTS[i%8]
		var q: float=_renderer._vent_age(i,now)
		var root:=float(_state._bed(vent))
		var spot:=Vector2(vent+q*12.0+sin(now*1.25+i*1.7+q*6.0)*(1.0+q*4.0),root-6.0-q*(64+i%4*15))
		if not near.has_point(spot): continue
		_puff(spot,-.8+.5*(i%5),(.75+.42*(i%4))*(.6+.6*q),Color(.72,.93,.90,_renderer._vent_opacity(q)*.95),1.0)

func _present_action(now: float) -> void:
	var state:=_state
	var top:=State.SURFACE-1.5
	var snapped:=state.mode==State.SNAPPED
	if snapped and state.clock<.45:
		var t:=state.clock/.45
		for i in range(12):
			var way:=Vector2.from_angle(TAU*i/12.0+.16)
			_puff(state.abort_from+Vector2(0,-12)+way*(3.0+22.0*(1.0-pow(1.0-t,2.0))),1.2+sin(i*2.0),1.3*(1.0-t*.6),Color(1.0,.84,.60,1.0-t))
	# The wake of the magnet.
	if state.mode in [State.DESCENDING,State.DIVING] and (state.mode!=State.DIVING or state.vel.length()>18.0):
		for j in range(1,state.trail.size()):
			var spot: Vector2=state.trail[j]
			if spot.y>State.SURFACE+7.0 and spot.distance_to(state.hook)>6.0:
				var age:=float(j)/maxf(1.0,state.trail.size())
				_puff(spot+Vector2(sin(now*4.1+j)*2.5,-j*.6),.3*sin(j*2.3),1.55-age*.6,Color(.74,.94,.90,.85*(1.0-age)),1.0)
	if state.mode==State.DIVING and state.lifting and state.hook.y>State.SURFACE+8.0:
		for j in range(7):
			var u:=fposmod(now*1.6+j*.253,1.0)
			var spot:=state.hook+Vector2(sin(u*PI*1.3+j*1.6)*(1.0+u*6.0),8.0+u*15.0)
			if spot.y<state._bed(spot.x)-1: _puff(spot,.6*sin(j*1.9),1.4-u*.5,Color(.78,.95,.91,.9*(1.0-u)),1.0)
	_splash(top)
	if state.pickup_time>0.0 and not snapped:
		var q:=1.0-state.pickup_time/state.tuning.pickup_seconds
		for j in range(10):
			var a:=TAU*j/10.0+q*.9
			var radius:=6.0+13.0*sin(minf(1.0,q*1.9)*PI*.5)
			var spot:=state.pickup_pos.lerp(state.hook,.30*q)+Vector2(cos(a)*radius,sin(a)*radius*.45-3.0*q)
			_puff(spot,1.0+sin(a)*1.3,(1.25 if j%2 else .85)*(1.0-q*.7),Color(1.0,.92,.66,1.0-q*q))
	var aiming:=state.mode==State.SURFACE_AIM
	_plumb.visible=aiming
	_halo.visible=aiming
	if aiming:
		var x: float=state.aim_marker_x
		_plumb.transform=Transform3D(Basis(Vector3.UP,now*1.4)*Basis.from_scale(Vector3.ONE*.95),at(Vector2(x,top-3.0+sin(now*3.0)*1.4),.3))
		var pulse:=fposmod(now*.55,1.0)
		_ring(_halo,x,.75+pulse*.55,Color(1.0,.86,.60,.95*(1.0-pulse*.75)))
	# The winch turns with the line: out while sinking, in while reeling.
	if state.mode!=State.SURFACE_AIM: _wheel_turn+=_step*(7.0 if state.lifting else -5.0)
	_wheel.transform=Transform3D(Basis(Vector3.BACK,_wheel_turn),at(Vector2(101.5,74.0),1.05))

func _splash(top: float) -> void:
	var state:=_state
	var active:=state.splash_time>0.0
	for ring in _rings: ring.visible=false
	if not active: return
	var t: float=1.0-state.splash_time/state.tuning.splash_seconds
	var x:=state.splash_pos.x
	for i in range(3):
		var wait:=i*.16
		var u:=clampf((t-wait)/(1.0-wait),0.0,1.0)
		if u<=0.0 or u>=1.0: continue
		_rings[i].visible=true
		_ring(_rings[i],x,.35+u*(3.4-i*.8),Color(.90,.97,.92,.9*(1.0-u)*(1.0-i*.22)))
	# A crown of drops: each flies its own arc and falls back into the sea.
	for i in range(26):
		var n:=fposmod(sin(i*12.9898)*43758.5,1.0)
		var u:=t*(1.25+.55*n)
		if u>=1.0: continue
		var a:=TAU*i/26.0+n
		var spread:=(3.0+u*(9.0+11.0*n))
		_puff(Vector2(x+cos(a)*spread,top-(9.0+17.0*n)*sin(PI*u)),sin(a)*spread*.10,(.55+.95*n)*(1.0-u*.45),Color(.88,.97,.94,.95))
	for i in range(14):
		var n:=fposmod(sin(i*78.233)*23984.3,1.0)
		var u:=clampf(t*1.15,0.0,1.0)
		_puff(Vector2(x+(n-.5)*(7.0+16.0*u),State.SURFACE+4.0+u*(10.0+18.0*n)),(n-.5)*2.0,.8+1.3*n,Color(.80,.96,.92,(1.0-u)*.95),1.0)

func _ring(ring: MeshInstance3D, x: float, radius: float, ink: Color) -> void:
	ring.position=Vector3(at(Vector2(x,State.SURFACE),0.0).x,SEA_TOP+.12,0.0)
	ring.scale=Vector3(radius,1.0,radius)
	(ring.material_override as ShaderMaterial).set_shader_parameter("ink",ink)
