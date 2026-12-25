extends SceneTree
## Real controller, marker rig, simulated input; no persisted save.
const State = preload("res://scripts/dive_state.gd")
const MAX_STEP_PER_SECOND := 180.0
var game
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("_run")
func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func key(k:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	root.push_input(e,true)
func fresh()->void:
	if game:
		root.remove_child(game)
		game.free()
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	root.add_child(game)
	game.set_process(false)
func dive_at(x:float)->void:
	game._begin_cast(x)
	for j in range(300):
		if game.mode==State.DIVING:return
		game._step(1.0/60.0)
func run_case(side:int,hz:int)->void:
	fresh()
	dive_at(265.0)
	expect(game.mode==State.DIVING,"%dHz actual cast to dive"%hz)
	# Place the real magnet near the gear extent to exercise off-axis retrieval.
	game.hook=game.entry+Vector2(side*100.0,104.0)
	game.vel=Vector2.ZERO
	game.rig.present(game)
	var original:Vector2=game.hook
	var old_length:float=game.rig.rope_length_for(game)
	key(KEY_SPACE,true)
	key(KEY_D if side>0 else KEY_A,true)
	var reached:=false
	var exited:=false
	var no_float_phase:=true
	var camera_step_ok:=true
	var bounded:=true
	var steps_ok:=true
	var tracked_line:=true
	var moved_inward:=false
	var min_length:=old_length
	for i in range(ceili(5.0*hz)):
		var before:Vector2=game.hook
		var after_length_before:float=game.rig.rope_length_for(game)
		var previous_cam: Vector2=game.camera_offset
		game._step(1.0/float(hz))
		game.rig.present(game)
		camera_step_ok=camera_step_ok and game.camera_offset.distance_to(previous_cam)<300.0/float(hz)+2.0
		no_float_phase=no_float_phase and game.mode!=State.RETURNING
		exited=exited or game.hook.y<State.SURFACE
		if game.mode==State.SURFACE_AIM:
			# At 30Hz the second simulation substep may already render the
			# usual dock idle bob. Accept only that exact authored idle pose
			# (or the exact hook) so this still proves actual bank contact.
			var dock_idle: Vector2=game.home_anchor+Vector2(sin(game.phase*1.48)*1.2,sin(game.phase*2.2)*.5)
			reached=game.hook.distance_to(game.home_anchor)<.01 or game.hook.distance_to(dock_idle)<.01
			steps_ok=steps_ok and before.distance_to(game.hook)<=MAX_STEP_PER_SECOND/float(hz)+.02
			break
		if game.mode!=State.DIVING:
			break
		bounded=bounded and game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+.02 and game.hook.y<=game.floor_for_magnet(game.hook.x)+.02
		steps_ok=steps_ok and before.distance_to(game.hook)<=MAX_STEP_PER_SECOND/float(hz)+.02
		var length_now:float=game.rig.rope_length_for(game)
		min_length=minf(min_length,length_now)
		if i>hz/2 and length_now>after_length_before+0.2:
			tracked_line=false
		moved_inward=moved_inward or absf(game.hook.x-game.home_anchor.x)<absf(original.x-game.home_anchor.x)-12.0
	key(KEY_D if side>0 else KEY_A,false)
	key(KEY_SPACE,false)
	expect(reached,"side %d @%dHz reaches actual bank hook before six seconds"%[side,hz])
	expect(bounded and steps_ok and camera_step_ok and no_float_phase and exited,"side %d @%dHz stays within cable and never teleports"%[side,hz])
	expect(moved_inward and min_length<old_length*.65 and tracked_line,"side %d @%dHz pulls along shortening line even against outward steering"%[side,hz])
	for i in range(hz*2):
		game._step(1.0/float(hz))
		if game.mode==State.SURFACE_AIM:break
	expect(game.mode==State.SURFACE_AIM,"side %d @%dHz returns to dock"%[side,hz])
func _run()->void:
	for hz in [30,60,120]:
		for side in [-1,1]:
			run_case(side,hz)
	fresh()
	dive_at(265.0)
	game.hook=game.entry+Vector2(80.0,0.0)
	game.vel=Vector2.ZERO
	game.dive_left=.08
	key(KEY_SPACE,true)
	game._step(.04)
	expect(game.mode==State.DIVING,"Wrong-x surface contact does not trigger return")
	game._step(.05)
	expect(game.mode==State.SNAPPED and game.dive_left==0.0,"Deadline still wins while pulling far from bank")
	key(KEY_SPACE,false)
	fresh()
	dive_at(265.0)
	game.hook=game.entry+Vector2(-65.0,58.0)
	game.vel=Vector2.ZERO
	key(KEY_SPACE,true)
	game._step(.4)
	var lifting_velocity:Vector2=game.vel
	var lifted_from:Vector2=game.hook
	key(KEY_SPACE,false)
	game._step(.6)
	expect(lifting_velocity.x<0.0 and lifting_velocity.y<0.0 and game.vel.y>lifting_velocity.y and game.mode==State.DIVING,"Release keeps inertia then resumes descent")
	game._step(1.3)
	expect(game.hook.y>lifted_from.y and game.vel.y>=0.0,"Released magnet sinks again")
	var r:float=game.rig.physics.bank_contact_radius
	expect(is_equal_approx(game._bank_contact_fraction(game.home_anchor+Vector2(r+10,0),game.home_anchor+Vector2(r,0)),1.0),"Exact segment deadline boundary is computed, not approximated by height")
	root.remove_child(game)
	game.free()
	print("SHORE_REEL_PHYSICS ",checks-failures,"/",checks)
	quit(1 if failures else 0)
