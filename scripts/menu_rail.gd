extends Control
## Two dimensional brass pills, right aligned. Every button stays in its own
## scene with its own logic; the rail only lines up the ones currently shown.
@export_range(400.0,640.0,1.0,"suffix:px") var right_edge := 632.0
## Minimum visual gap between the separate brass pills.
@export_range(0.0,8.0,0.5,"suffix:px") var button_inset := 3.0
@onready var plate: Panel = $Plate
@onready var dividers: Array[Node] = $Dividers.get_children()
var _buttons: Array[Button] = []

func bind(buttons: Array[Button]) -> void:
	_buttons = buttons
	for button in _buttons:
		button.visibility_changed.connect(arrange)
	arrange()

func arrange() -> void:
	# The two separate dimensional pills have their own authored frames.
	# An old shared plate would visibly stack a second rim behind them.
	plate.hide()
	for divider in dividers:divider.hide()
	if not _buttons.is_empty() and _buttons[0].has_meta("r112_exact_hud"):return
	var shown:Array[Button]=[]
	var width:=0.0
	var gap:=maxf(5.0,button_inset)
	for button in _buttons:
		if button.visible:
			shown.append(button)
			width+=button.size.x
	if not shown.is_empty():width+=gap*float(shown.size()-1)
	var x:=right_edge-width
	for button in shown:
		button.position.x=x
		x+=button.size.x+gap
