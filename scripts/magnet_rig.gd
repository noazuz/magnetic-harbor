extends Node2D
## Visible, editable magnet assembly. The controller owns game mode, input,
## collection, the collision/cable limiter and the timer; this node owns motion
## response and the continuous rope silhouette. Coordinates are world pixels.
const State = preload("res://scripts/dive_state.gd")
const Physics = preload("res://scripts/magnet_physics.gd")
const SMOOTH_CABLE_SHADER=preload("res://scripts/smooth_fishing_line.gdshader")
const Magnet3D = preload("res://scripts/magnet_3d_view.gd")
const PuckFrames := 19
const POSE_SUBSTEPS := 3
# Four coherent positional frames per native world pixel, only above water.
const SURFACE_MOTION_GRID := 4.0
const NEUTRAL_FRAME := 9
const HARBOR_PUCK := preload("res://art/magnet-rig-smooth-r41.png")
# The 24x26 native cells retain each original 22x24 endpoint with a 1px transparent safety margin.
const PUCK_OFFSET := Vector2(-11,-11)
const EYE_OFFSET := Vector2(0,-7)
# The physical eye stays at EYE_OFFSET. The original atlas eye cap is one
# native cell above it; the final two tilted poses move it one cell right/up.
const SEA_EYE_CAP := Vector2(0,-8)
const SEA_EYE_CAP_TILTED := Vector2(1,-9)
const SEA_EYE_CAP_TILT_FRAME := 17
const CARGO_OFFSET := Vector2(0,10)
const SWAY_FREQUENCY := 2.2
const SWAY_SPATIAL_PHASE := 5.0
const SUBMERGED_TINT_RANGE := 390.0
const VISUAL_BREAK_RECOIL := .65
const BREAK_PUCK_FADE_START := .58
const BREAK_PUCK_FADE_END := 1.45
const SPARE_FADE_START := 1.15
const BROKEN_ROPE_FADE_START := .40
const BROKEN_ROPE_FADE_END := 1.15
const LIFT_TENSION := .72
const CARGO_TENSION_PER_ITEM := .035

@export var параметри_магніту: Physics = preload("res://balance/magnet_physics.tres")
var physics: Physics:
	get: return параметри_магніту
	set(value): параметри_магніту=value
@onready var dock_cable: Line2D = $AboveWaterLine
@onready var underwater_cable: Line2D = $UnderwaterLine
@onready var pixel_cable: Node2D = $PixelLine
# Unchanged rounded path -> no new raster runs, even while subpixel sway continues.
# A run stores (world row, first occupied x, last occupied x), inclusive.
var _dry_points := PackedVector2Array()
var _wet_points_cached := PackedVector2Array()
var _dry_runs: Array[Vector3i] = []
var _wet_runs: Array[Vector3i] = []
var _legacy_dry_batch := PackedVector2Array()
var _legacy_wet_batch := PackedVector2Array()
# Historical raster tests still inspect these exact integer diagnostics.
# They are built on demand only; production never rasterizes a rope row.
var _dry_batch:PackedVector2Array:
	get:
		_ensure_legacy_diagnostics()
		return _legacy_dry_batch
var _wet_batch:PackedVector2Array:
	get:
		_ensure_legacy_diagnostics()
		return _legacy_wet_batch
var _diagnostic_state:State
var _diagnostic_path:=PackedVector2Array()
var _diagnostic_dirty:=false
var _surface_controls:=PackedVector2Array()
var _surface_runs:Array[Vector3i]=[]
var _surface_width:=0
var _smooth_points:=PackedVector2Array()
var _smooth_width:=.86
var _smooth_dry:=Color.TRANSPARENT
var _smooth_wet:=Color.TRANSPARENT
var _smooth_material:ShaderMaterial
var _smooth_mask_profile:Resource
var _smooth_mask_source:Texture2D
var _dry_width := 0
var _wet_width := 0
var _dry_ink := Color.TRANSPARENT
var _wet_ink := Color.TRANSPARENT
var _legacy_clip:=Rect2i()
var _last_clip:Rect2i:
	get:
		_ensure_legacy_diagnostics()
		return _legacy_clip
# Pixels inside the actual painted hull/eye silhouette, including its hollow
# center. Cached once from the same texture used by the Sprite2D.
var _sea_pose_cover: Array[Array] = []
var _last_magnet_cover: Array[Vector3i] = []
var _last_terrain: Resource
var _route_profile: Resource
var _route_levels := PackedFloat32Array()
var _route_spans := PackedVector2Array()
var _route_margin := -1.0
# Narrowest water between the surface and each level, for open-water casts.
var _route_open := PackedVector2Array()
const ROUTE_OPEN_SLACK := 6.0
var _foreground_profile: Resource
var _foreground_source: Texture2D
var _foreground_mask: Image
@onready var puck: Node2D = $Magnet
@onready var sprite: Sprite2D = $Magnet/Sprite
@onready var eye: Marker2D = $Magnet/Eyelet
@onready var cargo_anchor: Marker2D = $Magnet/CargoAttachment
@onready var water_contact: Marker2D = $WaterContact
@onready var winch: Marker2D = $Winch
@onready var spare: Sprite2D = $SpareMagnet
## Built on first use; the drawn magnet returns with the painted harbor.
var magnet_3d: Magnet3D
var _shows_3d := false
var tension := 0.0
var _last_visual_time := -1.0

func _ready() -> void:
	if physics==null or not physics.valid():
		push_warning("Некоректні параметри магніту. Використано безпечні типові значення.")
		physics=Physics.new()
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	dock_cable.width=physics.line_width
	underwater_cable.width=physics.line_width
	dock_cable.default_color=physics.dry_color
	# Retain the editable physical Line2Ds and their points, but paint a
	# single continuous antialiased stroke at actual canvas resolution.
	dock_cable.self_modulate.a=0.0
	underwater_cable.self_modulate.a=0.0
	_smooth_material=ShaderMaterial.new()
	_smooth_material.shader=SMOOTH_CABLE_SHADER
	_smooth_material.set_shader_parameter("water_y",float(State.SURFACE))
	_smooth_material.set_shader_parameter("clip_foreground",false)
	pixel_cable.material=_smooth_material
	pixel_cable.position=Vector2.ZERO
	pixel_cable.draw.connect(_draw_smooth_cable)
	_cache_sea_pose_cover()

## Velocity response. In lift mode the winch pulls along the tangent of the
## actual continuous crane cable; steering applies only a small sideways force.
## The controller remains responsible for collision, deadline and banking.
func step_motion(velocity: Vector2, horizontal: float, lifting: bool, cargo_count: int, delta: float, steering_speed: float, tuning: Resource, inward: Vector2=Vector2.UP, steer_fraction: float=1.0, sink_fast: bool=false, taut_outward: Vector2=Vector2.ZERO, reel_multiplier: float=1.0, cargo_drag_multiplier:float=1.0, sink_multiplier:float=1.0,current:float=0.0) -> Vector2:
	if delta<=0.0:
		return velocity
	var axis := clampf(horizontal,-1.0,1.0)
	var effective_load:=float(cargo_count)*clampf(cargo_drag_multiplier,0.0,1.0)
	var load_factor:=maxf(physics.minimum_loaded_speed,1.0-effective_load*physics.load_drag_per_item)
	var speed := maxf(steering_speed*physics.minimum_loaded_speed,steering_speed-effective_load*float(tuning.load_drag_per_find))
	# Currents alter the water-relative horizontal target, not cable payout.
	# Even the weakest loaded magnet retains at least 25% counter-current authority.
	var flow:=clampf(current,-speed*.75,speed*.75)
	if lifting:
		var pull := inward.normalized() if inward.length_squared()>0.00001 else Vector2.UP
		# Positive player input always steers to screen right. This force is
		# perpendicular to the line, never an opposing outward pulling force.
		var lateral := Vector2(-pull.y,pull.x)
		if lateral.x<0.0:
			lateral=-lateral
		var target := pull*physics.lift_speed*reel_multiplier*load_factor+lateral*(axis*speed*physics.reel_side_fraction+flow*.28)*clampf(steer_fraction,0.0,1.0)
		return velocity.lerp(target,1.0-exp(-physics.lift_response*delta))
	var target_y := float(tuning.sink_speed)*(1.0-physics.buoyancy_fraction)*load_factor
	var vertical_response := float(tuning.sink_response)
	# S is deliberate extra downward thrust. Space took the early lift branch above.
	# On release the normal water drag eases back to the passive sinking speed.
	if sink_fast:
		target_y += physics.sink_boost_speed * load_factor * maxf(1.0,sink_multiplier)
		vertical_response += physics.sink_boost_response
	var response := float(tuning.steering_response) if absf(axis)>physics.MIN_AXIS else float(tuning.braking_response)
	# At a fully extended shore line, solve the *requested* motion on its
	# tangent before damping. Otherwise horizontal braking fights the
	# inevitable inward component of gravity and almost pins the magnet.
	var target := Vector2(axis*speed+flow,target_y)
	if taut_outward.length_squared()>.00001 and target.dot(taut_outward)>0.0:
		var outward := taut_outward.normalized()
		target -= outward*target.dot(outward)
		# Tangential gravity keeps the suspended magnet swinging toward
		# the lowest point. A small deliberate steering force may oppose
		# the swing, but downward thrust itself cannot create a rigid stop.
		var gravity := Vector2.DOWN*target_y
		gravity -= outward*gravity.dot(outward)
		var steer := Vector2.RIGHT*(axis*speed*physics.reel_side_fraction+flow*.55)
		steer -= outward*steer.dot(outward)
		target=gravity+steer
		var tangent_velocity := velocity-outward*maxf(0.0,velocity.dot(outward))
		return tangent_velocity.lerp(target,1.0-exp(-vertical_response*delta))
	return Vector2(
		lerpf(velocity.x,axis*speed+flow,1.0-exp(-response*delta)),
		lerpf(velocity.y,target_y,1.0-exp(-vertical_response*delta))
	)

func tension_for(state: State,lifting: bool) -> float:
	var paid_out := state.paid_line_limit()
	var used := state.hook.distance_to(state.pulley_anchor)/paid_out
	var extension := smoothstep(physics.tension_start,1.0,used)
	var motion_load := clampf(absf(state.vel.x)/maxf(state.steering_speed,1.0),0.0,1.0)*.24
	var loaded_tension := minf(.18,float(state.cargo_count())*CARGO_TENSION_PER_ITEM)
	return clampf(maxf(extension,LIFT_TENSION if lifting else 0.0)+motion_load+loaded_tension,0.0,1.0)

func _curve(a: Vector2,b: Vector2,slack: float,wave: float,now: float,first: int=0) -> PackedVector2Array:
	var points := PackedVector2Array()
	var segments := physics.rope_segments
	points.resize(segments+1-first)
	for i in range(first,segments+1):
		var u := float(i)/float(segments)
		var envelope := sin(PI*u)
		var sway := sin(now*SWAY_FREQUENCY-u*SWAY_SPATIAL_PHASE)*wave*envelope
		points[i-first]=a.lerp(b,u)+Vector2(sway,slack*envelope)
	return points

## The full line uses one path from the crane to the magnet's actual eye.
## The intersection with the water plane is presentation only: no float or pivot.
func _rope_points(start: Vector2,finish: Vector2,now: float,first: int=0) -> PackedVector2Array:
	var distance := start.distance_to(finish)
	var raw_slack := minf(physics.max_slack,absf(finish.x-start.x)*.050)
	var slack := minf(raw_slack,distance*.14)*(1.0-tension*.97)
	if finish.y<=State.SURFACE:
		slack = minf(slack,maxf(0.0,(State.SURFACE-maxf(start.y,finish.y))*.75))
	var wave := minf(physics.sway_amplitude,distance*.10)*(1.0-tension*.85)
	return _curve(start,finish,slack,wave,now,first)

func rope_path_for(state: State) -> PackedVector2Array:
	return _rope_points(state.pulley_anchor,state.hook+eye.position,state.phase)

func rope_length_for(state: State) -> float:
	var points := rope_path_for(state)
	var length := 0.0
	for i in range(1,points.size()):
		length+=points[i].distance_to(points[i-1])
	return length

func inward_rope_tangent(state: State) -> Vector2:
	_approach_tension(tension_for(state,state.lifting),state.phase)
	var radial := (state.home_anchor-state.hook).normalized()
	if state.cave_line.active(): return (state.cave_line.pull_point(state.tuning.puck_radius)-state.hook).normalized()
	if state.is_open_sea():
		var ledge := _ledge_above(state)
		if ledge!=Vector2.INF: return (ledge-state.hook).normalized()
	if physics.rope_segments<1: return radial
	# Only the last segment, at the eye, decides the direction of the pull.
	var end := _rope_points(state.pulley_anchor,state.hook+eye.position,state.phase,physics.rope_segments-1)
	var inward := (end[0]-end[1]).normalized()
	# The magnet eye is offset from its center: blend to the true home position
	# on the last part so the hook docks, rather than being pulled above it.
	var blend := smoothstep(physics.bank_contact_radius*2.0,physics.mooring_radius*3.0,state.hook.distance_to(state.home_anchor))
	var direction := radial.lerp(inward,blend).normalized()
	if direction.dot(radial)<.35: direction=radial
	return direction

## Lays the line through the passages behind the magnet.
func thread_labyrinth(state: State) -> void:
	if state.cave_line.labyrinth==null: return
	var from := state.pulley_anchor
	if state.cave_line.active():
		_sea_route_levels(state)
		from=_taut_sea_path(state,state.pulley_anchor,state.cave_line.bends[0])[-2]
	state.cave_line.follow(state,from)

## The nearest edge over which the line bends on its way up, or INF. The broad
## terraces of the open sea would otherwise hold a magnet pulled straight home.
func _ledge_above(state: State) -> Vector2:
	if state.collision_region==null or state.hook.y<=State.SURFACE: return Vector2.INF
	_sea_route_levels(state)
	if _in_open_water(PackedVector2Array([state.pulley_anchor,state.hook]),state.hook.y): return Vector2.INF
	var path := _taut_sea_path(state,state.pulley_anchor,state.hook)
	return path[-2] if path.size()>2 else Vector2.INF

func _split_at_water(points: PackedVector2Array) -> void:
	var dry := PackedVector2Array()
	var wet := PackedVector2Array()
	water_contact.position=points[0] if not points.is_empty() else Vector2.ZERO
	for i in range(points.size()):
		var now := points[i]
		if i>0:
			var prior := points[i-1]
			if prior.y<=State.SURFACE and now.y>State.SURFACE:
				var crossing := prior.lerp(now,(State.SURFACE-prior.y)/(now.y-prior.y))
				dry.append(crossing)
				wet.append(crossing)
				water_contact.position=crossing
		if now.y<=State.SURFACE: dry.append(now)
		else: wet.append(now)
	dock_cable.points=dry
	underwater_cable.points=wet
	underwater_cable.visible=wet.size()>=2

func cargo_attachment_offset() -> Vector2:
	return cargo_anchor.position

func eye_attachment_offset() -> Vector2:
	return eye.position

func _approach_tension(target: float, now: float) -> void:
	if _last_visual_time<0.0 or now<_last_visual_time:
		tension=target
	else:
		var elapsed := now-_last_visual_time
		tension=lerpf(tension,target,1.0-exp(-physics.tension_response*elapsed))
	_last_visual_time=now

func _cache_sea_pose_cover() -> void:
	var atlas := HARBOR_PUCK.get_image()
	if atlas.is_compressed(): atlas.decompress()
	var cell_width := atlas.get_width() / PuckFrames
	_sea_pose_cover.clear()
	for pose in range(PuckFrames):
		var rows: Array[Vector3i] = []
		for y in range(atlas.get_height()):
			var left := cell_width
			var right := -1
			for x in range(cell_width):
				if atlas.get_pixel(pose*cell_width+x,y).a > .5:
					left = mini(left,x)
					right = x
			if right >= left: rows.append(Vector3i(y,left,right))
		_sea_pose_cover.append(rows)

func _magnet_cover(state: State) -> Array[Vector3i]:
	var cover: Array[Vector3i] = []
	if not state.is_ocean_region() or state.mode==State.SNAPPED or not puck.visible:
		return cover
	var origin := Vector2i((puck.position+sprite.position).round())
	for row: Vector3i in _sea_pose_cover[sprite.frame]:
		cover.append(row+Vector3i(origin.y,origin.x,origin.x))
	return cover

## Actual visual presentation: small float-control polyline, no pixel
## snapping/raster runs, no CPU texture readback or viewport-sized upload.
func _present_smooth_cable(state:State,physical_path:PackedVector2Array,display_path:PackedVector2Array)->void:
	var points:=display_path if not display_path.is_empty() else physical_path
	var width:=clampf(physics.line_width*.86,.55,3.0)
	var dry:=dock_cable.default_color
	dry.a*=dock_cable.modulate.a
	var wet:=underwater_cable.default_color
	wet.a*=underwater_cable.modulate.a
	var profile:=state.collision_region
	var mask:Texture2D
	if profile!=null and "rope_foreground_mask" in profile:
		mask=profile.get("rope_foreground_mask") as Texture2D
	if profile!=_smooth_mask_profile or mask!=_smooth_mask_source:
		# Historical CPU diagnostics must not inherit another region.
		if profile!=_foreground_profile:
			_foreground_profile=null
			_foreground_source=null
			_foreground_mask=null
		_smooth_mask_profile=profile
		_smooth_mask_source=mask
		var rock_only: bool = state.is_hunting_region() and state.renderer.wreck_3d.active
		_smooth_material.set_shader_parameter("rock_only", rock_only)
		_smooth_material.set_shader_parameter("clip_foreground",mask!=null and mask.get_size()==Vector2(state.world_extent()))
		if mask!=null:
			_smooth_material.set_shader_parameter("foreground_mask",mask)
			_smooth_material.set_shader_parameter("world_size",Vector2(state.world_extent()))
	if dry!=_smooth_dry:
		_smooth_dry=dry
		_smooth_material.set_shader_parameter("dry_ink",dry)
	if wet!=_smooth_wet:
		_smooth_wet=wet
		_smooth_material.set_shader_parameter("wet_ink",wet)
	# The whole nearest-filtered magnet and its cable share one quarter-pixel
	# pose above water. Four positional steps per native pixel add smooth
	# intermediate frames without bending, blending or rebuilding sprite art.
	# Once the cable enters water, keep the original continuous R83 renderer.
	var dry_only:=state.mode!=State.SNAPPED and points.size()>=2 and not _shows_3d
	if dry_only:
		for point in points:
			if point.y>State.SURFACE:
				dry_only=false
				break
	var surface_controls:=PackedVector2Array()
	if dry_only:
		var visual_hook:=(state.hook*SURFACE_MOTION_GRID).round()/SURFACE_MOTION_GRID
		sprite.position=PUCK_OFFSET+visual_hook-state.hook
		var start:=(state.pulley_anchor*SURFACE_MOTION_GRID).round()/SURFACE_MOTION_GRID
		var finish:=visual_hook+(painted_eye_cap(state.hook,sprite.frame)-state.hook.round())
		var distance:=start.distance_to(finish)
		var slack:=minf(minf(physics.max_slack,absf(finish.x-start.x)*.05),distance*.14)
		slack=minf(slack,maxf(0.0,(State.SURFACE-maxf(start.y,finish.y))*.75))
		var fine_curve:=_curve(start,finish,slack,0.0,0.0)
		for i in range(fine_curve.size()):
			fine_curve[i]*=SURFACE_MOTION_GRID
		surface_controls=_snapped_cable(fine_curve,true)
	var surface_width:=maxi(1,roundi(physics.line_width*SURFACE_MOTION_GRID))
	var surface_changed:=surface_controls!=_surface_controls or surface_width!=_surface_width
	if surface_changed:
		_surface_controls=surface_controls
		_surface_width=surface_width
		_surface_runs=_raster_runs_clipped(_surface_controls,_surface_width,Rect2i(Vector2i.ZERO,state.world_extent()*int(SURFACE_MOTION_GRID)))
	var smooth_controls:=PackedVector2Array() if dry_only else points
	if surface_changed or smooth_controls!=_smooth_points or not is_equal_approx(width,_smooth_width):
		_smooth_points=smooth_controls
		_smooth_width=width
		pixel_cable.queue_redraw()
	# Keep prior integer raster checks reproducible on explicit property
	# reads only. No old Bresenham work during actual play.
	_diagnostic_state=state
	_diagnostic_path=display_path
	_diagnostic_dirty=true

func _ensure_legacy_diagnostics()->void:
	if not _diagnostic_dirty or not is_instance_valid(_diagnostic_state):return
	_diagnostic_dirty=false
	_build_legacy_raster_diagnostic(_diagnostic_state,_diagnostic_path)

func _build_legacy_raster_diagnostic(state: State, display_path: PackedVector2Array = PackedVector2Array()) -> void:
	var camera := Vector2i(state.camera_offset.round()).clamp(Vector2i(0,-roundi(state.sky_room())), state.world_extent() - State.VIEW)
	var clip := Rect2i(camera, State.VIEW)
	var width_d := maxi(1, roundi(dock_cable.width))
	var width_w := maxi(1, roundi(underwater_cable.width))
	var dry_color := dock_cable.default_color
	dry_color.a *= dock_cable.modulate.a
	var wet_color := underwater_cable.default_color
	wet_color.a *= underwater_cable.modulate.a
	# The inspector's two Line2Ds retain exactly the physical rope geometry.
	# Only the visible sea raster finishes at the moving painted cap.
	var dry_controls := dock_cable.points
	var wet_controls := underwater_cable.points
	if not display_path.is_empty():
		var sides := _display_water_split(display_path)
		dry_controls = sides[0]
		wet_controls = sides[1]
	var dry := _snapped_cable(dry_controls, dry_color.a > .001)
	var wet := _snapped_cable(wet_controls, wet_controls.size() >= 2 and wet_color.a > .001)
	var changed_d := dry != _dry_points or width_d != _dry_width
	var changed_w := wet != _wet_points_cached or width_w != _wet_width
	var moved := clip != _legacy_clip
	var magnet_cover := _magnet_cover(state)
	var cover_changed := magnet_cover != _last_magnet_cover
	var terrain_changed := state.collision_region != _last_terrain
	if not (changed_d or changed_w or moved or cover_changed or terrain_changed or _dry_ink != dry_color or _wet_ink != wet_color):
		return
	if changed_d or moved:
		_dry_points = dry
		_dry_width = width_d
		_dry_runs = _raster_runs_clipped(dry,width_d,clip)
	if changed_w or moved:
		_wet_points_cached = wet
		_wet_width = width_w
		_wet_runs = _raster_runs_clipped(wet,width_w,clip)
	if changed_w or moved or cover_changed or terrain_changed:
		_legacy_wet_batch = _make_cable_batch(_wet_runs, magnet_cover, clip,state)
	if changed_d or changed_w or moved or cover_changed or terrain_changed:
		# The old buffer used replacement, not alpha-over. Do not double-paint
		# the waterline junction or crossings while the wet line fades after a break.
		var dry_cover := _wet_runs.duplicate()
		dry_cover.append_array(magnet_cover)
		dry_cover.sort()
		_legacy_dry_batch = _make_cable_batch(_dry_runs, dry_cover, clip,state)
	_last_terrain=state.collision_region
	_last_magnet_cover = magnet_cover
	_legacy_clip = clip
	_dry_ink = dry_color
	_wet_ink = wet_color

func _snapped_cable(controls: PackedVector2Array, active: bool) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if not active:
		return pts
	var last := Vector2(INF, INF)
	for control in controls:
		var cell := control.round()
		if cell != last:
			pts.append(cell)
			last = cell
	# A line shorter than a texel still paints its one attachment cell.
	if pts.size() == 1 and controls.size() >= 2:
		pts.append(pts[0])
	return pts

## Range-limit the original integer Bresenham without changing any pixel or
## rope control point. A line from the surface to the abyss only rasterizes
## the current camera rows, avoiding thousands of hidden texels every frame.
func _raster_runs_clipped(points:PackedVector2Array,width:int,clip:Rect2i)->Array[Vector3i]:
	var spans:Array[Vector3i]=[]
	var padded:=clip.grow(width)
	for segment in range(1,points.size()):
		var a:=Vector2i(points[segment-1])
		var b:=Vector2i(points[segment])
		var dx:=absi(b.x-a.x)
		var dy:=absi(b.y-a.y)
		var sx:=1 if b.x>a.x else -1
		var sy:=1 if b.y>a.y else -1
		var major:=maxi(dx,dy)
		if major==0:
			if padded.has_point(a):_push_wide_run(spans,a.y,a.x,a.x,width)
			continue
		var first:=0
		var last:=major
		if dx>=dy:
			first=maxi(first,padded.position.x-a.x if sx>0 else a.x-padded.end.x+1)
			last=mini(last,padded.end.x-1-a.x if sx>0 else a.x-padded.position.x)
		else:
			first=maxi(first,padded.position.y-a.y if sy>0 else a.y-padded.end.y+1)
			last=mini(last,padded.end.y-1-a.y if sy>0 else a.y-padded.position.y)
		var row:=-2147483647
		var left:=0
		var right:=0
		for k in range(first,last+1):
			var px:=a.x+sx*(k if dx>=dy else floori(float(2*k*dx+major)/float(2*major)))
			var py:=a.y+sy*(floori(float(2*k*dy+major)/float(2*major)) if dx>=dy else k)
			if not padded.has_point(Vector2i(px,py)):continue
			if py!=row:
				if row!=-2147483647:_push_wide_run(spans,row,left,right,width)
				row=py
				left=px
				right=px
			else:
				left=mini(left,px)
				right=maxi(right,px)
		if row!=-2147483647:_push_wide_run(spans,row,left,right,width)
	spans.sort()
	var used:=0
	for i in range(spans.size()):
		var next:=spans[i]
		if used>0:
			var prev:=spans[used-1]
			if prev.x==next.x and next.y<=prev.z+1:
				spans[used-1]=Vector3i(prev.x,prev.y,maxi(prev.z,next.z))
				continue
		spans[used]=next
		used+=1
	spans.resize(used)
	return spans

func _raster_runs(points: PackedVector2Array, width: int) -> Array[Vector3i]:
	var spans: Array[Vector3i] = []
	for segment in range(1, points.size()):
		var p := Vector2i(points[segment-1])
		var b := Vector2i(points[segment])
		var dx := absi(b.x - p.x)
		var dy := -absi(b.y - p.y)
		var sx := 1 if p.x < b.x else -1
		var sy := 1 if p.y < b.y else -1
		var err := dx + dy
		var row := p.y
		var left := p.x
		var right := p.x
		while true:
			if p.y != row:
				_push_wide_run(spans, row, left, right, width)
				row = p.y
				left = p.x
				right = p.x
			else:
				left = mini(left, p.x)
				right = maxi(right, p.x)
			if p == b:
				break
			var twice := err * 2
			if twice >= dy:
				err += dy
				p.x += sx
			if twice <= dx:
				err += dx
				p.y += sy
		_push_wide_run(spans, row, left, right, width)
	# Lexicographic order: row then start. Merge overlaps in-place, preserving
	# disjoint portions in the same row (a slack line can double back).
	spans.sort()
	var used := 0
	for i in range(spans.size()):
		var next := spans[i]
		if used > 0:
			var prev := spans[used-1]
			if prev.x == next.x and next.y <= prev.z + 1:
				spans[used-1] = Vector3i(prev.x, prev.y, maxi(prev.z, next.z))
				continue
		spans[used] = next
		used += 1
	spans.resize(used)
	return spans

func _push_wide_run(out: Array[Vector3i], row: int, left: int, right: int, width: int) -> void:
	var half := width >> 1
	for yy in range(row-half, row-half+width):
		out.append(Vector3i(yy, left-half, right-half+width-1))

func _append_cable_span(out: PackedVector2Array, x1: int, x2: int, row: int, origin: Vector2i) -> void:
	if x1 <= x2:
		var y := float(row-origin.y) + 0.5
		# A width +1 line draws a quad. Integer X edges and half-cell Y centers
		# cover precisely [x1,x2] inclusive, including isolated single pixels.
		out.append(Vector2(float(x1 - origin.x), y))
		out.append(Vector2(float(x2 + 1 - origin.x), y))

## The same native-pixel foreground occupancy map used by the location
## artwork: red marks open water, green marks rock. Retain a cached CPU image, never
## render a second terrain or read back a viewport on each frame.
func _prepare_foreground_mask(state:State) -> void:
	var profile:=state.collision_region
	var source:Texture2D
	if profile!=null and "rope_foreground_mask" in profile:
		source=profile.get("rope_foreground_mask") as Texture2D
	if profile==_foreground_profile and source==_foreground_source:return
	_foreground_profile=profile
	_foreground_source=source
	_foreground_mask=null
	if source==null:return
	var pixels:=source.get_image()
	if pixels==null:return
	if pixels.is_compressed():
		if pixels.decompress()!=OK:return
	if pixels.get_size()!=state.world_extent():return
	_foreground_mask=pixels

## A cable lies behind the rock face, inherited baked props, and plants;
## the explicit geometric floor/side clipping stays as a safety net.
func _append_ground_safe_span(out:PackedVector2Array,x1:int,x2:int,row:int,origin:Vector2i,state:State) -> void:
	if state.collision_region==null or row<State.SURFACE:
		_append_cable_span(out,x1,x2,row,origin)
		return
	var rock_only: bool = state.is_hunting_region() and state.renderer.wreck_3d.active
	var first:=-1
	for x in range(x1,x2+1):
		var in_water:=state.floor_points.is_empty() or row<state._bed(x)
		if in_water and _foreground_mask!=null:
			var cell:=Vector2i(x,row)
			in_water=Rect2i(Vector2i.ZERO,_foreground_mask.get_size()).has_point(cell)
			if in_water:
				var mask := _foreground_mask.get_pixel(x,row)
				in_water = mask.g <= .5 if rock_only else mask.r > .5
		if in_water:
			if first<0:first=x
		elif first>=0:
			_append_cable_span(out,first,x-1,row,origin)
			first=-1
	if first>=0:_append_cable_span(out,first,x2,row,origin)

func _make_cable_batch(runs: Array[Vector3i], cover: Array[Vector3i], clip: Rect2i,state:State) -> PackedVector2Array:
	_prepare_foreground_mask(state)
	var out := PackedVector2Array()
	var cursor := 0
	var far := clip.end
	for span in runs:
		if span.x < clip.position.y:
			continue
		if span.x >= far.y:
			break
		var left := maxi(span.y, clip.position.x)
		var right := mini(span.z, far.x - 1)
		if state.collision_region!=null and span.x>=State.SURFACE:
			left=maxi(left,roundi(state.collision_region.cliff_at(float(span.x),true))+1)
			right=mini(right,roundi(state.collision_region.cliff_at(float(span.x),false))-1)
		if left > right:
			continue
		while cursor < cover.size() and (cover[cursor].x < span.x or (cover[cursor].x == span.x and cover[cursor].z < left)):
			cursor += 1
		var k := cursor
		while k < cover.size():
			var block := cover[k]
			if block.x != span.x or block.y > right:
				break
			_append_ground_safe_span(out, left, mini(block.y - 1, right), span.x, clip.position,state)
			left = maxi(left, block.z + 1)
			if left > right:
				break
			k += 1
		_append_ground_safe_span(out, left, right, span.x, clip.position,state)
	return out

## Presentation only. The rope reaches the opaque bolt at the very top of
## this exact authored frame, not the transparent ring or the housing.
func painted_eye_cap(hook: Vector2, pose: int) -> Vector2:
	return hook.round() + (SEA_EYE_CAP_TILTED if pose >= SEA_EYE_CAP_TILT_FRAME else SEA_EYE_CAP)

## Draw the shortest taut polyline through the vertically monotone
## water corridor. Each real terrain breakpoint is a portal; string pulling
## keeps the allowed slope interval until a true blocker forces ONE corner.
## Unlike clamping every animated sample, this never traces concave banks or
## marches along the upper/lower outline of a ledge. Nothing here feeds back
## into rope_path_for, reel tangents, paid-out radius, or movement.
var _hilly_bed:=false
const BED_GAP:=4.0
func _sea_route_levels(state:State) -> void:
	var margin:=maxf(2.5,physics.line_width*.5+2.0)
	if state.collision_region==_route_profile and is_equal_approx(margin,_route_margin):return
	_route_profile=state.collision_region
	_route_margin=margin
	_hilly_bed=state.is_open_sea()
	var levels:=PackedFloat32Array([State.SURFACE])
	if _route_profile!=null:
		for contour in [state.collision_region.left_cliff,state.collision_region.right_cliff]:
			for point:Vector2 in contour:
				if point.y>State.SURFACE:levels.append(point.y)
	levels.sort()
	_route_levels.clear()
	_route_spans.clear()
	for y in levels:
		if _route_levels.is_empty() or y>_route_levels[-1]+.001:
			_route_levels.append(y)
			_route_spans.append(_visual_rope_span(state,y))
	_route_open.clear()
	var open := Vector2(-INF,INF)
	for span in _route_spans:
		open=Vector2(maxf(open.x,span.x),minf(open.y,span.y))
		_route_open.append(open)

func _visual_rope_span(state:State,y:float) -> Vector2:
	# Keep a visible water-side gap around corners despite nearest-pixel
	# rounding. This is not the (much larger) magnetic collision radius.
	var span:=state.ocean_water_span(y,maxf(2.5,physics.line_width*.5+2.0))
	if span.x>span.y:
		var mid:float=(span.x+span.y)*.5
		return Vector2(mid,mid)
	return span

func _taut_sea_path(state:State,start:Vector2,finish:Vector2) -> PackedVector2Array:
	var portals:=PackedVector3Array([Vector3(start.x,start.x,start.y)])
	var first := _route_levels.bsearch(start.y + .001, false)
	var last := _route_levels.bsearch(finish.y - .001)
	for i in range(first, last):
		var y:=_route_levels[i]
		var span:=_route_spans[i]
		portals.append(Vector3(span.x,span.y,y))
	portals.append(Vector3(finish.x,finish.x,finish.y))
	var path:=PackedVector2Array([start])
	var apex_index:=0
	var low:float=-INF
	var high:float=INF
	var left_pin:=-1
	var right_pin:=-1
	var index:=1
	while index<portals.size():
		var row:=portals[index]
		var anchor:=path[-1]
		var dy:=row.z-anchor.y
		if dy<=.001:
			index+=1
			continue
		var new_low:float=(row.x-anchor.x)/dy
		var new_high:float=(row.y-anchor.x)/dy
		var turn:=-1
		var corner_x:=0.0
		if new_low>high+.000001 and right_pin>apex_index:
			turn=right_pin
			corner_x=portals[turn].y
		elif new_high<low-.000001 and left_pin>apex_index:
			turn=left_pin
			corner_x=portals[turn].x
		if turn>apex_index:
			var corner:=Vector2(corner_x,portals[turn].z)
			if corner!=path[-1]:path.append(corner)
			apex_index=turn
			index=apex_index+1
			low=-INF
			high=INF
			left_pin=-1
			right_pin=-1
			continue
		if new_low>low:
			low=new_low
			left_pin=index
		if new_high<high:
			high=new_high
			right_pin=index
		index+=1
	if path[-1]!=finish:path.append(finish)
	return _over_bed(path)

## The bed of the open sea rises into mountains: the last stretch of the line
## lies over every summit between the magnet and the previous bend.
func _over_bed(path:PackedVector2Array) -> PackedVector2Array:
	var finish:=path[-1]
	if not _hilly_bed or finish.y<=_route_profile.shallowest_floor(): return path
	var bed: PackedVector2Array=_route_profile.профіль_дна
	path.remove_at(path.size()-1)
	for turn in range(24):
		var from:=path[-1]
		var side:=signf(finish.x-from.x)
		if side==0.0: break
		var best:=(finish.y-from.y)/absf(finish.x-from.x)
		var summit:=Vector2.INF
		for point in bed:
			var along:=(point.x-from.x)*side
			if along<=1.0 or (finish.x-point.x)*side<=1.0: continue
			var rise:=(point.y-BED_GAP-from.y)/along
			if rise<best-.0001:
				best=rise
				summit=Vector2(point.x,point.y-BED_GAP)
		if summit==Vector2.INF: break
		path.append(summit)
	path.append(finish)
	return path

## In unobstructed water retain the original authored sag and sway. If
## that small animation alone approaches a cliff, continuously temper only
## its lateral deviation from the clear chord instead of snapping between
## an animated cable and a border-clamped path each frame.
func _sway_fit_at(state:State,p:Vector2,start:Vector2,finish:Vector2,cached_span:Vector2 = Vector2.INF) -> float:
	if p.y<State.SURFACE:return 1.0
	var base:float=lerpf(start.x,finish.x,clampf((p.y-start.y)/(finish.y-start.y),0.0,1.0))
	var deviation:=p.x-base
	if absf(deviation)<.0001:return 1.0
	var span:=cached_span if cached_span!=Vector2.INF else _visual_rope_span(state,p.y)
	if deviation<-.0001 and p.x<span.x:return clampf((base-span.x)/(-deviation),0.0,1.0)
	if deviation>.0001 and p.x>span.y:return clampf((span.y-base)/deviation,0.0,1.0)
	return 1.0

func _safe_open_curve(state:State,points:PackedVector2Array,start:Vector2,finish:Vector2) -> PackedVector2Array:
	var fit:=_sway_fit_at(state,points[0],start,finish)
	for i in range(1,points.size()):
		var a:=points[i-1]
		var b:=points[i]
		fit=minf(fit,_sway_fit_at(state,b,start,finish))
		var dy := b.y-a.y
		if absf(dy)<=.001:
			continue
		# Each segment only crosses a slice of the sorted portals. Reuse the
		# clearance already measured at those depths by the taut route.
		var first := _route_levels.bsearch(minf(a.y,b.y), false)
		var last := _route_levels.bsearch(maxf(a.y,b.y))
		for portal in range(first, last):
			var y := _route_levels[portal]
			var at := a.lerp(b,(y-a.y)/dy)
			fit=minf(fit,_sway_fit_at(state,at,start,finish,_route_spans[portal]))
	if fit>=.99999:return points
	var result:=PackedVector2Array([start])
	for i in range(1,points.size()-1):
		var p:=points[i]
		var base:float=lerpf(start.x,finish.x,clampf((p.y-start.y)/(finish.y-start.y),0.0,1.0))
		result.append(Vector2(lerpf(base,p.x,fit),p.y))
	result.append(finish)
	return result

func _sea_display_path(state:State,points:PackedVector2Array) -> PackedVector2Array:
	if state.collision_region==null or points.size()<2:return points
	var start:=points[0]
	var finish:=points[-1]
	if finish.y<=State.SURFACE or finish.y<=start.y+.001:return points
	_sea_route_levels(state)
	if state.cave_line.active():
		var route:=_taut_sea_path(state,start,state.cave_line.bends[0])
		route.append_array(state.cave_line.bends.slice(1))
		route.append(finish)
		return route
	if _in_open_water(points,finish.y): return points
	var contacts:=_taut_sea_path(state,start,finish)
	if contacts.size()>2:return contacts
	return _safe_open_curve(state,points,start,finish)

## True when no rock anywhere above the magnet comes near the drawn curve, so
## neither routing around ledges nor damping the sway could change a point.
func _in_open_water(points:PackedVector2Array,depth:float) -> bool:
	if _route_open.is_empty(): return false
	var open:=_route_open[mini(_route_levels.bsearch(depth),_route_open.size()-1)]
	var low:=open.x+ROUTE_OPEN_SLACK
	var high:=open.y-ROUTE_OPEN_SLACK
	for point in points:
		if point.y>=State.SURFACE and (point.x<low or point.x>high): return false
	return _over_bed(PackedVector2Array([points[0],points[-1]])).size()==2

## A heavy magnet pulls its short cable straight in the air; the underwater
## sway eases in with depth, so entering the water never kicks the line.
func _visible_rope(state:State) -> PackedVector2Array:
	var start:=state.pulley_anchor
	var finish:=_visible_eye(state)
	if not _shows_3d: return _rope_points(start,finish,state.phase)
	var distance:=start.distance_to(finish)
	var slack:=minf(minf(physics.max_slack,absf(finish.x-start.x)*.05),distance*.14)*(1.0-tension*.97)
	if finish.y<=State.SURFACE: slack=minf(slack,maxf(0.0,(State.SURFACE-maxf(start.y,finish.y))*.75))
	var wave:=minf(physics.sway_amplitude,distance*.10)*(1.0-tension*.85)*smoothstep(State.SURFACE,State.SURFACE+40.0,finish.y)
	return _curve(start,finish,slack,wave,state.phase)

func _visible_eye(state:State) -> Vector2:
	return state.hook+magnet_3d.eye_offset() if _shows_3d else painted_eye_cap(state.hook,sprite.frame)

## The 3D magnet accompanies the 3D vessel and the living 3D bay.
func _select_magnet(state:State) -> void:
	var surface=state.renderer.surface_view
	var wanted:bool=surface.uses_boat_3d() if state.is_ocean_region() else state.renderer.lively_bay()
	if wanted and magnet_3d==null:
		magnet_3d=Magnet3D.new()
		add_child(magnet_3d)
		move_child(magnet_3d,puck.get_index())
	_shows_3d=wanted and magnet_3d.build()
	sprite.visible=not _shows_3d
	if not _shows_3d and magnet_3d!=null and magnet_3d.visible: magnet_3d.suspend()

## Undisturbed line exactly as drawn; predators aim and measure bites on it.
func visible_line_path(state:State) -> PackedVector2Array:
	return _sea_display_path(state,_visible_rope(state))

## A bitten taut line forms a tent: full pull at the teeth, none at the
## neighbouring anchors. Presentation only, paid-out length is unchanged.
func _with_grips(path:PackedVector2Array,grips:Array) -> PackedVector2Array:
	var result:=path
	for grip:Dictionary in grips:
		var total:=0.0
		for i in range(1,result.size()): total+=result[i].distance_to(result[i-1])
		var center:=total-float(grip.back)
		if center<=1.0 or float(grip.back)<=1.0: continue
		var first:=maxf(0.0,center-95.0)
		var last:=minf(total,center+95.0)
		var bent:=PackedVector2Array([result[0]])
		var walked:=0.0
		for i in range(1,result.size()):
			var a:=result[i-1]
			var b:=result[i]
			var part:=a.distance_to(b)
			for stop:float in [first,center,last]:
				if stop>walked+.01 and stop<walked+part-.01:
					bent.append(a.lerp(b,(stop-walked)/part)+grip.offset*_tent(stop,first,center,last))
			walked+=part
			bent.append(b+grip.offset*_tent(walked,first,center,last))
		result=bent
	return result

func _tent(at:float,first:float,center:float,last:float) -> float:
	if at<=first or at>=last: return 0.0
	return (at-first)/(center-first) if at<=center else (last-at)/(last-center)

func _display_water_split(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var dry := PackedVector2Array()
	var wet := PackedVector2Array()
	for i in range(points.size()):
		var now := points[i]
		if i > 0:
			var previous := points[i-1]
			if previous.y <= State.SURFACE and now.y > State.SURFACE:
				var cross := previous.lerp(now,(State.SURFACE-previous.y)/(now.y-previous.y))
				dry.append(cross)
				wet.append(cross)
		if now.y <= State.SURFACE: dry.append(now)
		else: wet.append(now)
	return [dry,wet]

func _draw_smooth_cable()->void:
	if not _surface_runs.is_empty():
		for run in _surface_runs:
			pixel_cable.draw_rect(Rect2(run.y/SURFACE_MOTION_GRID,run.x/SURFACE_MOTION_GRID,(run.z-run.y+1)/SURFACE_MOTION_GRID,1.0/SURFACE_MOTION_GRID),Color.WHITE)
		return
	if _smooth_points.size()<2:return
	# Godot anti-aliases the translucent edge of a positive-width polyline
	# at display resolution. One pass means no dark seam where air meets
	# water, nor doubled alpha from two separately drawn junctions.
	pixel_cable.draw_polyline(_smooth_points,Color.WHITE,_smooth_width,true)

## Child of the unscaled world root; the parent camera handles presentation.
## Both ports share the exact original magnet art, hitbox and animation.
func select_region(_ocean: bool) -> void:
	var chosen: Texture2D=HARBOR_PUCK
	if sprite.texture==chosen and spare.texture==chosen: return
	sprite.texture=chosen
	spare.texture=chosen
	sprite.position=PUCK_OFFSET
	eye.position=EYE_OFFSET
	cargo_anchor.position=CARGO_OFFSET
	sprite.hframes=PuckFrames
	spare.hframes=PuckFrames
	sprite.frame=NEUTRAL_FRAME
	spare.frame=NEUTRAL_FRAME

func present(state: State) -> void:
	select_region(state.is_ocean_region())
	_select_magnet(state)
	if _shows_3d: magnet_3d.advance(state)
	var lifting := state.lifting
	winch.position=state.pulley_anchor
	puck.position=state.hook
	# Same physics tilt, more authored intermediate positions. The visual
	# pixel grid is snapped, while puck/rope/collection physics retain floats.
	sprite.frame=clampi(roundi(state.tilt/physics.pose_step*POSE_SUBSTEPS)+NEUTRAL_FRAME,0,PuckFrames-1)
	sprite.position=PUCK_OFFSET+(state.hook.round()-state.hook)
	var broken := state.mode==State.SNAPPED
	var old_alpha := 1.0
	var spare_alpha := 0.0
	var break_fade_end := maxf(SPARE_FADE_START+.01,float(state.tuning.snap_return_seconds))
	if broken:
		old_alpha=1.0-smoothstep(BREAK_PUCK_FADE_START,BREAK_PUCK_FADE_END,state.clock)
		spare_alpha=smoothstep(SPARE_FADE_START,break_fade_end,state.clock)
	puck.visible=old_alpha>.001
	puck.modulate.a=old_alpha
	spare.position=state.home_anchor.round()+PUCK_OFFSET
	spare.visible=spare_alpha>.001
	spare.modulate.a=spare_alpha
	if _shows_3d:
		spare.hide()
		var clock=state.renderer.surface_view.get_node("DayNightCycle")
		magnet_3d.present(state,clock.phase,old_alpha,spare_alpha)
	_approach_tension(0.0 if broken else tension_for(state,lifting),state.phase)
	var dry_start := winch.position
	var eye_point := puck.position+eye.position
	dock_cable.width=physics.line_width
	underwater_cable.width=physics.line_width
	dock_cable.default_color=physics.dry_color
	underwater_cable.modulate.a=1.0
	# Split the very same physical rope at the current water crossing. The
	# waterline tint is not a fixed tether and does not control the trajectory.
	var end_point := eye_point
	if broken:
		underwater_cable.modulate.a=1.0-smoothstep(BROKEN_ROPE_FADE_START,BROKEN_ROPE_FADE_END,state.clock)
		var retract := smoothstep(0.0,VISUAL_BREAK_RECOIL,state.clock)
		end_point=(state.abort_from+eye.position).lerp(state.home_anchor+eye.position,retract)
		end_point.x+=sin(state.clock*24.0)*6.0*(1.0-retract)
	underwater_cable.default_color=physics.wet_color.lerp(physics.deep_color,clampf((end_point.y-State.SURFACE)/SUBMERGED_TINT_RANGE,0.0,1.0)*.7)
	var physical_visual_path:=_rope_points(dry_start,end_point,state.phase)
	_split_at_water(physical_visual_path)
	underwater_cable.visible=underwater_cable.visible and underwater_cable.modulate.a>.001
	var display_path := PackedVector2Array()
	if _shows_3d and not state.is_ocean_region() and not broken:
		display_path=_visible_rope(state)
	elif state.is_ocean_region() and not broken:
		display_path = visible_line_path(state)
		if not state.line_grips.is_empty(): display_path=_with_grips(display_path,state.line_grips)
	_present_smooth_cable(state,physical_visual_path,display_path)
