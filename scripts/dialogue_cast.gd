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
