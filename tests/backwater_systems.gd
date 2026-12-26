extends SceneTree
## Godot --headless --audio-driver Dummy --script res://tests/backwater_systems.gd
## One in-memory run, plus one fresh OS-temp ledger. Never load a real save.
const Ledger := preload("res://scripts/catch_ledger.gd")
const Rules := preload("res://scripts/upgrade_rules.gd")
var g
var checks := 0
var failed := 0
var completed: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func ok(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failed += 1
		push_error("BACKWATER: " + label)

func _run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name().to_lower() != "dummy":
		push_error("Use --headless --audio-driver Dummy; test will not play a tone on speakers.")
		quit(2)
		return
	g = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	g.save_path = ""
	root.add_child(g)
	g.set_process(false)
	await process_frame
	_daylight()
	_cables()
	_economy()
	await _sound()
	ok(completed.size()==4,"All four regression groups ran all the way to completion")
	print("BACKWATER_SYSTEMS ", checks-failed, "/", checks, " FAILED=", failed)
	g.free()
	quit(1 if failed else 0)

func _daylight() -> void:
	var day = g.renderer.surface_view.find_child("DayNightCycle",true,false)
	ok(day != null, "The authored surface contains the clock and sky sprites")
	if day == null: return
	day.set_process(false)
	var morning := Vector2.ZERO
	var noon := Vector2.ZERO
	var evening := Vector2.ZERO
	var noon_light := Color.WHITE
	var previous_reflection := -1.0
	for t: float in [.08,.25,.42]:
		day.phase = t
		day._present()
		var refs: Array = g.renderer.surface_view.light_reflections()
		ok(refs.size()==2 and refs[0].strength>0.5 and refs[1].strength<.001 and is_equal_approx(refs[0].x,day.sun.position.x) and refs[0].x>previous_reflection, "Day reflection follows the moving sun at "+str(t))
		var reflection_pixels := Image.create_empty(704,150,false,Image.FORMAT_RGBA8)
		g.renderer._draw_light_path(reflection_pixels,1.,refs[0].x,refs[0].color,refs[0].strength)
		var bounds := reflection_pixels.get_used_rect()
		ok(bounds.has_area() and absf(bounds.get_center().x-refs[0].x)<22 and bounds.position.y>=g.SURFACE,"Native water glints are centered beneath the actual visible sun")
		previous_reflection = refs[0].x
		if t < .2: morning = day.sun.position
		elif t < .3:
			noon = day.sun.position
			noon_light = day.world.modulate
		else: evening = day.sun.position
	ok(morning.x<noon.x and noon.x<evening.x and noon.y < morning.y-8 and noon.y < evening.y-8, "Sun crosses the entire arch, not just side-to-side")
	var last_x := -1.0
	for t: float in [.58,.75,.92]:
		day.phase=t
		day._present()
		var refs: Array = g.renderer.surface_view.light_reflections()
		ok(refs[0].strength<.001 and refs[1].strength>.12 and is_equal_approx(refs[1].x,day.moon.position.x) and refs[1].x>last_x, "Moon and its separate reflection progress at "+str(t))
		last_x = refs[1].x
		if t==.75:
			ok(day.moon.position.distance_to(noon)<.01 and day.stars.self_modulate.a>.1, "Moon reaches its apex; stars are visible")
			var night: Color=day.world.modulate
			ok(night.get_luminance()>.55 and night.get_luminance()<noon_light.get_luminance() and night.b>night.r and is_equal_approx(night.a,1), "Night keeps world opaque, legible, and cool")
	var ancestor: Node=g.hud
	var layer_found:=false
	while ancestor:
		if ancestor is CanvasLayer: layer_found=true
		ancestor=ancestor.get_parent()
	ok(layer_found and not day.world.is_ancestor_of(g.hud),"HUD is outside the tinted world on its own canvas")
	for boundary: float in [0.0,.5]:
		day.phase=fposmod(boundary-.0005,1.0)
		day._present()
		var before:Color=day.world.modulate
		var old: Array=g.renderer.surface_view.light_reflections()
		day.phase=fposmod(boundary+.0005,1.0)
		day._present()
		var after:Color=day.world.modulate
		var next: Array=g.renderer.surface_view.light_reflections()
		ok(absf(before.get_luminance()-after.get_luminance())<.025 and maxf(old[0].strength,old[1].strength)<.015 and maxf(next[0].strength,next[1].strength)<.015, "Horizon blends without a lit footprint jumping")
	day.phase=.9998
	day._process(1.0)
	ok(day.phase>=0 and day.phase<.1,"Clock wraps without resetting gameplay")

	completed["daylight"]=true

func _reference_pixels(points: PackedVector2Array, width: int, clip: Rect2i) -> Dictionary:
	# Independent reference: traditional per-pixel, square-brush Bresenham.
	# Deliberately not used by production or by the batch decoder below.
	var cells := {}
	for i in range(1,points.size()):
		var a:=Vector2i(points[i-1].round()); var b:=Vector2i(points[i].round())
		var dx:=absi(b.x-a.x); var dy:=-absi(b.y-a.y)
		var sx:=1 if a.x<b.x else -1; var sy:=1 if a.y<b.y else -1
		var err:=dx+dy
		while true:
			for y in range(width):
				for x in range(width):
					var p:=a+Vector2i(x-(width>>1),y-(width>>1))
					if clip.has_point(p): cells[p]=true
			if a==b: break
			var twice:=2*err
			if twice>=dy: err+=dy; a.x+=sx
			if twice<=dx: err+=dx; a.y+=sy
	return cells

func _decoded(batch: PackedVector2Array, origin: Vector2i) -> Dictionary:
	var cells := {}
	if batch.size()%2: return {"invalid":true}
	for i in range(0,batch.size(),2):
		var a:=batch[i]; var b:=batch[i+1]
		if a.y!=b.y or b.x<=a.x or floorf(a.x)!=a.x or floorf(b.x)!=b.x or a.y!=floorf(a.y)+.5:
			return {"invalid":true}
		for x in range(int(a.x),int(b.x)): cells[Vector2i(x,floori(a.y))+origin]=true
	return cells

func _cables() -> void:
	var no_cover: Array[Vector3i]=[]
	var d:=PackedVector2Array([Vector2(-13,13),Vector2(15.4,11.4),Vector2(22,27),Vector2(11,12),Vector2(25,10),Vector2(42,22)])
	var w:=PackedVector2Array([Vector2(6,30),Vector2(20,10),Vector2(20,10),Vector2(20,35)])
	var clip:=Rect2i(8,8,24,23)
	for width in [1,2,3]:
		var a:Array[Vector3i]=g.rig._raster_runs(d,width)
		var b:Array[Vector3i]=g.rig._raster_runs(w,width)
		var dry:=_reference_pixels(d,width,clip)
		var wet:=_reference_pixels(w,width,clip)
		for key in wet: dry.erase(key)
		ok(_decoded(g.rig._make_cable_batch(a,b,clip),clip.position)==dry, "Dry batch equals clipped original raster, no doubled alpha at crossings; brush "+str(width))
		ok(_decoded(g.rig._make_cable_batch(b,no_cover,clip),clip.position)==wet, "Wet batch equals clipped original raster including endpoints; brush "+str(width))
	var dot:=PackedVector2Array([Vector2(8,8),Vector2(8,8)])
	var runs:Array[Vector3i]=g.rig._raster_runs(dot,1)
	ok(_decoded(g.rig._make_cable_batch(runs,no_cover,clip),clip.position)=={Vector2i(8,8):true},"Subpixel cable still owns exactly one texel at the viewport edge")

	completed["cables"]=true

func _economy() -> void:
	var rules:Rules=g.rules.duplicate(true)
	var caps:={"line":"максимальний_рівень_волосіні","time":"максимальний_рівень_часу","speed":"максимальний_рівень_швидкості","value":"максимальний_рівень_вартості","spawn":"максимальний_рівень_появи"}
	var exported:={}
	for property in rules.get_property_list():
		if (int(property.usage)&PROPERTY_USAGE_EDITOR)!=0: exported[String(property.name)]=true
	for id in caps:
		ok(exported.has(caps[id]), "Editable cap exists for "+id)
		if not exported.has(caps[id]): return
		rules.set(caps[id],5)
		ok(rules.cap(id)==5, "Inspector change reaches the real effective cap for "+id)
	ok(rules.valid(),"A resource with five levels in every group is valid")
	g.rules=rules
	g.shop_ui.set_open(true)
	g.ledger.coins=100000
	for id: String in ["line","time","speed","value","spawn"]:
		for level in range(5):
			var price:=rules.price(id,level)
			var coins:int=g.ledger.coins
			var last:=rules.effective(id,level)
			var expected:int=rules.value_first_price if id=="value" else ceili(rules.get(id+"_first_price")*pow(float(rules.get(id+"_price_growth")),level))
			g.shop_ui._select_category(g.shop_ui.Category.ECONOMY if id in ["value","spawn"] else g.shop_ui.Category.EQUIPMENT,false)
			ok(price==expected and price>0 and g.buy_upgrade(id), "Actual next-level quote and purchase: %s %d"%[id,level+1])
			ok(g.ledger.upgrade_level(id)==level+1 and g.ledger.coins==coins-price and rules.effective(id,level+1)>last, "Deduct once and grant this level: %s %d"%[id,level+1])
		var at_cap:int=g.ledger.coins
		ok(not g.buy_upgrade(id) and g.ledger.coins==at_cap and rules.price(id,5)==0, "Cannot spend beyond edited cap: "+id)
	ok(is_equal_approx(g.spawn_rate,rules.spawn_base*pow(rules.spawn_multiplier,5)),"Repeated world refill upgrade is active in director")
	for i in g.tuning.item_prices.size():
		ok(g.sale_prices()[i]==int(g.tuning.item_prices[i])*int(pow(rules.value_multiplier,5)), "Repeated salvage value reaches actual quote for item "+str(i))
	g.shop_ui.set_open(false)
	# Empty one berth if necessary, then exercise the director's real refill path.
	if g.water._next_empty()<0:
		for i in g.water.sites.size():
			if g.water.take(i):
				g.water.land(i)
				break
	g.water.progress=0.
	var serial:int=g.water.serial
	var interval:float=g.tuning.spawn_interval/g.spawn_rate
	g._advance(interval*.55)
	ok(is_equal_approx(g.water.progress,.55) and g.water.serial==serial,"Edited high-level refill advances at its real tuned rate without early spawns")
	g._advance(interval*.55)
	ok(g.water.serial==serial+1,"Purchased refill changes time to the next actual water arrival")
	var path:=OS.get_temp_dir().path_join("magnetic-harbor-cap-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()])
	var saved:=Ledger.new();saved.setup(path);saved.coins=g.ledger.coins;saved.upgrades=g.ledger.upgrades.duplicate(true)
	ok(saved.commit(), "Temporary on-disk checkpoint saved")
	var loaded:=Ledger.new();loaded.setup(path)
	ok(loaded.upgrades==saved.upgrades and loaded.coins==saved.coins and not loaded.persistence_blocked,"High-level values and balance survive real JSON roundtrip")
	DirAccess.remove_absolute(path)
	var rejected:=Ledger.new();rejected.setup("");rejected.coins=rules.value_first_price-1
	var prior:Dictionary=rejected.snapshot()
	ok(not rejected.buy("value",rules) and rejected.snapshot()==prior,"Insufficient funds cannot modify balance or upgrades")
	rules.value_cap=1000
	ok(rules.price("value",100)==0 and rules.effective("value",100)<=Rules.MAX_TOTAL_VALUE_MULTIPLIER, "Value multiplier cannot overflow the safe range")
	rules.spawn_cap=1000;rules.spawn_price_growth=1e100
	ok(rules.price("spawn",5)==0 and is_finite(rules.effective("spawn",995)), "Unrepresentable prices rejected and huge refill effects bounded")
	rejected.inventory[0]=2;rejected.coins=Ledger.MAX_EXACT_INTEGER-1
	var q:=PackedInt64Array([Ledger.MAX_EXACT_INTEGER,1,1,1,1,1])
	ok(rejected.sell_all(q)==0 and rejected.inventory[0]==2 and rejected.coins==Ledger.MAX_EXACT_INTEGER-1,"Unaffordable sale in wallet's exact range rejected atomically")

	completed["economy"]=true

func _tone()->AudioStreamWAV:
	var tone:=AudioStreamWAV.new();tone.mix_rate=48000;tone.format=AudioStreamWAV.FORMAT_16_BITS
	tone.loop_mode=AudioStreamWAV.LOOP_FORWARD;tone.loop_begin=0;tone.loop_end=480
	var bytes:=PackedByteArray();bytes.resize(960)
	for i in 480: bytes.encode_s16(i*2,roundi(4500*sin(TAU*6000.0*i/48000.0)))
	tone.data=bytes
	return tone

func _energy(capture:AudioEffectCapture)->float:
	await create_timer(.12,true,false,true).timeout
	capture.clear_buffer()
	await create_timer(.15,true,false,true).timeout
	var pcm:=capture.get_buffer(capture.get_frames_available())
	var sum:=0.
	for frame in pcm: sum += frame.length_squared()
	return sqrt(sum/maxi(1,pcm.size()))

func _sound() -> void:
	var snd=g.sfx; snd.set_process(false)
	var idx:=AudioServer.get_bus_index(&"Harbor")
	ok(idx>0 and AudioServer.get_bus_send(idx)==&"Master","Native Harbor bus feeds but does not modify Master")
	if idx<=0:return
	var effect:=AudioServer.get_bus_effect(idx,0) as AudioEffectLowPassFilter
	ok(effect!=null and AudioServer.is_bus_effect_enabled(idx,0),"Authored lowpass is present and enabled")
	if effect==null:return
	for voice in snd.get_children():
		if voice is AudioStreamPlayer: ok(voice.bus==&"Harbor","Player routes through Harbor: "+str(voice.name))
	var m:AudioStreamPlayer=snd.music
	var starts:int=snd.music_starts
	await create_timer(.14,true,false,true).timeout
	var pos:=m.get_playback_position()
	snd.set_muted(true)
	await create_timer(.09,true,false,true).timeout
	ok(m.stream_paused and absf(m.get_playback_position()-pos)<.12 and not snd.voices.purchase.playing,"Mute pauses score in place and stops transient effects")
	snd.set_muted(false)
	await create_timer(.20,true,false,true).timeout
	ok(snd.music_starts==starts and m.playing and m.get_playback_position()>pos+.015,"Unmute advances existing score rather than restarting")
	m.stream_paused=true # isolate controlled acoustic probe
	for v in snd.voices.values():v.stop()
	var probe:=AudioStreamPlayer.new();probe.stream=_tone();probe.bus=&"Harbor";root.add_child(probe)
	var capture:=AudioEffectCapture.new();capture.buffer_length=.6
	var slot:=AudioServer.get_bus_effect_count(idx);AudioServer.add_bus_effect(idx,capture)
	g.camera_offset=Vector2.ZERO;g.hook=g.home_anchor;g._process(0.0)
	for i in 300:snd._process(1./60.)
	var dry_hz:=effect.cutoff_hz;var dry_db:=AudioServer.get_bus_volume_db(idx);var master:=AudioServer.get_bus_volume_db(0)
	probe.play()
	var dry_energy:float=await _energy(capture)
	g.camera_offset=Vector2(0,220);g.hook=Vector2(300,300+g.SURFACE);g._process(0.0)
	snd._process(1./60.)
	var onset:=effect.cutoff_hz
	for i in 300:snd._process(1./60.)
	var wet_energy:float=await _energy(capture)
	ok(effect.cutoff_hz>150 and effect.cutoff_hz<dry_hz*.3 and onset<dry_hz and onset>effect.cutoff_hz*2.0,"Director immersion smoothly lowers the actual filter cutoff")
	ok(AudioServer.get_bus_volume_db(idx)<dry_db and is_equal_approx(master,AudioServer.get_bus_volume_db(0)),"Submersion reduces game-only gain, not Master")
	ok(dry_energy>.007 and wet_energy<dry_energy*.24,"6 kHz probe is physically attenuated after the filter using Dummy audio")
	g.camera_offset=Vector2.ZERO;g.hook=g.home_anchor;g._process(0.0)
	var wet_hz:=effect.cutoff_hz;snd._process(1./60.)
	ok(effect.cutoff_hz>wet_hz and effect.cutoff_hz<dry_hz,"Surfacing also begins with a continuous glide")
	for i in 430:snd._process(1./60.)
	var restored:float=await _energy(capture)
	ok(is_equal_approx(effect.cutoff_hz,dry_hz) and is_equal_approx(dry_db,AudioServer.get_bus_volume_db(idx)) and restored>dry_energy*.7 and restored<dry_energy*1.3,"Native high-band energy and authored dry gain restore on return")
	ok(snd.music_starts==starts,"Changing depth creates no new score voice")
	print("BACKWATER_MIX rms dry/wet/restored=",dry_energy,"/",wet_energy,"/",restored)
	probe.stop();probe.free();AudioServer.remove_bus_effect(idx,slot)
	completed["sound"]=true
