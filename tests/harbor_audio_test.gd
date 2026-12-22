extends SceneTree
## Exercises the game's real sample loop without opening speakers or waiting four wall-clock minutes.
var checks:=0
var bad:=0
func _initialize() -> void: call_deferred("_run")
func expect(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		bad+=1
		push_error(label)
func _run() -> void:
	var g=load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	g.save_path=""
	root.add_child(g)
	g.set_process(false)
	await process_frame
	var music: AudioStreamPlayer=g.sfx.music
	var stream:=music.stream as AudioStreamWAV
	if not stream:
		push_error("Music missing from main scene");quit(1);return
	expect(g.sfx.music_starts==1 and music.playing,"One music voice at startup")
	expect(stream.stereo and stream.mix_rate==24000 and stream.get_length()>75 and stream.get_length()<78,"Expected complete stereo harbor piece")
	expect(stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and stream.loop_begin==0 and stream.loop_end>0,"Native sample boundaries explicitly looping")
	for cue in ["shop_open","inventory_open","panel_close"]:
		var sample: AudioStream=g.sfx.voices[cue].stream
		expect(sample and sample.get_length()>.1 and sample.get_length()<1.0 and not sample.get("loop"),"Imported finite distinct UI cue "+cue)
	g.shop_ui.set_open(true)
	g.inventory_ui.set_open(true)
	g.inventory_ui.set_open(false)
	expect(g.sfx.fired.shop_open==1 and g.sfx.fired.inventory_open==1 and g.sfx.fired.panel_close==1 and g.sfx.music_starts==1,"Two opens, one close, no double chimes or restarting score")
	g.sfx.set_muted(true)
	expect(music.stream_paused and not g.sfx.voices.panel_close.playing,"Game mute pauses music and active effects")
	g.sfx.set_muted(false)
	expect(not music.stream_paused and g.sfx.music_starts==1,"Unmute resumes the same voice")
	var play:=stream.instantiate_playback()
	play.start(stream.get_length()-.05)
	var wraps:=0
	var previous:=play.get_playback_position()
	var frames:=0
	var audible:=true
	const CHUNK:=8192
	var max_frames:=ceili(stream.get_length()*AudioServer.get_mix_rate()*2.08)
	while frames<max_frames:
		var pcm:PackedVector2Array=play.mix_audio(1.0,CHUNK)
		if pcm.size()!=CHUNK:audible=false;break
		var next:=play.get_playback_position()
		if next<previous:wraps+=1
		var sample_energy:=0.0
		for i in range(0,pcm.size(),48):sample_energy+=pcm[i].length_squared()
		audible=audible and sample_energy>.000001
		previous=next
		frames+=CHUNK
	expect(wraps>=3 and play.is_playing() and audible,"Three native loop seam crossings generate a continuous non-silent PCM stream")
	print("DRIFT_SOUND ",checks-bad,"/",checks," wraps=",wraps," samples=",frames)
	quit(0 if bad==0 else 1)
