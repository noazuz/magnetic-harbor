extends Resource
## One speaker for the shared dialogue card. All textures of a speaker share one
## canvas size and the face atlas order described in harbor_dialogue.gd.
@export var speaker_name: String = ""
@export var acting_frames: SpriteFrames
@export var body_texture: Texture2D
@export var collar_texture: Texture2D
@export var left_shoulder_texture: Texture2D
@export var right_shoulder_texture: Texture2D
@export_range(0.5,1.5,0.01) var voice_pitch: float = 1.0
## Finer portraits move by more of their smaller pixels, so gestures match Pasha's.
@export_range(1.0,3.0,0.05) var motion_scale: float = 1.0

@export_group("3D-портрет")
## The bust built by concepts/dialogue_3d/build_portraits.mjs. Without a model
## the card shows the painted frames above.
@export var portrait_model: PackedScene
@export var eye_place: Vector3 = Vector3(.262,.035,.53)
@export_range(0.05,0.4,0.005) var eye_size: float = 0.165
@export var iris_color: Color = Color("4a2c18")
@export var lid_color: Color = Color("cf9067")
@export var lip_color: Color = Color("9d5340")
## Resting turn of the head: nod, turn and tilt, in radians.
@export var head_turn: Vector3 = Vector3(.03,-.24,.075)
