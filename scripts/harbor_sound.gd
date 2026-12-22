extends Node
## Licenses: assets/audio/SOURCES.md, UI-SOURCES.md and MUSIC-SOURCES.md.
## A single music voice belongs to this game session; opening a panel never recreates it.
const CUE_NODES := {"water_entry": "Сплеск", "pickup": "Підбір", "reel": "Лебідка", "sale": "Продаж", "purchase": "Купівля", "snap": "Обрив", "shop_open": "ВідкриттяКрамниці", "inventory_open": "ВідкриттяСкладу", "panel_close": "Закриття"}
const IDS := ["water_entry","pickup","reel","sale","snap","purchase","shop_open","inventory_open","panel_close"]
const MUSIC_PATH := "res://assets/audio/harbor_loop.wav"
const MUSIC_GAIN_DB := -16.5
const MUSIC_START_DB := -55.0
## Тривалість м’якого вступу музики, с.
@export_range(0.05, 5.0, 0.05, "suffix:с") var вступ_музики: float = 1.35
const PICKUP_VOICES := 2
const PITCH_VARIATION := [1.0,1.035,.986]

var voices: Dictionary = {}
var fired: Dictionary = {}
var muted := false
@onready var music: AudioStreamPlayer = $Музика
var music_starts := 0

func _ready() -> void:
	for id in IDS:
		var p := get_node(NodePath(CUE_NODES[id])) as AudioStreamPlayer
		voices[id] = p
		fired[id] = 0
	if music.stream != null:
		var track := music.stream as AudioStreamWAV
		if track != null and track.get_length()>0:
			# Native sample loop: no "finished" signal, seek or frame-sized scheduling gap.
			if track.loop_mode != AudioStreamWAV.LOOP_FORWARD:
				track.loop_begin = 0
				track.loop_end = roundi(track.get_length()*track.mix_rate)
				track.loop_mode = AudioStreamWAV.LOOP_FORWARD
			music.stream=track
			var target_gain := music.volume_db
			music.volume_db=MUSIC_START_DB
			music.play()
			music_starts+=1
			create_tween().tween_property(music,"volume_db",target_gain,вступ_музики).set_trans(Tween.TRANS_SINE)

func set_muted(value: bool) -> void:
	muted=value
	music.stream_paused=muted # Resume at the prior musical position instead of restarting the loop.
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
	p.pitch_scale=PITCH_VARIATION[(int(fired[id])-1)%PITCH_VARIATION.size()] if id=="pickup" else 1.0
	if id=="purchase":
		p.pitch_scale=.88
	p.play()

## A normal editor restart or close does not leave a looping soundtrack behind.
func _exit_tree() -> void:
	if is_instance_valid(music):
		music.stop()
	for voice in voices.values():
		if is_instance_valid(voice):
			voice.stop()
