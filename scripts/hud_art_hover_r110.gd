extends Node
## Decorative child only: native ButtonFeedback still owns every action/recoil.
var target:Button
var art:TextureRect
var plate:TextureRect
var glow:Tween
func _ready()->void:
	target=get_parent() as Button
	art=target.get_node_or_null("SculptedIcon") as TextureRect
	plate=target.get_node_or_null("SculptedPlate") as TextureRect
	target.mouse_entered.connect(_light.bind(true))
	target.mouse_exited.connect(_light.bind(false))
	target.focus_entered.connect(_light.bind(true))
	target.focus_exited.connect(_light.bind(false))
	target.visibility_changed.connect(_reset_if_hidden)
func _reset_if_hidden()->void:
	if not target.is_visible_in_tree():
		if glow!=null and glow.is_valid():glow.kill()
		if art!=null:art.modulate=Color.WHITE
		if plate!=null:plate.modulate=Color.WHITE
func _light(over:bool)->void:
	if target.disabled or not target.is_visible_in_tree():return
	if glow!=null and glow.is_valid():glow.kill()
	var lit:=over or target.has_focus()
	var tint:=Color(1.13,1.10,1.02,1.0) if lit else Color.WHITE
	if ButtonFeedback.reduced_motion:
		if art!=null:art.modulate=tint
		if plate!=null:plate.modulate=tint
		return
	glow=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if art!=null:glow.tween_property(art,"modulate",tint,.14)
	if plate!=null:glow.tween_property(plate,"modulate",tint,.14)
