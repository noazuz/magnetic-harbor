@tool
extends ProgressBar
## Selected nautical experience gauge: exact source-derived frame, dark track,
## blue liquid artwork, static dial and independent needle. The native Range
## remains the only progress value. Other meters retain their original style.
const FRAME=preload("res://art/ui/brass_r102/xp_frame.png")
const LIQUID=preload("res://art/ui/variant2/xp_fill_teal_r111.png")
const LIQUID_FLOW=preload("res://art/ui/variant2/xp_flow_teal_r111.png")
const DIAL=preload("res://art/ui/brass_r102/xp_dial.png")
const NEEDLE=preload("res://art/ui/brass_r102/xp_needle.png")
const PIN=preload("res://art/ui/brass_r102/xp_pin.png")
@export var reference_chrome:bool=false
const EXACT_FRAME:Texture2D=preload("res://art/ui/variant2/clean_r114/xp_housing.png")
const EXACT_LIQUID:Texture2D=preload("res://art/ui/variant2/clean_r114/liquid.png")
const EXACT_NEEDLE:Texture2D=preload("res://art/ui/variant2/clean_r114/xp_needle.png")
const EXACT_SIZE:=Vector2(2100,435)
const EXACT_TUBE:=Rect2(557,178,1327,132)
const EXACT_CENTER:=Vector2(297,215)
const ART_SIZE:=Vector2(244,44)
const COMPASS_CENTER:=Vector2(21.0,22.0)
const TRACK_LEFT:=42.0
const TRACK_RIGHT:=230.0
# Actual water atlas alpha is in y12..24. Fit it into the centered inner
# glass (not along its lower edge), retaining every original flow frame.
const LIQUID_SOURCE_TOP:=11.0
const LIQUID_SOURCE_HEIGHT:=14.0
const LIQUID_TOP:=16.0
const LIQUID_HEIGHT:=18.0
const TURN_SECONDS:=0.96
const FLOW_FRAMES:=60
const FLOW_FPS:=30.0
const SPARK_SECONDS:=0.78
var _liquid_frame:int=0
var _liquid_clock:=0.0
var _spark_age:=SPARK_SECONDS
var _spark_tick:=0
var compass_angle:float=0.0:
	set(value):
		compass_angle=value
		queue_redraw()
var _turn_target:=0.0
var _compass_motion:Tween

func _ready()->void:
	var clear:=StyleBoxEmpty.new()
	add_theme_stylebox_override("background",clear)
	add_theme_stylebox_override("fill",clear)
	show_percentage=false
	step=0.0
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	value_changed.connect(func(_value:float)->void:
		queue_redraw()
		_sync_animation_activity())
	visibility_changed.connect(_sync_animation_activity)
	resized.connect(queue_redraw)
	_sync_animation_activity()
	queue_redraw()

func _sync_animation_activity()->void:
	var active:=not Engine.is_editor_hint() and is_visible_in_tree() and not ButtonFeedback.reduced_motion
	if not active:
		_liquid_clock=0.0
		_liquid_frame=0
		_spark_age=SPARK_SECONDS
		queue_redraw()
	set_process(active and (value>min_value or _spark_age<SPARK_SECONDS))

func _process(delta:float)->void:
	if not is_visible_in_tree() or ButtonFeedback.reduced_motion:
		_sync_animation_activity()
		return
	var old_frame:=_liquid_frame
	_liquid_clock=fmod(_liquid_clock+delta,FLOW_FRAMES/FLOW_FPS)
	_liquid_frame=int(_liquid_clock*FLOW_FPS)%FLOW_FRAMES
	var old_spark_tick:=_spark_tick
	if _spark_age<SPARK_SECONDS:
		_spark_age=minf(SPARK_SECONDS,_spark_age+delta)
		_spark_tick=ceili(_spark_age*24.0)
	if old_frame!=_liquid_frame or old_spark_tick!=_spark_tick:queue_redraw()
	if value<=min_value and _spark_age>=SPARK_SECONDS:set_process(false)

func reset_compass()->void:
	if _compass_motion!=null and _compass_motion.is_valid(): _compass_motion.kill()
	_turn_target=0.0
	compass_angle=0.0
	_spark_age=SPARK_SECONDS
	_sync_animation_activity()

func celebrate_level()->void:
	if Engine.is_editor_hint() or ButtonFeedback.reduced_motion: return
	# Each accepted genuine level-up contributes exactly one revolution;
	# a second event while moving retains the outstanding rotational distance.
	_spark_age=0.0
	_spark_tick=0
	_sync_animation_activity()
	_turn_target+=TAU
	if _compass_motion!=null and _compass_motion.is_valid():_compass_motion.kill()
	var duration:=TURN_SECONDS*(_turn_target-compass_angle)/TAU
	_compass_motion=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_compass_motion.tween_property(self,"compass_angle",_turn_target,duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func artwork_rect()->Rect2:
	var design:=EXACT_SIZE if reference_chrome else ART_SIZE
	var factor:=minf(size.x/design.x,size.y/design.y)
	var dimensions:=design*factor
	return Rect2((size-dimensions)*.5,dimensions)

func liquid_rect(fraction:float)->Rect2:
	var art:=artwork_rect()
	if reference_chrome:
		var exact_factor:=art.size.x/EXACT_SIZE.x
		return Rect2(art.position+EXACT_TUBE.position*exact_factor,Vector2(EXACT_TUBE.size.x*clampf(fraction,0.0,1.0),EXACT_TUBE.size.y)*exact_factor)
	var factor:=art.size.x/ART_SIZE.x
	var width:=(TRACK_RIGHT-TRACK_LEFT)*clampf(fraction,0.0,1.0)
	return Rect2(art.position+Vector2(TRACK_LEFT,LIQUID_TOP)*factor,Vector2(width,LIQUID_HEIGHT)*factor)

func _draw()->void:
	if size.x<=0.0 or size.y<=0.0:return
	if reference_chrome:
		_draw_reference()
		return
	var artwork:=artwork_rect()
	var factor:=artwork.size.x/ART_SIZE.x
	var origin:=artwork.position
	draw_texture_rect(FRAME,artwork,false)
	var fraction:=clampf((value-min_value)/(max_value-min_value),0.0,1.0) if max_value>min_value else 0.0
	_draw_clean_liquid(liquid_rect(1.0),fraction)
	var center:=origin+COMPASS_CENTER*factor
	var disk_size:=Vector2(49,49)*factor
	# The brass housing, etched rose and gold pivot remain fixed. Only the
	# transparent red/ivory needle is affected by the animation transform.
	draw_texture_rect(DIAL,Rect2(center-disk_size*0.5,disk_size),false)
	draw_set_transform(center,compass_angle)
	draw_texture_rect(NEEDLE,Rect2(-disk_size*0.5,disk_size),false)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(PIN,Rect2(center-disk_size*0.5,disk_size),false)
	if _spark_age<SPARK_SECONDS and not Engine.is_editor_hint() and not ButtonFeedback.reduced_motion:
		_draw_level_sparks(center,disk_size.x*.5)

func _draw_level_sparks(center:Vector2,radius:float)->void:
	# Five small deterministic pixel glints drift away from the left-hand
	# compass rim. No texture allocation, node churn or particles while hidden.
	var angles:PackedFloat32Array=PackedFloat32Array([-2.72,-2.14,-1.47,2.52,1.85])
	for i in range(angles.size()):
		var age:=_spark_age-float(i)*.035
		if age<0.0 or age>.59:continue
		var t:=clampf(age/.59,0.0,1.0)
		var alpha:=smoothstep(0.0,.15,t)*(1.0-smoothstep(.38,1.0,t))
		var position:Vector2=(center+Vector2.from_angle(angles[i])*(radius*.72+5.3*smoothstep(0.0,1.0,t))).round()
		var tint:=Color(1.0,.88,.51,alpha)
		draw_rect(Rect2(position,Vector2.ONE),tint)
		if i%2==0 and t<.62:
			tint.a*=.64
			draw_rect(Rect2(position-Vector2(1,0),Vector2(3,1)),tint)
			draw_rect(Rect2(position-Vector2(0,1),Vector2(1,3)),tint)



func _draw_reference()->void:
	var art:=artwork_rect()
	var f:=art.size.x/EXACT_SIZE.x
	draw_texture_rect(EXACT_FRAME,art,false)
	var fraction:=clampf((value-min_value)/maxf(.000001,max_value-min_value),0.0,1.0)
	_draw_clean_liquid(liquid_rect(1.0),fraction)
	var center:=art.position+EXACT_CENTER*f
	var disk:=Vector2(240,240)*f
	draw_set_transform(center,compass_angle)
	draw_texture_rect(EXACT_NEEDLE,Rect2(-disk*.5,disk),false)
	draw_set_transform(Vector2.ZERO)
	if _spark_age<SPARK_SECONDS and not Engine.is_editor_hint() and not ButtonFeedback.reduced_motion:_draw_level_sparks(center,190*f)

## One continuously clipped capsule; fixed source UVs prevent any
## geometry stretching, duplicate rectangles, or leftover sample fill.
## At tiny fractions radius shrinks, so 1% still draws a valid cap.
func _draw_clean_liquid(full:Rect2,fraction:float)->void:
	var width:=full.size.x*clampf(fraction,0.0,1.0)
	if width<=0.02 or full.size.y<=0.02:return
	var r:=minf(width,full.size.y)*.44
	var points:=PackedVector2Array()
	var middle:=full.position.y+full.size.y*.5
	# For a very narrow fill use a small rounded bar, full tube height.
	var right:=full.position.x+width
	var h:=full.size.y
	var top:=full.position.y
	var bot:=top+h
	for i in range(9):
		var theta:float=-PI*.5+PI*.5*float(i)/8.0
		points.append(Vector2(right-r,top+r)+Vector2.from_angle(theta)*r)
	for i in range(9):
		var theta:float=PI*.5*float(i)/8.0
		points.append(Vector2(right-r,bot-r)+Vector2.from_angle(theta)*r)
	for i in range(9):
		var theta:float=PI*.5+PI*.5*float(i)/8.0
		points.append(Vector2(full.position.x+r,bot-r)+Vector2.from_angle(theta)*r)
	for i in range(9):
		var theta:float=PI+PI*.5*float(i)/8.0
		points.append(Vector2(full.position.x+r,top+r)+Vector2.from_angle(theta)*r)
	var uv:=PackedVector2Array()
	var flow:=0.055*sin(TAU*float(_liquid_frame)/float(FLOW_FRAMES))
	for point in points:uv.append((point-full.position)/full.size+Vector2(flow,0.0))
	draw_polygon(points,PackedColorArray([Color.WHITE]),uv,EXACT_LIQUID)
