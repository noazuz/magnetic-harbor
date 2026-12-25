extends SceneTree
const Stock=preload("res://scripts/water_stock.gd")
const Catalog=preload("res://scripts/salvage_catalog.gd")
const Ledger=preload("res://scripts/catch_ledger.gd")
const Tutorial=preload("res://scripts/tutorial_progress.gd")
var g
var passed:=0
var failed:=0
func _initialize():call_deferred("run")
func check(condition:bool,label:String):
	if condition:passed+=1
	else:
		failed+=1
		push_error("R44 STOCK "+label)
func audit(s)->bool:
	var rects:Array[Rect2]=[]
	for i in range(s.sites.size()):
		if not s.available(i):continue
		var p:Vector2=s.position(i)
		var half:Vector2=g.collision_region.loot_half_size(s.kind(i))
		if p.distance_to(g.constrain_salvage(p,maxf(half.x,half.y)))>.05 or not g.collision_region.decor_clear(p,half):return false
		var rect:=Rect2(p-half,half*2.0)
		for r in rects:
			if rect.intersects(r):return false
		rects.append(rect)
	return true
func run():
	var folder=OS.get_environment("R44_PERF_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	g=load("res://scenes/main.tscn").instantiate()
	g.save_path=""
	g.slot_directory_override=folder.path_join("slots")
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g._configure_region("wreckwater")
	var minima:Array[Vector2]=[Vector2.INF,Vector2.INF]
	var maxima:Array[Vector2]=[-Vector2.INF,-Vector2.INF]
	var bands:=[PackedInt32Array([0,0,0,0]),PackedInt32Array([0,0,0,0])]
	var seeds:Dictionary={}
	for trial in range(12):
		var s=Stock.new()
		s.bind(g,{})
		seeds[s.layout_seed]=true
		check(s.active_count()==59,"seed "+str(trial)+" active 59")
		var starters:=0
		var ordinary:=0
		var cargo:=0
		for i in range(s.sites.size()):
			if not s.available(i):continue
			var is_cargo:=Catalog.is_cargo(s.kind(i))
			if s._is_starter(i):
				if not is_cargo:starters+=1
			var p:Vector2=s.sites[i].anchor
			var k:=1 if is_cargo else 0
			if is_cargo:cargo+=1
			else:ordinary+=1
			minima[k]=minima[k].min(p)
			maxima[k]=maxima[k].max(p)
			var band:=clampi(floori((p.y-100.0)/1000.0),0,3)
			bands[k][band]+=1
		check(starters==3 and cargo>0 and ordinary>3,"seed "+str(trial)+" starter and mixed materials")
		check(audit(s),"seed "+str(trial)+" no initial overlap / rock / decor")
		s.tick(.77,1.0)
		check(audit(s),"seed "+str(trial)+" moving poses legal")
		var i:=randi_range(3,s.sites.size()-1)
		var prior:Vector2=s.sites[i].anchor
		check(s.take(i) and s.land(i) and s.active_count()==59 and s.available(i) and s.visibility(i)>.99 and s.sites[i].anchor.distance_to(prior)>20.0,"seed "+str(trial)+" immediate random replacement")
		check(audit(s),"seed "+str(trial)+" remixed poses legal")
	check(seeds.size()==12,"independent seeds")
	for k in range(2):
		check(maxima[k].x-minima[k].x>700 and maxima[k].y-minima[k].y>3100,"both kinds unrestricted broad x/y")
		var full:=true
		for n in bands[k]:
			if n<=0:full=false
		check(full,"both kinds across four depth bands")
	print("R44 STOCK ",passed,"/",passed+failed," bounds=",minima," -> ",maxima," bands=",bands," seeds=",seeds.size())
	quit(0 if failed==0 else 1)
