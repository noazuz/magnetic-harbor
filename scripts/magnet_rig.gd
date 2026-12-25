extends Node2D
## Visible, editable magnet assembly. The controller owns game mode, input,
## collection, the collision/cable limiter and the timer; this node owns motion
## response and the continuous rope silhouette. Coordinates are world pixels.
const State = preload("res://scripts/dive_state.gd")
const Physics = preload("res://scripts/magnet_physics.gd")
const PuckFrames := 19
const POSE_SUBSTEPS := 3
const NEUTRAL_FRAME := 9
const HARBOR_PUCK := preload("res://art/magnet-rig-smooth-r41.png")
const BOAT_PUCK := preload("res://art/wreckwater-magnet-rig-smooth-r41.png")
# The 24x26 native cells retain each original 22x24 endpoint with a 1px transparent safety margin.
const PUCK_OFFSET := Vector2(-11,-11)
const EYE_OFFSET := Vector2(0,-7)
# The physical eye stays at EYE_OFFSET. The sea skin's painted eye cap is one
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
@onready var dock_cable: Line2D = $НадводнаЛіска
@onready var underwater_cable: Line2D = $ПідводнаЛіска
@onready var pixel_cable: Node2D = $ПіксельнаЛіска
# Unchanged rounded path -> no new raster runs, even while subpixel sway continues.
# A run stores (world row, first occupied x, last occupied x), inclusive.
var _dry_points := PackedVector2Array()
var _wet_points_cached := PackedVector2Array()
var _dry_runs: Array[Vector3i] = []
var _wet_runs: Array[Vector3i] = []
var _dry_batch := PackedVector2Array()
var _wet_batch := PackedVector2Array()
var _dry_width := 0
var _wet_width := 0
var _dry_ink := Color.TRANSPARENT
var _wet_ink := Color.TRANSPARENT
var _last_clip := Rect2i()
# Pixels inside the actual painted hull/eye silhouette, including its hollow
# center. Cached once from the same texture used by the Sprite2D.
var _sea_pose_cover: Array[Array] = []
var _last_magnet_cover: Array[Vector3i] = []
var _last_terrain: Resource
var _route_profile: Resource
var _route_levels := PackedFloat32Array()
@onready var puck: Node2D = $Магніт
@onready var sprite: Sprite2D = $Магніт/Зображення
@onready var eye: Marker2D = $Магніт/Вушко
@onready var cargo_anchor: Marker2D = $Магніт/КріпленняВантажу
@onready var water_contact: Marker2D = $КонтактЗВодою
@onready var winch: Marker2D = $Лебідка
@onready var spare: Sprite2D = $ЗапаснийМагніт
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
	# Preserve editable Line2D geometry and its shown/hidden state; only its
	# smooth vector fill is superseded by the actual world-pixel display.
	dock_cable.self_modulate.a=0.0
	underwater_cable.self_modulate.a=0.0
	pixel_cable.draw.connect(_draw_pixel_cables)
	_cache_sea_pose_cover()

## Velocity response. In lift mode the winch pulls along the tangent of the
## actual continuous crane cable; steering applies only a small sideways force.
## The controller remains responsible for collision, deadline and banking.
func step_motion(velocity: Vector2, horizontal: float, lifting: bool, cargo_count: int, delta: float, steering_speed: float, tuning: Resource, inward: Vector2=Vector2.UP, steer_fraction: float=1.0, sink_fast: bool=false, taut_outward: Vector2=Vector2.ZERO, reel_multiplier: float=1.0) -> Vector2:
	if delta<=0.0:
		return velocity
	var axis := clampf(horizontal,-1.0,1.0)
	var load_factor := physics.loaded_speed_factor(cargo_count)
	var speed := maxf(steering_speed*physics.minimum_loaded_speed,steering_speed-float(cargo_count)*float(tuning.load_drag_per_find))
	if lifting:
		var pull := inward.normalized() if inward.length_squared()>0.00001 else Vector2.UP
		# Positive player input always steers to screen right. This force is
		# perpendicular to the line, never an opposing outward pulling force.
		var lateral := Vector2(-pull.y,pull.x)
		if lateral.x<0.0:
			lateral=-lateral
		var target := pull*physics.lift_speed*reel_multiplier*load_factor+lateral*axis*speed*physics.reel_side_fraction*clampf(steer_fraction,0.0,1.0)
		return velocity.lerp(target,1.0-exp(-physics.lift_response*delta))
	var target_y := float(tuning.sink_speed)*(1.0-physics.buoyancy_fraction)*load_factor
	var vertical_response := float(tuning.sink_response)
	# S is deliberate extra downward thrust. Space took the early lift branch above.
	# On release the normal water drag eases back to the passive sinking speed.
	if sink_fast:
		target_y += physics.sink_boost_speed * load_factor
		vertical_response += physics.sink_boost_response
	var response := float(tuning.steering_response) if absf(axis)>physics.MIN_AXIS else float(tuning.braking_response)
	# At a fully extended shore line, solve the *requested* motion on its
	# tangent before damping. Otherwise horizontal braking fights the
	# inevitable inward component of gravity and almost pins the magnet.
	var target := Vector2(axis*speed,target_y)
	if taut_outward.length_squared()>.00001 and target.dot(taut_outward)>0.0:
		var outward := taut_outward.normalized()
		target -= outward*target.dot(outward)
		# Tangential gravity keeps the suspended magnet swinging toward
		# the lowest point. A small deliberate steering force may oppose
		# the swing, but downward thrust itself cannot create a rigid stop.
		var gravity := Vector2.DOWN*target_y
		gravity -= outward*gravity.dot(outward)
		var steer := Vector2.RIGHT*axis*speed*physics.reel_side_fraction
		steer -= outward*steer.dot(outward)
		target=gravity+steer
		var tangent_velocity := velocity-outward*maxf(0.0,velocity.dot(outward))
		return tangent_velocity.lerp(target,1.0-exp(-vertical_response*delta))
	return Vector2(
		lerpf(velocity.x,axis*speed,1.0-exp(-response*delta)),
		lerpf(velocity.y,target_y,1.0-exp(-vertical_response*delta))
	)

func tension_for(state: State,lifting: bool) -> float:
	var paid_out := state.paid_line_limit()
	var used := state.hook.distance_to(state.pulley_anchor)/paid_out
	var extension := smoothstep(physics.tension_start,1.0,used)
	var motion_load := clampf(absf(state.vel.x)/maxf(state.steering_speed,1.0),0.0,1.0)*.24
	var loaded_tension := minf(.18,float(state.cargo_count())*CARGO_TENSION_PER_ITEM)
	return clampf(maxf(extension,LIFT_TENSION if lifting else 0.0)+motion_load+loaded_tension,0.0,1.0)

func _curve(a: Vector2,b: Vector2,slack: float,wave: float,now: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(physics.rope_segments+1):
		var u := float(i)/float(physics.rope_segments)
		var envelope := sin(PI*u)
		var sway := sin(now*SWAY_FREQUENCY-u*SWAY_SPATIAL_PHASE)*wave*envelope
		points.append(a.lerp(b,u)+Vector2(sway,slack*envelope))
	return points

## The full line uses one path from the crane to the magnet's actual eye.
## The intersection with the water plane is presentation only: no float or pivot.
func _rope_points(start: Vector2,finish: Vector2,now: float) -> PackedVector2Array:
	var distance := start.distance_to(finish)
	var raw_slack := minf(physics.max_slack,absf(finish.x-start.x)*.050)
	var slack := minf(raw_slack,distance*.14)*(1.0-tension*.97)
	if finish.y<=State.SURFACE:
		slack = minf(slack,maxf(0.0,(State.SURFACE-maxf(start.y,finish.y))*.75))
	var wave := minf(physics.sway_amplitude,distance*.10)*(1.0-tension*.85)
	return _curve(start,finish,slack,wave,now)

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
	var points := rope_path_for(state)
	var radial := (state.home_anchor-state.hook).normalized()
	if points.size()<2: return radial
	var inward := (points[points.size()-2]-points[points.size()-1]).normalized()
	# The magnet eye is offset from its center: blend to the true home position
	# on the last part so the hook docks, rather than being pulled above it.
	var blend := smoothstep(physics.bank_contact_radius*2.0,physics.mooring_radius*3.0,state.hook.distance_to(state.home_anchor))
	var direction := radial.lerp(inward,blend).normalized()
	if direction.dot(radial)<.35: direction=radial
	return direction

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
	var atlas := BOAT_PUCK.get_image()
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

## Integer spans paint the same occupied world cells as the old nearest-sampled
## raster. No image allocation/clear, texture update, or full-screen quad.
func _paint_pixel_cables(state: State, display_path: PackedVector2Array = PackedVector2Array()) -> void:
	var camera := Vector2i(state.camera_offset.round()).clamp(Vector2i.ZERO, state.world_extent() - State.VIEW)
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
	var moved := clip != _last_clip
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
		_wet_batch = _make_cable_batch(_wet_runs, magnet_cover, clip,state)
	if changed_d or changed_w or moved or cover_changed or terrain_changed:
		# The old buffer used replacement, not alpha-over. Do not double-paint
		# the waterline junction or crossings while the wet line fades after a break.
		var dry_cover := _wet_runs.duplicate()
		dry_cover.append_array(magnet_cover)
		dry_cover.sort()
		_dry_batch = _make_cable_batch(_dry_runs, dry_cover, clip,state)
	_last_terrain=state.collision_region
	_last_magnet_cover = magnet_cover
	_last_clip = clip
	_dry_ink = dry_color
	_wet_ink = wet_color
	pixel_cable.position = Vector2(camera)
	pixel_cable.queue_redraw()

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

## The native terrain face owns opaque boundary pixels. Any remaining
## diagonal raster fringe or final seabed contact is hidden behind that rock.
func _append_ground_safe_span(out:PackedVector2Array,x1:int,x2:int,row:int,origin:Vector2i,state:State) -> void:
	if state.collision_region==null or row<State.SURFACE or state.floor_points.is_empty():
		_append_cable_span(out,x1,x2,row,origin)
		return
	var first:=-1
	for x in range(x1,x2+1):
		if row<state._bed(x):
			if first<0:first=x
		elif first>=0:
			_append_cable_span(out,first,x-1,row,origin)
			first=-1
	if first>=0:_append_cable_span(out,first,x2,row,origin)

func _make_cable_batch(runs: Array[Vector3i], cover: Array[Vector3i], clip: Rect2i,state:State) -> PackedVector2Array:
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

## Insert the actual rock contour breakpoints into each original rope
## segment. Between consecutive breakpoints both solid banks are linear,
## so a straight segment within their bounds cannot cut their corners.
## This is cosmetic only: rope_path_for and all physical tension/limits stay
## unchanged, including the exact original pulley and painted eye endpoints.
func _sea_route_levels(state:State) -> void:
	if state.collision_region==_route_profile:return
	_route_profile=state.collision_region
	_route_levels.clear()
	_route_levels.append(State.SURFACE)
	if _route_profile!=null:
		for contour in [state.collision_region.left_cliff,state.collision_region.right_cliff]:
			for point:Vector2 in contour:
				if point.y>State.SURFACE:_route_levels.append(point.y)
	_route_levels.sort()

func _route_water_point(state:State,p:Vector2) -> Vector2:
	if p.y<State.SURFACE:return p
	var margin:=maxf(1.0,physics.line_width*.5+.5)
	var span:=state.ocean_water_span(p.y,margin)
	return Vector2(clampf(p.x,span.x,maxf(span.x,span.y)),p.y)

func _sea_display_path(state:State,points:PackedVector2Array) -> PackedVector2Array:
	if state.collision_region==null or points.size()<2:return points
	_sea_route_levels(state)
	var result:=PackedVector2Array([points[0]])
	for i in range(1,points.size()):
		var a:=points[i-1]
		var b:=points[i]
		if b.y>a.y:
			for y in _route_levels:
				if y>a.y and y<b.y:
					var q:=_route_water_point(state,a.lerp(b,(y-a.y)/(b.y-a.y)))
					if q!=result[-1]:result.append(q)
		elif b.y<a.y:
			for j in range(_route_levels.size()-1,-1,-1):
				var y:=_route_levels[j]
				if y<a.y and y>b.y:
					var q:=_route_water_point(state,a.lerp(b,(y-a.y)/(b.y-a.y)))
					if q!=result[-1]:result.append(q)
		var next:=b if i==points.size()-1 else _route_water_point(state,b)
		if next!=result[-1]:result.append(next)
	return result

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

func _draw_pixel_cables() -> void:
	if not _dry_batch.is_empty():
		pixel_cable.draw_multiline(_dry_batch, _dry_ink, 1.0, false)
	if not _wet_batch.is_empty():
		pixel_cable.draw_multiline(_wet_batch, _wet_ink, 1.0, false)


## Child of the unscaled world root; the parent camera handles presentation.
## Each port owns its equipment artwork; the hitbox and rope are shared.
func select_region(ocean: bool) -> void:
	var chosen: Texture2D=BOAT_PUCK if ocean else HARBOR_PUCK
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
	_split_at_water(_rope_points(dry_start,end_point,state.phase))
	underwater_cable.visible=underwater_cable.visible and underwater_cable.modulate.a>.001
	var display_path := PackedVector2Array()
	if state.is_ocean_region() and not broken:
		display_path = _sea_display_path(state,_rope_points(dry_start,painted_eye_cap(state.hook,sprite.frame),state.phase))
	_paint_pixel_cables(state,display_path)
