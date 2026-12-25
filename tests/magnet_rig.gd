extends SceneTree
## Physics and true scene-tree rope/sprite geometry, no save or player input.
const RigScene = preload("res://scenes/magnet_rig.tscn")
const State = preload("res://scripts/dive_state.gd")
const Physics = preload("res://scripts/magnet_physics.gd")
const Tuning = preload("res://scripts/harbor_tuning.gd")
const DT := 1.0/60.0
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("_run")
func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _simulate(rig:Node,initial:Vector2,axis:float,lift:bool,load_count:int,speed:float,tune:Resource,seconds:float)->Vector2:
	var velocity := initial
	for i in range(ceili(seconds/DT)):
		velocity=rig.step_motion(velocity,axis,lift,load_count,DT,speed,tune)
	return velocity
func _run()->void:
	var rig = RigScene.instantiate()
	root.add_child(rig)
	await process_frame
	var tuning:=Tuning.new()
	var state:=State.new()
	var invalid:=Physics.new()
	invalid.lift_speed=NAN
	expect(rig.physics.valid() and not invalid.valid(),"Physical inspector resource rejects non-finite speed")
	expect(rig.get_node("Магніт/Зображення") is Sprite2D and rig.sprite.texture!=null and rig.sprite.hframes==7,"Editable magnet uses actual original atlas sprite")
	expect(rig.get_node("НадводнаЛіска") is Line2D and rig.get_node("ПідводнаЛіска") is Line2D,"Two visible independent physical cable segments")
	expect(rig.eye is Marker2D and rig.cargo_anchor is Marker2D and rig.winch is Marker2D,"Attachment markers exist in editable scene")
	var initial:Vector2=rig.step_motion(Vector2.ZERO,1.0,false,0,DT,90.0,tuning)
	expect(initial.x>0 and initial.x<90.0 and initial.y>0 and initial.y<tuning.sink_speed,"Smooth starting acceleration in both axes")
	var free:=_simulate(rig,Vector2.ZERO,1.0,false,0,90.0,tuning,3.0)
	var loaded:=_simulate(rig,Vector2.ZERO,1.0,false,4,90.0,tuning,3.0)
	expect(loaded.x<free.x and loaded.y<free.y and loaded.y>0,"Cargo reduces movement, remains buoyant downward")
	var stopped:=_simulate(rig,free,0.0,false,0,90.0,tuning,1.0)
	expect(absf(stopped.x)<absf(free.x)*.03,"Water drag smoothly slows idle horizontal travel")
	var press:Vector2=rig.step_motion(free,0.0,true,0,DT,90.0,tuning)
	expect(press.y<free.y and press.y> -rig.physics.lift_speed,"Hold-space reverses vertical velocity without teleport")
	var ascent:=_simulate(rig,free,0.0,true,0,90.0,tuning,2.0)
	expect(ascent.y< -60,"Held Space achieves safe lift speed")
	var released:Vector2=rig.step_motion(ascent,0.0,false,0,DT,90.0,tuning)
	expect(released.y>ascent.y and released.y<0,"Release transitions gradually to descent")
	var sunk:=_simulate(rig,released,0.0,false,0,90.0,tuning,3.0)
	expect(sunk.y>0 and sunk.y<=tuning.sink_speed,"Release continues the automatic sinking motion")
	var y:=110.0
	var v:=Vector2.ZERO
	var ascent_time:=0.0
	while y>0.0 and ascent_time<6.0:
		v=rig.step_motion(v,0.0,true,4,DT,90.0,tuning)
		y+=v.y*DT
		ascent_time+=DT
	expect(y<=0 and ascent_time<3.0,"Loaded 110px ascent fits initial six-second budget")
	state.mode=State.DIVING
	state.entry=Vector2(250,92)
	state.hook=Vector2(285,150)
	state.pulley_anchor=Vector2(151,62)
	state.lifting=false
	state.cable_limit=120
	state.steering_speed=90
	state.phase=18.4
	rig.present(state)
	var relaxed: float=rig.tension
	var relaxed_curve: PackedVector2Array=rig.underwater_cable.points
	expect(rig.puck.position==state.hook and rig.dock_cable.points[0]==state.pulley_anchor,"Editable pulley marker drives rope origin")
	expect(rig.underwater_cable.visible and rig.underwater_cable.points[0].distance_to(rig.water_contact.position)<.01 and rig.dock_cable.points[-1].distance_to(rig.water_contact.position)<.01 and rig.underwater_cable.points[-1].distance_to(rig.puck.position+rig.eye.position)<.01,"Dry and wet line meet at actual moving water crossing and magnet eye")
	state.lifting=true
	rig.present(state)
	expect(is_equal_approx(rig.tension,relaxed),"Same visual instant cannot jump tension")
	state.phase+=DT
	rig.present(state)
	expect(rig.tension>relaxed and rig.tension<rig.tension_for(state,true) and rig.underwater_cable.points!=relaxed_curve,"Hold-space smoothly tightens visible line")
	state.phase+=1.0
	rig.present(state)
	expect(absf(rig.tension-rig.tension_for(state,true))<.002,"Tension converges")
	var held:float=rig.tension
	state.lifting=false
	state.phase+=DT
	rig.present(state)
	expect(rig.tension<held and rig.tension>relaxed,"Release eases toward slack rather than jumping")
	state.hook=Vector2(170,82)
	state.lifting=true
	rig.present(state)
	expect(not rig.underwater_cable.visible and rig.dock_cable.points[-1]==rig.puck.position+rig.eye.position,"Airborne return connects dock directly")
	state.mode=State.SNAPPED
	state.hook=Vector2(285,150)
	state.abort_from=state.hook
	state.clock=.05
	rig.present(state)
	var old:Vector2=rig.underwater_cable.points[-1]
	state.clock=.6
	rig.present(state)
	expect(rig.dock_cable.points[-1].distance_to(state.home_anchor+rig.eye.position)<old.distance_to(state.home_anchor+rig.eye.position),"Broken line retracts toward the bank, not a surface float")
	state.clock=1.3
	state.phase+=0.7
	rig.present(state)
	expect(rig.puck.modulate.a>0 and rig.puck.modulate.a<1 and rig.spare.modulate.a>0 and rig.spare.modulate.a<1,"Snap crossfade has two genuinely translucent sprites")
	state.clock=state.tuning.snap_return_seconds
	state.phase+=state.clock-1.3
	rig.present(state)
	expect(not rig.puck.visible and is_equal_approx(rig.spare.modulate.a,1.0) and rig.dock_cable.points[-1].distance_to(state.home_anchor+rig.eye.position)<.01,"Spare and rope reach dock before handoff")
	state.mode=State.SURFACE_AIM
	state.hook=state.home_anchor
	rig.present(state)
	expect(rig.puck.visible and not rig.spare.visible and is_equal_approx(rig.puck.modulate.a,1.0),"Same dock position handoff is seamless")
	var exported:bool=false
	for property in rig.physics.get_property_list():
		if property.name=="швидкість_підйому" and (int(property.usage)&PROPERTY_USAGE_EDITOR)!=0:
			exported=true
	expect(exported,"Real exported Ukrainian Inspector label")
	rig.cargo_anchor.position=Vector2(2,12)
	expect(rig.cargo_attachment_offset()==Vector2(2,12),"Actual edited cargo marker controls attachment")
	state.free()
	print("MAGNET_RIG ",checks-failures,"/",checks)
	quit(1 if failures else 0)
