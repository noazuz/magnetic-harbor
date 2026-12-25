extends SceneTree
## Targeted dialogue/modal launch check. All slots and settings stay in memory/private profile.
var d
var checks := 0
var failures := 0
var out := ""

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _click(p: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = root.get_final_transform() * p
		event.global_position = event.position
		event.pressed = down
		root.push_input(event, false)

func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or out.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(label+".png")) == OK, "Screenshot: "+label)

func _capture_pose(label: String) -> void:
	if DisplayServer.get_name() == "headless" or out.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	# Fixed capture window relative to the chart, not following the body.
	# This exposes real torso displacement and the lower coat/rail overlap.
	var rect: Rect2 = d.portrait_root.get_global_rect()
	rect.position = d.layout.get_global_transform()*d._portrait_home-Vector2(2,2)
	rect.size += Vector2(4,4)
	var canvas := root.get_final_transform()
	var a := Vector2i((canvas*rect.position).round())
	var b := Vector2i((canvas*rect.end).round())
	check(image.get_region(Rect2i(a,b-a)).save_png(out.path_join(label+".png")) == OK, "Native actual face capture: "+label)

func _exercise_all_poses() -> void:
	# Actual scene texture selection for every hand-drawn body/mouth/eye cell.
	var mouths: Array[Texture2D] = [d.portrait,d.talk_small,d.talk_mid,d.talk_wide,d.talk_round]
	check(d.portrait_view.material==null and not d.has_node("Макет/Панель/Печатка"), "No shader deformation or shell")
	check(d.acting_frames != null and d.acting_frames.has_animation(&"face") and d.acting_frames.get_frame_count(&"face")==15, "One shared 15-cell head atlas, no body redraws")
	check(d.portrait_root.texture==d.body_texture and d.collar_view.texture==d.collar_texture, "Existing body and foreground collar textures remain fixed")
	d.left_shoulder_view.position=Vector2.ZERO
	d.right_shoulder_view.position=Vector2.ZERO
	d._reset_torso()
	for body in range(4):
		d._body_index=body
		var positions: Array[Vector2] = [Vector2.ZERO,Vector2(-1,0),Vector2(1,1),Vector2(0,1)]
		d.portrait_view.position=positions[body]*d.head_step_pixels*d._native_pixel
		for m in range(5):
			for eye in range(3):
				d.typing=m!=0
				d._mouth=mouths[m]
				d._mouth_left=0.0 if m==0 else d.mouth_hold_seconds-.01 if m==2 else d.mouth_hold_seconds*.5
				d._blink_left=0.0 if eye==0 else d.blink_seconds-.01 if eye==1 else d.blink_seconds*.5
				d._update_portrait()
				var selected: AtlasTexture = d.portrait_view.texture as AtlasTexture
				check(d._last_mouth_index==m and d._last_eye_index==eye and selected==d._pose_texture(m,eye,body), "Actual authored cell %d/%d/%d" % [body,m,eye])
				check(selected != null and selected.region==Rect2((m*3+eye)*124,0,124,105) and selected.filter_clip and d.portrait_view.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST, "Cell uses exact clipped nearest 124×105 atlas region")
				if body==0 or (m in [0,3,4] and eye in [0,2]):
					await _capture_pose("pose-%d-%d-%d" % [body,m,eye])
	d.typing=false
	d._mouth_left=0.0
	d._blink_left=0.0
	d._body_index=0
	d._apply_head_offset()
	d._gesture_active=false
	d._idle_active=false
	d._update_portrait()

func _exercise_shoulders() -> void:
	# The original sine-loop test sampled wall clock; the new independent
	# breath planner has a held rest and varied cycles. Exercise the actual arc.
	var left := {}
	var right := {}
	var asymmetric := false
	var previous_l := 0.0
	var previous_r := 0.0
	d._reset_acting(1138)
	d._breath_wait=0.0
	d.left_shoulder_view.position=Vector2.ZERO
	d.right_shoulder_view.position=Vector2.ZERO
	for i in range(360):
		d._update_acting(1.0/60.0)
		d._apply_shoulder_offsets()
		var a: Vector2 = d.left_shoulder_view.position/d._screen_pixel
		var b: Vector2 = d.right_shoulder_view.position/d._screen_pixel
		left[a.y]=true
		right[b.y]=true
		asymmetric = asymmetric or a.y!=b.y
		check(a.x==0 and b.x==0 and absf(a.y)<=roundf(d._native_pixel/d._screen_pixel) and absf(b.y)<=roundf(d._native_pixel/d._screen_pixel) and a.distance_to(a.round())<.001 and b.distance_to(b.round())<.001, "Bounded whole-screen-pixel shoulder motion")
		if i>0:
			check(absf(a.y-previous_l)<=1.001 and absf(b.y-previous_r)<=1.001, "Continuous breath changes at most one screen pixel per frame")
		previous_l=a.y
		previous_r=b.y
	check(asymmetric and left.size()>=2 and right.size()>=2, "Both shoulders breathe with smooth steps and natural phase lag")
	check(d.left_shoulder_view.texture==d.left_shoulder_texture and d.right_shoulder_view.texture==d.right_shoulder_texture and d.left_shoulder_view.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST and d.right_shoulder_view.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST, "Shoulders reuse existing nearest-filtered texture pixels")
	check(d.left_shoulder_view.get_index()<d.portrait_view.get_index() and d.right_shoulder_view.get_index()<d.portrait_view.get_index(), "Shoulders under the immutable face and scarf")
	d._reset_acting(1451)
	d.left_shoulder_view.position=Vector2.ZERO
	d.right_shoulder_view.position=Vector2.ZERO

func _capture_acting_sequence() -> void:
	if DisplayServer.get_name()=="headless":
		return
	# Sample the real running portrait at a consistent 15fps, keeping
	# exact engine-selected frame indices and forcing one normal blink
	# during speech. No synthetic transforms or source mockup.
	d.set_process(false)
	d._blink_wait=.45
	d._breath_wait=0.0
	d._start_gesture(d.GestureKind.LEAN_RIGHT,true)
	var states: Array[Dictionary] = []
	var body_seen := {}
	var eye_seen := {}
	var mouth_seen := {}
	var overlap := false
	var shoulder_seen := {}
	var torso_seen := {}
	var torso_relative := false
	var previous_torso: Vector2 = (d.portrait_root.position-d._portrait_home)/d._screen_pixel
	for i in range(36):
		d._process(1.0/15.0)
		shoulder_seen[Vector2(d.left_shoulder_view.position.y,d.right_shoulder_view.position.y)]=true
		body_seen[d._body_index]=true
		eye_seen[d._last_eye_index]=true
		mouth_seen[d._last_mouth_index]=true
		if d._last_eye_index>0 and d._last_mouth_index>0:
			overlap=true
		var torso: Vector2=(d.portrait_root.position-d._portrait_home)/d._screen_pixel
		torso_seen[torso]=true
		torso_relative=torso_relative or (torso!=Vector2.ZERO and (d.portrait_view.position!=Vector2.ZERO or d.left_shoulder_view.position!=d.right_shoulder_view.position))
		var torso_reach: float=float(roundi(d.torso_max_native_pixels*d._native_pixel/d._screen_pixel))
		check(torso.distance_to(torso.round())<.001 and absf(torso.x)<=torso_reach+.001 and absf(torso.y)<=torso_reach+.001 and absf(torso.x-previous_torso.x)<=1.001 and absf(torso.y-previous_torso.y)<=1.001, "Bounded continuous torso follow on real physical pixel grid")
		previous_torso=torso
		check(d.portrait_root.texture==d.body_texture and d.collar_view.position==Vector2.ZERO and d.collar_view.texture==d.collar_texture and d.portrait_root.scale==Vector2.ONE and is_zero_approx(d.portrait_root.rotation), "Immutable body and collar move together without warp")
		# Relative layers retain their underlay-safe positions. Card overlap is
		# checked in all captures below; no detached lower coat edge.
		var shift: Vector2 = d.portrait_view.position / d._screen_pixel
		var reach: float = d.head_step_pixels*d._native_pixel/d._screen_pixel
		check(shift.distance_to(shift.round())<.001 and absf(shift.x)<=reach+.001 and absf(shift.y)<=reach+.001 and d.portrait_view.rotation==0.0 and d.portrait_view.scale==Vector2.ONE, "Only immutable head moves by bounded integer screen pixels: %s reach %.6f" % [shift,reach])
		states.append({"body":d._body_index,"mouth":d._last_mouth_index,"eyes":d._last_eye_index,"revealed":d.revealed,"shoulder_l":d.left_shoulder_view.position.y/d._screen_pixel,"shoulder_r":d.right_shoulder_view.position.y/d._screen_pixel,"torso_x":torso.x,"torso_y":torso.y})
		await _capture_pose("sequence-%02d" % i)
	check(body_seen.size()>=3 and mouth_seen.size()>=3 and eye_seen.size()>=2 and overlap and shoulder_seen.size()>=5, "Sequence exercises breathing shoulders, varied body, speaking and simultaneous blink")
	check(torso_seen.size()>=2 and torso_relative,"Actual scene torso follows but head and shoulders retain independent movement")
	_layout()
	var log := FileAccess.open(out.path_join("sequence-states.json"),FileAccess.WRITE)
	log.store_string(JSON.stringify(states))
	log.close()
	d.set_process(true)

func _layout() -> void:
	var panel: Control = d.get_node("Макет/Панель")
	var portrait: Control = d.get_node("Макет/Портрет")
	var name_label: Label = d.get_node("Макет/Панель/Оповідач")
	var body: RichTextLabel = d.get_node("Макет/Панель/ТекстДіалогу")
	var button: Button = d.get_node("Макет/Панель/Продовжити")
	var screen: Rect2 = d.get_global_rect()
	check(screen.encloses(panel.get_global_rect()) and screen.encloses(portrait.get_global_rect()), "Card and portrait within viewport: %s, %s, %s" % [screen,panel.get_global_rect(),portrait.get_global_rect()])
	check(absf(portrait.get_global_rect().get_center().x - panel.get_global_rect().get_center().x)<6.0 and portrait.get_global_rect().position.y<panel.get_global_rect().position.y, "Portrait centered above card")
	check(panel.get_global_rect().encloses(name_label.get_global_rect()) and name_label.get_global_rect().position.x<panel.get_global_rect().get_center().x, "Pasha inside top-left of panel")
	check(body.get_content_height() <= body.size.y + 1.0 and body.get_global_rect().end.y<button.get_global_rect().position.y, "Readable paragraph and unobstructed continue")
	check(d.portrait_view.texture != null and d.portrait.resource_path.ends_with("pasha_idle.png"), "Approved portrait texture assigned")
	check(panel.size.x <= 384.0 and panel.size.y <= 111.0 and absf(panel.get_global_rect().get_center().y-screen.get_center().y)<30.0, "Smaller centered 384 by 111 shell panel")
	check(portrait.size.x > d.portrait.get_width()*1.25 and portrait.scale == Vector2.ONE and is_zero_approx(portrait.rotation) and portrait.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Larger crisp nearest portrait, no deformation")
	var canvas: Transform2D = d._portrait_canvas()
	var physical_scale: float = portrait.size.x*canvas.get_scale().x/d.body_texture.get_width()
	check(absf(physical_scale-roundf(physical_scale))<.001 and (canvas*portrait.get_global_rect().position).distance_to((canvas*portrait.get_global_rect().position).round())<.01, "Integer physical pixel magnification and aligned origin")
	check(portrait.get_global_rect().end.y > panel.get_global_rect().position.y+8.0 and d.get_node("Макет/Панель").get_index()>portrait.get_index(), "Tapered lower coat overlaps behind the chart top rail")
	check(name_label.text=="Pasha" and body.get_parsed_text().begins_with("Welcome, stranger"), "Editable speaker and initial text")

func _wait_until(predicate: Callable, seconds: float = 12.0) -> bool:
	var deadline := Time.get_ticks_msec()+int(seconds*1000.0)
	while not predicate.call() and Time.get_ticks_msec()<deadline:
		await process_frame
	return predicate.call()

func _hidden_and_blocked() -> bool:
	return not d.continue_button.visible and d.continue_button.disabled and d.continue_button.mouse_filter==Control.MOUSE_FILTER_IGNORE and d.continue_button.focus_mode==Control.FOCUS_NONE and not d.can_advance()

func _assert_no_hint(node: Node) -> void:
	if node is Label:
		check(not ("Esc" in node.text or "Enter to" in node.text),"No keyboard shortcut hint label")
	for child in node.get_children():
		_assert_no_hint(child)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out=args[0]
	d=load("res://scenes/ui/harbor_dialogue.tscn").instantiate()
	root.add_child(d)
	await process_frame
	var pages: Array[String]=["Welcome, stranger! Need some coin? Drop your magnet and pull up old metal from these waves.","Watch your line, and bring the scrap ashore.","Good luck on your voyage!"]
	var advanced: Array[int]=[]
	var exits := [0]
	d.page_advanced.connect(func(index: int) -> void: advanced.append(index))
	d.dismissed.connect(func() -> void: exits[0]+=1)
	d.present(1.0,false,pages,0)
	await create_timer(.20).timeout
	check(d.visible and d.typing and d.current_page==0 and d.revealed<d.dialogue_text.length(),"First mandatory page uncovers text gradually")
	check(_hidden_and_blocked(),"No Continue button or input focus during speech")
	_assert_no_hint(d)
	_layout()
	await _capture("dialogue-typing-no-button")
	var before: int=d.revealed
	d.advance()
	d.dismiss()
	_click(d.continue_button.get_global_rect().get_center())
	check(d.visible and d.current_page==0 and d.typing and d.revealed==before and advanced.is_empty() and exits[0]==0,"Early direct advance, Escape route, and mouse cannot skip text")
	# Preserve original R20 physical animation QA using actual node poses.
	_exercise_shoulders()
	if DisplayServer.get_name()!="headless":
		await _capture_acting_sequence()
	d.set_process(false)
	d._waiting_for_speech=false
	await _exercise_all_poses()
	d.present(1.0,false,pages,0)
	# Actual typist completes naturally, no forced reveal. Freeze only the
	# button's transition to capture/check a genuine intermediate frame.
	check(await _wait_until(func() -> bool: return d.continue_button.visible),"Continue appears after speech completes")
	d.set_process(false)
	check(not d.typing and d.revealed==d.dialogue_text.length() and not d.voice.playing and d._mouth_left<=0.0,"All glyphs and voice tail finished before button")
	check(not d.can_advance() and d.continue_button.disabled and d.continue_button.mouse_filter==Control.MOUSE_FILTER_IGNORE,"Button animation starts noninteractive")
	d._update_continue(d.continue_appearance_seconds*.40)
	check(d.continue_button.modulate.a>0.0 and d.continue_button.modulate.a<1.0 and d.continue_button.position.y>d._continue_home.y and d.continue_button.position.y<d._continue_home.y+d.continue_slide_pixels,"Smooth intermediate fade and rise in fixed footer")
	await _capture("dialogue-button-fade")
	d.advance()
	d.dismiss()
	_click(d.continue_button.get_global_rect().get_center())
	check(d.current_page==0 and not d.can_advance() and exits[0]==0,"No input bypasses button appearance")
	d._update_continue(d.continue_appearance_seconds)
	check(d.can_advance() and d.continue_button.visible and not d.continue_button.disabled and d.continue_button.mouse_filter==Control.MOUSE_FILTER_STOP and d.continue_button.modulate.a==1.0 and d.continue_button.position==d._continue_home,"Continue enabled only after entire appearance animation")
	await _capture("dialogue-ready")
	d.dismiss()
	check(d.visible and d.can_advance() and exits[0]==0,"Escape dismissal remains blocked even if ready")
	d.advance()
	check(d.current_page==1 and d.dialogue_text==pages[1] and d.typing and d.revealed==0 and _hidden_and_blocked() and advanced==[1],"One gated advance starts next page and hides button immediately")
	d.advance()
	check(d.current_page==1 and d.revealed==0,"Repeated input cannot jump next page")
	d.set_process(true)
	check(await _wait_until(func() -> bool: return d.can_advance()),"Second page completes normally")
	_click(d.continue_button.get_global_rect().get_center())
	check(d.current_page==2 and advanced==[1,2] and _hidden_and_blocked() and d.visible,"Physical mouse click advances exactly one page")
	check(await _wait_until(func() -> bool: return d.can_advance()),"Last page completes speech and reveal animation")
	_click(d.continue_button.get_global_rect().get_center())
	check(not d.visible and not d.voice.playing and exits[0]==1 and advanced==[1,2],"Only final completed-page button dismisses once")
	# Resume a persisted page index; no replay from zero.
	d.present(0.0,true,pages,1)
	check(d.current_page==1 and d.dialogue_text==pages[1] and d.revealed==0 and _hidden_and_blocked(),"Saved middle page resumes directly, muted voice")
	d.set_process(false)
	d._elapsed=d._next_letter
	for i in range(d.dialogue_text.length()):
		d._elapsed=d._next_letter
		d._reveal_next()
	check(not d.typing and d._waiting_for_speech and not d.can_advance(),"Entire text can finish without exposing an early button")
	d._elapsed=d._completion_not_before+0.1
	d._mouth_left=0.0
	d._update_continue(.01)
	check(d.continue_button.visible and not d.can_advance() and not d.voice.playing,"Muted completion still uses same animation gate")
	d._update_continue(d.continue_appearance_seconds)
	d.advance()
	check(d.current_page==2 and d.typing and _hidden_and_blocked(),"Resumed page advances to final without replay")
	# Audio tail check: actual short fictional sample is playing when the last
	# letter is revealed. Even if glyph fade and mouth have settled, button
	# does not appear until sound playback finishes.
	var one_page: Array[String]=["Ah"]
	d.present(1.0,false,one_page,0)
	d.set_process(false)
	d._elapsed=d._next_letter
	d._reveal_next()
	d._elapsed=d._next_letter
	d._reveal_next()
	check(d.voice.playing and not d.typing and d._waiting_for_speech,"Final voiced syllable tails after final glyph")
	d._elapsed=d._completion_not_before+.1
	d._mouth_left=0.0
	d._update_continue(.01)
	check(_hidden_and_blocked(),"Audio tail blocks button even after text fade")
	d.voice.stop()
	d._update_continue(.01)
	check(d.continue_button.visible and not d.can_advance(),"Once audio finishes, button begins appearance, not before")
	d._update_continue(d.continue_appearance_seconds)
	d.notification(Node.NOTIFICATION_PAUSED)
	check(not d.can_advance() and not d.voice.playing and d._mouth_left==0.0,"Pause suspends the gate and voice")
	d.notification(Node.NOTIFICATION_UNPAUSED)
	d.advance()
	check(not d.visible and exits[0]==2,"Final real advance closes one-page dialogue, no skip route")
	if DisplayServer.get_name()!="headless":
		d.present(0.0,true,pages,0)
		d.set_process(false)
		root.mode=Window.MODE_WINDOWED
		for w in [Vector2i(960,540),Vector2i(800,600)]:
			root.size=w
			await process_frame
			await process_frame
			d._process(d.entrance_seconds+.05)
			_layout()
			check(_hidden_and_blocked(),"No footer button during speech in resized viewport")
			await _capture("dialogue-typing-%dx%d" % [w.x,w.y])
	d.queue_free()
	await process_frame
	print("DIALOGUE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
