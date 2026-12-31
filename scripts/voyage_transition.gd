extends Control
## One brief cover conceals the geometry swap; the same UI remains underneath.
@export_group("Перехід до місця")
@export_range(0.1,1.0,0.05,"suffix:с") var час_затемнення: float = 0.32
@export_range(0.1,1.0,0.05,"suffix:с") var час_появи: float = 0.42
## Minimum presentation after the cover is fully opaque; loading may take longer.
@export_range(0.3,2.0,0.05,"suffix:с") var час_назви:float=.65
var covered_at_usec:int=0
@onready var title: Label = $"NameLabel"
func cover(destination_name: String) -> void:
	title.text=destination_name
	show()
	modulate.a=0.0
	var fade:=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(self,"modulate:a",1.0,час_затемнення).set_trans(Tween.TRANS_SINE)
	await fade.finished
	covered_at_usec=Time.get_ticks_usec()

## Darkness that comes slowly, over a world that is still moving.
func dim(amount: float) -> void:
	title.text=""
	visible=amount>0.0
	modulate.a=clampf(amount,0.0,1.0)
	covered_at_usec=Time.get_ticks_usec()

func name_place(destination_name: String) -> void:
	title.text=destination_name
	covered_at_usec=Time.get_ticks_usec()

func hold_title() -> void:
	var remaining:=час_назви-float(Time.get_ticks_usec()-covered_at_usec)/1000000.0
	if remaining>0.0:await get_tree().create_timer(remaining).timeout

func uncover() -> void:
	var fade:=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(self,"modulate:a",0.0,час_появи).set_trans(Tween.TRANS_SINE)
	await fade.finished
	hide()
