extends Node
## Licenses: assets/audio/SOURCES.md, UI-SOURCES.md and MUSIC-SOURCES.md.
## Pause the location score during combat and resume it at the same position.
enum Score { SILENT = -1, HARBOR, MENU, WRECKWATER, IRONJAW, OPEN_SEA, DEPTHS, EEL, BATTLE, WONDER, CHASE, FAREWELL }
## Fights, and pieces which are heard once from beginning to end.
const DUELS := [Score.IRONJAW, Score.EEL, Score.BATTLE]
const PIECES := [Score.WONDER, Score.CHASE, Score.FAREWELL]
const CUE_NODES := {"shop_click": "ShopClickSound", "line_limit": "LineLimitSound", "water_exit": "WaterExitSound", "deposit": "CatchBankedSound", "water_entry": "SplashSound", "pickup": "PickupSound", "reel": "Winch", "sale": "SaleSound", "purchase": "PurchaseSound", "snap": "LineSnapSound", "shop_open": "OpenShopSound", "inventory_open": "OpenInventorySound", "panel_close": "CloseSound", "save_open": "OpenSavesSound", "save_done": "SaveSound", "load_done": "LoadSound", "delete_done": "DeleteSound", "new_done": "NewVoyageSound", "level_up": "LevelChimeSound", "line_bite": "LineBiteSound","line_shock": "LineShockSound", "danger": "DangerSound","thunder": "ThunderSound","pearl_pull": "PearlPullSound","mine_beep": "MineBeepSound","mine_blast": "MineBlastSound","shark_roar": "SharkRoarSound","chain_hit": "ChainHitSound","eel_hiss": "EelHissSound","islet_wakes": "IsletWakesSound","whale_call": "WhaleCallSound","abyss_pull": "AbyssPullSound","abyss_finale": "AbyssFinaleSound","shark_growl": "SharkGrowlSound","shark_rush": "SharkRushSound","shark_bite": "SharkBiteSound","rock_slam": "RockSlamSound","chain_snap": "ChainSnapSound","chain_drag": "ChainDragSound","shark_dies": "SharkDiesSound","eel_lunge": "EelLungeSound","eel_bite": "EelBiteSound","eel_dies": "EelDiesSound","pin_grind": "PinGrindSound","shackle_break": "ShackleBreakSound","rock_break": "RockBreakSound","pearl_rise": "PearlRiseSound","abyss_jerk": "AbyssJerkSound","lighthouse_clang": "LighthouseClangSound","kraken_groan": "KrakenGroanSound","whale_leaves": "WhaleLeavesSound","deep_groan": "DeepGroanSound","abyss_victory": "AbyssVictorySound"}
const IDS := ["shop_click","line_limit","water_exit","deposit","water_entry","pickup","reel","sale","snap","purchase","shop_open","inventory_open","panel_close","save_open","save_done","load_done","delete_done","new_done","level_up","line_bite","line_shock","danger","thunder","pearl_pull","mine_beep","mine_blast","shark_roar","chain_hit","eel_hiss","islet_wakes","whale_call","abyss_pull","abyss_finale","shark_growl","shark_rush","shark_bite","rock_slam","chain_snap","chain_drag","shark_dies","eel_lunge","eel_bite","eel_dies","pin_grind","shackle_break","rock_break","pearl_rise","abyss_jerk","lighthouse_clang","kraken_groan","whale_leaves","deep_groan","abyss_victory"]
## Тривалість м’якого вступу музики, с.
@export_range(0.05, 5.0, 0.05, "suffix:с") var вступ_музики: float = 1.35
@export_range(0.05, 3.0, 0.05, "suffix:с") var вступ_бою: float = 0.45
@export_range(0.05, 1.0, 0.05) var поріг_міцності_ліски: float = 0.25
const PITCH_VARIATION := [1.0,1.035,.986]
## Interface actions share the button click, with a dedicated cue for sales.
const UI_IDS := ["shop_click","shop_open","inventory_open","panel_close","save_open","save_done","load_done","delete_done","new_done","sale","purchase"]
@export_group("Звук кнопок")
@export_range(-30.0,0.0,0.5,"suffix:дБ") var гучність_кнопок_дб: float = -21.0:
	set(value):
		гучність_кнопок_дб=value
		if voices.has("shop_click"):
			base_volume["shop_click"]=db_to_linear(value)
			voices["shop_click"].volume_linear=base_volume["shop_click"]*effects_level
@export_group("")
var ui_activations := 0
var last_ui_activation_usec := 0
var last_ui_playback_usec := 0
var ui_playbacks := 0

const GAME_BUS: StringName = &"Harbor"

@export_group("Підводне звучання")
## Частота фільтра над водою. Вище значення зберігає прозоре звучання на причалі.
@export_range(8000.0, 20500.0, 100.0, "suffix:Гц") var частота_на_поверхні: float = 20000.0
## На повному зануренні високі частоти гаснуть у всіх голосів: музики, гачка та панелей.
@export_range(250.0, 6000.0, 25.0, "suffix:Гц") var частота_під_водою: float = 1250.0
## Легка зміна гучності лише ігрової шини; окремі голоси зберігають свій баланс.
@export_range(-12.0, 0.0, 0.25, "suffix:дБ") var зміна_гучності_під_водою: float = -3.25
## Час плавного входу/виходу. Фільтр не перемикається одним кадром при перетині хвилі.
@export_range(0.05, 2.5, 0.01, "suffix:с") var час_занурення: float = 0.32
@export_range(0.05, 2.5, 0.01, "suffix:с") var час_вирину: float = 0.50
@export_group("")

@export_group("Котушка")
## Soft mechanical winding loop follows the reel while Space is held.
@export_range(0.03,0.8,0.01,"suffix:с") var плавність_котушки: float = .10
@export_group("")
var _reel_requested := false
var _reel_gain := 0.0
var _reel_base_gain := 0.0
var effects_level := 1.0
@onready var reel_loop: AudioStreamPlayer = $WinchLoop

var _depth_target := 0.0
var _depth_mix := 0.0
var _game_bus_index := -1
var _game_bus_base_db := 0.0
var _water_filter: AudioEffectLowPassFilter

var voices: Dictionary = {}
var base_volume: Dictionary = {}
var music_level := 1.0
var _location_score := Score.HARBOR
var _target := Score.SILENT
var _warned_time := false
var _warned_line := false
# Components follow Score order. Sliders scale the whole mix, even mid-fade.
var _gains := PackedFloat32Array()
var mix := PackedFloat32Array()
## 0 — calm open sea, 1 — the storm theme and the wind have taken over.
var _storm := 0.0
var _storm_gain := 0.0
var _wind_gain := 0.0
var _fury := 0.0
var _fury_gain := 0.0
var _water_gain := 0.0
var _water_level := 0.0
## The magnet is far down in the last sea: the calm music there is another one.
var _deep := false
var crossfade: Tween
var fired: Dictionary = {}
var base_pitch: Dictionary = {}
var muted := false
@onready var music: AudioStreamPlayer = $Music
@onready var menu_music: AudioStreamPlayer = $MenuMusic
@onready var _scores: Array[AudioStreamPlayer] = [music, menu_music, $WreckwaterMusic, $IronjawMusic, $OpenSeaMusic, $AbyssDepthsMusic, $AbyssEelMusic, $AbyssBattleMusic, $AbyssWonderMusic, $AbyssChaseMusic, $AbyssFarewellMusic]
## Choir and trumpets, always at the same bar as the battle under them.
@onready var _fury_music: AudioStreamPlayer = $AbyssFuryMusic
@onready var _abyss_water: AudioStreamPlayer = $AbyssAmbience
## The second half of the open sea score, always at the same bar as the first.
@onready var _storm_music: AudioStreamPlayer = $OpenSeaStormMusic
@onready var _wind: AudioStreamPlayer = $OpenSeaWind
@onready var _song: AudioStreamPlayer = $MermaidSong
var _song_level := 0.0
var _song_gain := 1.0
var music_starts := 0

func _ready() -> void:
	_bind_game_bus()
	for id in IDS:
		var p := get_node(NodePath(CUE_NODES[id])) as AudioStreamPlayer
		voices[id] = p
		if id=="shop_click":
			p.volume_db=гучність_кнопок_дб
		base_volume[id] = p.volume_linear
		base_pitch[id] = p.pitch_scale
		fired[id] = 0
	_reel_base_gain = reel_loop.volume_linear
	reel_loop.volume_linear = 0.0
	var reel_track := reel_loop.stream as AudioStreamWAV
	if reel_track:
		reel_track.loop_begin=0
		reel_track.loop_end=roundi(reel_track.get_length()*reel_track.mix_rate)
		reel_track.loop_mode=AudioStreamWAV.LOOP_FORWARD
	var track := music.stream as AudioStreamWAV
	if track and track.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		track.loop_begin = 0
		track.loop_end = roundi(track.get_length() * track.mix_rate)
		track.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_song_gain = _song.volume_linear
	for player in [_scores[Score.OPEN_SEA], _storm_music, _wind, _song, _scores[Score.DEPTHS], _scores[Score.EEL], _scores[Score.BATTLE], _fury_music, _abyss_water]:
		var tape := player.stream as AudioStreamWAV
		tape.loop_begin = 0
		tape.loop_end = roundi(tape.get_length() * tape.mix_rate)
		tape.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_storm_gain = _storm_music.volume_linear
	_wind_gain = _wind.volume_linear
	_fury_gain = _fury_music.volume_linear
	_water_gain = _abyss_water.volume_linear
	for piece in PIECES: _scores[piece].finished.connect(_piece_over.bind(piece))
	for player in _scores: _gains.append(player.volume_linear)
	_set_mix(_silence())

func _silence() -> PackedFloat32Array:
	var levels := PackedFloat32Array()
	levels.resize(_scores.size())
	return levels

## The weather of the open sea turns the calm theme into the storm one.
func set_storm(level: float) -> void:
	if is_equal_approx(_storm, level): return
	_storm = level
	_set_mix(mix)

## How furious the guard is: 0 — the battle alone, 1 — with the whole choir.
func set_fury(level: float) -> void:
	if is_equal_approx(_fury, level): return
	_fury = level
	_set_mix(mix)

## Called all the time in the last sea; `water` is how loud the chasm itself is.
func set_abyss(deep: bool, water: float) -> void:
	if not is_equal_approx(_water_level, water):
		_water_level = water
		_apply_abyss_water()
	if deep == _deep: return
	_deep = deep
	if _target == _location_score or _target == Score.DEPTHS: _transition(_calm_score(), 4.0)

func _apply_abyss_water() -> void:
	var heard := _water_level > .002 and not muted
	if heard and not _abyss_water.has_stream_playback(): _abyss_water.play()
	if _abyss_water.has_stream_playback(): _abyss_water.stream_paused = not heard
	_abyss_water.volume_linear = _water_gain * _water_level * effects_level

func _calm_score() -> Score:
	return Score.DEPTHS if _deep else _location_score

## A piece written to a scene: always from its first bar.
func play_piece(piece: Score, seconds: float) -> void:
	_scores[piece].stop()
	_transition(piece, seconds)

func _piece_over(piece: Score) -> void:
	if _target == piece: _transition(_calm_score(), 4.0)

## The song in the caves grows with every turn taken the right way.
func set_song(level: float) -> void:
	_song_level = move_toward(_song_level, level, .006)
	var heard := _song_level > .002 and not muted
	if heard and not _song.has_stream_playback(): _song.play()
	if _song.has_stream_playback(): _song.stream_paused = not heard
	_song.volume_linear = _song_gain * _song_level * effects_level

func play_menu_music(track: AudioStream, gain_db: float, seconds: float) -> void:
	if not track:
		play_harbor_music()
		return
	if menu_music.stream != track:
		menu_music.stream = track
	_gains[Score.MENU] = db_to_linear(gain_db)
	_transition(Score.MENU, seconds)

func set_region_music(region: String) -> void:
	_location_score = {"wreckwater": Score.WRECKWATER, "opensea": Score.OPEN_SEA, "farsea": Score.OPEN_SEA}.get(region, Score.HARBOR)
	_deep = false
	_water_level = 0.0
	_apply_abyss_water()
	_scores[Score.FAREWELL].stop()
	# Slot selection can change the destination while the title is still open.
	end_dive()
	if _target != Score.SILENT and _target != Score.MENU and _target != _location_score:
		play_harbor_music()

func play_harbor_music(seconds: float = -1.0) -> void:
	# The song for the father is heard to its end, already over the quiet sea.
	if _target == Score.FAREWELL and _scores[Score.FAREWELL].has_stream_playback(): return
	_transition(_calm_score(), вступ_музики if seconds < 0.0 else seconds)

func update_dive(fighting: bool, low_time: bool, integrity: float, duel: Score = Score.IRONJAW) -> void:
	if fighting and _target != duel:
		_transition(duel, вступ_бою)
	elif not fighting and _target in DUELS:
		play_harbor_music()
	# Each risk gets one warning per dive. Coincident risks share the same bell.
	var low_line := integrity <= поріг_міцності_ліски
	if (low_time and not _warned_time) or (low_line and not _warned_line):
		if not voices["danger"].playing:
			cue("danger")
		_warned_time = _warned_time or low_time
		_warned_line = _warned_line or low_line

func end_dive() -> void:
	_warned_time = false
	_warned_line = false
	voices["danger"].stop()
	if _target in DUELS:
		play_harbor_music()

func fade_out(seconds: float) -> void:
	_transition(Score.SILENT, seconds)

func _transition(score: Score, seconds: float) -> void:
	if crossfade:
		crossfade.kill()
	_target = score
	var target := _silence()
	if score != Score.SILENT:
		target[score] = 1.0
		var next := _scores[score]
		if not next.has_stream_playback():
			next.play()
			if next == music:
				music_starts += 1
			if score == Score.OPEN_SEA:
				_storm_music.play()
				_wind.play()
			if score == Score.BATTLE: _fury_music.play()
		next.stream_paused = muted
		if score == Score.OPEN_SEA:
			_storm_music.stream_paused = muted
			_wind.stream_paused = muted
		if score == Score.BATTLE: _fury_music.stream_paused = muted
	crossfade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var from := mix.duplicate()
	crossfade.tween_method(_blend_mix.bind(from, target), 0.0, 1.0, seconds)
	crossfade.tween_callback(_pause_silent_tracks)

func _pause_silent_tracks() -> void:
	for i in _scores.size():
		var player := _scores[i]
		if not player.has_stream_playback():
			continue
		if (i in DUELS or i in PIECES) and _target != i and mix[i] == 0.0:
			player.stop() # The next encounter starts with the opening phrase.
			if i == Score.BATTLE: _fury_music.stop()
		else:
			player.stream_paused = muted or (mix[i] == 0.0 and _target != i)
			if i == Score.OPEN_SEA:
				_storm_music.stream_paused = player.stream_paused
				_wind.stream_paused = player.stream_paused
			if i == Score.BATTLE: _fury_music.stream_paused = player.stream_paused

func _blend_mix(part: float, from: PackedFloat32Array, to: PackedFloat32Array) -> void:
	var levels := from.duplicate()
	for i in levels.size(): levels[i] = lerpf(from[i], to[i], part)
	_set_mix(levels)

func _set_mix(levels: PackedFloat32Array) -> void:
	mix = levels
	for i in _scores.size():
		_scores[i].volume_linear = _gains[i] * mix[i] * music_level
	var sea := mix[Score.OPEN_SEA]
	var turn := smoothstep(.1, .85, _storm)
	_scores[Score.OPEN_SEA].volume_linear *= cos(turn * PI * .5)
	_storm_music.volume_linear = _storm_gain * sea * sin(turn * PI * .5) * music_level
	_fury_music.volume_linear = _fury_gain * mix[Score.BATTLE] * _fury * music_level
	# A breeze never quite dies out here.
	_wind.volume_linear = _wind_gain * sea * lerpf(.12, 1.0, _storm) * effects_level

func set_levels(music_volume: float, effects_volume: float) -> void:
	music_level = music_volume
	effects_level = effects_volume
	_set_mix(mix)
	_apply_reel_gain()
	_apply_abyss_water()
	for id in voices:
		voices[id].volume_linear = base_volume[id] * effects_volume

## Нормалізована глибина слухача: 0 = повітря, 1 = підводний світ.
## Director supplies the existing camera/rig immersion; no player restarts or seeks here.
func set_submersion(amount: float) -> void:
	_depth_target = clampf(amount, 0.0, 1.0)

func _bind_game_bus() -> void:
	_game_bus_index = AudioServer.get_bus_index(GAME_BUS)
	if _game_bus_index <= 0:
		# Never fall back to Master if the dedicated layout is unavailable.
		return
	_game_bus_base_db = AudioServer.get_bus_volume_db(_game_bus_index)
	for slot in range(AudioServer.get_bus_effect_count(_game_bus_index)):
		var effect := AudioServer.get_bus_effect(_game_bus_index, slot) as AudioEffectLowPassFilter
		if effect != null:
			_water_filter = effect
			break
	_apply_water_mix(0.0)

func set_reeling(active: bool) -> void:
	_reel_requested=active
	if active and not muted and reel_loop.stream and not reel_loop.playing:
		_reel_gain=0.0
		_apply_reel_gain()
		reel_loop.play()

func _apply_reel_gain() -> void:
	if is_instance_valid(reel_loop): reel_loop.volume_linear=_reel_base_gain*effects_level*_reel_gain

func _update_reel(delta: float) -> void:
	var target := 1.0 if _reel_requested and not muted else 0.0
	_reel_gain=lerpf(_reel_gain,target,1.0-exp(-minf(delta,.075)/maxf(.01,плавність_котушки)))
	if absf(_reel_gain-target)<.003: _reel_gain=target
	_apply_reel_gain()
	if target==0.0 and _reel_gain==0.0 and reel_loop.playing: reel_loop.stop()

func _process(delta: float) -> void:
	_update_reel(delta)
	if _water_filter == null or _depth_mix == _depth_target:
		return
	var tau := час_занурення if _depth_target > _depth_mix else час_вирину
	# Cap hitch-sized frame steps; using real seconds avoids framerate-dependent sweeps.
	var alpha := 1.0 - exp(-minf(delta, 0.075) / maxf(0.01, tau))
	_depth_mix = lerpf(_depth_mix, _depth_target, alpha)
	if absf(_depth_mix - _depth_target) < 0.00025:
		_depth_mix = _depth_target
	_apply_water_mix(_depth_mix)

func _apply_water_mix(depth: float) -> void:
	if _water_filter == null or _game_bus_index <= 0:
		return
	var top := minf(частота_на_поверхні, AudioServer.get_mix_rate() * 0.47)
	var bottom := minf(частота_під_водою, top)
	# Sweep in octaves rather than Hz; maintain 0 dB tilt at the surface.
	_water_filter.cutoff_hz = top * pow(bottom / top, depth)
	AudioServer.set_bus_volume_db(_game_bus_index, _game_bus_base_db + зміна_гучності_під_водою * depth)

func set_muted(value: bool) -> void:
	muted=value
	_pause_silent_tracks()
	_apply_abyss_water()
	if muted:
		reel_loop.stop()
		_reel_gain=0.0
		_apply_reel_gain()
		for p in voices.values():
			p.stop()

func cue(id: String, audible_ui: bool=true, pitch: float=1.0) -> void:
	if not voices.has(id):
		return
	fired[id]+=1
	var is_ui := id in UI_IDS
	# A transaction may confirm after its accepted button already clicked.
	# Retain semantic counters but never replay the same UI voice.
	if is_ui and not audible_ui: return
	var player_id := "shop_click" if is_ui and id != "sale" else id
	var p: AudioStreamPlayer=voices[player_id]
	if is_ui:
		ui_activations+=1
		last_ui_activation_usec=Time.get_ticks_usec()
	if muted or not p.stream or ((is_ui or id=="level_up" or id=="danger") and effects_level<=0.0):
		return
	p.pitch_scale=PITCH_VARIATION[(int(fired[id])-1)%PITCH_VARIATION.size()] if id=="pickup" else float(base_pitch.get(player_id,1.0))*pitch
	p.play()
	if is_ui:
		ui_playbacks+=1
		last_ui_playback_usec=Time.get_ticks_usec()

## A normal editor restart or close does not leave a looping soundtrack behind.
func _exit_tree() -> void:
	_apply_water_mix(0.0)
	if is_instance_valid(reel_loop): reel_loop.stop()
	for player in _scores + [_storm_music, _wind, _song, _fury_music, _abyss_water] as Array[AudioStreamPlayer]:
		if is_instance_valid(player):
			player.stop()
	for voice in voices.values():
		if is_instance_valid(voice):
			voice.stop()
