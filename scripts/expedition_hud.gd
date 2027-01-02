extends Control
## Dive instruments of the expedition. Reads state only; every key press and
## rule stays in harbor.gd and expedition.gd.
const SPENT := Color(1,1,1,.32)
const FADE := .35
const CALM := Color(0.949,0.886,0.741)
const ALARM := Color(1.0,0.45,0.32)
## Below the instruments while diving, on open water under the boat at the surface.
const NOTICE_DIVE_Y := 45.0
const NOTICE_SURFACE_Y := 104.0
var game
@onready var gear: Panel = $Gear
@onready var streak: Panel = $Streak
@onready var boss_plate: Panel = $Boss
@onready var notice: Label = $Notice

func bind(owner_game) -> void:
	game=owner_game

func _process(_delta: float) -> void:
	if game==null or not is_instance_valid(game.renderer): return
	var dive=game.expedition
	var wreck: bool=game.is_hunting_region() and not game.voyage_in_progress
	var diving: bool=wreck and game.mode in [game.DESCENDING,game.DIVING]
	gear.visible=diving
	streak.visible=diving and dive.streak_multiplier()>1.0
	var rival=dive.rival() if diving else null
	boss_plate.visible=rival!=null
	if diving:
		_gauge("Bait",str(dive.baits),dive.baits>0 or dive.bait_active())
		_gauge("Lantern","On" if dive.lantern else "Off",dive.lantern)
		$Streak/Value.text="x%.2f" % dive.streak_multiplier()
	if boss_plate.visible:
		_set_teeth(rival.phases,rival.phase)
		var freeze: bool=rival.warning()
		$Boss/Name.text="Hold still!" if freeze else ("Shake: A / D" if rival.gripping() else rival.title)
		$Boss/Name.add_theme_color_override("font_color",ALARM if freeze else CALM)
		$Boss/Escape.modulate=ALARM if freeze else Color.WHITE
		$Boss/Escape.value=rival.escape_progress()
	var age: float=dive.notice_age
	notice.visible=wreck and age<dive.NOTICE_SECONDS and not game.dialogue.visible and not game.dock_panel_open() and not game.title_menu.visible
	if notice.visible:
		notice.text=dive.notice
		notice.position.y=NOTICE_DIVE_Y if diving else NOTICE_SURFACE_Y+game.sky_room()*game.WORLD_SCALE
		notice.modulate.a=smoothstep(0.0,FADE*.6,age)*(1.0-smoothstep(dive.NOTICE_SECONDS-FADE,dive.NOTICE_SECONDS,age))

## As many teeth as the fight has phases, always within the same plate.
func _set_teeth(count: int, spent: int) -> void:
	for i in range(maxi(count,boss_plate.get_child_count())):
		var tooth:=boss_plate.get_node_or_null("Tooth%d" % i) as Control
		if tooth==null:
			if i>=count: break
			tooth=$Boss/Tooth0.duplicate()
			tooth.name="Tooth%d" % i
			boss_plate.add_child(tooth)
		tooth.visible=i<count
		tooth.modulate=SPENT if i<spent else Color.WHITE
		tooth.position.x=110.0+66.0*(i+.5)/count-10.0 if count>3 else 110.0+22.0*i

func _gauge(id: String, text: String, ready: bool) -> void:
	gear.get_node(id).modulate=Color.WHITE if ready else SPENT
	gear.get_node(id+"Count").text=text
