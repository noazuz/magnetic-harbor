extends Control
## Dive instruments of the expedition. Reads state only; every key press and
## rule stays in harbor.gd and expedition.gd.
const Ironjaw = preload("res://scripts/ironjaw.gd")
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
	boss_plate.visible=diving and dive.boss.fighting()
	if diving:
		_gauge("Bait",str(dive.baits),dive.baits>0 or dive.bait_active())
		_gauge("Lantern","On" if dive.lantern else "Off",dive.lantern)
		$Streak/Value.text="x%.2f" % dive.streak_multiplier()
	if boss_plate.visible:
		for i in range(Ironjaw.PHASES): get_node("Boss/Tooth%d" % i).modulate=SPENT if i<dive.boss.phase else Color.WHITE
		var freeze: bool=dive.boss.warning()
		$Boss/Name.text="Hold still!" if freeze else ("Shake: A / D" if dive.boss.gripping() else "Ironjaw")
		$Boss/Name.add_theme_color_override("font_color",ALARM if freeze else CALM)
		$Boss/Escape.modulate=ALARM if freeze else Color.WHITE
		$Boss/Escape.value=dive.boss.escape_progress()
	var age: float=dive.notice_age
	notice.visible=wreck and age<dive.NOTICE_SECONDS and not game.dialogue.visible and not game.dock_panel_open() and not game.title_menu.visible
	if notice.visible:
		notice.text=dive.notice
		notice.position.y=NOTICE_DIVE_Y if diving else NOTICE_SURFACE_Y+game.sky_room()*game.WORLD_SCALE
		notice.modulate.a=smoothstep(0.0,FADE*.6,age)*(1.0-smoothstep(dive.NOTICE_SECONDS-FADE,dive.NOTICE_SECONDS,age))

func _gauge(id: String, text: String, ready: bool) -> void:
	gear.get_node(id).modulate=Color.WHITE if ready else SPENT
	gear.get_node(id+"Count").text=text
