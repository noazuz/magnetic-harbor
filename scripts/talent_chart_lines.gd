extends Control
## Static chart routes are redrawn only when the model or selection changes.
var _catalog: Array[Dictionary] = []
var _centers: Dictionary = {}
var _states: Dictionary = {}
var _selection := ""
var _accents: Dictionary = {"magnet":Color("#daa16f"),"explorer":Color("#78bab2"),"merchant":Color("#dec480"),"defense":Color("#94aee0")}

func present(catalog: Array[Dictionary], centers: Dictionary, states: Dictionary, selected: String) -> void:
	_catalog = catalog
	_centers = centers
	_states = states
	_selection = selected
	queue_redraw()

# Vertical subtype prerequisite routes stop short of each medallion frame.
# Unrelated columns never draw a connection; future joint research must be
# explicitly designed, not inferred from proximity.
const MEDALLION_HALF := 21.0
const ROUTE_CLEARANCE := 3.0

func route_points(a:Vector2,b:Vector2)->PackedVector2Array:
	var delta:=b-a
	if delta.length_squared()<0.01:return PackedVector2Array()
	var direction:=delta.normalized()
	var edge_distance:=(MEDALLION_HALF+ROUTE_CLEARANCE)/maxf(absf(direction.x),absf(direction.y))
	if delta.length()<=2.0*edge_distance:return PackedVector2Array()
	return PackedVector2Array([a+direction*edge_distance,b-direction*edge_distance])

func _route(a:Vector2,b:Vector2,accent:Color,active:bool,chosen:bool) -> void:
	var points:=route_points(a,b)
	if points.size()<2:return
	# One narrow copper/steel ligament per real vertical prerequisite.
	# Keep an actual gap before every circular medallion and no crossover.
	var base:=Color("#6b4e3b") if active else Color("#746e5f")
	var gleam:=Color("#d29c60") if active else Color("#a69c84")
	if chosen and active:gleam=Color("#62d7c7")
	draw_polyline(points,Color("#42382e"),3.5,true)
	draw_polyline(points,base,2.6,true)
	var highlight:=PackedVector2Array([points[0]+Vector2(-.55,0),points[1]+Vector2(-.55,0)])
	draw_polyline(highlight,gleam,.85,true)

func _dashes(a:Vector2,b:Vector2,color:Color,width:float) -> void:
	var delta:=b-a
	var distance:=delta.length()
	if distance<.1:return
	var direction:=delta/distance
	var step:=0.0
	while step<distance:
		draw_line(a+direction*step,a+direction*minf(distance,step+3.0),color,width,false)
		step+=5.0

func _draw() -> void:
	var active_items:Dictionary={}
	for item:Dictionary in _catalog:active_items[item.id]=item
	for item:Dictionary in _catalog:
		var id:String=item.id
		if not _centers.has(id):continue
		var branch:String=item.branch
		var accent:Color=_accents.get(branch,Color("#d9ac70"))
		var prereq:Dictionary=item.get("prerequisites",{})
		for raw_id in prereq.keys():
			var previous:String=str(raw_id)
			if not _centers.has(previous) or not active_items.has(previous):continue
			if str(active_items[previous].get("subtype",""))!=str(item.get("subtype","")):continue
			# Only a lower node in the same subtype may be linked.
			if absf(_centers[previous].x-_centers[id].x)>.01 or _centers[previous].y>=_centers[id].y:continue
			var former:Dictionary=_states.get(previous,{})
			var active:=not item.has("mystery") and int(former.get("rank",0))>=int(prereq[raw_id])
			_route(_centers[previous],_centers[id],accent,active,id==_selection or previous==_selection)
