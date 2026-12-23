extends Node
## Licenses: assets/audio/SOURCES.md, UI-SOURCES.md and MUSIC-SOURCES.md.
## Each score keeps its playback position while the other one is audible.
const CUE_NODES := {"water_exit": "ВихідЗВоди", "deposit": "УловНаСкладі", "water_entry": "Сплеск", "pickup": "Підбір", "reel": "Лебідка", "sale": "Продаж", "purchase": "Купівля", "snap": "Обрив", "shop_open": "ВідкриттяКрамниці", "inventory_open": "ВідкриттяСкладу", "panel_close": "Закриття", "save_open": "ВідкриттяЗбережень", "save_done": "Збережено", "load_done": "Завантажено", "delete_done": "Видалено", "new_done": "НовийРейс"}
const IDS := ["water_exit","deposit","water_entry","pickup","reel","sale","snap","purchase","shop_open","inventory_open","panel_close","save_open","save_done","load_done","delete_done","new_done"]
## Тривалість м’якого вступу музики, с.
@export_range(0.05, 5.0, 0.05, "suffix:с") var вступ_музики: float = 1.35
const PITCH_VARIATION := [1.0,1.035,.986]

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

var _depth_target := 0.0
var _depth_mix := 0.0
var _game_bus_index := -1
var _game_bus_base_db := 0.0
var _water_filter: AudioEffectLowPassFilter

var voices: Dictionary = {}
var base_volume: Dictionary = {}
var music_level := 1.0
var harbor_gain := 0.0
var menu_gain := 0.0
# x is gameplay, y is the title. Slider changes scale both during a transition.
var mix := Vector2.ZERO
var crossfade: Tween
var fired: Dictionary = {}
var base_pitch: Dictionary = {}
var muted := false
@onready var music: AudioStreamPlayer = $Музика
@onready var menu_music: AudioStreamPlayer = $MenuMusic
var music_starts := 0

func _ready() -> void:
	_bind_game_bus()
	for id in IDS:
		var p := get_node(NodePath(CUE_NODES[id])) as AudioStreamPlayer
		voices[id] = p
		base_volume[id] = p.volume_linear
		base_pitch[id] = p.pitch_scale
		fired[id] = 0
	var track := music.stream as AudioStreamWAV
	if track and track.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		track.loop_begin = 0
		track.loop_end = roundi(track.get_length() * track.mix_rate)
		track.loop_mode = AudioStreamWAV.LOOP_FORWARD
	harbor_gain = music.volume_linear
	_set_mix(Vector2.ZERO)

func play_menu_music(track: AudioStream, gain_db: float, seconds: float) -> void:
	if not track:
		play_harbor_music()
		return
	if menu_music.stream != track:
		menu_music.stream = track
	menu_gain = db_to_linear(gain_db)
	_transition(menu_music, Vector2(0.0, 1.0), seconds)

func play_harbor_music(seconds: float = -1.0) -> void:
	if music.stream:
		_transition(music, Vector2(1.0, 0.0), вступ_музики if seconds < 0.0 else seconds)

func fade_out(seconds: float) -> void:
	_transition(null, Vector2.ZERO, seconds)

func _transition(next: AudioStreamPlayer, target: Vector2, seconds: float) -> void:
	if crossfade:
		crossfade.kill()
	if next:
		if not next.has_stream_playback():
			next.play()
			if next == music:
				music_starts += 1
		next.stream_paused = muted
	crossfade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	crossfade.tween_method(_set_mix, mix, target, seconds)
	crossfade.tween_callback(_pause_silent_tracks)

func _pause_silent_tracks() -> void:
	if music.has_stream_playback():
		music.stream_paused = muted or mix.x == 0.0
	if menu_music.has_stream_playback():
		menu_music.stream_paused = muted or mix.y == 0.0

func _set_mix(levels: Vector2) -> void:
	mix = levels
	music.volume_linear = harbor_gain * mix.x * music_level
	menu_music.volume_linear = menu_gain * mix.y * music_level

func set_levels(music_volume: float, effects_volume: float) -> void:
	music_level = music_volume
	_set_mix(mix)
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

func _process(delta: float) -> void:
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
	if crossfade and crossfade.is_running():
		music.stream_paused = muted
		menu_music.stream_paused = muted
	else:
		_pause_silent_tracks()
	if muted:
		for p in voices.values():
			p.stop()

func cue(id: String) -> void:
	if not voices.has(id):
		return
	fired[id]+=1
	var p: AudioStreamPlayer=voices[id]
	if muted or not p.stream:
		return
	p.pitch_scale=PITCH_VARIATION[(int(fired[id])-1)%PITCH_VARIATION.size()] if id=="pickup" else float(base_pitch.get(id,1.0))
	if id in ["purchase", "new_done", "save_done"]:
		p.pitch_scale=.88
	p.play()

## A normal editor restart or close does not leave a looping soundtrack behind.
func _exit_tree() -> void:
	_apply_water_mix(0.0)
	if is_instance_valid(music):
		music.stop()
	if is_instance_valid(menu_music):
		menu_music.stop()
	for voice in voices.values():
		if is_instance_valid(voice):
			voice.stop()
