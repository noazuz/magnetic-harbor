@tool
extends Node2D
const Region=preload("res://scripts/voyage_region.gd")
@export var профіль_локації: Region
var renderer: Node2D
var world_state
@onready var surface_view=get_node("Surface")
@onready var wave_strip: ColorRect=get_node("SurfaceWaves")
func _ready() -> void:
	if Engine.is_editor_hint():
		if профіль_локації!=null:
			профіль_локації.changed.connect(_present_editor)
		_present_editor()
func _present_editor() -> void:
	var pier:Sprite2D=get_node("Surface/Pier")
	pier.get_node("EditorRig").show()
	wave_strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if профіль_локації==null:
		return
	var environment=get_node("UnderwaterWorld")
	environment.configure(профіль_локації,true)
	get_node("Surface/Sky").texture=профіль_локації.небо
	get_node("Surface/Shore").texture=профіль_локації.горизонт
	pier.texture=профіль_локації.човен
	pier.position.x=профіль_локації.boat_x_offset()
	pier.get_node("BoatEquipment").show()
	wave_strip.size.x=float(environment.texture.get_width())
	var waves:ShaderMaterial=wave_strip.material
	waves.set_shader_parameter("pier_mask",pier.texture)
	waves.set_shader_parameter("pier_world_offset",pier.position)
	waves.set_shader_parameter("strip_size",wave_strip.size)
	var contact:ShaderMaterial=pier.material
	contact.set_shader_parameter("world_origin",pier.position)
func bind(owner_renderer:Node2D,state) -> void:
	renderer=owner_renderer
	world_state=state
	modulate=Color.WHITE
	var clock=surface_view.get_node("DayNightCycle")
	clock.world=renderer
func boat_wave_parameters() -> Vector2:
	return renderer.boat_wave_parameters() if is_instance_valid(renderer) else Vector2(4.0,1.2)
func clock_phase() -> float:
	return float(surface_view.get_node("DayNightCycle").phase)
func activate(profile:Region,global_phase:float) -> void:
	process_mode=Node.PROCESS_MODE_INHERIT
	show()
	var clock=surface_view.get_node("DayNightCycle")
	clock.phase=global_phase
	surface_view.set_voyage_region(profile)
	clock.sync_current_clock()
func deactivate() -> void:
	hide()
	process_mode=Node.PROCESS_MODE_DISABLED
