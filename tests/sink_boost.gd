extends SceneTree
## Held S is the only added keyboard behavior. No real player save.
const DT := 1.0/60.0
const State = preload("res://scripts/dive_state.gd")
var game
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func physical(k: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode=k
	event.physical_keycode=k
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func step_for(seconds: float) -> void:
	for i in range(roundi(seconds/DT)):
		game._step(DT)

func set_pose() -> void:
	game.hook=game.entry+Vector2(0,28)
	game.vel=Vector2.ZERO
	game.carry.clear()
	game.dive_left=5.0
	game.lifting=false

func _run() -> void:
	var config := InputMap.action_get_events("sink_fast")
	expect(InputMap.has_action("sink_fast") and config.size()==1 and config[0] is InputEventKey and config[0].physical_keycode==KEY_S,
		"Project InputMap binds held physical S alone")
	game=load("res://scenes/main.tscn").instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	game.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	game.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	game.save_path=""
	root.add_child(game)
	game.set_process(false)
	game.sfx.set_muted(true)
	await process_frame
	game._begin_cast(235.0)
	for i in range(300):
		if game.mode==State.DIVING:
			break
		game._step(DT)
	expect(game.mode==State.DIVING,"Actual controller enters underwater")
	var rig = game.rig
	var t = game.tuning
	var baseline: Vector2=rig.step_motion(Vector2.ZERO,0.0,false,0,DT,game.steering_speed,t)
	var boosted: Vector2=rig.step_motion(Vector2.ZERO,0.0,false,0,DT,game.steering_speed,t,Vector2.UP,1.0,true)
	expect(boosted.y>baseline.y and boosted.x==baseline.x,"S increases downward acceleration only")
	var reel: Vector2=rig.step_motion(Vector2(12,40),0.3,true,0,DT,game.steering_speed,t,Vector2(0.4,-1),1.0)
	var both: Vector2=rig.step_motion(Vector2(12,40),0.3,true,0,DT,game.steering_speed,t,Vector2(0.4,-1),1.0,true)
	expect(both.is_equal_approx(reel),"Held Space ignores S: existing tangent takes precedence")
	set_pose()
	step_for(.30)
	var passive_y: float=game.hook.y
	var passive_v: float=game.vel.y
	set_pose()
	physical(KEY_W,true)
	step_for(.30)
	expect(is_equal_approx(game.hook.y,passive_y) and is_equal_approx(game.vel.y,passive_v),"W still has no vertical action")
	physical(KEY_W,false)
	set_pose()
	physical(KEY_S,true)
	expect(Input.is_action_pressed("sink_fast"),"Real S press reaches authored action")
	step_for(.30)
	expect(game.hook.y>passive_y+1 and game.vel.y>passive_v+2,"Held S drives actual magnet down faster")
	var before: float=game.vel.y
	physical(KEY_S,false)
	expect(not Input.is_action_pressed("sink_fast"),"Release clears action")
	game._step(DT)
	expect(game.vel.y<before and game.vel.y>passive_v and game.mode==State.DIVING,"Release eases toward passive descent instead of jumping")
	# Deep, off-axis contact cannot cross cable or bottom, even with held boost.
	game.hook=game.entry+Vector2(0,game.cable_limit-3.0)
	game.hook=game._bound(game.hook)
	game.vel=Vector2.ZERO
	physical(KEY_S,true)
	step_for(.40)
	expect(game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+.05 and game.hook.y<=game.floor_for_magnet(game.hook.x)+.05,
		"Held S respects authored cable and sediment constraints")
	physical(KEY_S,false)
	# Invalid new inspector settings are rejected without changing defaults.
	var bad=rig.physics.duplicate()
	bad.sink_boost_speed=-1
	expect(not bad.valid(),"Inspector validation rejects negative added speed")
	root.remove_child(game)
	game.free()
	print("SINK_BOOST ",checks-failures,"/",checks)
	quit(1 if failures else 0)
