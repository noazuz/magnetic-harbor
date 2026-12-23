extends Node2D
## Visible, editable magnet assembly. The controller owns game mode, input,
## collection, the collision/cable limiter and the timer; this node owns motion
## response and the continuous rope silhouette. Coordinates are world pixels.
const State = preload("res://scripts/dive_state.gd")
const Physics = preload("res://scripts/magnet_physics.gd")
const PuckFrames := 7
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
@onready var dock_cable: Line2D = $DockCable
@onready var underwater_cable: Line2D = $UnderwaterCable
@onready var pixel_cable: Node2D = $PixelCable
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
@onready var puck: Node2D = $Puck
@onready var sprite: Sprite2D = $Puck/Sprite
@onready var eye: Marker2D = $Puck/Eye
@onready var cargo_anchor: Marker2D = $Puck/CargoAnchor
@onready var entry_anchor: Marker2D = $Entry
@onready var winch: Marker2D = $Winch
@onready var spare: Sprite2D = $SparePuck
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

## Velocity response. In lift mode the winch pulls along the tangent of the
## actual rendered wet cable; steering applies only a small sideways force.
## The controller remains responsible for collision, deadline and banking.
func step_motion(velocity: Vector2, horizontal: float, lifting: bool, cargo_count: int, delta: float, steering_speed: float, tuning: Resource, inward: Vector2=Vector2.UP, steer_fraction: float=1.0, sink_fast: bool=false) -> Vector2:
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
		var target := pull*physics.lift_speed*load_factor+lateral*axis*speed*physics.reel_side_fraction*clampf(steer_fraction,0.0,1.0)
		return velocity.lerp(target,1.0-exp(-physics.lift_response*delta))
	var target_y := float(tuning.sink_speed)*(1.0-physics.buoyancy_fraction)*load_factor
	var vertical_response := float(tuning.sink_response)
	# S is deliberate extra downward thrust. Space took the early lift branch above.
	# On release the normal water drag eases back to the passive sinking speed.
	if sink_fast:
		target_y += physics.sink_boost_speed * load_factor
		vertical_response += physics.sink_boost_response
	var response := float(tuning.steering_response) if absf(axis)>physics.MIN_AXIS else float(tuning.braking_response)
	return Vector2(
		lerpf(velocity.x,axis*speed,1.0-exp(-response*delta)),
		lerpf(velocity.y,target_y,1.0-exp(-vertical_response*delta))
	)

func tension_for(state: State,lifting: bool) -> float:
	var paid_out := maxf(1.0,state.cable_limit)
	var used := state.hook.distance_to(state.entry)/paid_out
	var extension := smoothstep(physics.tension_start,1.0,used)
	var motion_load := clampf(absf(state.vel.x)/maxf(state.steering_speed,1.0),0.0,1.0)*.24
	var loaded_tension := minf(.18,float(state.carry.size())*CARGO_TENSION_PER_ITEM)
	return clampf(maxf(extension,LIFT_TENSION if lifting else 0.0)+motion_load+loaded_tension,0.0,1.0)

func _curve(a: Vector2,b: Vector2,slack: float,wave: float,now: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(physics.rope_segments+1):
		var u := float(i)/float(physics.rope_segments)
		var envelope := sin(PI*u)
		var sway := sin(now*SWAY_FREQUENCY-u*SWAY_SPATIAL_PHASE)*wave*envelope
		points.append(a.lerp(b,u)+Vector2(sway,slack*envelope))
	return points

## One shared path for rendering and the simulation. The bobbing float and
## editable magnet eye are in the same world coordinates used by the rig.
func _float_point(state: State) -> Vector2:
	return state.entry+Vector2(0,sin(state.phase*3.0)*.85)

func _wet_points(start: Vector2,finish: Vector2,now: float) -> PackedVector2Array:
	var raw_slack := minf(physics.max_slack,absf(finish.x-start.x)*.055)
	# Near contact the remaining line is short, so it cannot sag past the eye.
	var slack := minf(raw_slack,(finish-start).length()*.14)*(1.0-tension*.94)
	var wave := minf(physics.sway_amplitude,(finish-start).length()*.12)*(1.0-tension*.83)
	return _curve(start,finish,slack,wave,now)

func wet_path_for(state: State) -> PackedVector2Array:
	return _wet_points(_float_point(state),state.hook+eye.position,state.phase)

func wet_length_for(state: State) -> float:
	var points := wet_path_for(state)
	var length := 0.0
	for i in range(1,points.size()):
		length+=points[i].distance_to(points[i-1])
	return length

func inward_wet_tangent(state: State) -> Vector2:
	# Update the filtered tension with simulation time. present() calls the
	# same routine at render time and a repeated phase is a no-op.
	_approach_tension(tension_for(state,state.lifting),state.phase)
	var points := wet_path_for(state)
	var radial := (state.entry-state.hook).normalized()
	if points.size()<2:
		return radial
	var inward := (points[points.size()-2]-points[points.size()-1]).normalized()
	if inward.length_squared()<.01:
		inward=radial
	# The rope attaches above the puck's center. At the final few pixels use
	# center approach so the eye can cross the float rather than stall there.
	var blend := smoothstep(physics.mooring_radius,physics.mooring_radius*3.0,state.hook.distance_to(state.entry))
	var direction := radial.lerp(inward,blend).normalized()
	if direction.dot(radial)<.35:
		direction=radial
	return direction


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

## Integer spans paint the same occupied world cells as the old nearest-sampled
## raster. No image allocation/clear, texture update, or full-screen quad.
func _paint_pixel_cables(state: State) -> void:
	var camera := Vector2i(state.camera_offset.round()).clamp(Vector2i.ZERO, State.MAP - State.VIEW)
	var clip := Rect2i(camera, State.VIEW)
	var width_d := maxi(1, roundi(dock_cable.width))
	var width_w := maxi(1, roundi(underwater_cable.width))
	var dry_color := dock_cable.default_color
	dry_color.a *= dock_cable.modulate.a
	var wet_color := underwater_cable.default_color
	wet_color.a *= underwater_cable.modulate.a
	var dry := _snapped_cable(dock_cable, dry_color.a > .001)
	var wet := _snapped_cable(underwater_cable, underwater_cable.visible and wet_color.a > .001)
	var changed_d := dry != _dry_points or width_d != _dry_width
	var changed_w := wet != _wet_points_cached or width_w != _wet_width
	var moved := clip != _last_clip
	if not (changed_d or changed_w or moved or _dry_ink != dry_color or _wet_ink != wet_color):
		return
	if changed_d:
		_dry_points = dry
		_dry_width = width_d
		_dry_runs = _raster_runs(dry, width_d)
	if changed_w:
		_wet_points_cached = wet
		_wet_width = width_w
		_wet_runs = _raster_runs(wet, width_w)
	if changed_w or moved:
		_wet_batch = _make_cable_batch(_wet_runs, [], clip)
	if changed_d or changed_w or moved:
		# The old buffer used replacement, not alpha-over. Do not double-paint
		# the float junction or crossings while the wet line fades after a break.
		_dry_batch = _make_cable_batch(_dry_runs, _wet_runs, clip)
	_last_clip = clip
	_dry_ink = dry_color
	_wet_ink = wet_color
	pixel_cable.position = Vector2(camera)
	pixel_cable.queue_redraw()

func _snapped_cable(line: Line2D, active: bool) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if not active:
		return pts
	var controls := line.points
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

func _make_cable_batch(runs: Array[Vector3i], cover: Array[Vector3i], clip: Rect2i) -> PackedVector2Array:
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
		if left > right:
			continue
		while cursor < cover.size() and (cover[cursor].x < span.x or (cover[cursor].x == span.x and cover[cursor].z < left)):
			cursor += 1
		var k := cursor
		while k < cover.size():
			var block := cover[k]
			if block.x != span.x or block.y > right:
				break
			_append_cable_span(out, left, mini(block.y - 1, right), span.x, clip.position)
			left = maxi(left, block.z + 1)
			if left > right:
				break
			k += 1
		_append_cable_span(out, left, right, span.x, clip.position)
	return out

func _draw_pixel_cables() -> void:
	if not _dry_batch.is_empty():
		pixel_cable.draw_multiline(_dry_batch, _dry_ink, 1.0, false)
	if not _wet_batch.is_empty():
		pixel_cable.draw_multiline(_wet_batch, _wet_ink, 1.0, false)


## Child of the unscaled world root; the parent camera handles presentation.
func present(state: State) -> void:
	var lifting := state.lifting
	winch.position=state.pulley_anchor
	puck.position=state.hook
	entry_anchor.position=_float_point(state)
	sprite.frame=clampi(roundi(state.tilt/physics.pose_step)+PuckFrames/2,0,PuckFrames-1)
	var airborne := state.mode in [State.SURFACE_AIM,State.CASTING] or state.mode==State.RETURNING
	var broken := state.mode==State.SNAPPED
	var old_alpha := 1.0
	var spare_alpha := 0.0
	var break_fade_end := maxf(SPARE_FADE_START+.01,float(state.tuning.snap_return_seconds))
	if broken:
		old_alpha=1.0-smoothstep(BREAK_PUCK_FADE_START,BREAK_PUCK_FADE_END,state.clock)
		spare_alpha=smoothstep(SPARE_FADE_START,break_fade_end,state.clock)
	puck.visible=old_alpha>.001
	puck.modulate.a=old_alpha
	spare.position=state.home_anchor+sprite.position
	spare.visible=spare_alpha>.001
	spare.modulate.a=spare_alpha
	_approach_tension(0.0 if broken else tension_for(state,lifting or state.mode==State.RETURNING),state.phase)
	var dry_start := winch.position
	var eye_point := puck.position+eye.position
	dock_cable.width=physics.line_width
	underwater_cable.width=physics.line_width
	dock_cable.default_color=physics.dry_color
	underwater_cable.modulate.a=1.0
	if airborne:
		underwater_cable.visible=false
		var slack := minf(physics.surface_slack,absf(eye_point.x-dry_start.x)*.035)
		dock_cable.points=_curve(dry_start,eye_point,slack,physics.sway_amplitude*.42,state.phase)
		_paint_pixel_cables(state)
		return
	var dry_end := entry_anchor.position.lerp(state.home_anchor+eye.position,spare_alpha)
	dock_cable.points=_curve(dry_start,dry_end,minf(physics.surface_slack,absf(dry_end.x-dry_start.x)*.025),physics.sway_amplitude*.38,state.phase)
	underwater_cable.visible=true
	var end_point := eye_point
	if broken:
		underwater_cable.modulate.a=1.0-smoothstep(BROKEN_ROPE_FADE_START,BROKEN_ROPE_FADE_END,state.clock)
		underwater_cable.visible=underwater_cable.modulate.a>.001
		var retract := smoothstep(0.0,VISUAL_BREAK_RECOIL,state.clock)
		end_point=(state.abort_from+Vector2(0,-19)).lerp(entry_anchor.position+Vector2(0,7),retract)
		end_point.x+=sin(state.clock*24.0)*6.0*(1.0-retract)
	underwater_cable.default_color=physics.wet_color.lerp(physics.deep_color,clampf((end_point.y-State.SURFACE)/SUBMERGED_TINT_RANGE,0.0,1.0)*.7)
	underwater_cable.points=_wet_points(entry_anchor.position,end_point,state.phase)
	_paint_pixel_cables(state)
