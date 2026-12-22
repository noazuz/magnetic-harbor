extends SceneTree
## Starter solvability after losing everything; cargo continuity across real terrain.
const DT := 1.0/60.0
const Current = preload("res://scripts/water_stock.gd")
var g
var checks:=0
var wrong:=0
func _initialize() -> void: call_deferred("_run")
func eq(ok:bool, label:String) -> void:
	checks+=1
	if not ok:
		wrong+=1
		push_error(label)
func _new() -> void:
	if g: root.remove_child(g);g.free()
	g=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	g.save_path=""
	root.add_child(g)
	g.set_process(false)
func advance_until(mode:int) -> bool:
	for j in range(1200):
		if g.mode==mode:return true
		g._step(DT)
	return false
func _run() -> void:
	_new()
	await process_frame
	for j in range(5000):g._step(DT) # Fill every berth; an extra secret spawn cannot rescue the player.
	eq(g.water.sites.all(func(s):return s.stage==Current.Stage.LOOSE), "All water berths physically occupied")
	for id in [9,0]:
		g._begin_cast(g.water.position(id).x)
		eq(advance_until(g.DIVING), "Real starter dive")
		eq(advance_until(g.SNAPPED) and g.water.sites[id].stage==Current.Stage.FALLING, "Six-second deadline drops the real starter "+str(id))
		eq(advance_until(g.SURFACE_AIM), "Returns to dock")
	eq(g.ledger.coins==0 and g.ledger.total_quantity()==0, "Player genuinely bankrupt and unequipped")
	var last: Array[Vector2]=[g.water.position(9),g.water.position(0)]
	var crossed: Array[bool]=[false,false]
	var deep: Array[bool]=[false,false]
	var visible:=true
	var smooth:=true
	var serial_before:int=g.water.serial
	for tick in range(3600):
		g._step(DT)
		var ids: Array[int]=[9,0]
		for k in range(2):
			var i:=ids[k]
			var p:Vector2=g.water.position(i)
			var flag:int=g.water.sites[i].stage
			crossed[k]=crossed[k] or flag==Current.Stage.IN_CURRENT
			deep[k]=deep[k] or (flag==Current.Stage.SETTLED and p.y-g.SURFACE>g.cable_limit+10)
			visible=visible and g.water.visibility(i)>.999
			smooth=smooth and last[k].distance_to(p)<2.2
			last[k]=p
	eq(deep[0] and deep[1],"Both original items actually settle beyond starter cable")
	eq(crossed[0] and crossed[1] and visible and smooth and g.water.serial==serial_before, "Both old physical pieces return on continuously visible paths with no respawn or teleport")
	eq(g.water.position(9).y-g.SURFACE<g.cable_limit and g.water.available(9),"Bankrupt player has a reachable catch again")
	g._begin_cast(g.water.position(9).x)
	advance_until(g.DIVING)
	for j in range(300):
		if 9 in g.carry:break
		g._step(DT)
	eq(9 in g.carry,"Same recovered wire can be hooked by unupgraded gear")
	g.lifting=true;advance_until(g.SURFACE_AIM)
	g.inventory_ui.set_open(true)
	eq(g.sell_item(4) and g.ledger.coins==2,"Real starter recovery reaches a legal sale")
	_new()
	for id in ["line","time","speed"]:g.ledger.upgrades[id]=g.rules.cap(id)
	g._sync_outfit();g._begin_cast(235);advance_until(g.DIVING)
	var peak:=0.0
	var grounded:=false
	var was_attached:=false
	var relative:=Vector2.ZERO
	for j in range(1250):
		g._step(DT)
		if 9 not in g.carry:continue
		var on_puck:Vector2=g.renderer._attachment(9,g.carry.find(9))-g.hook
		if was_attached:peak=maxf(peak,absf(on_puck.x-relative.x))
		relative=on_puck;was_attached=true
		if absf(g.hook.y-g.floor_for_magnet(g.hook.x))<.15:grounded=true
	eq(grounded and peak<2.0,"Actual carried wire tucks into a floor pose without a lateral jump")
	var continuous:=true
	# Exercise slope sign changes at fixed clearance. Attachment may bend; its chosen side stays consistent.
	for clearance:float in [0.0,3.0,9.0,19.0,24.0]:
		var prior:=Vector2.ZERO;var initial:=true
		for x in range(180,780):
			g.hook=Vector2(x,g.floor_for_magnet(x)-clearance)
			var item:Vector2=g.renderer._attachment(9,g.carry.find(9))
			if not initial:continuous=continuous and absf((item-g.hook).x-prior.x)<1
			continuous=continuous and item.y<=g._cargo_ceiling(item.x)+.01
			prior=item-g.hook;initial=false
	eq(continuous,"3000 real contour poses: stable sides, no buried cargo")
	print("DRIFT_RECOVERY ",checks-wrong,"/",checks," max relative lateral motion/frame ",peak)
	quit(0 if wrong==0 else 1)
