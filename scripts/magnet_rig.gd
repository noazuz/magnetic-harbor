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

## Velocity integrator. Exponential response is stable at variable/sub-step dt;
## the controller applies its cable, terrain and surface collision constraints.
func step_motion(velocity: Vector2, horizontal: float, lifting: bool, cargo_count: int, delta: float, steering_speed: float, tuning: Resource) -> Vector2:
	if delta<=0.0:
		return velocity
	var axis := clampf(horizontal,-1.0,1.0)
	var load_factor := physics.loaded_speed_factor(cargo_count)
	var target_x := axis*maxf(steering_speed*physics.minimum_loaded_speed,steering_speed-float(cargo_count)*float(tuning.load_drag_per_find))
	var target_y := -physics.lift_speed*load_factor if lifting else float(tuning.sink_speed)*(1.0-physics.buoyancy_fraction)*load_factor
	var response := float(tuning.steering_response) if absf(axis)>physics.MIN_AXIS else float(tuning.braking_response)
	var vertical_response := physics.lift_response if lifting else float(tuning.sink_response)
	return Vector2(
		lerpf(velocity.x,target_x,1.0-exp(-response*delta)),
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

## Child of the unscaled world root; the parent camera handles presentation.
func present(state: State) -> void:
	var lifting := state.lifting
	winch.position=state.pulley_anchor
	puck.position=state.hook.round()
	entry_anchor.position=state.entry+Vector2(0,sin(state.phase*3.0)*.85)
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
	var slack := minf(physics.max_slack,absf(end_point.x-entry_anchor.position.x)*.055)*(1.0-tension*.94)
	var wave := physics.sway_amplitude*(1.0-tension*.83)
	underwater_cable.points=_curve(entry_anchor.position,end_point,slack,wave,state.phase)
