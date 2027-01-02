extends Control
## Animated dialogue card. Director owns all gameplay/modal state.
signal dismissed
## Emitted solely after the full typing/speech/Continue gate accepts input.
signal continued
## Zero-based page transition; the director may persist this index.
signal page_advanced(index: int)
const Ink := preload("res://scripts/dialogue_ink.gd")
const Cast := preload("res://scripts/dialogue_cast.gd")
enum GestureKind { NOD, LEAN_LEFT, LEAN_RIGHT, SHRUG }
@export var speaker_name: String = "Pasha"
@export_multiline var dialogue_text: String = "Welcome, stranger! Need some coin? Drop your magnet and pull up old metal from these waves."

@export_group("Portrait")
@export var portrait: Texture2D
@export var talk_small: Texture2D
@export var talk_wide: Texture2D
@export var talk_round: Texture2D
@export var blink: Texture2D
@export var blink_half: Texture2D
@export var talk_mid: Texture2D
## Aligned eye-state frames ordered neutral, small, mid, wide, round.
@export var eye_half_frames: Array[Texture2D] = []
@export var eye_closed_frames: Array[Texture2D] = []
@export_range(1.2, 2.0, 0.05) var portrait_magnification := 1.55
@export_range(0.1, 0.5, 0.01) var blink_seconds := 0.30
## Immutable body and collar; the head sheet of tools/portrait_atlas.py:
## 13 mouths (closed, then 4 openings in 3 widths) x 5 eyelids.
@export var acting_frames: SpriteFrames
@export var body_texture: Texture2D
@export var collar_texture: Texture2D
## The coat underlay stays opaque; each shoulder uses an immutable cutout.
@export var left_shoulder_texture: Texture2D
@export var right_shoulder_texture: Texture2D
@export_range(0.0, 1.0, 0.05) var shoulder_breath_pixels := 0.95
@export_range(1.5, 5.0, 0.1) var shoulder_breath_seconds := 3.5
@export_range(0, 2, 1) var head_step_pixels := 1
@export_range(0.06, 0.50, 0.01) var gesture_prepare_seconds := 0.24
@export_range(0.06, 0.60, 0.01) var gesture_emphasis_seconds := 0.38
@export_range(0.06, 0.90, 0.01) var gesture_recover_seconds := 0.52
@export_range(0.50, 2.50, 0.05) var gesture_gap_seconds := 1.30
@export_range(0.15, 1.50, 0.01) var idle_pose_seconds := 0.85
@export_range(1.0, 5.0, 0.05) var idle_gap_seconds := 2.9
@export_range(0.0, 1.0, 0.01) var entrance_seconds := 0.24
## Seconds for the mouth to travel from closed to fully open.
@export_range(0.03, 0.30, 0.01) var mouth_travel_seconds := 0.12
## Softens every start and stop of the head and shoulders.
@export_range(0.0, 0.20, 0.01) var motion_ease_seconds := 0.06

@export_group("Природний ритм")
## How strongly the timing and pauses vary between phrases (not image pixels).
@export_range(0.0, 0.40, 0.05) var acting_timing_variation := 0.25
## Probability of a gesture on a suitably emphasized word.
@export_range(0.10, 0.80, 0.05) var word_gesture_chance := 0.40
@export_range(0.10, 1.50, 0.05) var breath_rest_seconds := 0.65
@export_range(1.5, 5.0, 0.1) var blink_interval_min := 2.4
@export_range(2.5, 7.0, 0.1) var blink_interval_max := 5.6

@export_group("Рух корпусу")
## Torso follows the existing head/shoulder gesture at a lower amplitude.
@export_range(0.0, 1.0, 0.05) var torso_follow_strength := 0.85
## A slight anatomical lag, rather than locking every layer rigidly together.
@export_range(0.08, 0.40, 0.01) var torso_follow_seconds := 0.19
## Keep the lower coat safely behind the dialogue panel.
@export_range(0.0, 0.85, 0.05) var torso_max_native_pixels := 0.75

@export_group("3D-портрет")
## The living bust of the house speaker. Empty: the painted portrait is shown.
@export var house_model: PackedScene

@export_group("Typing")
@export_range(8.0, 70.0, 1.0) var letters_per_second := 27.0
@export_range(0.0, 0.2, 0.005) var glyph_fade_seconds := 0.085
@export_range(0.0, 0.7, 0.01) var comma_pause := 0.14
@export_range(0.0, 1.2, 0.01) var sentence_pause := 0.30

@export_group("Продовження діалогу")
## Continue appears only after text, final voice tail and punctuation pause.
@export_range(0.12, 0.60, 0.01) var continue_appearance_seconds := 0.28
@export_range(0.0, 5.0, 0.5) var continue_slide_pixels := 4.0

@export_group("Voice")
@export var syllables: Array[AudioStream] = []
@export_range(-40.0, 0.0, 0.5) var voice_db := -15.0
@export_range(0.07, 0.3, 0.005) var syllable_spacing := 0.15
@export_range(0.03, 0.25, 0.005) var mouth_hold_seconds := 0.158
@export_range(0.015, 0.07, 0.005) var mouth_transition_seconds := 0.033
@export_group("")

@onready var layout: Control = $Layout
@onready var speaker: Label = $Layout/Panel/Narrator
@onready var message: RichTextLabel = $Layout/Panel/DialogueText
@onready var portrait_root: TextureRect = $Layout/Portrait
@onready var left_shoulder_view: TextureRect = $Layout/Portrait/LeftShoulder
@onready var right_shoulder_view: TextureRect = $Layout/Portrait/RightShoulder
@onready var portrait_view: TextureRect = $Layout/Portrait/Head
@onready var collar_view: TextureRect = $Layout/Portrait/Collar
@onready var bust = $Layout/Bust
@onready var continue_button: Button = $Layout/Panel/Continue
@onready var voice: AudioStreamPlayer = $Voice

## Pasha, as authored in the scene. Other speakers borrow the same card.
var _house_cast := Cast.new()
var _cast: Cast = _house_cast
var _voice_pitch := 1.0
var _motion_scale := 1.0
var typing := false
var revealed := 0
var spoken_syllables := 0
var current_page := 0
var _pages: Array[String] = []
## What did not fit on the card: shown after Continue as part of the same page.
var _rest := ""
var _waiting_for_speech := false
var _completion_not_before := 0.0
var _continue_revealing := false
var _continue_ready := false
var _continue_elapsed := 0.0
var _continue_home := Vector2.ZERO
var _elapsed := 0.0
var _next_letter := 0.0
var _since_voice := 1.0
var _mouth_left := 0.0
var _blink_left := 0.0
var _blink_wait := 2.7
var _voice_level := 1.0
var _voice_muted := false
var _focus_suspended := false
var _ink = Ink.new()
var _mouth: Texture2D
var _portrait_home := Vector2.ZERO
var _screen_pixel := 1.0
var _native_pixel := 1.0
var _body_index := 0
var _gesture_elapsed := 0.0
var _gesture_active := false
var _gesture_cooldown := 0.0
var _idle_elapsed := 0.0
var _idle_wait := 1.2
var _idle_active := false
var _last_mouth_index := 0
var _last_eye_index := 0
var _acting_rng := RandomNumberGenerator.new()
var _gesture_kind: int = GestureKind.NOD
var _last_gesture_kind := -1
var _gesture_prepare_span := 0.15
var _gesture_emphasis_span := 0.28
var _gesture_recover_span := 0.20
var _gesture_anticipation := Vector2(-1,0)
var _gesture_accent := Vector2(1,1)
var _shoulder_anticipation := Vector2.ZERO
var _shoulder_accent := Vector2.ZERO
var _phrase_open := true
var _words_since_gesture := 0
var _idle_span := 0.30
var _idle_direction := Vector2(-0.65,0.35)
var _breath_active := false
var _breath_elapsed := 0.0
var _breath_wait := 0.2
var _breath_span := 3.5
var _breath_amplitude := Vector2(0.9,0.85)
var _breath_lag := 0.10
var _breath_left_leads := true
var _allow_double_blink := true
var _head_motion_native := Vector2.ZERO
var _shoulder_motion_native := Vector2.ZERO
var _torso_motion_native := Vector2.ZERO
var _torso_screen_offset := Vector2.ZERO
var _head_screen_offset := Vector2.ZERO
var _shoulder_screen_offset := Vector2.ZERO
var _mouth_open := 0.0
var _mouth_width := 1.0

func _ready() -> void:
	_house_cast.speaker_name = speaker_name
	_house_cast.portrait_model = house_model
	_house_cast.acting_frames = acting_frames
	_house_cast.body_texture = body_texture
	_house_cast.collar_texture = collar_texture
	_house_cast.left_shoulder_texture = left_shoulder_texture
	_house_cast.right_shoulder_texture = right_shoulder_texture
	continue_button.pressed.connect(advance.bind(continue_button))
	_continue_home = continue_button.position
	_hide_continue()
	set_process(false)
	_refresh_content()

## Choose the speaker before present(); null brings Pasha back.
func set_cast(cast: Cast = null) -> void:
	if cast == null:
		cast = _house_cast
	_cast = cast
	speaker_name = cast.speaker_name
	acting_frames = cast.acting_frames
	body_texture = cast.body_texture
	collar_texture = cast.collar_texture
	left_shoulder_texture = cast.left_shoulder_texture
	right_shoulder_texture = cast.right_shoulder_texture
	_voice_pitch = cast.voice_pitch
	_motion_scale = cast.motion_scale

func _refresh_text() -> void:
	speaker.text = speaker_name
	message.clear()
	_ink = Ink.new()
	_ink.fade_seconds = glyph_fade_seconds
	message.push_customfx(_ink,{})
	message.add_text(dialogue_text)
	message.pop()
	message.visible_characters = 0

func _refresh_content() -> void:
	_refresh_text()
	portrait_root.visible = not bust.show_speaker(_cast)
	portrait_root.texture = body_texture
	collar_view.texture = collar_texture
	left_shoulder_view.texture = left_shoulder_texture
	right_shoulder_view.texture = right_shoulder_texture
	left_shoulder_view.position = Vector2.ZERO
	right_shoulder_view.position = Vector2.ZERO
	portrait_view.texture = _pose_texture(0,0,0)
	_sync_portrait_pixels()
	portrait_root.position = _portrait_home
	portrait_view.position = Vector2.ZERO
	portrait_view.scale = Vector2.ONE
	portrait_view.rotation = 0.0

func _portrait_canvas() -> Transform2D:
	# Headless Godot exposes a tiny dummy physical output (64×36), not
	# an actual display. Use a representative 2× canvas for layout there.
	if DisplayServer.get_name() == "headless":
		return Transform2D.IDENTITY.scaled(Vector2(2.0,2.0))
	return get_viewport().get_final_transform()

func _sync_portrait_pixels() -> void:
	# Map each sprite pixel to an integer number of physical screen pixels.
	# Keep that crisp scale at native fullscreen and at smaller windows.
	if body_texture == null:
		return
	var canvas := _portrait_canvas()
	var zoom := maxf(canvas.get_scale().x, 0.01)
	var physical_magnification := maxi(1, roundi(portrait_magnification * zoom))
	# Very small windows must still show the entire face above the card.
	var largest_fitting := maxi(1, floori(180.0 * zoom / body_texture.get_height()))
	physical_magnification = mini(physical_magnification, largest_fitting)
	_screen_pixel = 1.0 / zoom
	_native_pixel = physical_magnification * _screen_pixel
	portrait_root.size = body_texture.get_size() * _native_pixel
	left_shoulder_view.size = portrait_root.size
	right_shoulder_view.size = portrait_root.size
	portrait_view.size = portrait_root.size
	collar_view.size = portrait_root.size
	collar_view.position = Vector2.ZERO
	# Tapered shoulders actually extend underneath the chart rail.
	# No border/opaque background or clipping is used to disguise the coat.
	var desired := Vector2((layout.size.x-portrait_root.size.x)*.5, maxf(4.0,154.0-portrait_root.size.y))
	var screen_transform := canvas * layout.get_global_transform()
	_portrait_home = screen_transform.affine_inverse() * (screen_transform * desired).round()

func present(effects_level: float = 1.0, muted: bool = false, pages: Array[String] = [], start_page: int = 0) -> void:
	_silence()
	_pages.clear()
	if pages.is_empty():
		_pages.append(dialogue_text)
	else:
		_pages.assign(pages)
	current_page = clampi(start_page,0,_pages.size()-1)
	dialogue_text = _pages[current_page]
	_refresh_content()
	_voice_level = clampf(effects_level,0.0,1.0)
	_voice_muted = muted
	_focus_suspended = false
	_elapsed = 0.0
	_reset_acting()
	layout.modulate.a = 0.0 if entrance_seconds>0.0 else 1.0
	layout.scale = Vector2.ONE
	portrait_view.scale = Vector2.ONE
	portrait_view.rotation = 0.0
	show()
	set_process(true)
	_begin_page(current_page,true)

func _begin_page(index: int, first_page: bool = false) -> void:
	_silence(first_page)
	current_page = index
	_begin_part(_pages[index],first_page)

## As much as the card holds; the saved page index never counts these parts.
func _begin_part(text: String, first_page: bool = false) -> void:
	var taken := _fitting(text)
	_rest = text.substr(taken).strip_edges()
	dialogue_text = text.left(taken).strip_edges()
	_refresh_text()
	_hide_continue()
	_waiting_for_speech = false
	_next_letter = _elapsed+maxf(0.05,entrance_seconds*.65) if first_page else _elapsed+0.12
	_since_voice = syllable_spacing
	_phrase_open = true
	_words_since_gesture = 0
	revealed = 0
	spoken_syllables = 0
	typing = not dialogue_text.is_empty()
	if not typing:
		_complete_text()

## Length of the part that fits, ending with a sentence where that is possible.
func _fitting(text: String) -> int:
	if _fits(text): return text.length()
	var sentence := 0
	var word := 0
	for i in range(1,text.length()):
		if text[i] != " ": continue
		if not _fits(text.left(i)): break
		word = i
		if text[i-1] in ".!?": sentence = i
	if sentence > 0: return sentence
	return word if word > 0 else text.length()

func _fits(text: String) -> bool:
	var font := message.get_theme_font("normal_font")
	var points := message.get_theme_font_size("normal_font_size")
	return font.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,message.size.x,points).y <= message.size.y+1.0

func _process(delta: float) -> void:
	_elapsed += delta
	_since_voice += delta
	_ink.elapsed = _elapsed
	var enter := smoothstep(0.0,1.0,clampf(_elapsed/maxf(entrance_seconds,0.001),0.0,1.0))
	layout.modulate.a = enter
	_sync_portrait_pixels()
	# Stable coat and scarf keep the neck filled behind separately moving
	# shoulder and head cells. Never resample the original pixel textures.
	_update_acting(delta)
	_ease_head(delta)
	_ease_shoulders(delta)
	_ease_torso(delta)
	_place_layers()
	_mouth_left = maxf(_mouth_left-delta,0.0)
	_blink_wait -= delta
	_blink_left = maxf(_blink_left-delta,0.0)
	if _blink_wait <= 0.0 and _blink_left <= 0.0:
		_begin_blink()
	# Normal frames reveal one character at a time; after a hitch, at most
	# four glyphs catch up, and the voice cooldown prevents a sound burst.
	var catchup := 0
	while typing and _elapsed >= _next_letter and catchup < 4:
		_reveal_next()
		catchup += 1
	if typing and catchup >= 4:
		_next_letter = maxf(_next_letter,_elapsed+1.0/letters_per_second)
	_update_portrait(delta)
	bust.act(delta,_last_mouth_index,_last_eye_index,_head_motion_native,_shoulder_motion_native,_torso_motion_native)
	_update_continue(delta)

func _reveal_next() -> void:
	if revealed >= dialogue_text.length():
		_complete_text()
		return
	var ch := dialogue_text.substr(revealed,1)
	revealed += 1
	_ink.revealed_at.append(_elapsed)
	message.visible_characters = revealed
	var delay := 1.0 / maxf(letters_per_second,1.0)
	if ch in [".","!","?"]:
		delay += sentence_pause
		_phrase_open = true
		_phrase_blink()
		_settle_mouth()
	elif ch in [",",":",";"]:
		delay += comma_pause
		_phrase_open = true
		_phrase_blink()
		_settle_mouth()
	elif ch in [" ","\n","\t"]:
		delay *= 0.80
		_settle_mouth()
	elif ch.to_lower() != ch.to_upper():
		_consider_word_gesture(revealed-1)
		_speak_glyph(ch.to_lower())
	_next_letter += delay
	if revealed >= dialogue_text.length():
		_complete_text()

func _speak_glyph(ch: String) -> void:
	if _focus_suspended:
		return
	if _since_voice < syllable_spacing:
		return
	_since_voice = 0.0
	var vowel := 1
	if ch in ["a","e","i"]:
		_mouth = talk_wide
		vowel = 0 if ch=="a" else 1
	elif ch in ["o","u"]:
		_mouth = talk_round
		vowel = 2 if ch=="o" else 4
	else:
		_mouth = talk_small
		vowel = 3 if revealed%3==0 else 1
	_mouth_left = mouth_hold_seconds
	# The phrase gesture has its own timing. A voiced glyph only drives speech
	# and never restarts shoulders or the independent blink.
	spoken_syllables += 1
	if _voice_muted or _voice_level <= 0.0 or syllables.is_empty():
		return
	voice.stream = syllables[vowel % syllables.size()]
	voice.pitch_scale = _voice_pitch * (0.96 + 0.09 * sin(float(revealed)*1.73))
	voice.volume_db = voice_db + linear_to_db(maxf(_voice_level,0.001))
	voice.play()

func _settle_mouth() -> void:
	# Close gradually while the short sample naturally tails off.
	_mouth_left = minf(_mouth_left, mouth_transition_seconds)

func _reset_acting(seed_value: int = -1) -> void:
	# A fresh performance for every dialogue, independent of gameplay RNG.
	if seed_value >= 0:
		_acting_rng.seed = seed_value
	else:
		_acting_rng.randomize()
	_body_index = 0
	_gesture_elapsed = 0.0
	_gesture_active = false
	_gesture_cooldown = 0.0
	_last_gesture_kind = -1
	_phrase_open = true
	_words_since_gesture = 0
	_idle_elapsed = 0.0
	_idle_wait = _acting_rng.randf_range(0.9,1.6)
	_idle_active = false
	_breath_active = false
	_breath_elapsed = 0.0
	_breath_wait = _acting_rng.randf_range(0.1,0.4)
	_blink_left = 0.0
	_blink_wait = _acting_rng.randf_range(blink_interval_min*.75,blink_interval_max*.70)
	_allow_double_blink = true
	_reset_torso()

func _begin_blink() -> void:
	_blink_left = blink_seconds
	# A rare second blink, then a normal variable pause. Independent of mouth.
	if _allow_double_blink and _acting_rng.randf() < 0.10:
		_blink_wait = blink_seconds+_acting_rng.randf_range(0.20,0.34)
		_allow_double_blink = false
	else:
		_blink_wait = _acting_rng.randf_range(blink_interval_min,maxf(blink_interval_min+.1,blink_interval_max))
		_allow_double_blink = true

func _phrase_blink() -> void:
	# Eyelids occasionally close with a punctuation pause, not at a fixed beat.
	if _blink_left <= 0.0 and _blink_wait < 1.0 and _acting_rng.randf() < 0.60:
		_blink_wait = minf(_blink_wait,_acting_rng.randf_range(0.08,0.18))

func _is_letter(ch: String) -> bool:
	return not ch.is_empty() and ch.to_lower() != ch.to_upper()

func _consider_word_gesture(index: int) -> void:
	# Never start another nod for every syllable. Only consider actual word
	# boundaries, favouring beginnings of clauses and longer stressed words.
	if index > 0 and _is_letter(dialogue_text.substr(index-1,1)):
		return
	var phrase_start := _phrase_open
	_phrase_open = false
	_words_since_gesture += 1
	if _focus_suspended or _gesture_active or _idle_active or _gesture_cooldown > 0.0:
		return
	var length := 0
	while index+length < dialogue_text.length() and _is_letter(dialogue_text.substr(index+length,1)):
		length += 1
	if length < 3 and not phrase_start:
		return
	var chance := word_gesture_chance
	chance += 0.28 if phrase_start else 0.0
	chance += minf(float(maxi(0,length-4))*.035,0.18)
	chance += minf(float(maxi(0,_words_since_gesture-2))*.07,0.24)
	# Even eligible words can be spoken without body movement.
	if _acting_rng.randf() >= minf(chance,0.88):
		return
	var kind := _choose_gesture(index)
	_start_gesture(kind,true)
	_words_since_gesture = 0

func _choose_gesture(index: int) -> int:
	var candidates: Array[int] = [GestureKind.NOD,GestureKind.LEAN_LEFT,GestureKind.LEAN_RIGHT,GestureKind.SHRUG]
	var ending := ""
	for i in range(index,mini(index+80,dialogue_text.length())):
		var ch := dialogue_text.substr(i,1)
		if ch in [".","!","?"]:
			ending = ch
			break
	# Questions tend to lean in, emphatic sentences tend to nod. Avoid
	# selecting the same gesture twice even if punctuation favours it.
	if ending == "?":
		candidates.append_array([GestureKind.LEAN_LEFT,GestureKind.LEAN_RIGHT])
	elif ending == "!":
		candidates.append_array([GestureKind.NOD,GestureKind.SHRUG])
	var eligible: Array[int] = []
	for kind in candidates:
		if kind != _last_gesture_kind:
			eligible.append(kind)
	return eligible[_acting_rng.randi_range(0,eligible.size()-1)]

func _vary_time(seconds: float) -> float:
	return seconds*_acting_rng.randf_range(1.0-acting_timing_variation,1.0+acting_timing_variation)

func _gesture_curve(prepare: Vector2, accent: Vector2) -> Vector2:
	var emphasis_end := _gesture_prepare_span+_gesture_emphasis_span
	if _gesture_elapsed < _gesture_prepare_span:
		return Vector2.ZERO.lerp(prepare,smoothstep(0.0,1.0,_gesture_elapsed/_gesture_prepare_span))
	if _gesture_elapsed < emphasis_end:
		return prepare.lerp(accent,smoothstep(0.0,1.0,(_gesture_elapsed-_gesture_prepare_span)/_gesture_emphasis_span))
	return accent.lerp(Vector2.ZERO,smoothstep(0.0,1.0,(_gesture_elapsed-emphasis_end)/_gesture_recover_span))

func _eased(from: Vector2, to: Vector2, delta: float) -> Vector2:
	return from.lerp(to,1.0-exp(-maxf(delta,0.0)/maxf(motion_ease_seconds,0.001)))

func _ease_head(delta: float) -> void:
	var pose := Vector2.ZERO
	if _gesture_active and not _focus_suspended:
		pose = _gesture_curve(_gesture_anticipation,_gesture_accent)
	elif _idle_active and not _focus_suspended:
		var arc := sin(PI*clampf(_idle_elapsed/(2.0*_idle_span),0.0,1.0))
		pose = _idle_direction*arc*arc
	_head_motion_native = _eased(_head_motion_native,pose*head_step_pixels,delta)

func _breath_curve(t: float) -> float:
	# Soft inhale, longer exhale, then an actual held breath. No endless
	# sine wave; each cycle has different length, depth and leading shoulder.
	if t <= 0.0 or t >= 1.0:
		return 0.0
	if t < 0.43:
		return -smoothstep(0.0,0.43,t)
	if t < 0.80:
		return lerpf(-1.0,0.24,smoothstep(0.43,0.80,t))
	return lerpf(0.24,0.0,smoothstep(0.80,1.0,t))

func _update_breath(delta: float) -> void:
	if _focus_suspended:
		return
	if not _breath_active:
		_breath_wait -= delta
		if _breath_wait > 0.0:
			return
		_breath_active = true
		_breath_elapsed = 0.0
		_breath_span = _vary_time(shoulder_breath_seconds)
		_breath_amplitude = Vector2(_acting_rng.randf_range(0.78,1.0),_acting_rng.randf_range(0.78,1.0))
		_breath_lag = _acting_rng.randf_range(0.06,0.14)
		_breath_left_leads = _acting_rng.randf() < 0.5
	_breath_elapsed += delta
	if _breath_elapsed >= _breath_span:
		_breath_active = false
		_breath_wait = _vary_time(breath_rest_seconds)

func _ease_shoulders(delta: float) -> void:
	if _focus_suspended:
		return
	var pose := Vector2.ZERO
	if _breath_active:
		var phase := clampf(_breath_elapsed/maxf(_breath_span,0.01),0.0,1.0)
		var late_phase := clampf((phase-_breath_lag)/(1.0-_breath_lag),0.0,1.0)
		var early := _breath_curve(phase)
		var late := _breath_curve(late_phase)
		pose = (Vector2(early,late) if _breath_left_leads else Vector2(late,early))*_breath_amplitude
	if _gesture_active:
		# Both shoulders participate in the same head gesture, not separate
		# mechanical oscillators. Breathing continues underneath.
		var weight := _gesture_curve(Vector2(0.45,0.45),Vector2.ONE).x
		pose = pose*(1.0-0.55*weight)+_gesture_curve(_shoulder_anticipation,_shoulder_accent)
	pose = pose.clamp(Vector2(-1.0,-1.0),Vector2(1.0,1.0))*shoulder_breath_pixels
	_shoulder_motion_native = _eased(_shoulder_motion_native,pose,delta)

func _reset_torso() -> void:
	_head_motion_native = Vector2.ZERO
	_shoulder_motion_native = Vector2.ZERO
	_torso_motion_native = Vector2.ZERO
	_torso_screen_offset = Vector2.ZERO
	_head_screen_offset = Vector2.ZERO
	_shoulder_screen_offset = Vector2.ZERO
	if is_instance_valid(portrait_root):
		portrait_root.position = _portrait_home
		portrait_view.position = Vector2.ZERO
		left_shoulder_view.position = Vector2.ZERO
		right_shoulder_view.position = Vector2.ZERO

func _ease_torso(delta: float) -> void:
	if _focus_suspended:
		_reset_torso()
		return
	# Follow the shared upper-body gesture. Lead shoulder weight induces a
	# small lateral sway; breathing and the nod affect the centre of mass.
	# Head and shoulders keep their individual registered local movements.
	var shoulder_mean := (_shoulder_motion_native.x+_shoulder_motion_native.y)*0.5
	var shoulder_balance := _shoulder_motion_native.x-_shoulder_motion_native.y
	var target := Vector2(_head_motion_native.x*0.58+shoulder_balance*0.20,shoulder_mean*0.85+_head_motion_native.y*0.30)*torso_follow_strength
	var limit := Vector2.ONE*torso_max_native_pixels
	target = target.clamp(-limit,limit)
	var blend := 1.0-exp(-maxf(delta,0.0)/maxf(torso_follow_seconds,0.01))
	_torso_motion_native = _torso_motion_native.lerp(target,blend)

## One display pixel at a time. The dead zone keeps a layer from trembling
## between two pixels while its pose rests near the middle.
func _pixel_step(from: float, to: float) -> float:
	return from if absf(to-from) <= 0.62 else move_toward(from,roundf(to),1.0)

func _place_layers() -> void:
	# Source art stays immutable: whole layers travel on the physical display
	# grid. Head and shoulders are placed on the screen, not on the moving
	# body, so the roundings of two layers never add up to a jerk.
	if _focus_suspended:
		return
	var grid := _native_pixel*_motion_scale/_screen_pixel
	var body := _torso_motion_native*grid
	var head := body+_head_motion_native*grid
	var arms := Vector2(body.y,body.y)+_shoulder_motion_native*grid
	_torso_screen_offset = Vector2(_pixel_step(_torso_screen_offset.x,body.x),_pixel_step(_torso_screen_offset.y,body.y))
	_head_screen_offset = Vector2(_pixel_step(_head_screen_offset.x,head.x),_pixel_step(_head_screen_offset.y,head.y))
	_shoulder_screen_offset = Vector2(_pixel_step(_shoulder_screen_offset.x,arms.x),_pixel_step(_shoulder_screen_offset.y,arms.y))
	portrait_root.position = _portrait_home+_torso_screen_offset*_screen_pixel
	portrait_view.position = (_head_screen_offset-_torso_screen_offset)*_screen_pixel
	left_shoulder_view.position = Vector2(0,(_shoulder_screen_offset.x-_torso_screen_offset.y)*_screen_pixel)
	right_shoulder_view.position = Vector2(0,(_shoulder_screen_offset.y-_torso_screen_offset.y)*_screen_pixel)

func _start_gesture(kind: int = GestureKind.NOD, vary: bool = false) -> void:
	_gesture_active = true
	_gesture_elapsed = 0.0
	_idle_active = false
	_body_index = 1
	_gesture_kind = kind
	_last_gesture_kind = kind
	_gesture_prepare_span = _vary_time(gesture_prepare_seconds) if vary else gesture_prepare_seconds
	_gesture_emphasis_span = _vary_time(gesture_emphasis_seconds) if vary else gesture_emphasis_seconds
	_gesture_recover_span = _vary_time(gesture_recover_seconds) if vary else gesture_recover_seconds
	_gesture_cooldown = _gesture_prepare_span+_gesture_emphasis_span+_gesture_recover_span+_vary_time(gesture_gap_seconds) if vary else gesture_gap_seconds
	match kind:
		GestureKind.LEAN_LEFT:
			_gesture_anticipation = Vector2(0.35,0.12)
			_gesture_accent = Vector2(-0.92,0.46)
			_shoulder_anticipation = Vector2(0.10,-0.18)
			_shoulder_accent = Vector2(-0.75,0.16)
		GestureKind.LEAN_RIGHT:
			_gesture_anticipation = Vector2(-0.35,0.12)
			_gesture_accent = Vector2(0.92,0.46)
			_shoulder_anticipation = Vector2(-0.18,0.10)
			_shoulder_accent = Vector2(0.16,-0.75)
		GestureKind.SHRUG:
			_gesture_anticipation = Vector2(-0.20,0.15)
			_gesture_accent = Vector2(0.25,0.38)
			_shoulder_anticipation = Vector2(0.12,0.15)
			_shoulder_accent = Vector2(-0.82,-0.66)
		_:
			_gesture_anticipation = Vector2(-0.36,0.10) if vary else Vector2(-1,0)
			_gesture_accent = Vector2(0.28,1.0) if vary else Vector2(1,1)
			_shoulder_anticipation = Vector2(-0.26,-0.18)
			_shoulder_accent = Vector2(0.16,0.28)

func _update_acting(delta: float) -> void:
	_update_breath(delta)
	_gesture_cooldown = maxf(0.0,_gesture_cooldown-delta)
	if _gesture_active:
		_gesture_elapsed += delta
		var begin_recover := _gesture_prepare_span+_gesture_emphasis_span
		if _gesture_elapsed < _gesture_prepare_span:
			_body_index = 1
		elif _gesture_elapsed < begin_recover:
			_body_index = 2
		elif _gesture_elapsed < begin_recover+_gesture_recover_span:
			_body_index = 3
		else:
			_gesture_active = false
			_body_index = 0
			_idle_wait = _vary_time(idle_gap_seconds)
		return
	if (typing or _waiting_for_speech) and not _idle_active:
		_body_index = 0
		return
	if not _idle_active:
		_idle_wait -= delta
		if _idle_wait <= 0.0:
			_idle_active = true
			_idle_elapsed = 0.0
			_idle_span = _vary_time(idle_pose_seconds)
			_idle_direction = Vector2(_acting_rng.randf_range(0.45,0.85)*(-1.0 if _acting_rng.randf()<.5 else 1.0),_acting_rng.randf_range(0.25,0.48))
		else:
			_body_index = 0
			return
	_idle_elapsed += delta
	if _idle_elapsed < _idle_span:
		_body_index = 1
	elif _idle_elapsed < _idle_span*2.0:
		_body_index = 3
	else:
		_idle_active = false
		_idle_wait = _vary_time(idle_gap_seconds)
		_body_index = 0

func _pose_texture(mouth_index: int, eye_index: int, _body_index_ignored: int = -1) -> Texture2D:
	var cell := clampi(mouth_index,0,12)*5+clampi(eye_index,0,4)
	if acting_frames != null and acting_frames.has_animation(&"face") and cell < acting_frames.get_frame_count(&"face"):
		return acting_frames.get_frame_texture(&"face",cell)
	return portrait

func _eyelid() -> float:
	# Lids fall quickly, rest for a moment and rise more slowly.
	if _blink_left <= 0.0:
		return 0.0
	var t := 1.0-_blink_left/maxf(blink_seconds,0.01)
	return smoothstep(0.0,0.32,t)*(1.0-smoothstep(0.48,1.0,t))

func _update_portrait(delta: float) -> void:
	# The jaw travels towards the spoken sound through every drawn opening and
	# width, so neighbouring sounds flow into each other instead of snapping.
	var mouth_index := 0
	var opening := 0.0
	var width := _mouth_width
	if (typing or _waiting_for_speech) and _mouth_left > 0.0 and _mouth != null:
		if _mouth == talk_wide:
			mouth_index = 3
			opening = 1.0
			width = 2.0
		elif _mouth == talk_round:
			mouth_index = 4
			opening = 1.0
			width = 0.0
		else:
			mouth_index = 1
			opening = 0.5
			width = 1.0
	var travel := delta/maxf(mouth_travel_seconds,0.01)
	_mouth_open = move_toward(_mouth_open,opening,travel)
	_mouth_width = move_toward(_mouth_width,width,travel*2.0)
	var level := roundi(_mouth_open*4.0)
	var lid := roundi(_eyelid()*4.0)
	# The 3D bust keeps its own five mouths and three eyelids.
	_last_mouth_index = mouth_index
	_last_eye_index = 0 if lid == 0 else 2 if lid == 4 else 1
	portrait_view.texture = _pose_texture(0 if level == 0 else 1+(level-1)*3+roundi(_mouth_width),lid)

func _silence(at_once: bool = true) -> void:
	_mouth_left = 0.0
	_mouth = null
	if is_instance_valid(voice):
		voice.stop()
	# Mid-scene the lips finish closing on their own in _update_portrait().
	if at_once and is_instance_valid(portrait_view):
		_mouth_open = 0.0
		portrait_view.texture = _pose_texture(0,0)

func _complete_text() -> void:
	# The last visible glyph still gets its normal fade, punctuation pause
	# and (if present) natural audio/mouth tail. Nothing can skip past it.
	if revealed < dialogue_text.length():
		return
	typing = false
	revealed = dialogue_text.length()
	message.visible_characters = -1
	_waiting_for_speech = true
	_completion_not_before = maxf(_next_letter,_elapsed+glyph_fade_seconds)

func _hide_continue() -> void:
	_continue_ready = false
	_continue_revealing = false
	_continue_elapsed = 0.0
	continue_button.disabled = true
	continue_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	continue_button.focus_mode = Control.FOCUS_NONE
	continue_button.modulate.a = 0.0
	continue_button.position = _continue_home+Vector2(0,continue_slide_pixels)
	continue_button.hide()

func _update_continue(delta: float) -> void:
	if _focus_suspended:
		return
	if _waiting_for_speech:
		if _elapsed < _completion_not_before or _mouth_left > 0.0 or voice.playing:
			return
		_waiting_for_speech = false
		_ink.complete = true
		_silence(false)
		_continue_elapsed = 0.0
		_continue_revealing = true
		continue_button.show()
		# Remains disabled/ignored while its fade and rise are in progress.
		return
	if not _continue_revealing:
		return
	_continue_elapsed += delta
	var t := clampf(_continue_elapsed/maxf(continue_appearance_seconds,0.001),0.0,1.0)
	var fade := smoothstep(0.0,1.0,t)
	var rise := 1.0-pow(1.0-t,3.0)
	continue_button.modulate.a = fade
	continue_button.position = _continue_home+Vector2(0,continue_slide_pixels*(1.0-rise))
	if t >= 1.0:
		_continue_revealing = false
		_continue_ready = true
		continue_button.position = _continue_home
		continue_button.modulate.a = 1.0
		continue_button.disabled = false
		continue_button.mouse_filter = Control.MOUSE_FILTER_STOP

var _advance_pending := false

func can_advance() -> bool:
	return not _advance_pending and visible and _continue_ready and not typing and not _waiting_for_speech and not _focus_suspended

func advance(origin: Button=null) -> void:
	# The accepted Continue remains present through the Back-style recoil.
	# Neither a repeated key nor a click can skip the speech or next page.
	if not can_advance() or not ButtonFeedback.begin_activation(origin): return
	_advance_pending=true
	continued.emit()
	var ready: bool=await ButtonFeedback.finish_activation(origin)
	_advance_pending=false
	if not ready or not visible: return
	_hide_continue()
	if not _rest.is_empty():
		_silence()
		_begin_part(_rest)
	elif current_page+1 < _pages.size():
		_begin_page(current_page+1)
		page_advanced.emit(current_page)
	else:
		_finish_dialogue()

func dismiss() -> void:
	# Mandatory tutorial: Escape and any generic dismissal cannot close it.
	pass

func _close_dialogue_ui() -> void:
	_advance_pending=false
	_silence()
	typing = false
	_waiting_for_speech = false
	_hide_continue()
	hide()
	set_process(false)

func _finish_dialogue() -> void:
	_close_dialogue_ui()
	dismissed.emit()

## A debug tutorial skip closes presentation without emitting dismissed/page_advanced.
func close_for_debug() -> void:
	if OS.is_debug_build() and visible:
		_close_dialogue_ui()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_focus_suspended = true
		_gesture_active = false
		_idle_active = false
		_body_index = 0
		if is_instance_valid(portrait_view):
			_reset_torso()
		_silence()
	elif what in [NOTIFICATION_UNPAUSED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_focus_suspended = false
