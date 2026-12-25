extends SceneTree
## Targeted deterministic sampling of the same varied acting planner used in dialogue.
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func _positions(d) -> Array[Vector2]:
	return [d.portrait_view.position/d._screen_pixel,d.left_shoulder_view.position/d._screen_pixel,d.right_shoulder_view.position/d._screen_pixel,(d.portrait_root.position-d._portrait_home)/d._screen_pixel]

func _check_step(d, prev: Array[Vector2], label: String) -> Array[Vector2]:
	var now := _positions(d)
	var reach: float = d._native_pixel/d._screen_pixel
	check(now[0].distance_to(now[0].round())<.001 and absf(now[0].x)<=reach and now[0].y>=0.0 and now[0].y<=reach,label+" head bounded on screen pixel grid")
	check(absf(now[0].x-prev[0].x)<=1.001 and absf(now[0].y-prev[0].y)<=1.001,label+" continuous head")
	for i in range(1,3):
		check(now[i].x==0.0 and absf(now[i].y)<=reach and now[i].distance_to(now[i].round())<.001,label+" shoulder bounded")
		check(absf(now[i].y-prev[i].y)<=1.001,label+" continuous shoulder")
	var torso_limit: float = float(roundi(d.torso_max_native_pixels*reach))
	check(now[3].distance_to(now[3].round())<.001 and absf(now[3].x)<=torso_limit+.001 and absf(now[3].y)<=torso_limit+.001,label+" torso bounded on whole screen pixels")
	check(absf(now[3].x-prev[3].x)<=1.001 and absf(now[3].y-prev[3].y)<=1.001,label+" torso follows at most one physical pixel per frame")
	check(d.collar_view.position==Vector2.ZERO and d.portrait_root.scale==Vector2.ONE and is_zero_approx(d.portrait_root.rotation),label+" torso/neck keep unwarped shared layer registration")
	return now

func _run() -> void:
	var d = load("res://scenes/ui/harbor_dialogue.tscn").instantiate()
	root.add_child(d)
	d.set_process(false)
	for magnification in [1.0,2.0,3.0]:
		d._native_pixel=magnification
		d._screen_pixel=1.0
		for kind in range(4):
			d._reset_acting(700+kind)
			d.typing=true
			d._breath_wait=0.0
			d._apply_head_offset()
			d._apply_shoulder_offsets()
			d._start_gesture(kind,true)
			var prev := _positions(d)
			var head_seen := {}
			var left_seen := {}
			var right_seen := {}
			var torso_seen := {}
			var relative_motion := false
			var asymmetric := false
			for i in range(300):
				d._update_acting(1.0/60.0)
				d._apply_head_offset()
				d._apply_shoulder_offsets()
				d._apply_torso_offset(1.0/60.0)
				prev=_check_step(d,prev,"gesture %d at %.0fx frame %d" % [kind,magnification,i])
				head_seen[prev[0]]=true
				left_seen[prev[1]]=true
				right_seen[prev[2]]=true
				torso_seen[prev[3]]=true
				relative_motion=relative_motion or (prev[3]!=Vector2.ZERO and (prev[0]!=Vector2.ZERO or prev[1]!=prev[2]))
				asymmetric=asymmetric or prev[1]!=prev[2]
			check(head_seen.size()>=2 or left_seen.size()>=2 or right_seen.size()>=2,"Each gesture moves source cels")
			check(not d._gesture_active and d.portrait_view.position==Vector2.ZERO,"Gesture returns to held rest")
			check(left_seen.size()>=2 and right_seen.size()>=2 and asymmetric,"Each shoulder contributes naturally")
			if magnification>=2.0:
				check(torso_seen.size()>=2 and relative_motion,"Torso follows coordinated activity but relative head/shoulder movement remains")
			check(d.portrait_root.texture==d.body_texture and d.left_shoulder_view.texture==d.left_shoulder_texture and d.right_shoulder_view.texture==d.right_shoulder_texture and d.collar_view.texture==d.collar_texture,"Immutable clothing unchanged throughout performance")
	check(is_equal_approx(d.shoulder_breath_seconds,3.5) and is_equal_approx(d.gesture_gap_seconds,1.30),"Slow base timings are still editable")
	# A multi-clause line exposes repetitive timing that a short sample can hide.
	d.dialogue_text="Welcome, traveler! Did you see the beautiful harbor? These old boats tell a story, and every treasure holds another memory. Take your magnet, gather the metal, then return to the shore. You might find something extraordinary today; stay curious and explore. When you finish the trip, we will talk again."
	var performances: Array[Array] = []
	var output := {}
	for seed_value in [2417,9021]:
		d.present(0.0,true)
		d.set_process(false)
		d._reset_acting(seed_value)
		var prev := _positions(d)
		var starts: Array[Dictionary] = []
		var blink_starts: Array[float] = []
		var breath_spans: Array[float] = []
		var idle_starts: Array[Dictionary] = []
		var just_gesture := false
		var just_blink := false
		var just_breath := false
		var just_idle := false
		var body_positions := {}
		var coordinated_motion := false
		for i in range(1900):
			d._process(1.0/60.0)
			prev=_check_step(d,prev,"phrase %d frame %d" % [seed_value,i])
			body_positions[prev[3]]=true
			coordinated_motion=coordinated_motion or (prev[3]!=Vector2.ZERO and (prev[0]!=Vector2.ZERO or prev[1]!=prev[2]))
			if d._gesture_active and not just_gesture:
				starts.append({"kind":d._gesture_kind,"time":d._elapsed,"word":d.revealed,"span":d._gesture_prepare_span+d._gesture_emphasis_span+d._gesture_recover_span})
				check(d.revealed<=1 or not d._is_letter(d.dialogue_text.substr(d.revealed-2,1)),"Body gesture begins on word boundary, not every voiced glyph")
			if d._blink_left>0.0 and not just_blink:
				blink_starts.append(d._elapsed)
			if d._breath_active and not just_breath:
				breath_spans.append(d._breath_span)
			if d._idle_active and not just_idle:
				idle_starts.append({"time":d._elapsed,"direction":str(d._idle_direction)})
			just_gesture=d._gesture_active
			just_blink=d._blink_left>0.0
			just_breath=d._breath_active
			just_idle=d._idle_active
		var kinds := {}
		var spans := {}
		var gaps := {}
		var sequence: Array = []
		for i in range(starts.size()):
			kinds[starts[i].kind]=true
			spans[roundf(starts[i].span*100.0)]=true
			sequence.append(starts[i].kind)
			if i>0:
				check(starts[i].kind!=starts[i-1].kind,"Consecutive phrases never repeat gesture type")
				gaps[roundf((starts[i].time-starts[i-1].time)*100.0)]=true
		check(starts.size()>=4 and kinds.size()>=3 and spans.size()>=3 and gaps.size()>=3,"Phrase gestures vary in timing, type and spacing")
		var blink_gaps := {}
		for i in range(1,blink_starts.size()):
			blink_gaps[roundf((blink_starts[i]-blink_starts[i-1])*100.0)]=true
		check(blink_starts.size()>=4 and blink_gaps.size()>=3,"Natural blink interval is varied")
		var breath_durations := {}
		for span in breath_spans:
			breath_durations[roundf(span*100.0)]=true
		check(breath_spans.size()>=4 and breath_durations.size()>=3,"Breathing duration varies, not an endless sine")
		check(idle_starts.size()>=2,"After speech, idle poses recur with held rests")
		check(body_positions.size()>=3 and coordinated_motion,"Torso follows natural phrase performance without locking separate head and shoulders")
		check(d.revealed==d.dialogue_text.length() and not d.typing and d._mouth_left==0.0 and not d.voice.playing,"Muted dialogue completes without voice, mouth returns to rest")
		output[str(seed_value)]={"gestures":starts,"blinks":blink_starts,"breath_spans":breath_spans,"idle":idle_starts}
		performances.append(sequence)
		check(d.can_advance(),"Completed performance now exposes gated Continue")
		d.advance()
		check(not d.visible,"Completed single page closes only on legitimate Continue")
	check(performances[0]!=performances[1],"Two performances of same dialogue do not repeat same movement sequence")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var file := FileAccess.open(args[0],FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(output,"  "))
			file.close()
	d.queue_free()
	await process_frame
	print("MOTION ",checks-failures,"/",checks)
	quit(1 if failures else 0)