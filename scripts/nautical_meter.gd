@tool
extends ProgressBar
## Brass-enamel instruments share the approved dimensional casing. A
## purchased rank has its own inset framed cell; compact timer/line gauges
## are continuous. Real Range values and all existing animation are unchanged.
const CASING:StyleBox=preload("res://scenes/ui/brass_r102/meter_track.tres")
const CELL:Texture2D=preload("res://art/ui/brass_r102/rank_cell.png")
const GLASS:Texture2D=preload("res://art/ui/brass_r102/rank_fill.png")
const V2_CELL:Texture2D=preload("res://art/ui/variant2/rank_empty_r111.png")
const V2_FILL:Texture2D=preload("res://art/ui/variant2/rank_filled_r111.png")
@export var luminous_cells:bool=false
@export var compact:bool=false:
	set(value):
		compact=value
		queue_redraw()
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
	if not compact:step=0.0
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	value_changed.connect(_value_moved)
	resized.connect(queue_redraw)
	visibility_changed.connect(queue_redraw)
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

## These rects are also used for the actual drawing, keeping all fill
## pieces inside their own cells rather than stretching over a border.
func meter_rect()->Rect2:
	return Rect2(Vector2.ZERO,Vector2(floorf(size.x),floorf(size.y)))

func section_rects()->Array[Rect2]:
	var outer:=meter_rect()
	var rail:=Rect2(2,2,outer.size.x-4,outer.size.y-4) if compact else Rect2(3,2,outer.size.x-6,outer.size.y-4)
	var count:=section_count()
	var gap:=minf(1.4,maxf(0.5,(rail.size.x-float(count)*3.0)/float(count-1))) if count>1 else 0.0
	var usable:=rail.size.x-gap*(count-1)
	var cells:Array[Rect2]=[]
	if usable<=float(count)*1.2 or rail.size.y<=0.0:return cells
	for i in range(count):
		var left:=rail.position.x+float(i)*(usable/float(count)+gap)
		var right:=rail.position.x+float(i+1)*usable/float(count)+float(i)*gap
		cells.append(Rect2(left,rail.position.y,right-left,rail.size.y))
	return cells

func inner_rect(cell:Rect2)->Rect2:
	return cell.grow(-.55 if compact else -minf(1.5,maxf(.24,minf(cell.size.x,cell.size.y)*.18)))

const CLEAN_GLASS:Texture2D=preload("res://art/ui/variant2/clean_r114/liquid.png")
var _outer_style:StyleBoxFlat
var _inner_style:StyleBoxFlat
var _cell_style:StyleBoxFlat

func _new_style(bg:Color,edge:Color,corner:int,border:int)->StyleBoxFlat:
	var base:=StyleBoxFlat.new()
	base.bg_color=bg
	base.border_color=edge
	base.set_border_width_all(border)
	base.set_corner_radius_all(corner)
	base.anti_aliasing=true
	base.anti_aliasing_size=.8
	base.corner_detail=8
	return base

func _styles()->void:
	if _outer_style!=null:return
	_outer_style=_new_style(Color("#181f21"),Color("#a17a50"),4,1)
	_inner_style=_new_style(Color("#132427"),Color("#353e3c"),3,1)
	_cell_style=_new_style(Color("#1c2a2c"),Color("#695c49"),2,1)

func _rounded_fill(cell:Rect2,fraction:float)->void:
	var w:=cell.size.x*clampf(fraction,0.0,1.0)
	if w<=0.03 or cell.size.y<=0.03:return
	var destination:=Rect2(cell.position,Vector2(w,cell.size.y))
	var cut:=minf(minf(w,cell.size.y)*.32,1.8)
	var points:=_octagon(destination,cut)
	var uv:=PackedVector2Array()
	for point in points:
		uv.append((point-cell.position)/cell.size)
	if compact:
		draw_colored_polygon(points,accent)
	else:draw_polygon(points,PackedColorArray([Color.WHITE]),uv,CLEAN_GLASS)

func _draw()->void:
	var outer:=meter_rect()
	if outer.size.x<5.0 or outer.size.y<3.0:return
	_styles()
	draw_style_box(_outer_style,outer)
	var interior:=outer.grow(-1.0)
	if interior.size.x<1 or interior.size.y<1:return
	draw_style_box(_inner_style,interior)
	if compact:
		var f:=clampf((value-min_value)/maxf(.000001,max_value-min_value),0.0,1.0)
		_rounded_fill(interior.grow(-.6),f)
		return
	var cells:=section_rects()
	for i in range(cells.size()):
		var cell:=cells[i]
		if cell.size.x<0.7 or cell.size.y<1:continue
		draw_style_box(_cell_style,cell)
		var inner:=inner_rect(cell)
		if inner.size.x>0.3 and inner.size.y>0.3:
			_rounded_fill(inner,section_fraction(i))
