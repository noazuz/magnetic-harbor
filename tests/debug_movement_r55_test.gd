extends "res://tests/debug_switches_r41_test.gd"
## Test the real Alt modal, isolated slot, and movement through Harbor._step.

const DT := 1.0/60.0
const TRIAL_SECONDS := 0.1

func _measure(direction: String) -> float:
	game.mode=game.DIVING
	game.hook=game.entry+Vector2(0,28)
	game.dive_left=4.0
	game._clear_steering()
	game.lifting=direction=="reel"
	var normal_sink: float=game.tuning.sink_speed*(1.0-game.rig.physics.buoyancy_fraction)
	game.vel=Vector2(0,normal_sink)
	if direction=="steer":
		key_event(KEY_D,true)
		game.vel.x=game.steering_speed
	elif direction=="reel":
		game.vel=game.rig.inward_rope_tangent(game)*game.rig.physics.lift_speed*game.reel_multiplier
	var start: Vector2=game.hook
	var phase: float=game.phase
	var time: float=game.clock
	var stock_time: float=game.water.elapsed
	for index in range(roundi(TRIAL_SECONDS/DT)):
		game._step(DT)
	if direction=="steer":
		key_event(KEY_D,false)
	check(game.mode==game.DIVING and is_equal_approx(4.0-game.dive_left,TRIAL_SECONDS),"Charge still counts real seconds: "+direction)
	check(is_equal_approx(game.phase-phase,TRIAL_SECONDS) and is_equal_approx(game.clock-time,TRIAL_SECONDS) and is_equal_approx(game.water.elapsed-stock_time,TRIAL_SECONDS),"World, phase and stock clocks unchanged: "+direction)
	var travel: Vector2=game.hook-start
	match direction:
		"steer": return travel.x
		"sink": return travel.y
	return -travel.dot((start-game.home_anchor).normalized())

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	await title()
	await choose(0)
	var debug=game.debug_menu
	if not OS.is_debug_build():
		game._debug_fast_movement=true
		check(game.debug_speed_multiplier()==1,"Release ignores even a forced runtime flag")
		tap(KEY_ALT)
		debug.open_menu()
		check(not paused and not debug.visible,"Release cannot open the menu")
		check(not game.apply_debug_action(Ledger.DebugAction.MOVEMENT_SPEED).is_empty(),"Release rejects the action")
		_report()
		return
	game.sfx.set_muted(false)
	game.sfx.set_levels(0.0,.5)
	tap(KEY_ALT)
	check(debug.visible and paused,"Actual solitary Alt release opens debug menu")
	var panel: Control=debug.speed_button.get_parent()
	check(root.get_visible_rect().encloses(panel.get_global_rect()),"Panel fits logical viewport")
	check(Rect2(Vector2.ZERO,panel.size).encloses(debug.speed_button.get_rect()),"New button fits panel")
	check(debug.speed_button.tooltip_text.is_empty(),"No hover label")
	for control in [debug.max_button,debug.coins_button,debug.skip_button,debug.time_button,debug.line_button,debug.close_button,debug.status]:
		check(not debug.speed_button.get_rect().intersects(control.get_rect()),"Speed button does not overlap other controls")
	check(debug.speed_button.text.ends_with("OFF") and game.debug_speed_multiplier()==1,"Speed starts OFF")
	await press(debug.skip_button,"Finish tutorial for measurement")
	game.set_process(false)
	# Isolate repeatable motion from random pickup/load changes in the slot.
	game.capacity_limit=0
	game._begin_cast(game.normalize_cast_x(game.tuning.left_water_limit+65.0))
	for step in range(300):
		if game.mode==game.DIVING: break
		game._step(DT)
	check(game.mode==game.DIVING,"Enter water through actual cast flow")
	var path: String=directory.path_join("slot_1.json")
	var before := FileAccess.get_file_as_string(path)
	check(not before.is_empty(),"Have a real isolated save for non-persistence assertion")
	check(not game.apply_debug_action(Ledger.DebugAction.MOVEMENT_SPEED).is_empty(),"Closed debug panel rejects the action")
	var baseline: Dictionary={}
	for direction in ["steer","sink","reel"]:
		baseline[direction]=_measure(direction)
	var position: Vector2=game.hook
	tap(KEY_ALT)
	await press(debug.speed_button,"Speed ON while diving")
	check(debug.speed_button.text.ends_with("ON") and game.debug_speed_multiplier()==3,"UI and runtime agree on ×3")
	check(game.hook==position,"Toggling does not teleport the magnet")
	tap(KEY_ALT)
	for direction in ["steer","sink","reel"]:
		var fast := _measure(direction)
		var slow: float=baseline[direction]
		var ratio := fast/maxf(slow,.001)
		print("R55 movement ",direction,": baseline=",slow," boosted=",fast," ratio=",ratio)
		check(slow>1.0 and ratio>2.85 and ratio<3.15,"Actual movement is approximately tripled: "+direction)
	# Try continuing below the paid rope/bottom boundary at debug speed.
	game.hook=game._bound(game.entry+Vector2.DOWN*(game.cable_limit+160.0))
	game.vel=Vector2.DOWN*game.tuning.sink_speed
	game.lifting=false
	game.dive_left=4.0
	Input.action_press("sink_fast")
	for index in range(90):
		game._step(DT)
	Input.action_release("sink_fast")
	check(game.mode==game.DIVING and game.hook.distance_to(game.pulley_anchor)<=game.paid_line_limit()+.05,"Tripled dive still respects paid rope")
	check(game.hook.y<=game.floor_for_magnet(game.hook.x)+.05,"Tripled dive still respects seabed")
	var charge := .014
	game.dive_left=charge
	game._step(charge*.8)
	check(game.mode==game.DIVING and is_equal_approx(game.dive_left,charge*.2),"No early timeout at ×3")
	game._step(charge*.3)
	check(game.mode==game.SNAPPED,"×3 does not bypass the actual deadline")
	for step in range(500):
		if game.mode==game.SURFACE_AIM: break
		game._step(DT)
	check(game.mode==game.SURFACE_AIM,"Snap returns normally")
	tap(KEY_ALT)
	await press(debug.speed_button,"Speed OFF")
	check(debug.speed_button.text.ends_with("OFF") and game.debug_speed_multiplier()==1,"Click again restores 1×")
	tap(KEY_ALT)
	for direction in ["steer","sink","reel"]:
		check(is_equal_approx(_measure(direction),baseline[direction]),"OFF restores normal travel: "+direction)
	check(FileAccess.get_file_as_string(path)==before,"Neither toggle changed the saved slot, including upgrades")
	tap(KEY_ALT)
	await press(debug.speed_button,"Speed ON before slot switch")
	check(game.debug_speed_multiplier()==3,"Switch still ON before loading another slot")
	tap(KEY_ALT)
	var next: Ledger=game.slots.new_slot(1)
	check(next!=null,"Create a second actual disk slot")
	if next!=null:
		game._enter_saved_run(next)
		await process_frame
		check(game.debug_speed_multiplier()==1,"Entering another save resets speed in the same Harbor instance")
		game.debug_menu._refresh_switches()
		check(game.debug_menu.speed_button.text.ends_with("OFF"),"Different slot shows speed OFF when reopened")
	_report()

func _report() -> void:
	print("R55 movement debug: %d/%d checks; %d failed" % [checks-fails,checks,fails])
	quit(0 if fails==0 else 1)
