extends PanelContainer
## Only shop item hovers use this card. It never catches pointer events,
## never blocks a native buy button, and never changes saved state.
const BODY_FONT=preload("res://scenes/ui/variant2/clean_r114/font_body.tres")
const HEAD_FONT=preload("res://scenes/ui/variant2/clean_r114/font_heading.tres")
var _title:Label
var _detail:Label
var _stats:Label
var _footer:Label
var _motion:Tween
var active_key:=""
var _desired:Control
var _modal:Control
var _bounds:Control

func _ready()->void:
	name="UpgradeHoverCard"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_NONE
	z_index=30
	scale=Vector2.ONE*.85
	var panel:=StyleBoxFlat.new()
	panel.bg_color=Color("#172629")
	panel.border_color=Color("#b18a60")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(7)
	panel.anti_aliasing=true
	panel.shadow_size=3
	panel.shadow_color=Color(0,0,0,.55)
	panel.shadow_offset=Vector2(0,2)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:panel.set_content_margin(side,6)
	add_theme_stylebox_override("panel",panel)
	var stack:=VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation",3)
	stack.custom_minimum_size.x=132
	add_child(stack)
	_title=_add_line(stack,13,HEAD_FONT,Color("#f7dfba"))
	_detail=_add_line(stack,10,BODY_FONT,Color("#d2e0d8"))
	_stats=_add_line(stack,10,HEAD_FONT,Color("#88e1d5"))
	_footer=_add_line(stack,9,BODY_FONT,Color("#cbb793"))
	custom_minimum_size.x=144
	hide()

func _add_line(parent:VBoxContainer,points:int,font:Font,ink:Color)->Label:
	var l:=Label.new()
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.focus_mode=Control.FOCUS_NONE
	l.custom_minimum_size.x=132
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font",font)
	l.add_theme_font_size_override("font_size",points)
	l.add_theme_color_override("font_color",ink)
	parent.add_child(l)
	return l

func show_row(key:String,title:String,detail:String,stats:String,footer:String,row:Control,modal:Control,bounds:Control)->void:
	_desired=row
	_modal=modal
	_bounds=bounds
	if active_key!=key or not visible:
		active_key=key
		_title.text=title
		_detail.text=detail
		_stats.text=stats
		_footer.text=footer
		reset_size()
		if _motion!=null and _motion.is_valid():_motion.kill()
		show()
		modulate.a=.0
		if ButtonFeedback.reduced_motion:modulate.a=1.0
		else:
			_motion=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_motion.tween_property(self,"modulate:a",1.0,.12)
	else:
		# If an actual purchase or currency change occurs while hovering,
		# refresh numbers from the current authoritative ledger at once.
		if _stats.text!=stats:_stats.text=stats
		if _footer.text!=footer:_footer.text=footer
	place()

func place()->void:
	if not visible or not is_instance_valid(_desired) or not is_instance_valid(_bounds):return
	var inverse:=_bounds.get_global_transform().affine_inverse()
	var row_at:=inverse*_desired.get_global_transform()
	var a:=row_at*Vector2.ZERO
	var b:=row_at*_desired.size
	var row:=Rect2(a,b-a)
	var modal_at:=inverse*_modal.get_global_transform()
	var area:=Rect2(modal_at*Vector2.ZERO,modal_at*_modal.size-modal_at*Vector2.ZERO)
	var view:=Rect2(Vector2(3,3),_bounds.size-Vector2(6,6))
	area=area.intersection(view).grow(-4)
	var dims:=size*scale
	var right:=Vector2(row.end.x+7,row.get_center().y-dims.y*.5)
	var left:=Vector2(row.position.x-dims.x-7,row.get_center().y-dims.y*.5)
	var below:=Vector2(row.position.x,row.end.y+7)
	var above:=Vector2(row.position.x,row.position.y-dims.y-7)
	var wanted:=left
	var outside_right:=Vector2(area.end.x+8,row.get_center().y-dims.y*.5)
	var outside_left:=Vector2(area.position.x-dims.x-8,row.get_center().y-dims.y*.5)
	# Prefer clear adjacent space if the viewport permits. No tooltip covers
	# purchasable rows when there is a whole free margin beside the modal.
	for candidate in [outside_right,outside_left]:
		var clamped:=Vector2(candidate.x,clampf(candidate.y,view.position.y,maxf(view.position.y,view.end.y-dims.y)))
		if view.encloses(Rect2(clamped,dims)):
			position=clamped
			return
	# Prefer genuinely clear space inside the actual modal; never overflow
	# its edge, even at 80% scale or a smaller viewport.
	for candidate in [right,left,below,above]:
		if area.encloses(Rect2(candidate,dims)):
			wanted=candidate
			break
	var hi:=Vector2(maxf(area.position.x,area.end.x-dims.x),maxf(area.position.y,area.end.y-dims.y))
	position=wanted.clamp(area.position,hi)

func clear(immediate:bool=false)->void:
	if active_key.is_empty() and not visible:return
	active_key=""
	_desired=null
	if _motion!=null and _motion.is_valid():_motion.kill()
	if immediate or ButtonFeedback.reduced_motion:
		hide()
		return
	if not visible:return
	_motion=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_motion.tween_property(self,"modulate:a",0.0,.10)
	_motion.tween_callback(hide)
