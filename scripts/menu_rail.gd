extends Control
## One copper plate behind the dock buttons. Every button stays in its own
## scene with its own logic; the rail only lines up the ones currently shown.
@export_range(400.0,640.0,1.0,"suffix:px") var right_edge := 632.0
## Enamel between a button and the rim or divider on each side.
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
	var shown: Array[Button] = []
	var width := 0.0
	for button in _buttons:
		if button.visible:
			shown.append(button)
			width += button.size.x+button_inset*2.0
	plate.visible = not shown.is_empty()
	for index in range(dividers.size()):
		dividers[index].visible = index<shown.size()-1
	var x := right_edge-width
	plate.position.x = x
	plate.size.x = width
	for index in range(shown.size()):
		shown[index].position.x = x+button_inset
		x += shown[index].size.x+button_inset*2.0
		if index<shown.size()-1:
			dividers[index].position.x = x-0.5
