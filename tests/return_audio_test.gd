extends SceneTree
## Run actual game entry in memory with Dummy audio backend. No slot/save writes.
const DT := 1.0/60.0
var game
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("_run")
func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func fresh()->void:
	if is_instance_valid(game):
		root.remove_child(game)
		game.free()
	game=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	# Explicit historical layout/cost fixture: preserve the original scenario.
	game.tuning = preload("res://tests/fixtures/harbor_tuning.tres").duplicate(true)
	game.rules = preload("res://tests/fixtures/upgrade_rules.tres").duplicate(true)
	game.save_path=""
	root.add_child(game)
	game.set_process(false)
func wait_mode(mode:int,limit:int=600)->bool:
	for i in range(limit):
		if game.mode==mode:return true
		game._step(DT)
	return game.mode==mode
func hold(down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=KEY_SPACE
	e.physical_keycode=KEY_SPACE
	e.pressed=down
	root.push_input(e,true)
func cast(x:float)->void:
	game._begin_cast(x)
	expect(wait_mode(game.DIVING),"Actual cast and entry")
func catch_nails()->bool:
	for i in range(180):
		if 0 in game.carry:return true
		game._step(DT)
		if game.mode!=game.DIVING:break
	return false
func _run()->void:
	fresh()
	await process_frame
	var surf:AudioStreamPlayer=game.sfx.voices.water_exit
	var deposit:AudioStreamPlayer=game.sfx.voices.deposit
	expect(surf!=deposit and surf.stream!=null and deposit.stream!=null and surf.stream!=deposit.stream,"Two distinct, finite source voices")
	expect(surf.stream.get_length()>.1 and deposit.stream.get_length()>.1 and not surf.stream.get("loop") and not deposit.stream.get("loop"),"Both cues are imported one-shots")
	expect(is_equal_approx(surf.pitch_scale,1.23) and is_equal_approx(deposit.pitch_scale,.80) and surf.volume_db<game.sfx.voices.water_entry.volume_db and deposit.volume_db<game.sfx.voices.sale.volume_db,"A quieter, distinct surface splash and leather deposit mix")
	cast(298.0)
	expect(catch_nails(),"Starter nails genuinely collected before return")
	var pickups:int=game.sfx.fired.pickup
	expect(game.sfx.fired.water_exit==0 and game.sfx.fired.deposit==0 and game.ledger.total_quantity()==0,"No success cue underwater")
	hold(true)
	for k in range(400):
		if game.sfx.fired.water_exit>0 or game.mode!=game.DIVING:break
		game._step(DT)
	expect(game.mode==game.DIVING and game.hook.y<game.SURFACE,"Held winch emerges without a float or automatic handoff")
	expect(game.sfx.fired.water_exit==1 and surf.playing and game.sfx.fired.deposit==0 and game.ledger.total_quantity()==0,"Surface cue plays at emergence, not early deposit")
	expect(is_equal_approx(surf.pitch_scale,1.23),"Separate node keeps emergence pitch during playback")
	var reel: AudioStreamPlayer=game.sfx.reel_loop
	expect(reel.stream is AudioStreamWAV and reel.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and reel.bus==&"Harbor","Original reel loop is on existing filtered bus")
	game.sfx._update_reel(.075)
	expect(reel.playing and reel.volume_linear>0.0 and reel.volume_linear<game.sfx._reel_base_gain,"Reel loop gently fades in on held pull")
	expect(wait_mode(game.SURFACE_AIM),"Cargo-bearing magnet returns to dock")
	hold(false)
	for k in range(20): game.sfx._update_reel(.075)
	expect(not reel.playing and is_zero_approx(reel.volume_linear),"Reel loop fades to silence at actual dock contact")
	expect(game.sfx.fired.deposit==1 and deposit.playing and game.sfx.fired.water_exit==1 and game.ledger.total_quantity()>0,"Exactly one soft deposit after real stock change")
	expect(game.sfx.fired.pickup==pickups and game.sfx.fired.sale==0 and game.ledger.coins==0,"Return is separate from pickup and sale")
	expect(is_equal_approx(deposit.pitch_scale,.80),"Deposit retains its intended lower pitch")
	game._step(1.0)
	expect(game.sfx.fired.deposit==1 and game.sfx.fired.water_exit==1,"Idle frames do not duplicate events")
	game.sfx.set_muted(true)
	expect(not surf.playing and not deposit.playing and game.sfx.music.stream_paused,"Mute stops both new voices")
	fresh()
	# Near left side, immediate winch before any nail/inventory contact.
	cast(265.0)
	expect(game.carry.is_empty(),"Empty return fixture")
	hold(true)
	expect(wait_mode(game.SURFACE_AIM),"Empty magnet physically reaches dock")
	hold(false)
	expect(game.sfx.fired.water_exit==1 and game.sfx.fired.deposit==0 and game.ledger.total_quantity()==0,"Empty landing has only emergence cue")
	fresh()
	cast(298.0)
	expect(catch_nails(),"Timeout fixture genuinely carries scrap")
	game._step(game.dive_left+.01)
	expect(game.mode==game.SNAPPED and game.sfx.fired.snap==1,"Actual timer break")
	expect(wait_mode(game.SURFACE_AIM),"Failure returns to dock")
	expect(game.sfx.fired.water_exit==0 and game.sfx.fired.deposit==0 and game.ledger.total_quantity()==0,"Snap cannot play success sounds or deliver loot")
	fresh()
	game.sfx.set_muted(true)
	cast(298.0)
	expect(catch_nails(),"Muted fixture genuinely collects")
	hold(true)
	expect(wait_mode(game.SURFACE_AIM),"Muted successful return")
	hold(false)
	expect(game.sfx.fired.water_exit==1 and game.sfx.fired.deposit==1 and game.ledger.total_quantity()>0,"Mute does not alter economic events")
	expect(not game.sfx.voices.water_exit.playing and not game.sfx.voices.deposit.playing,"Muted successful return plays no cue")
	game.sfx.set_muted(false)
	expect(not game.sfx.voices.water_exit.playing and not game.sfx.voices.deposit.playing,"Unmute does not retroactively replay cues")
	root.remove_child(game)
	game.free()
	print("RETURN_AUDIO ",checks-failures,"/",checks)
	quit(1 if failures else 0)
