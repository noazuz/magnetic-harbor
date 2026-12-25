extends Node2D
## The source art is the selected #1 skiff. The winch follows real cable
## travel, not a clock, so it cannot turn while the hook is docked.
const State = preload("res://scripts/dive_state.gd")
const SPOOL_FRAMES := 8
const BoatPixelPose=preload("res://scripts/boat_pixel_pose.gd")
const BoatSeaMotion=preload("res://scripts/boat_sea_motion.gd")
const WINCH_ATLAS=preload("res://art/scene/boat_winch_poses_r41.png")
var roll_frame:int=BoatPixelPose.NEUTRAL_ROLL
@export_group("Оснащення човна")
@export_range(1.0,8.0,0.1,"suffix: px") var радіус_барабана: float = 3.2
@export_range(0.0,1.0,0.05) var яскравість_ліхтаря: float = 1.0
@onready var spool: Sprite2D = $Барабан
@onready var lantern: Sprite2D = $Ліхтар
var active := false
var spool_turns := 0.0
var last_length := -1.0
var last_phase := -1.0
var lamp_strength := 0.0
var _clock := 0.0
const Region = preload("res://scripts/voyage_region.gd")
var _profile: Region
var _wave := Vector2(4.0,1.2)

func _ready() -> void:
	spool.texture=WINCH_ATLAS
	spool.position=Vector2(110,70)
	spool.hframes=8
	spool.vframes=BoatPixelPose.ROLL_COUNT
	spool.frame=BoatPixelPose.NEUTRAL_ROLL*8
	var lamp_material := CanvasItemMaterial.new()
	lamp_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lamp_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	lantern.material = lamp_material
	hide()

func set_active(value: bool) -> void:
	active=value
	visible=value
	spool_turns=0.0
	last_length=-1.0
	last_phase=-1.0
	lamp_strength=0.0
	roll_frame=BoatPixelPose.NEUTRAL_ROLL
	spool.frame=roll_frame*SPOOL_FRAMES
	lantern.hide()
	queue_redraw()

func present(state: State, clock_phase: float) -> void:
	if not active or not is_instance_valid(state): return
	var rig = state.get("rig")
	if not is_instance_valid(rig): return
	var length: float = rig.rope_length_for(state)
	if last_length>=0.0 and state.phase>=last_phase and state.mode in [State.CASTING,State.DESCENDING,State.DIVING,State.RETURNING]:
		spool_turns+=(length-last_length)/(TAU*радіус_барабана)
	last_length=length
	last_phase=state.phase
	roll_frame=int(state.get("boat_roll_frame"))
	spool.frame=roll_frame*SPOOL_FRAMES+posmod(floori(spool_turns*SPOOL_FRAMES),SPOOL_FRAMES)
	lantern.position=BoatPixelPose.map_point(Vector2(57,79),roll_frame)
	_clock=state.phase
	_profile=state.collision_region
	_wave=state.get("renderer").boat_wave_parameters()
	lamp_strength=smoothstep(0.04,0.52,-sin(TAU*clock_phase))*яскравість_ліхтаря*BoatSeaMotion.lamp(_clock)
	lantern.visible=lamp_strength>0.001
	lantern.modulate.a=lamp_strength
	queue_redraw()

func _draw() -> void:
	if not active or _profile==null: return
	var pose:Transform2D=get_parent().transform
	var inverse:=pose.affine_inverse()
	var ocean_field:=BoatSeaMotion.field(_clock)
	# Crisp, broken sea rims outside both ends of hull follow the actual wave.
	for side in [-1,1]:
		var edge:Vector2=pose*BoatPixelPose.map_point(Vector2(39.0 if side<0 else 130.0,92.0),roll_frame)
		for i in range(12):
			var wx:=roundf(edge.x+side*(float(i)+1.0))
			var wy:=roundf(State.SURFACE+BoatSeaMotion.height(wx,_clock,_wave.x,_wave.y,ocean_field)+1.0+float(i)/8.0)
			var strength:=maxf(.08,.49-float(i)*.032)*(.82+.16*BoatSeaMotion.correlated(_clock,1.8+float(i)*.13,211+side*31+i*3))
			if i%5!=4:
				draw_line(inverse*Vector2(wx,wy),inverse*Vector2(wx+side,wy),Color(.52,.76,.70,strength),1.0,false)
			if i%4==1:
				draw_line(inverse*Vector2(wx,wy+2.0),inverse*Vector2(wx+side*2.0,wy+2.0),Color(.32,.61,.59,strength*.6),1.0,false)
	if lamp_strength<=0.001: return
	var local_surface: float=State.SURFACE-get_parent().position.y
	# Tiny broken copper streaks below the hull, with no light during the day.
	for i in range(6):
		var x:=roundf(lantern.position.x+BoatSeaMotion.correlated(_clock,1.1+float(i)*.16,131+i*7)*(1.0+i*0.45))
		var y:=local_surface+8.0+i*1.7
		var width:=1.0+roundf((0.5+0.45*BoatSeaMotion.correlated(_clock,1.7+float(i)*.22,173+i*5))*maxf(1.0,5.0-i*0.65))
		var alpha:=lamp_strength*(0.39-i*0.045)
		draw_rect(Rect2(x-width*0.5,roundf(y),width,1.0),Color(0.96,0.58,0.21,alpha))
