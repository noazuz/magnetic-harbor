extends Node2D
## Everything that shines by itself and must stay visible in the dark.
var expedition

func _draw() -> void:
	if expedition!=null: expedition.draw_shine(self)
