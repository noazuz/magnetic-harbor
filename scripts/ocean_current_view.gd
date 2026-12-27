extends Node2D
const Ink=preload("res://scripts/ocean_current_ink.gdshader")
var field: RefCounted
var panels: Array[ColorRect]=[]
var materials: Array[ShaderMaterial]=[]
func present(next_field: RefCounted, phase:float, view:Rect2)->void:
	if field!=next_field:
		field=next_field
		for panel in panels:panel.hide()
		if field==null:return
		for i in range(field.zones.size()):
			if i>=panels.size():
				var panel:=ColorRect.new()
				panel.name="CurrentPatch%d"%i
				panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
				var ink:=ShaderMaterial.new()
				ink.shader=Ink
				panel.material=ink
				add_child(panel)
				panels.append(panel)
				materials.append(ink)
			var z:Vector4=field.zones[i]
			var p:=panels[i]
			p.position=Vector2(z.x-z.z,z.y-z.w)
			p.size=Vector2(z.z,z.w)*2.0
			materials[i].set_shader_parameter("dimensions",p.size)
			materials[i].set_shader_parameter("flow",field.speeds[i])
			materials[i].set_shader_parameter("variation",float(i)+float(field.seed_value%199)*.07)
	if field==null:return
	for i in range(field.zones.size()):
		var p:=panels[i]
		p.visible=view.grow(12.0).intersects(Rect2(p.position,p.size))
		if p.visible:materials[i].set_shader_parameter("elapsed",phase)
