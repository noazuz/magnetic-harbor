extends SceneTree
## Focused R30 test: no real save files or user stock are touched.
const Stock=preload("res://scripts/water_stock.gd")
var checks:=0
var failures:=0
var g

func _initialize()->void:
	call_deferred("_run")

func expect(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)

func _run()->void:
	g=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	g.save_path=""
	root.add_child(g)
	g.set_process(false)
	var s = Stock.new()
	s.bind(g,{})
	var count: int=s.active_count()
	var ids: Array[int]=[]
	var types: Dictionary={}
	for i in range(s.sites.size()):
		if s.available(i):
			ids.append(i)
	expect(ids.size()==count,"initial occupied slots")
	var starter_count:=0
	for i in ids:
		if i in g.tuning.shallow_drift_sites:
			starter_count+=1
	expect(starter_count==mini(g.tuning.starter_quota,count),"initial starter quota")
	var i:int=ids[0]
	var serial:int=s.serial
	var progress:float=s.progress
	for j in range(32):
		var old:Vector2=s.sites[i].anchor
		expect(s.take(i),"take stable site")
		expect(s.land(i),"land stable site")
		expect(s.sites[i].stage==Stock.Stage.ARRIVING and not s.available(i),"same tick incoming animation")
		expect(s.visibility(i)==0.0,"starts transparent")
		expect(s.sites[i].anchor.distance_to(old)>1.0,"new location")
		expect(s.active_count()==count,"no stock duplication")
		expect(s.serial==serial and is_equal_approx(s.progress,progress),"banking does not alter periodic timer")
		var kind:int=s.kind(i)
		types[kind]=true
		expect(kind in g.tuning.spawn_kinds,"uses configured material pool")
		expect(s.sites[i].anchor.distance_to(s._bounded(s.sites[i].anchor))<0.01,"legal anchor")
		var snapshot:Dictionary=s.snapshot()
		var restored=Stock.new()
		restored.bind(g,snapshot)
		expect(restored.kind(i)==kind and restored.sites[i].stage==Stock.Stage.ARRIVING and restored.sites[i].anchor.is_equal_approx(s.sites[i].anchor),"snapshot restores randomized type and arrival")
		s.tick(s.sites[i].duration+0.02,0.0)
		expect(s.available(i),"arrival becomes catchable")
	expect(types.size()>=3,"variety from weighted draw")
	var current_kind:int=s.kind(i)
	expect(s.take(i),"take randomized kind")
	s.release(i,s.position(i))
	expect(s.sites[i].stage==Stock.Stage.FALLING,"break still falls")
	for step in range(3):
		s.tick(s.sites[i].duration+0.02,0)
	expect(s.kind(i)==current_kind,"broken line preserves material")
	var legacy:Dictionary=s.snapshot()
	legacy.version=3
	for row in legacy.sites: row.erase("kind")
	var migrated=Stock.new()
	migrated.bind(g,legacy)
	expect(migrated.kind(i)==g.tuning.spawn_kinds[i],"v3 migration restores original material")
	expect(migrated.active_count()==s.active_count(),"v3 migration preserves stable occupancy")
	# A full bay must not grow when replacement is immediate.
	g.tuning.spawn_capacity=count
	var full: int=s.active_count()
	s.take(i)
	s.land(i)
	expect(s.active_count()==full,"at-cap instant replacement")
	print("R30 CATCH RESPAWN ",checks-failures,"/",checks)
	quit(1 if failures else 0)
