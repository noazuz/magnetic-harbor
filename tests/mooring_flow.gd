extends SceneTree
## Real main scene, isolated on-disk profile. No dependency on the player's saves.
const TICK: float = 1.0/60.0
var scene
var directory := "user://mooring-flow-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
var checks := 0
var errors := 0
func _initialize() -> void:
	call_deferred("_run")
func verify(value: bool, note: String) -> void:
	checks += 1
	if not value:
		errors += 1
		push_error(note)
func restart() -> void:
	if scene:
		root.remove_child(scene)
		scene.free()
	scene = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	scene.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	scene.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	scene.save_path = ""
	scene.slot_directory_override = directory
	# This suite fast-forwards and replaces full scenes. Do not start live
	# audio voices between simulated restarts; native_save_panel covers cues.
	for voice in scene.find_children("*","AudioStreamPlayer",true,false):
		voice.stream = null
	root.add_child(scene)
	# This embedded SceneTree fixture isn't current_scene. Explicitly enter
	# the same real title screen standalone _ready would open.
	scene.open_menu(false)
	scene.set_process(false)
func tick_until(state: int) -> bool:
	for i in range(900):
		if scene.mode==state: return true
		scene._step(TICK)
	return false
## Traverse the actual title buttons and their normal transition. The fixture
## pauses gameplay only *after* the title has fully dismissed, so manual ticks
## and physical key events cannot run underneath the menu.
func choose_voyage(index: int) -> bool:
	var menu=scene.title_menu
	if not menu.visible or menu.resuming:
		return false
	menu.start.pressed.emit()
	await create_timer(menu.tuning.page_seconds+0.08).timeout
	if menu.page!=menu.voyages or menu.changing_page:
		return false
	menu.slot_buttons[index].pressed.emit()
	await create_timer(menu.tuning.fade_seconds+0.08).timeout
	scene.set_process(false)
	return not menu.visible and scene.slots.active_slot==index
func open_slots() -> void:
	scene.open_menu(true)
	scene.title_menu.get_node("Пауза/Завантажити").pressed.emit()

func version(index: int) -> String:
	return str(scene.slot_rows()[index].revision)
func _run() -> void:
	restart()
	await process_frame
	var g = scene
	verify(g.slots.active_slot==-1 and g.slot_rows().size()==3,"Fresh run has three empty slots")
	verify(not g.request_slot("new",1,true),"Dock API refuses actions outside the save panel")
	for row in g.slot_rows(): verify(row.status=="empty","Opening a fresh main scene creates no save")
	var shop = g.shop_ui
	verify(shop._format_value(g.rules.effective("line",0),0)=="8 m","Starting line shows metres")
	verify(shop._format_value(g.rules.effective("line",1),0)=="10.25 m","Next line level shows metres")
	verify(shop._format_value(g.rules.effective("speed",0),2)=="4.3 m/s","Current speed shows metres per second")
	verify(shop._format_value(g.rules.effective("speed",1),2)=="4.9 m/s","Next speed shows metres per second")
	var spawn_index: int = shop.UPGRADE_IDS.find("spawn")
	verify(shop._format_value(6.0,1)=="6 s" and spawn_index >= 0 and shop._format_value(1.5,spawn_index).ends_with("1.50"),"Time and spawn keep their native units")
	var rules = g.rules.duplicate(true)
	rules.метрів_на_піксель = 0.10
	verify(rules.valid() and is_equal_approx(rules.meters(rules.effective("line",0)),16.0) and rules.effective("line",0)==160.0,"Calibration does not rescale physical gameplay")
	rules.початкове_значення_волосіні = 12.0
	verify(is_equal_approx(rules.effective("line",0),120.0) and is_equal_approx(rules.world_units(rules.meters(23.25)),23.25),"Inspector metres round-trip correctly")
	rules.метрів_на_піксель = 0
	verify(not rules.valid(),"Unusable display calibration is rejected")
	var selected: bool = await choose_voyage(0)
	verify(selected and g.slots.active_slot==0,"Title New game selects and binds first slot")
	g._begin_cast(235.0)
	verify(g.slots.active_slot==0 and tick_until(g.DIVING),"First actual cast from selected voyage reaches diving")
	verify(not g.request_slot("delete",0,true,version(0)),"Cannot delete progress while diving")
	for i in range(280):
		if 9 in g.carry: break
		g._step(TICK)
	verify(9 in g.carry,"First reachable wire still exists")
	for i in range(30):g._step(TICK)
	var hold := InputEventKey.new()
	hold.keycode=KEY_SPACE;hold.physical_keycode=KEY_SPACE;hold.pressed=true
	root.push_input(hold,true)
	for k in range(600):
		if g.hook.y<g.SURFACE or g.mode!=g.DIVING:break
		g._step(TICK)
	verify(g.mode==g.DIVING and g.hook.y<g.SURFACE and g.ledger.total_quantity()==0,"Holding Space physically emerges without depositing until bank")
	verify(tick_until(g.SURFACE_AIM) and g.ledger.total_quantity()==1 and g.ledger.coins==0,"Landing only banks items")
	hold.pressed=false;root.push_input(hold,true)
	open_slots()
	verify(g.request_slot("save",1) and g.slots.active_slot==1,"Save as makes independent second slot")
	var items: Array[int] = [0,1,2]
	g.ledger.land(items)
	var second_stock: int=g.ledger.total_quantity()
	verify(second_stock==4,"Second slot can progress independently")
	verify(not g.request_slot("save",0) and not g.request_slot("delete",0,false,version(0)),"Overwrite/delete require explicit confirmation")
	verify(g.request_slot("load",0,true,version(0)) and g.ledger.total_quantity()==1 and g.slots.active_slot==0,"Loading A restores A only")
	verify(not g.request_slot("delete",1,true,"wrong-revision"),"Dialog cannot delete a changed target")
	verify(g.request_slot("new",2,true) and g.ledger.total_quantity()==0 and g.ledger.coins==0,"New save starts independently in third slot")
	verify(g.request_slot("load",1,true,version(1)) and g.ledger.total_quantity()==second_stock,"Switching back restores second run")
	verify(g.request_slot("delete",1,true,version(1)) and g.slots.active_slot==-1 and g.ledger.total_quantity()==0,"Deleting current slot detaches active run immediately")
	restart()
	g=scene
	verify(g.slots.active_slot==-1 and g.slot_rows()[1].status=="empty","Restart/exit does not resurrect deleted slot")
	verify(g.slot_rows()[0].stock==1 and g.slot_rows()[2].status=="ready","Other two slots remain unaffected")
	var continued: bool = await choose_voyage(0)
	verify(continued and g.ledger.inventory[4]==1,"Title Continue loads real saved wire after restart")
	open_slots()
	# Simulate another live window saving slot A to force a fingerprint conflict.
	var concurrent = g.ledger.get_script().new()
	concurrent.setup(g.ledger.storage_path)
	var two: Array[int] = [0,0]
	concurrent.land(two)
	var expected_file := FileAccess.get_file_as_string(g.ledger.storage_path)
	var live_extra: Array[int] = [3,3,3,3]
	g.ledger.land(live_extra)
	verify(g.ledger.persistence_blocked and g.ledger.total_quantity()==5,"Local haul remains in memory on conflicting save")
	verify(g.request_slot("save",1) and g.slots.active_slot==1 and g.ledger.total_quantity()==5,"Save As rescues live inventory into an empty slot even if A cannot be written")
	verify(FileAccess.get_file_as_string(concurrent.storage_path)==expected_file and g.slot_rows()[0].stock==3,"Save As never overwrites the other window's A")
	verify(g.slot_error=="" and g.slot_rows()[1].stock==5,"Successful rescue confirms durable new target")
	g.save_ui.set_open(false,false)
	root.remove_child(g)
	g.free()
	g = null
	scene = null
	shop = null
	concurrent = null
	rules = null
	hold = null
	# Let queued UI refreshes, sound voices and the renderer finish cleanup
	# before asking the standalone SceneTree to quit.
	for frame in range(3): await process_frame
	print("MOORING_SLOTS_FLOW %d/%d passed" % [checks-errors, checks])
	quit(1 if errors else 0)
