extends ProgressBar
## Nautical rank instrument. Each real purchased rank occupies one engraved
## compartment; the native Range and existing rank tween remain authoritative.
@export var accent: Color = Color("#d69a5e"):
	set(value):
		accent=value
		queue_redraw()
@export var segments: int = 0:
	set(value):
		segments=maxi(0,value)
		queue_redraw()

func _ready()->void:
	var clear:=StyleBoxEmpty.new()
	add_theme_stylebox_override("background",clear)
	add_theme_stylebox_override("fill",clear)
	show_percentage=false
	step=0.0
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	value_changed.connect(_value_moved)
	resized.connect(queue_redraw)
	queue_redraw()

## Continuous gauges move far less than a visible step per frame. Redraw the
## engraved artwork only when its fill edge has moved a quarter of a unit.
var _drawn_step:=-1
func _value_moved(_value:float)->void:
	var step_now:=roundi((value-min_value)/maxf(.000001,max_value-min_value)*size.x*4.0)
	if step_now==_drawn_step and value>min_value and value<max_value:return
	_drawn_step=step_now
	queue_redraw()

func section_count()->int:
	return maxi(1,segments if segments>0 else roundi(max_value-min_value))

func section_fraction(index:int)->float:
	var count:=section_count()
	if index<0 or index>=count or max_value<=min_value:return 0.0
	return clampf((value-min_value)*float(count)/(max_value-min_value)-float(index),0.0,1.0)

func _octagon(rect:Rect2,cut:float)->PackedVector2Array:
	var x:=rect.position.x
	var y:=rect.position.y
	var r:=rect.end.x
	var b:=rect.end.y
	cut=minf(cut,minf(rect.size.x,rect.size.y)*.5)
	return PackedVector2Array([Vector2(x+cut,y),Vector2(r-cut,y),Vector2(r,y+cut),Vector2(r,b-cut),Vector2(r-cut,b),Vector2(x+cut,b),Vector2(x,b-cut),Vector2(x,y+cut)])

func _clip_right(points:PackedVector2Array,end_x:float)->PackedVector2Array:
	var out:=PackedVector2Array()
	if points.is_empty():return out
	var previous:=points[points.size()-1]
	for point in points:
		var previous_inside:=previous.x<=end_x
		var point_inside:=point.x<=end_x
		if previous_inside!=point_inside:
			var fraction:float=(end_x-previous.x)/(point.x-previous.x)
			var edge:=previous.lerp(point,fraction)
			if out.is_empty() or not out[out.size()-1].is_equal_approx(edge):out.append(edge)
		if point_inside and (out.is_empty() or not out[out.size()-1].is_equal_approx(point)):
			out.append(point)
		previous=point
	if out.size()>1 and out[0].is_equal_approx(out[out.size()-1]):out.remove_at(out.size()-1)
	return out

func _rivet(center:Vector2)->void:
	var rim:=PackedVector2Array([center+Vector2(0,-2),center+Vector2(2,0),center+Vector2(0,2),center+Vector2(-2,0)])
	draw_colored_polygon(rim,Color("#43291e"))
	var cap:=PackedVector2Array([center+Vector2(0,-1.5),center+Vector2(1.5,0),center+Vector2(0,1.5),center+Vector2(-1.5,0)])
	draw_colored_polygon(cap,Color("#c79458"))
	draw_rect(Rect2(center-Vector2(.5,1),Vector2(1,1)),Color("#ffe4a9"))

func _draw()->void:
	var w:=floorf(size.x)
	var h:=floorf(size.y)
	if w<18.0 or h<8.0:return
	# Layered engraved copper outer frame with clipped corners and brass end caps.
	draw_colored_polygon(_octagon(Rect2(0,0,w,h),2),Color("#35241c"))
	draw_colored_polygon(_octagon(Rect2(1,1,w-2,h-2),1.5),Color("#a76d3e"))
	draw_line(Vector2(3,1.5),Vector2(w-3,1.5),Color("#f4cd8e"),1.0,false)
	draw_line(Vector2(3,h-1.5),Vector2(w-3,h-1.5),Color("#5e3827"),1.0,false)
	var rail:=Rect2(6,2,w-12,h-4)
	draw_colored_polygon(_octagon(rail,1.5),Color("#10202c"))
	_rivet(Vector2(3.5,h*.5))
	_rivet(Vector2(w-3.5,h*.5))
	var count:=section_count()
	var gap:=2.0 if count>1 else 0.0
	var usable:=rail.size.x-gap*(count-1)
	if usable<float(count)*3.0:return
	# Each compartment has an independent metallic rim and shaded navy
	# enamel, so unearned, partial and fully earned ranks are unmistakable.
	for i in range(count):
		var left:=roundf(rail.position.x+float(i)*(usable/float(count)+gap))
		var right:=roundf(rail.position.x+float(i+1)*usable/float(count)+float(i)*gap)
		var cell:=Rect2(left,3,right-left,h-6)
		draw_colored_polygon(_octagon(cell,1.5),Color("#785338"))
		var inner:=cell.grow(-1.0)
		draw_colored_polygon(_octagon(inner,.8),Color("#152733"))
		draw_line(Vector2(inner.position.x+1,inner.position.y+.5),Vector2(inner.end.x-1,inner.position.y+.5),Color("#0a1723"),.7,false)
		var progress:=section_fraction(i)
		if progress*inner.size.x>.05:
			var end_x:=lerpf(inner.position.x,inner.end.x,progress)
			var fill:=_clip_right(_octagon(inner,.8),end_x)
			if fill.size()>=3:
				var top:=accent.lerp(Color("#ffe2a0"),.44)
				var bottom:=accent.darkened(.32)
				var shades:=PackedColorArray()
				for point in fill:
					shades.append(top.lerp(bottom,clampf((point.y-inner.position.y)/inner.size.y,0.0,1.0)))
				draw_polygon(fill,shades)
				if end_x-inner.position.x>2.0:
					draw_line(Vector2(inner.position.x+1,inner.position.y+.5),Vector2(end_x-.5,inner.position.y+.5),Color("#ffde9a"),.65,false)
		if i<count-1:
			var divider:=right+gap*.5
			draw_rect(Rect2(divider-.5,3,1,h-6),Color("#ad7746"))
			draw_rect(Rect2(divider-.5,3,1,1),Color("#f0c888"))
