extends SceneTree
const Stock=preload("res://scripts/water_stock.gd")
var g
func _initialize():call_deferred("run")
func run():
	g=load("res://scenes/main.tscn").instantiate()
	g.save_path=""
	g.slot_directory_override=OS.get_environment("R44_HARBOR_FOLDER")
	root.add_child(g)
	await process_frame
	g.set_process(false)
	var mins:=Vector2.INF
	var maxs:=-Vector2.INF
	var bands:=PackedInt32Array([0,0,0,0])
	var invalid:=0
	var total:=0
	var seeds:Dictionary={}
	for trial in range(12):
		var s=Stock.new()
		s.bind(g,{})
		seeds[s.layout_seed]=true
		for i in range(s.sites.size()):
			if not s.available(i) or s._is_starter(i):continue
			var p:Vector2=s.sites[i].anchor
			mins=mins.min(p)
			maxs=maxs.max(p)
			var band:=clampi(int((p.y-g.SURFACE)/(g._cargo_ceiling(p.x)-g.SURFACE)*4),0,3)
			bands[band]+=1
			if p.y>g._cargo_ceiling(p.x) or p.y<=g.SURFACE:invalid+=1
			total+=1
	print("HARBOR 12 seeds ",seeds.size()," total ",total," bounds ",mins," to ",maxs," bands ",bands," invalid ",invalid)
	quit(0 if seeds.size()==12 and invalid==0 and bands[0]>0 and bands[1]>0 and bands[2]>0 and bands[3]>0 else 1)