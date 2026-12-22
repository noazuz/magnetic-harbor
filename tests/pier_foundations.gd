extends SceneTree
## Footprint regression: actual imported renderer layer follows the collision chart.
const SurfaceView = preload("res://scripts/surface_view.gd")
const PackedChart = preload("res://art/brasswater.png")
const PIER_WIDTH := 154
const WORLD_HEIGHT := 620
const FOREGROUND_ROWS := 166
const MAIN_PILE_X := [22,49,80,109,129]
const PILE_LEAN := [1,-1,1,-1,1]
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _bed(chart: Image, x: int) -> int:
	var p := chart.get_pixel(x, WORLD_HEIGHT+FOREGROUND_ROWS)
	return p.r8+p.g8*256

func _run() -> void:
	var chart: Image = PackedChart.duplicate()
	var bay := preload("res://scenes/bay.tscn").instantiate()
	root.add_child(bay)
	var surface := bay.get_node("НадВодою") as SurfaceView
	await process_frame
	_check(surface.pier.get_width()==PIER_WIDTH,"Preserved footprint width")
	for x in MAIN_PILE_X:
		_check(surface.pier.get_height()>_bed(chart,x),"Pile layer covers seabed at x="+str(x))
	for i in MAIN_PILE_X.size():
		var x: int = MAIN_PILE_X[i]
		var lean: int = PILE_LEAN[i]
		var foot := x+lean
		_check(surface.pier.get_pixel(foot,_bed(chart,foot)-1).a>0.50,"Continuous foot meets bed "+str(x))
		var uninterrupted := true
		for y in range(102,_bed(chart,foot)-3):
			var xx := roundi(x+float(lean)*clampf(float(y-92)/float(_bed(chart,x)-92),0,1))
			if surface.pier.get_pixel(xx,y).a<0.50:
				uninterrupted=false
				break
		_check(uninterrupted,"Pile uninterrupted from shallow to seabed at "+str(x))
	var world:=chart.get_region(Rect2i(0,0,chart.get_width(),WORLD_HEIGHT))
	surface.present(0,Vector2i(0,210))
	_check(surface.visible,"Deep camera still includes pier feet")
	surface.paint(world)
	var contact_x:=130
	var contact_y:=_bed(chart,contact_x)-1
	_check(world.get_pixel(contact_x,contact_y)!=chart.get_pixel(contact_x,contact_y),"Deep foot actually composited")
	var out:=OS.get_cmdline_user_args()
	if not out.is_empty():
		_check(world.get_region(Rect2i(0,0,330,330)).save_png(out[0])==OK,"Rendered geometry image")
	print("PIER FOUNDATIONS: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
