extends "res://scripts/dive_state.gd"
## Dive director. Input chooses a cast or horizontal steering, never a depth.
## Inventory is committed at landing; only an explicit dock sale awards coins.
const WorldRenderer = preload("res://scripts/harbor_renderer.gd")
const HarborHud = preload("res://scripts/harbor_hud.gd")
const DockInventory = preload("res://scripts/inventory_panel.gd")
const DockOrders = preload("res://scripts/orders_panel.gd")
const DockAlbum = preload("res://scripts/album_panel.gd")
const CompassStory = preload("res://scripts/compass_story.gd")
const CompassDialogue = preload("res://scripts/compass_dialogue.gd")
const MermaidStory = preload("res://scripts/mermaid_story.gd")
const MermaidMeeting = preload("res://scripts/mermaid_meeting.gd")
const AbyssStory = preload("res://scripts/abyss_story.gd")
const AbyssFinale = preload("res://scripts/abyss_finale.gd")
const PearlCrossing = preload("res://scripts/pearl_crossing.gd")
const MERMAID = preload("res://scenes/ui/mermaid_cast.tres")
const OrdersTuning = preload("res://scripts/orders_tuning.gd")
const RepairOrders = preload("res://scripts/repair_orders.gd")
const DialogueCast = preload("res://scripts/dialogue_cast.gd")
const DockShop = preload("res://scripts/upgrade_shop.gd")
const CatchLedger = preload("res://scripts/catch_ledger.gd")
const AudioCues = preload("res://scripts/harbor_sound.gd")
const SlotBook = preload("res://scripts/save_slots.gd")
const Tutorial := preload("res://scripts/tutorial_progress.gd")
const Region = preload("res://scripts/voyage_region.gd")
const BoatOfferTuning = preload("res://scripts/boat_offer_tuning.gd")
const TutorialTuning := preload("res://scripts/tutorial_tuning.gd")
@export_group("Навчання")
@export var налаштування_навчання: TutorialTuning = preload("res://balance/tutorial.tres")
@export_group("")
@export_group("Морська подорож")
@export var місцевість_уламків: Region = preload("res://balance/wreckwater.tres")
@export var місцевість_відкритого_моря: Region = preload("res://balance/open_sea.tres")
@export var місцевість_за_перлиною: Region = preload("res://balance/far_sea.tres")
## Історія штормового компаса, що відкриває відкрите море.
@export var діалоги_компаса: CompassDialogue = preload("res://balance/compass_dialogue.tres")
@export_group("")
@onready var voyage_overlay = $"VoyageLayer/VoyageTransition"
@onready var pearl_lens = $LensLayer/PearlLens
var voyage_in_progress := false
var region_ready_pending:=false
var _slot_ready_epoch:int=0
var last_ready_region:String=""
var last_ready_gpu_frames:int=0
var _harbor_tuning: Tuning
var _region_snapshots: Dictionary = {}
var _wreckwater_intro_page := -1
var _base_pulley: Vector2
var _base_home: Vector2

var tutorial_enforced := false
var treasure_dialogue_active := false
var boat_offer_dialogue_active := false
var defense_dialogue_active := false
## Fish bit through the line this dive; saved once the magnet is back.
var _line_bitten_through := false
@export_group("Пропозиція човна")
@export var налаштування_човна: BoatOfferTuning = preload("res://balance/boat_offer.tres")
@export_group("")
@onready var reveal_ui = $TreasureLayer/ChestReveal
@onready var map_ui = $TreasureLayer/WorldMapOverlay
@onready var map_button: Button = $Interface/HUD/MapButton
var tutorial_tuning: TutorialTuning:
	get: return налаштування_навчання
const NORMAL_SAVE := CatchLedger.DEFAULT_PATH
const SIMULATION_HZ := 60.0
const MAX_SUBSTEPS := 64
# A soft medium-PC ceiling on CPU-drawn effects; the lightweight camera transform runs every frame.
const RIG_PRESENTATION_HZ := 60.0
## Інтервал між зразками сліду магніту.
@export_range(0.02,0.2,0.002,"suffix:с") var період_сліду: float = .048
## Кількість зразків у хвості магніту.
@export_range(2,26,1) var довжина_сліду: int = 11
const SLOPE_TOLERANCE := .075
const CAST_WINDUP := Vector2(-3, -6)
const SURFACE_CAMERA_MARGIN := 6.0
@export_group("Анімація оснащення")
## Висота дуги після виходу магніту з води.
@export_range(8.0,45.0,0.5,"suffix:пкс") var дуга_над_причалом: float = 18.0
## Додаткове падіння магніту під час обриву.
@export_range(0.0,60.0,1.0,"suffix:пкс") var занурення_при_обриві: float = 25.0
## Максимальний видимий нахил корпусу.
@export_range(1.0,40.0,0.5,"suffix:°") var межа_нахилу: float = 20.0
## Реакція нахилу на зміну напрямку.
@export_range(0.5,24.0,0.5) var згладжування_нахилу: float = 7.0
@export_group("Звучання під водою")
## На якій глибині під поплавцем магніт занурюється в повний підводний мікс.
@export_range(4.0,100.0,1.0,"suffix:пкс") var глибина_повного_звучання: float = 34.0
## Камера веде перехід; частка магніту додає відчуття глибини під час спуску.
@export_range(0.0,1.0,0.01) var частка_глибини_магніту: float = 0.30
@export_group("")
const SALE_EASE_POWER := 2.25

var ledger := CatchLedger.new()
signal progression_changed
signal catch_progressed(xp_gain:int,levels_gained:int)
## Emitted once, after the magnet has brought the boss's tooth to the boat.
signal boss_trophy_raised
## The way to the third location, saved with the voyage's water world.
var compass_story := CompassStory.new()
var compass_dialogue_active := false
var mermaid_story := MermaidStory.new()
var abyss_story := AbyssStory.new()
var _finale: AbyssFinale
var mermaid := MermaidMeeting.new(self)
var crossing := PearlCrossing.new(self,mermaid.tuning)
## The debug menu may visit the open sea without touching the story.
var _debug_open_sea := false
const Progression=preload("res://scripts/diver_progression.gd")
var progression: Progression:
	get: return ledger.progression
var _second_wind_used:=false
var _assisted_dive:=false
var deep_ballast_boost:=0.0
var deep_pressure_reduction:=0.0
var deep_flux_bonus:=0.0
@onready var talent_ui = get_node_or_null("Interface/TalentTree")

func can_open_talents() -> bool:
	return is_instance_valid(talent_ui) and mode==SURFACE_AIM and tutorial_stage()==Tutorial.Stage.COMPLETE and not title_menu.visible and not dialogue.visible and not debug_menu.visible and not _treasure_modal() and not _treasure_pending() and not dock_panel_open()

func purchase_talent(id:String) -> bool:
	if mode!=SURFACE_AIM or not is_instance_valid(talent_ui) or not talent_ui.is_open or ledger.persistence_blocked: return false
	_start_starter_slot()
	ledger.water_world=water.snapshot()
	if not ledger.unlock_talent(id): return false
	_sync_outfit()
	progression_changed.emit()
	hud.refresh()
	return true

func deepwater_effect_active()->bool:
	return is_ocean_region() and hook.y-SURFACE>=rules.deep_effect_depth

func pickup_radius_effective() -> float:
	var extra:=deep_flux_bonus if deepwater_effect_active() else 0.0
	return (tuning.pickup_radius+Progression.MAGNET_PULL_RADIUS_PER_RANK*progression.rank("magnet_pull")+extra)*(1.0+0.1*progression.rank("wide_sweep") if lifting else 1.0)

func _activate_second_wind() -> bool:
	if not lifting or _second_wind_used or progression.rank("second_wind")==0: return false
	_second_wind_used=true
	dive_left=3.0
	return true

## Tests override with "" before entering the tree; production never loads test saves.
var save_path: String = NORMAL_SAVE
## A test can explicitly select a sandbox slot directory before the scene enters the tree.
## The normal game never picks up a test path. Legacy/custom test files retain their isolated behavior.
var slot_directory_override := ""
var slots := SlotBook.new()
var slot_error := ""
var uses_slot_files := true
var _tried_starter_slot := false
@onready var save_ui = $Interface/SaveSlots
@onready var title_menu = $MenuLayer/TitleMenu
@onready var dialogue = $DialogueLayer/HarborDialogue
@onready var debug_menu = $DebugLayer/DebugMenu
@onready var renderer: WorldRenderer = $WorldRenderer
@onready var rig = $WorldRenderer/MagnetRig
@onready var hud: HarborHud = $Interface/HUD
@onready var inventory_ui: DockInventory = $Interface/InventoryPanel
@onready var shop_ui: DockShop = $Interface/ShopPanel
@onready var orders_ui: DockOrders = $Interface/OrdersPanel
@onready var album_ui: DockAlbum = $Interface/AlbumPanel
var expedition:
	get: return renderer.expedition
## Замовлення ремонтника Остапа: обсяги, нагороди й репліки.
@export var налаштування_замовлень: OrdersTuning = preload("res://balance/orders.tres")
const OSTAP = preload("res://scenes/ui/ostap_cast.tres")
var orders_dialogue_active := false
@onready var sfx: AudioCues = $GameAudio
var space_down := false
## W reels the magnet too; casting stays on Space and the mouse.
var w_down := false
var lift_armed := true
var pressed: Dictionary = {}
var has_played := false
var mouse_held := false
var mouse_fresh := false
var pointer := Vector2.ZERO
var mouse_in_window := false
var cast_duration := 0.0
var last_safe_cam := Vector2.ZERO
var render_timer := 0.0
var _rig_timer := 0.0
var _camera_lead := Vector2.ZERO
var _steer_axis_now := 0.0
var trail_clock := 0.0
var wallet_from := 0
var wallet_to := 0
var wallet_gain := 0
var wallet_age := 0.0
var landed_count := 0
var stock_pop_left := 0.0

func _ready() -> void:
	if налаштування_човна==null: налаштування_човна=BoatOfferTuning.new()
	if налаштування_навчання==null: налаштування_навчання=TutorialTuning.new()
	if tuning == null or not tuning.valid():
		push_warning("Invalid harbor tuning. Using safe defaults for this session; the designer resource was not changed.")
		tuning = Tuning.new()
	if rules == null or not rules.valid():
		push_warning("Invalid outfitter tuning. Using defaults for this session.")
		rules = UpgradeRules.new()
	# World simulation follows editable local markers, not screen coordinates.
	pulley_anchor = renderer.to_local(renderer.surface_view.pier_sprite.get_node("PulleyAnchor").global_position)
	home_anchor = renderer.to_local(renderer.surface_view.pier_sprite.get_node("MagnetHome").global_position)
	_base_pulley=pulley_anchor
	_base_home=home_anchor
	_harbor_tuning=tuning
	hook = home_anchor
	cargo_attachment_offset = rig.cargo_anchor.position
	# A standalone game starts at the title. Embedded bays can supply their own profile.
	var launch_from_title := get_tree().current_scene == self
	tutorial_enforced = launch_from_title
	_open_progress(launch_from_title)
	_sync_outfit()
	wallet_from = ledger.coins
	wallet_to = ledger.coins
	wallet_age = tuning.credit_seconds
	renderer.bind(self)
	var restored_stock:=_restore_region_from_save(ledger.water_world)
	water.bind(self, restored_stock)
	phase = water.elapsed
	_update_voyage_anchor()
	camera_offset=surface_camera_offset()
	surface_x=normalize_cast_x(default_cast_x())
	aim_marker_x=surface_x
	entry=Vector2(surface_x,SURFACE)
	hook=home_anchor
	hud.bind(self)
	inventory_ui.bind(self)
	shop_ui.bind(self)
	orders_ui.bind(self)
	album_ui.bind(self)
	$Interface/ExpeditionHud.bind(self)
	save_ui.bind(self)
	if is_instance_valid(talent_ui): talent_ui.bind(self)
	debug_menu.bind(self)
	dialogue.dismissed.connect(_dismiss_dialogue)
	dialogue.continued.connect(func():sfx.cue("shop_click"))
	dialogue.page_advanced.connect(_tutorial_page_advanced)
	boss_trophy_raised.connect(_begin_compass_story)
	reveal_ui.reveal_completed.connect(_treasure_opened)
	reveal_ui.reveal_cue.connect(sfx.cue)
	map_ui.map_closed.connect(_map_closed)
	map_ui.destination_requested.connect(_travel_to_region)
	map_ui.study_completed.connect(_map_study_completed)
	if map_ui.has_signal("button_accepted"):
		map_ui.connect("button_accepted",func():sfx.cue("shop_click"))
	map_button.pressed.connect(_open_world_map.bind(map_button))
	_draw_frame()
	if launch_from_title:
		open_menu(false)
	else:
		sfx.play_harbor_music()

# --- Developer cheats (Alt) -------------------------------------------------
# Switches live only until another voyage is loaded. Saved cheats, their undo
# log and the save point belong to the ledger.
const DEBUG_MOVEMENT_STEPS: Array[int] = [1,2,3,5]
const DEBUG_TIME_STEPS: Array[float] = [1.0,2.0,4.0,0.5]
var debug_movement := 1
var debug_time_scale := 1.0
var debug_calm_water := false

func _reset_debug_session() -> void:
	debug_unlimited_time=false
	debug_unlimited_line=false
	debug_movement=1
	debug_calm_water=false
	debug_time_scale=1.0
	Engine.time_scale=1.0

func debug_speed_multiplier() -> int:
	return debug_movement if OS.is_debug_build() else 1

func debug_predators_off() -> bool:
	return debug_calm_water and OS.is_debug_build()

func debug_switches_on() -> bool:
	return debug_unlimited_time or debug_unlimited_line or debug_movement!=1 or debug_calm_water

func _dive_assisted() -> bool:
	return debug_time_enabled() or debug_line_enabled() or debug_speed_multiplier()>1 or debug_predators_off()

## Any loaded voyage, in any situation except while a location is changing.
func can_open_debug_menu() -> bool:
	return OS.is_debug_build() and not title_menu.visible and not voyage_in_progress and not region_ready_pending and (not uses_slot_files or slots.active_slot != SlotBook.NO_SLOT)

func prepare_debug_pause() -> void:
	_clear_steering()
	space_down = false
	w_down = false
	lifting = false
	lift_armed = not _reel_key_pressed()
	mouse_in_window = false
	sfx.set_reeling(false)

func debug_error() -> String:
	return ledger.last_error if not ledger.last_error.is_empty() else "This change could not be saved."

## Brings the game to a plain, idle dock from any moment: closes stories,
## books and panels without advancing them and lands the magnet with its catch.
func _debug_settle(keep_catch: bool=true) -> void:
	if dialogue.visible: dialogue.close_for_debug()
	treasure_dialogue_active=false
	boat_offer_dialogue_active=false
	defense_dialogue_active=false
	orders_dialogue_active=false
	compass_dialogue_active=false
	mermaid.talking=false
	_stop_crossing()
	_stop_abyss_scene()
	if reveal_ui.visible: reveal_ui.reset_reveal()
	if map_ui.visible: map_ui.close_map(false,false)
	if is_instance_valid(talent_ui): talent_ui.set_open(false,false)
	close_dock_panels()
	if mode!=SURFACE_AIM and keep_catch:
		_line_bitten_through=false
		_assisted_dive=true
		_finish(mode==DIVING)
		camera_offset=surface_camera_offset()
	renderer.process_mode=Node.PROCESS_MODE_INHERIT
	set_process(true)

func _debug_changed() -> void:
	if mode==SURFACE_AIM: _sync_outfit()
	wallet_from=ledger.coins
	wallet_to=ledger.coins
	wallet_gain=0
	wallet_age=tuning.credit_seconds
	progression_changed.emit()
	_refresh_tutorial_view()
	save_ui.refresh()
	_draw_frame()

## Session switches. Returns an error, or nothing.
func debug_switch(id: String) -> String:
	if not ledger.persistence_blocked and not ledger.debug_ensure_save_point(water.snapshot()): return debug_error()
	match id:
		"charge": debug_unlimited_time=not debug_unlimited_time
		"line":
			debug_unlimited_line=not debug_unlimited_line
			# Never strand the magnet beyond the ordinary line again.
			if not debug_unlimited_line and mode!=SURFACE_AIM: _debug_settle()
			if mode==SURFACE_AIM:
				surface_x=normalize_cast_x(surface_x)
				aim_marker_x=surface_x
		"movement": debug_movement=DEBUG_MOVEMENT_STEPS[(DEBUG_MOVEMENT_STEPS.find(debug_movement)+1)%DEBUG_MOVEMENT_STEPS.size()]
		"predators":
			debug_calm_water=not debug_calm_water
			renderer.line_hunters.visible=not debug_calm_water
			renderer.line_hunters.begin_dive()
			expedition.boss.dismiss()
		"time_scale":
			debug_time_scale=DEBUG_TIME_STEPS[(DEBUG_TIME_STEPS.find(debug_time_scale)+1)%DEBUG_TIME_STEPS.size()]
			Engine.time_scale=debug_time_scale
	_draw_frame()
	return ""

func debug_day_phase() -> float:
	return renderer.surface_view.get_node("DayNightCycle").phase

func debug_set_day(phase_of_day: float) -> void:
	var clock_node=renderer.surface_view.get_node("DayNightCycle")
	clock_node.phase=phase_of_day
	clock_node.sync_current_clock()
	_draw_frame()

func debug_cheat(id: String) -> String:
	if ledger.persistence_blocked: return debug_error()
	if not id in ["coins_1000","coins_100000","finds"]: _debug_settle()
	if not ledger.debug_cheat(id,rules,налаштування_замовлень,water.snapshot()): return debug_error()
	_debug_changed()
	return ""

func debug_undo(index: int) -> String:
	return _debug_take_back(func(world:Dictionary)->bool: return ledger.debug_undo(index,world),ledger.cheat_undo_story(index))

func debug_undo_all() -> String:
	var story: Dictionary={}
	for i in range(ledger.cheat_log().size()):
		if story.is_empty(): story=ledger.cheat_undo_story(i)
	var error:=_debug_take_back(ledger.debug_undo_all,story)
	if error.is_empty():
		_reset_debug_session()
		renderer.line_hunters.visible=true
		if mode==SURFACE_AIM: surface_x=normalize_cast_x(surface_x)
	return error

## If the undone story had no boat yet, sail home first: the harbor continues
## from its own stored state and Wreckwater is closed again.
func _debug_take_back(change: Callable, story: Dictionary) -> String:
	if ledger.persistence_blocked: return debug_error()
	_debug_settle()
	var world:=water.snapshot()
	var loses_boat: bool=not story.is_empty() and int(story.boat_offer)!=CatchLedger.BoatOffer.OWNED
	var home: Dictionary=_region_snapshots.get(REGION_HARBOR,{})
	if loses_boat: world=home if is_ocean_region() else _plain_region_snapshot(world)
	if not change.call(world): return debug_error()
	if loses_boat:
		var relocate:=is_ocean_region()
		_region_snapshots.clear()
		_wreckwater_intro_page=-1
		compass_story.restore(null)
		mermaid_story.restore(null)
		abyss_story.restore(null)
		if relocate: _debug_reload_world()
	_debug_changed()
	return ""

func debug_restore_save_point() -> String:
	if not ledger.has_save_point(): return "There is no save point yet."
	if ledger.persistence_blocked: return debug_error()
	_debug_settle(false)
	if not ledger.debug_restore_save_point(): return debug_error()
	_debug_reload_world()
	_reset_debug_session()
	renderer.line_hunters.visible=true
	return ""

func debug_new_save_point() -> String:
	if ledger.persistence_blocked: return debug_error()
	return "" if ledger.debug_new_save_point(water.snapshot()) else debug_error()

## Rebuild the location from the ledger, keeping the player's switches.
func _debug_reload_world() -> void:
	var kept:=[debug_unlimited_time,debug_unlimited_line,debug_movement,debug_calm_water,debug_time_scale]
	_enter_saved_run(ledger)
	debug_unlimited_time=kept[0]
	debug_unlimited_line=kept[1]
	debug_movement=kept[2]
	debug_calm_water=kept[3]
	debug_time_scale=kept[4]
	Engine.time_scale=debug_time_scale

## Travels through the ordinary map route, including its save and fallback.
func debug_travel(destination: String=REGION_HARBOR) -> String:
	if ledger.persistence_blocked: return debug_error()
	_debug_open_sea=_debug_open_sea or destination in [REGION_OPEN,REGION_FAR]
	if destination!=REGION_HARBOR and not boat_owned():
		var error:=debug_cheat("unlock")
		if not error.is_empty(): return error
	_debug_settle()
	debug_menu.close_menu()
	_pause_for_treasure_modal()
	map_ui.set_current_region(current_region_id)
	map_ui.set_boat_access(true,false,налаштування_човна.study_seconds())
	map_ui.open_map()
	await _travel_to_region(destination,true)
	if map_ui.visible: map_ui.close_map(false,true)
	return ""

func open_menu(at_dock: bool) -> void:
	if is_instance_valid(talent_ui): talent_ui.set_open(false,false)
	if title_menu.game == null:
		title_menu.setup(self)
	_clear_steering()
	space_down = false
	w_down = false
	lifting = false
	if is_instance_valid(sfx): sfx.set_reeling(false)
	mouse_in_window = false
	Engine.time_scale=1.0
	set_process(false)
	renderer.process_mode = Node.PROCESS_MODE_DISABLED
	cover_harbor_for_menu(at_dock)
	title_menu.open(at_dock)

func cover_harbor_for_menu(at_dock: bool) -> void:
	renderer.visible = at_dock
	$Interface.hide()

func show_harbor() -> void:
	renderer.show()
	$Interface.show()

func resume_harbor() -> void:
	Engine.time_scale=debug_time_scale
	region_ready_pending=false
	renderer.process_mode = Node.PROCESS_MODE_INHERIT
	set_process(true)
	_refresh_tutorial_view()
	_tutorial_check()

func tutorial_stage() -> int:
	return int(ledger.tutorial_progress.stage) if tutorial_enforced else Tutorial.Stage.COMPLETE

func dock_controls_available() -> bool:
	return mode==SURFACE_AIM and not dialogue.visible and not _treasure_modal()

func tutorial_allows_panel(panel: Control) -> bool:
	var stage := tutorial_stage()
	if panel==inventory_ui:
		return stage>=Tutorial.Stage.SELL
	if panel==shop_ui:
		return stage>=Tutorial.Stage.BUY
	if panel==orders_ui:
		return stage==Tutorial.Stage.COMPLETE and not ledger.persistence_blocked
	if panel==album_ui:
		return stage==Tutorial.Stage.COMPLETE and is_ocean_region()
	return true

func dock_panel_open() -> bool:
	return inventory_ui.is_open or shop_ui.is_open or save_ui.is_open or orders_ui.is_open or album_ui.is_open

func close_dock_panels() -> void:
	for dock_panel in [inventory_ui,shop_ui,save_ui,orders_ui,album_ui]:
		dock_panel.set_open(false,false)

func _tutorial_set_stage(stage: int) -> void:
	var state := ledger.tutorial_progress.duplicate(true)
	state.stage=stage
	state.page=0
	ledger.water_world=water.snapshot()
	ledger.save_tutorial(state)
	_refresh_tutorial_view()

func _tutorial_page_advanced(index: int) -> void:
	if boat_offer_dialogue_active:
		ledger.advance_boat_offer(index,water.snapshot())
		return
	if defense_dialogue_active:
		ledger.advance_defense_story(Progression.DefenseStory.DIALOGUE,index,water.snapshot())
		return
	if orders_dialogue_active:
		ledger.advance_orders_intro(RepairOrders.Intro.DIALOGUE,index,налаштування_замовлень,water.snapshot())
		return
	if mermaid.talking: return
	if compass_dialogue_active:
		if compass_story.advance(index): _save_story()
		return
	if treasure_dialogue_active:
		ledger.water_world=water.snapshot()
		ledger.advance_treasure_quest(CatchLedger.TreasureQuest.DIALOGUE,index)
		return
	if _wreckwater_intro_page>=0:
		_save_wreckwater_intro_page(index)
		return
	if not tutorial_enforced:
		return
	var state := ledger.tutorial_progress.duplicate(true)
	state.page=index
	ledger.water_world=water.snapshot()
	ledger.save_tutorial(state)

func _refresh_tutorial_view() -> void:
	inventory_ui.refresh()
	shop_ui.refresh()
	orders_ui.refresh()
	album_ui.refresh()
	hud.refresh()

func _cheapest_upgrade() -> int:
	var price := 0
	for id in UpgradeRules.IDS:
		var level: int = ledger.upgrade_level(id)
		if level>=rules.cap(id,ledger.deepwater_unlocked()):
			continue
		var next_price: int = rules.price(id,level,ledger.deepwater_unlocked())
		if next_price>0 and (price==0 or next_price<price):
			price=next_price
	return price

func tutorial_objective() -> String:
	if dialogue.visible or title_menu.visible or dock_panel_open():
		return ""
	match tutorial_stage():
		Tutorial.Stage.CATCH:
			return "Bring finds to shore: %d / %d" % [mini(int(ledger.tutorial_progress.banked),tutorial_tuning.catch_target()),tutorial_tuning.catch_target()]
		Tutorial.Stage.SELL:
			return "Sell a find in Inventory [I]"
		Tutorial.Stage.BUY:
			var price := _cheapest_upgrade()
			if price<=0:
				return "Visit the shop [U]"
			if ledger.coins<price:
				var missing: int = price-ledger.coins
				return "Earn %d more coin%s for an upgrade" % [missing,"" if missing==1 else "s"]
			return "Buy your first upgrade [U]"
		Tutorial.Stage.COMPLETE:
			if stranded() and mode==SURFACE_AIM: return expedition.abyss.tuning.підказка_без_карти
			return mermaid.objective() if mermaid.here() else _compass_objective()
	return ""

func _tutorial_check() -> void:
	if ButtonFeedback.has_pending_activation(): return
	if is_instance_valid(debug_menu) and debug_menu.visible:
		return
	if not tutorial_enforced or title_menu.visible or dialogue.visible or mode!=SURFACE_AIM:
		return
	if _wreckwater_intro_page>=0 and not _treasure_modal():
		var pages:=tutorial_tuning.wreckwater_pages()
		if not pages.is_empty():
			_open_dialogue(pages,mini(_wreckwater_intro_page,pages.size()-1))
			return
		_save_wreckwater_intro_page(-1)
	# Counts are persisted with the actual ledger transaction. If the game
	# closes between the catch/sale and narration, load resumes here.
	var stage:=tutorial_stage()
	if stage==Tutorial.Stage.CATCH and int(ledger.tutorial_progress.banked)>=tutorial_tuning.catch_target():
		_tutorial_set_stage(Tutorial.Stage.INVENTORY_INTRO)
	elif stage==Tutorial.Stage.SELL and int(ledger.tutorial_progress.sold)>0:
		inventory_ui.set_open(false,false)
		_tutorial_set_stage(Tutorial.Stage.SHOP_INTRO)
	elif stage==Tutorial.Stage.BUY and (int(ledger.tutorial_progress.bought)>0 or (shop_ui.is_open and _cheapest_upgrade()==0)):
		shop_ui.set_open(false,false)
		_tutorial_set_stage(Tutorial.Stage.FAREWELL)
	stage=tutorial_stage()
	if stage==Tutorial.Stage.COMPLETE:
		if ledger.boat_offer==CatchLedger.BoatOffer.DIALOGUE and not ledger.persistence_blocked and not _treasure_modal():
			_show_boat_offer_dialogue()
		elif _compass_story_waiting():
			_show_compass_dialogue()
		elif _crossing_waiting():
			_begin_crossing()
		elif progression.defense_story==Progression.DefenseStory.DIALOGUE and not ledger.persistence_blocked and not _treasure_modal() and not _treasure_pending():
			_show_defense_dialogue()
		else:
			_treasure_check()
		return
	if stage in [Tutorial.Stage.INTRO,Tutorial.Stage.INVENTORY_INTRO,Tutorial.Stage.SHOP_INTRO,Tutorial.Stage.FAREWELL]:
		var pages:=tutorial_tuning.pages_for(stage)
		if pages.is_empty():
			# An intentionally emptied designer text never leaves a softlock.
			_tutorial_next_after_dialogue(stage)
		else:
			_open_dialogue(pages,mini(int(ledger.tutorial_progress.page),pages.size()-1))

## The tooth is on the boat and saved: Pasha has something to say about it.
func _begin_compass_story() -> void:
	if compass_story.begin(): _save_story()

## Ostap and the farewell wait at the pier; the tooth is discussed on the spot.
func _compass_story_waiting() -> bool:
	if ledger.persistence_blocked or _treasure_modal() or not boat_owned(): return false
	if is_open_sea(): return current_region_id==REGION_OPEN and compass_story.is_unlocked() and not compass_story.arrival_seen
	return compass_story.talking() and (compass_story.stage==CompassStory.Stage.TOOTH or current_region_id==REGION_HARBOR)

func _show_compass_dialogue() -> void:
	compass_dialogue_active=true
	var pages:=діалоги_компаса.pages(compass_story.stage)
	# An intentionally emptied text still opens the way.
	if pages.is_empty(): _finish_compass_dialogue()
	else: _open_dialogue(pages,mini(compass_story.page,pages.size()-1),OSTAP if compass_story.stage==CompassStory.Stage.ASSEMBLY else null)

func _finish_compass_dialogue() -> void:
	compass_dialogue_active=false
	var changed:=compass_story.finish_arrival() if is_open_sea() else compass_story.finish_talk()
	# The search starts at once, with the parts already lying in the water.
	if compass_story.searching() and is_wreck_region(): expedition.place_parts()
	if changed: _save_story()
	# Pasha speaks right after Ostap.
	if compass_story.talking(): call_deferred("_tutorial_check")

## Deep in the caves the mermaid speaks while the dive waits for her.
func _meet_mermaid() -> void:
	mermaid.talking=true
	mermaid.greeted=true
	vel=Vector2.ZERO
	var pages:=mermaid.tuning.pages(mermaid_story.stage)
	if pages.is_empty(): _finish_mermaid_talk()
	else: _open_dialogue(pages,0,MERMAID)

func _finish_mermaid_talk() -> void:
	mermaid.talking=false
	if mermaid_story.meet(): _save_story()
	if mermaid_story.offers_pearl(): expedition.give_pearl(mermaid.place()+Vector2(5,-15)*mermaid.tuning.зріст)

## The pearl is on the boat and saved there: it will not lie still.
func _crossing_waiting() -> bool:
	return mermaid_story.crossing_due() and current_region_id==REGION_OPEN and not crossing.given_up and not ledger.persistence_blocked and not _treasure_modal()

func _begin_crossing() -> void:
	close_dock_panels()
	_clear_steering()
	space_down=false
	w_down=false
	mouse_in_window=false
	_cast_after_turn=false
	boat_travel_velocity=0.0
	crossing.begin()
	sfx.cue("pearl_pull")
	_refresh_tutorial_view()
	_refresh_map_button()

func _stop_crossing() -> void:
	if not crossing.active(): return
	crossing.stop()
	plunging=false
	voyage_overlay.dim(0.0)
	_present_crossing()

func _stop_abyss_scene() -> void:
	if _finale!=null:
		_finale.queue_free()
		_finale=null
		renderer.show()
	if expedition.abyss==null or not expedition.abyss.scene.active(): return
	expedition.abyss.scene.stop()
	voyage_overlay.dim(0.0)
	_present_abyss_scene()

func _advance_crossing(dt: float) -> void:
	var done:=crossing.advance(dt)
	plunging=crossing.phase==PearlCrossing.Phase.PULL
	# The hull, the line and the camera take their places in one and the same step.
	_update_voyage_anchor()
	hook=home_anchor+renderer.surface_view.boat_3d.magnet_swing()+crossing.drop()
	camera_offset=crossing.follow(surface_camera_offset(),dt)
	if plunging: voyage_overlay.dim(crossing.darkness())
	_present_crossing()
	if done: _arrive_by_pearl()
	elif not crossing.active(): _refresh_tutorial_view()

func in_abyss_scene() -> bool:
	return expedition.abyss!=null and expedition.abyss.scene.active() and mode==DIVING

func save_story() -> void:
	_save_story()

func _present_abyss_scene() -> void:
	var scene=expedition.abyss.scene
	var seen: float=1.0-scene.hides_hud()
	hud.modulate.a=seen
	$Interface/ExpeditionHud.modulate.a=seen
	if scene.active(): pearl_lens.show_through(scene,self,phase*620.0)
	else: pearl_lens.hide()

## Behind the lighthouse: the meeting, then the boat again with all the catch.
func show_finale() -> void:
	if _finale!=null: return
	_finale=AbyssFinale.new()
	_finale.texts=expedition.abyss.tuning
	_finale.finished.connect(_leave_finale)
	$VoyageLayer.add_child(_finale)
	renderer.hide()
	pearl_lens.hide()
	sfx.play_piece(AudioCues.Score.FAREWELL,.3)
	# Behind the lighthouse there is no water over the ears.
	sfx.set_submersion(.12)
	sfx.set_abyss(false,0.0)
	sfx.cue("abyss_finale")

func _leave_finale() -> void:
	voyage_overlay.dim(1.0)
	_finale.queue_free()
	_finale=null
	renderer.show()
	abyss_story.tell()
	expedition.abyss.scene.stop()
	_present_abyss_scene()
	_finish(true)
	camera_offset=surface_camera_offset()
	_save_story()
	sfx.play_harbor_music()
	await voyage_overlay.uncover()

## During the scene the plates step aside and the picture is seen through the lens.
func _present_crossing() -> void:
	var seen:=1.0-crossing.hides_hud()
	hud.modulate.a=seen
	$Interface/ExpeditionHud.modulate.a=seen
	if crossing.moving(): pearl_lens.show_through(crossing,self,phase*620.0)
	else: pearl_lens.hide()

## The same checkpoint and the same way back after a failure as on the chart.
func _arrive_by_pearl() -> void:
	crossing.go_dark()
	plunging=false
	_present_crossing()
	voyage_in_progress=true
	_pause_for_treasure_modal()
	voyage_overlay.dim(1.0)
	var arrived:=await _change_region(REGION_FAR,true)
	if arrived:
		sfx.set_region_music(current_region_id)
		voyage_overlay.name_place(collision_region.назва)
	else:
		crossing.stop()
		crossing.given_up=true
		_present_crossing()
	_sync_outfit()
	await prepare_region_view()
	await voyage_overlay.hold_title()
	voyage_in_progress=false
	if arrived:
		crossing.rise()
		splash_pos=Vector2(boat_pose.origin.x+collision_region.центр_човна,SURFACE)
		splash_time=tuning.splash_seconds
	_resume_after_treasure_modal()
	await voyage_overlay.uncover()

## The next step of the compass story for the objective plate.
func _compass_objective() -> String:
	if compass_story.stage==CompassStory.Stage.ASSEMBLY: return діалоги_компаса.підказка_остапа
	if not compass_story.searching(): return ""
	if not is_wreck_region():
		return діалоги_компаса.підказка_в_гавані % [compass_story.raised_count(),CompassStory.PARTS] if current_region_id==REGION_HARBOR else ""
	var part=expedition.nearest_part()
	if part==null: return ""
	var from:=hook if mode==DIVING else Vector2(pulley_anchor.x,SURFACE)
	var aside:=roundi((part.pos.x-from.x)/20.0)
	var way:="" if aside==0 else ", %d m %s" % [absi(aside),"right" if aside>0 else "left"]
	return діалоги_компаса.підказка_пошуку % [expedition.part_name(part),maxi(0,roundi((part.pos.y-SURFACE)/20.0)),way]

func _save_story() -> void:
	ledger.save_water_world(water.snapshot())

func _open_dialogue(pages: Array[String]=[], page: int=0, cast: DialogueCast=null) -> void:
	_clear_steering()
	space_down = false
	w_down = false
	lifting = false
	lift_armed = true
	mouse_in_window = false
	sfx.set_reeling(false)
	# Dialogue owns input while the world keeps running, including after the chart closes.
	renderer.process_mode = Node.PROCESS_MODE_INHERIT
	set_process(true)
	dialogue.set_cast(cast)
	dialogue.present(sfx.effects_level,sfx.muted,pages,page)
	_refresh_tutorial_view()

func _tutorial_next_after_dialogue(stage: int) -> void:
	match stage:
		Tutorial.Stage.INTRO: _tutorial_set_stage(Tutorial.Stage.CATCH)
		Tutorial.Stage.INVENTORY_INTRO: _tutorial_set_stage(Tutorial.Stage.SELL)
		Tutorial.Stage.SHOP_INTRO: _tutorial_set_stage(Tutorial.Stage.BUY)
		Tutorial.Stage.FAREWELL: _tutorial_set_stage(Tutorial.Stage.COMPLETE)

func _dismiss_dialogue() -> void:
	if orders_dialogue_active:
		orders_dialogue_active=false
		_open_orders_board()
		return
	if defense_dialogue_active:
		defense_dialogue_active=false
		_open_defense_discipline()
		return
	if boat_offer_dialogue_active:
		boat_offer_dialogue_active=false
		ledger.finish_boat_offer(water.snapshot())
		_resume_after_treasure_modal()
		return
	_clear_steering()
	space_down = false
	w_down = false
	lift_armed = true
	mouse_in_window = false
	if treasure_dialogue_active:
		treasure_dialogue_active=false
		ledger.advance_treasure_quest(CatchLedger.TreasureQuest.OPEN_CHEST)
		_open_treasure_reveal()
		return
	if mermaid.talking:
		_finish_mermaid_talk()
		_refresh_tutorial_view()
		return
	if compass_dialogue_active:
		_finish_compass_dialogue()
		_resume_after_treasure_modal()
		return
	if _wreckwater_intro_page>=0:
		_save_wreckwater_intro_page(-1)
		_resume_after_treasure_modal()
		return
	if tutorial_enforced:
		_tutorial_next_after_dialogue(tutorial_stage())
	if not title_menu.visible:
		renderer.process_mode = Node.PROCESS_MODE_INHERIT
		set_process(true)
	_refresh_tutorial_view()

func start_voyage(index: int, revision: String) -> bool:
	if not title_menu.visible or title_menu.resuming or index < 0 or index >= SlotBook.SLOT_COUNT:
		return false
	var info := slots.slot_info(index)
	if info.revision != revision:
		slot_error = "Slot changed. Choose again."
		return false
	var chosen: CatchLedger
	match info.status:
		"ready":
			chosen = slots.load_slot(index)
		"empty":
			chosen = slots.new_slot(index)
		_:
			slot_error = "This save cannot be loaded."
			return false
	if chosen == null:
		slot_error = slots.last_error
		return false
	slot_error = ""
	_enter_saved_run(chosen)
	return true

func _clear_steering() -> void:
	boat_travel_velocity=0.0
	pressed.clear()
	mouse_held = false
	mouse_fresh = false

func _change_mode(next: int) -> void:
	if mode == DIVING and next != DIVING:
		sfx.end_dive()
	if next==DIVING:
		_current_hazard_inside=false
		_current_hazard_after=0.0
		_fish_hazard_after=0.0
	if next in [SURFACE_AIM,CASTING]: cave_line.clear()
	mode = next
	clock = 0.0
	_clear_steering()
	lifting = false
	if is_instance_valid(sfx): sfx.set_reeling(false)
	lift_armed = not (space_down or w_down)
	inventory_ui.refresh()
	shop_ui.refresh()
	orders_ui.refresh()
	album_ui.refresh()
	save_ui.refresh()

func _sync_outfit() -> void:
	# A purchase can only happen at the dock. Cache the authoritative values for the next dive.
	var deepwater:=ledger.deepwater_unlocked()
	deep_ballast_boost=rules.effective("ballast",ledger.upgrade_level("ballast"),deepwater)
	deep_pressure_reduction=rules.effective("pressure",ledger.upgrade_level("pressure"),deepwater)
	deep_flux_bonus=rules.effective("flux",ledger.upgrade_level("flux"),deepwater)
	cable_limit = rules.effective("line", ledger.upgrade_level("line"),deepwater)*(1.0+0.08*progression.rank("long_line"))
	dive_budget = rules.effective("time", ledger.upgrade_level("time"),deepwater)+2.0*progression.rank("deep_breath")
	spawn_rate = rules.effective("spawn", ledger.upgrade_level("spawn"),deepwater)
	steering_speed = rules.effective("speed", ledger.upgrade_level("speed"),deepwater)*(1.0+0.10*progression.rank("steady_hand"))
	reel_multiplier = rules.effective("reel", ledger.upgrade_level("reel"),deepwater)*(1.0+0.12*progression.rank("swift_reel"))
	treasure_recovered = ledger.treasure_recovered
	if collision_region!=null:
		# The last sea is far deeper: there the same gear reaches farther.
		cable_limit*=collision_region.множник_ліски
		dive_budget*=collision_region.множник_заряду
		reel_multiplier*=collision_region.множник_підйому
	capacity_limit = maxi(1, int(rules.effective("capacity", ledger.upgrade_level("capacity"),deepwater)))+progression.rank("cargo_pack")
	dive_left = dive_budget
	surface_x = normalize_cast_x(surface_x)

var _cast_swing:=Vector2.ZERO
# Strong-flow entry and discrete chewing own separate grace windows.
var _current_hazard_inside:=false
var _current_hazard_after:=0.0
var _fish_hazard_after:=0.0
const CURRENT_HAZARD_ENTER:=56.0
const CURRENT_HAZARD_EXIT:=34.0
const CURRENT_DROP_RATIO:=.70
const FISH_DROP_RATIO:=.30

## Only unbanked, physically attached ordinary cargo is touched.
## Drop outermost pieces first; the last retained piece gives a player a
## meaningful reason to reel home. A single-item haul can still be lost.
func _drop_hazard_cargo(ratio:float,flow:float)->int:
	var valuables:int=expedition.droppable_count() if is_hunting_region() else 0
	var held:=carry.size()+valuables
	if mode!=DIVING or hook.y<SURFACE or held==0:return 0
	var count:=clampi(roundi(float(held)*ratio),1,maxi(1,held-1))
	var removed:=0
	var slot:=carry.size()-1
	# The latest catch hangs outermost and goes first, special or not.
	while removed<count:
		var special:int=expedition.droppable() if valuables>0 else -1
		if special>=0 and (slot<0 or special_cargo[special].caught_at>=float(caught_at.get(carry[slot],0.0))):
			expedition.drop_find(special,flow)
			removed+=1
			continue
		if slot<0:break
		var id:int=carry[slot]
		var at:Vector2=renderer._attachment(id,slot)
		if water.release_hazard(id,at,flow):
			carry.remove_at(slot)
			caught_from.erase(id)
			caught_at.erase(id)
			removed+=1
		slot-=1
	return removed

func _update_current_hazard(flow:float)->void:
	if mode!=DIVING or hook.y<SURFACE:
		_current_hazard_inside=false
		return
	var magnitude:=absf(flow)
	if magnitude<=CURRENT_HAZARD_EXIT:
		_current_hazard_inside=false
		return
	if _current_hazard_inside or magnitude<CURRENT_HAZARD_ENTER:return
	_current_hazard_inside=true
	# A biting fish has already taken its share: one attack never costs more.
	if renderer.line_hunters.holding():return
	if phase<_current_hazard_after:return
	_current_hazard_after=phase+1.35
	if _drop_hazard_cargo(CURRENT_DROP_RATIO,flow)>0:
		sfx.cue("line_limit")

func fish_drop_cargo()->int:
	if mode!=DIVING or hook.y<SURFACE or phase<_fish_hazard_after:return 0
	_fish_hazard_after=phase+.75
	return _drop_hazard_cargo(FISH_DROP_RATIO,water.current_field.flow_at(hook))


func _begin_cast(x: float) -> void:
	if ButtonFeedback.has_pending_activation(): return
	if _treasure_modal() or _treasure_pending() or dialogue.visible or mode != SURFACE_AIM or dock_panel_open() or x<min_cast_x() or x>max_cast_x():
		return
	if _boat_turning():
		# The crane is still swinging: cast as soon as the hull has come round.
		surface_x = normalize_cast_x(x)
		_cast_after_turn = true
		return
	_cast_after_turn = false
	_start_starter_slot()
	has_played = true
	_second_wind_used=false
	_assisted_dive=_dive_assisted()
	surface_x = normalize_cast_x(x)
	entry = Vector2(surface_x, SURFACE)
	_cast_swing=Vector2.ZERO
	if renderer.surface_view.uses_boat_3d():
		# Leave from where the hanging magnet actually is.
		_cast_swing=renderer.surface_view.boat_3d.magnet_swing()
	hook = home_anchor+_cast_swing
	vel = Vector2.ZERO
	carry.clear()
	treasure_attached = false
	caught_at.clear()
	caught_from.clear()
	trail.clear()
	cast_duration = tuning.cast_base_seconds+absf(surface_x-home_anchor.x)*tuning.cast_seconds_per_pixel
	dive_left = dive_budget
	mermaid.greeted=false
	renderer.line_hunters.begin_dive()
	expedition.begin_dive()
	_change_mode(CASTING)

func _exit_tree() -> void:
	Engine.time_scale=1.0
	# Do not create a file just for opening a fresh scene. Keep an active session
	# or restored bay, including in-flight finds, between real game launches.
	if water.active and (not uses_slot_files or slots.active_slot != SlotBook.NO_SLOT) and (has_played or not ledger.water_world.is_empty()):
		ledger.save_water_world(water.snapshot())

func _can_aim_at(screen: Vector2) -> bool:
	if dialogue.visible or _treasure_modal() or _treasure_pending(): return false
	if map_button.visible and map_button.get_global_rect().has_point(screen): return false
	if not _surface_valid(screen): return false
	for dock_panel in [inventory_ui,shop_ui,save_ui,orders_ui,album_ui]:
		if dock_panel.is_open: return false
		var button: Button = dock_panel.open_button
		if button.is_visible_in_tree() and button.get_global_rect().has_point(screen): return false
	var dock_status: Control = hud.get_node("Pier")
	# Dock is a full-canvas, mouse-transparent layout container. Only
	# painted readouts occlude the water; do not mask its empty rectangle.
	for member in dock_status.get_children():
		var readout := member as Control
		if readout and readout.is_visible_in_tree() and readout.get_global_rect().has_point(screen):
			return false
	return true

func _pointer_motion(p: Vector2) -> void:
	pointer = p
	mouse_in_window = Rect2(Vector2.ZERO, Vector2(DESIGN)).has_point(p)
	if mode == SURFACE_AIM and _can_aim_at(p):
		surface_x = normalize_cast_x(_world_point(p).x)
	elif mode == DIVING and mouse_held:
		mouse_fresh = true

func _pointer_button(p: Vector2, down: bool) -> void:
	_pointer_motion(p)
	if not down:
		mouse_held = false
		mouse_fresh = false
		return
	if mode == SURFACE_AIM and _can_aim_at(p):
		_begin_cast(normalize_cast_x(_world_point(p).x))
	elif mode == DIVING:
		mouse_held = true
		mouse_fresh = true

func _input(event: InputEvent) -> void:
	var title_active: bool = title_menu.visible
	# A slot loaded from Pause stays under the title until Resume presents
	# the region. During that period the title/save UI must remain usable.
	if voyage_in_progress or crossing.active() or in_abyss_scene() or (region_ready_pending and (not title_active or title_menu.leaving)):
		get_viewport().set_input_as_handled()
		return
	if ButtonFeedback.has_pending_activation() and event.is_pressed():
		get_viewport().set_input_as_handled()
		return
	if title_active:
		# A transition owns input until its accepted recoil/fade ends. A second
		# native press must not animate only to have the command rejected by
		# changing_page/leaving, or reach a gameplay control beneath the cover.
		# Release events still flow normally so no button or key remains held.
		if (title_menu.changing_page or title_menu.leaving) and event.is_pressed():
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo:
			var title_key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			if title_key == KEY_ESCAPE:
				title_menu.cancel()
			elif title_key == KEY_F11:
				title_menu.preferences.toggle_fullscreen()
			else:
				return
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(debug_menu) and debug_menu.visible: return
	if is_instance_valid(talent_ui) and talent_ui.is_open:
		if event is InputEventKey and event.pressed and not event.echo:
			var talent_key:Key=event.physical_keycode if event.physical_keycode!=KEY_NONE else event.keycode
			if talent_key in [KEY_ESCAPE,KEY_K]:
				if talent_key==KEY_K:talent_ui.request_toggle()
				else:talent_ui.request_close()
				get_viewport().set_input_as_handled()
		return
	# Reveal owns every key/mouse event itself, including the newly ready
	# Continue. Returning here avoids swallowing its fresh keyboard input.
	if is_instance_valid(reveal_ui) and reveal_ui.visible: return
	if _treasure_modal() or (_treasure_pending() and not dialogue.visible):
		# The active modal owns pointer input; escape only closes the chart.
		if event is InputEventKey:
			if map_ui.visible and event.pressed and not event.echo and (event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE):
				map_ui.close_map()
				get_viewport().set_input_as_handled()
			elif not map_ui.visible:
				get_viewport().set_input_as_handled()
		return
	# Mandatory dialogue accepts only a ready Continue. Other keyboard shortcuts
	# and key releases stay inside the modal; mouse clicks reach its Control.
	if dialogue.visible and event is InputEventKey:
		var dialog_key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if event.pressed and not event.echo:
			if dialog_key in [KEY_ENTER, KEY_KP_ENTER]:
				dialogue.advance(dialogue.continue_button)
		get_viewport().set_input_as_handled()
		return
	# Global shortcuts precede focused Control buttons. Never let the close key
	# also toggle fullscreen or begin a cast.
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if key==KEY_E and mode==DIVING:
		# Do not clear the user's steering/reel keys on a successful discharge.
		if not dock_panel_open() and not ButtonFeedback.has_pending_activation():
			renderer.line_hunters.try_shock()
		get_viewport().set_input_as_handled()
		return
	if key in [KEY_Q,KEY_F] and mode==DIVING and is_hunting_region():
		if key==KEY_Q: expedition.throw_bait()
		else: expedition.toggle_lantern()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ESCAPE and save_ui.is_open and save_ui.confirm_open:
		save_ui.close_confirmation()
	elif key == KEY_ESCAPE and save_ui.is_open:
		save_ui.set_open(false)
	elif key==KEY_K and can_open_talents():
		talent_ui.request_open()
	elif key == KEY_U and mode == SURFACE_AIM:
		if tutorial_allows_panel(shop_ui): shop_ui.set_open(not shop_ui.is_open)
	elif key == KEY_ESCAPE and shop_ui.is_open:
		shop_ui.go_back_or_close()
	elif key == KEY_I and mode == SURFACE_AIM:
		if tutorial_allows_panel(inventory_ui): inventory_ui.set_open(not inventory_ui.is_open)
	elif key == KEY_O and mode == SURFACE_AIM:
		if tutorial_allows_panel(orders_ui): orders_ui.set_open(not orders_ui.is_open)
	elif key == KEY_ESCAPE and orders_ui.is_open:
		orders_ui.set_open(false)
	elif key == KEY_L and mode == SURFACE_AIM and is_ocean_region():
		if tutorial_allows_panel(album_ui): album_ui.set_open(not album_ui.is_open)
	elif key == KEY_ESCAPE and album_ui.is_open:
		album_ui.set_open(false)
	elif key == KEY_ESCAPE and inventory_ui.is_open:
		inventory_ui.set_open(false)
	elif key == KEY_M:
		sfx.set_muted(not sfx.muted)
	elif key == KEY_ESCAPE:
		sfx.cue("shop_click")
		open_menu(true)
	elif key in [KEY_F11, KEY_ESCAPE]:
		_handle_window_key(key)
	else:
		return
	_clear_steering()
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if voyage_in_progress or region_ready_pending or ButtonFeedback.has_pending_activation(): return
	if _treasure_modal() or _treasure_pending() or debug_menu.visible or dialogue.visible or title_menu.visible or dock_panel_open():
		return
	if event is InputEventMouseMotion:
		_pointer_motion(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer_button(event.position, event.pressed)
	elif event is InputEventScreenTouch and event.index == 0:
		_pointer_button(event.position, event.pressed)
	elif event is InputEventScreenDrag and event.index == 0:
		_pointer_motion(event.position)
	elif event is InputEventKey:
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if key in [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]:
			pressed[key] = event.pressed
			if event.pressed:
				mouse_fresh = false
				if mode == SURFACE_AIM and not is_ocean_region():
					var direction: float = -1.0 if key in [KEY_A, KEY_LEFT] else 1.0
					var target_x:=surface_x+tuning.keyboard_cast_step*direction
					if is_ocean_region() and target_x>=vessel_left_edge-5.0 and target_x<=vessel_right_edge+5.0:
						target_x=vessel_left_edge-6.0 if direction<0.0 else vessel_right_edge+6.0
					surface_x = normalize_cast_x(target_x)
		elif key in [KEY_SPACE, KEY_W] and not event.echo:
			if key == KEY_W: w_down = event.pressed
			else: space_down = event.pressed
			if not (space_down or w_down):
				lift_armed = true
				lifting = false
				sfx.set_reeling(false)
			elif not event.pressed:
				pass # The other reel key is still held.
			elif mode == SURFACE_AIM:
				if key == KEY_SPACE: _begin_cast(surface_x)
			elif mode == DIVING and lift_armed and not lifting:
				lifting = true
				sfx.cue("reel")
				sfx.set_reeling(true)

func _reel_key_pressed() -> bool:
	return Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_W)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN and not _reel_key_pressed():
		# The operating system may deliver the release to a different foreground window.
		# A genuinely fresh press is immediately usable again; a still-held key is not.
		lift_armed = true
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_clear_steering()
		space_down = false
		w_down = false
		lifting = false
		if is_instance_valid(sfx): sfx.set_reeling(false)
		lift_armed = false

func _steering_axis() -> float:
	var right: bool = pressed.get(KEY_D, false) or pressed.get(KEY_RIGHT, false)
	var left: bool = pressed.get(KEY_A, false) or pressed.get(KEY_LEFT, false)
	if left or right:
		mouse_fresh = false
		return float(int(right)-int(left))
	if mouse_held and mouse_fresh and mouse_in_window:
		var distance := _world_point(pointer).x-hook.x
		var strength := clampf((absf(distance)-tuning.mouse_dead_zone)/tuning.full_steer_distance, 0, 1)
		return signf(distance)*strength
	return 0.0

## Resolve the contact on the inward normal, not an X wall. Substeps
## keep fast motion from tunnelling across short ledges; the radial rope
## and solid contact are alternated to a shared feasible position.
func _cliff_slide(point:Vector2, radius:float) -> Vector2:
	var p:=point
	for pass_index in range(3):
		var span:=ocean_water_span(p.y,radius)
		var left:=p.x<span.x
		if not left and p.x<=span.y: return p
		var near:=ocean_water_span(p.y-2.0,radius)
		var far:=ocean_water_span(p.y+2.0,radius)
		var slope:float=(far.x-near.x)/4.0 if left else (far.y-near.y)/4.0
		var normal:=Vector2(1.0,-slope).normalized() if left else Vector2(-1.0,slope).normalized()
		var penetration:float=(span.x-p.x) if left else (p.x-span.y)
		p+=normal*(penetration*absf(normal.x)+0.015)
		vel-=normal*minf(0.0,vel.dot(normal))
	var final_span:=ocean_water_span(p.y,radius)
	p.x=clampf(p.x,final_span.x,final_span.y)
	return p

## The same contact inside a mountain: the nearest place where the magnet fits.
func _passage_slide(next:Vector2, from:Vector2, radius:float) -> Vector2:
	var maze=cave_line.labyrinth
	if maze.holds(next,radius) or collision_region.contains_water(next,radius): return next
	if not maze.holds(from,radius-.05): return next
	var at: Vector2=maze.project(next,radius)
	var normal:=(at-next).normalized()
	vel-=normal*minf(0.0,vel.dot(normal))
	return at

func _ocean_bound(candidate:Vector2) -> Vector2:
	var limit:=paid_line_limit()
	var maze=cave_line.labyrinth
	if maze!=null and (hook.y<SURFACE or not maze.near(hook)): maze=null
	var radius:=tuning.puck_radius
	var start:=hook
	var motion:=candidate-start
	var steps:=maxi(1,ceili(motion.length()/3.0))
	# Same water/above-water minimum as Brasswater; retain ocean cliffs.
	var min_y:float=minf(home_anchor.y,SURFACE) if lifting or start.y<SURFACE else SURFACE
	# Above every point of the bed the floor clamps below cannot act.
	var open_y:float=collision_region.shallowest_floor()-maxf(radius,tuning.floor_clearance)-2.0
	var p:=start
	for step in range(steps):
		var next:=p+motion/float(steps)
		for attempt in range(4):
			var offset:=next-pulley_anchor
			if offset.length_squared()>limit*limit:
				var n:=offset.normalized()
				next=pulley_anchor+n*limit
				vel-=n*maxf(0.0,vel.dot(n))
			if maze!=null:
				next=_passage_slide(next,p,radius)
				if maze.holds(next,radius-.02): continue
			if next.y>=SURFACE: next=_cliff_slide(next,radius)
			var before_y:=next.y
			next.y=maxf(next.y,min_y) if next.y<open_y else clampf(next.y,min_y,maxf(min_y,floor_for_magnet(next.x)))
			if not lifting and ((before_y<next.y and vel.y<0.0) or (before_y>next.y and vel.y>0.0)):
				vel.y=0.0
		# A steep ledge and taut cable can impose competing projections.
		# Accept only a point satisfying both, preserving the last legal substep.
		var safe_span := ocean_water_span(next.y, radius)
		var in_water := next.y < SURFACE or (next.x >= safe_span.x - 0.02 and next.x <= safe_span.y + 0.02)
		var on_line := next.distance_to(pulley_anchor) <= limit + 0.05
		if on_line and maze!=null and maze.holds(next,radius-.05): p = next
		elif in_water and on_line and (next.y < open_y or next.y <= floor_for_magnet(next.x) + 0.02):
			p = next
	return p

func _bound(candidate: Vector2) -> Vector2:
	if collision_region!=null: return _ocean_bound(candidate)
	var location := candidate
	# The continuous line is anchored at the crane, never at the splash point.
	var limit := paid_line_limit()
	var radial := location-pulley_anchor
	if radial.length_squared()>limit*limit:
		var normal := radial.normalized()
		location=pulley_anchor+normal*limit
		vel-=normal*maxf(0.0,vel.dot(normal))
	var above_water := location.y< SURFACE and (lifting or hook.y< SURFACE)
	var left: float = minf(home_anchor.x,tuning.left_water_limit) if above_water else tuning.left_water_limit
	# Above the shore lip a released magnet must drift back to water before sinking,
	# rather than jump horizontally or fall through the dock.
	if not lifting and hook.x<tuning.left_water_limit:
		left=minf(hook.x,left)
	# Remove only velocity pointing into a physical boundary. The tangent
	# from the rope projection is valid motion and must not be discarded.
	var unclamped_x := location.x
	location.x=clampf(location.x,left,world_dimensions.x-tuning.right_edge_padding)
	if not lifting and ((unclamped_x<location.x and vel.x<0.0) or (unclamped_x>location.x and vel.x>0.0)):
		vel.x=0.0
	var checked_depth := minf(hook.y,location.y) if lifting and vel.y<0.0 else hook.y
	if location.y>=SURFACE and floor_for_magnet(location.x)<minf(checked_depth,location.y)-SLOPE_TOLERANCE:
		location.x=hook.x
		if not lifting: vel.x=0.0
	var max_y := downward_ceiling_at(location.x)
	if location.x<tuning.left_water_limit:
		max_y=minf(max_y,SURFACE-.1)
	var min_y: float = minf(home_anchor.y,SURFACE) if lifting or hook.y<SURFACE else SURFACE
	var unclamped_y := location.y
	location.y=clampf(location.y,min_y,maxf(min_y,max_y))
	if not lifting and ((unclamped_y<location.y and vel.y<0.0) or (unclamped_y>location.y and vel.y>0.0)):
		vel.y=0.0
	# Terrain response can restore X after a radial projection. Reapply
	# the physical circle before publishing the final position.
	var corrected := location-pulley_anchor
	if corrected.length_squared()>limit*limit:
		var normal := corrected.normalized()
		location=pulley_anchor+normal*limit
		vel-=normal*maxf(0.0,vel.dot(normal))
	return location

func _emit_water_exit(from: Vector2, to: Vector2) -> void:
	if from.y>=SURFACE and to.y<SURFACE:
		var fraction := clampf((SURFACE-from.y)/(to.y-from.y),0.0,1.0)
		splash_pos = from.lerp(to,fraction)
		splash_time = tuning.splash_seconds
		sfx.cue("water_exit")

## Only predators end a dive this way; a timeout or a manual snap never does.
func line_bitten_through() -> void:
	if mode!=DIVING: return
	_line_bitten_through=progression.defense_story==Progression.DefenseStory.LOCKED
	_snap()

func _snap() -> void:
	if mode != DIVING:
		return
	dive_left = 0
	abort_from = hook
	last_safe_cam = camera_offset
	for slot in range(carry.size()):
		water.release(carry[slot], renderer._attachment(carry[slot], slot))
	carry.clear()
	# The unique heavy chest settles back on its original seabed ledge.
	treasure_attached = false
	expedition.lose_cargo()
	trail.clear()
	sfx.cue("snap")
	_change_mode(SNAPPED)

func _finish(landed: bool) -> void:
	if landed:
		var cargo_types: Array[int] = []
		for spawn in carry:
			# Receipt belongs to the item actually caught; landing immediately
			# rerolls the stable water slot for its next randomized find.
			var kind: int=water.kind(spawn)
			if water.land(spawn):
				cargo_types.append(kind)
		var secured_chest := treasure_attached and can_recover_treasure()
		if secured_chest: treasure_landing_from=treasure_pose()
		var valuables: int=special_cargo.size()
		if not cargo_types.is_empty() or secured_chest or valuables>0:
			ledger.water_world = water.snapshot()
			var stock_before: int = ledger.total_quantity()
			var previous_xp:=progression.total_xp
			var previous_rank:=progression.level
			var haul: Dictionary={}
			if is_hunting_region():
				haul=expedition.bank(cargo_types,sale_prices())
				if not _assisted_dive: progression.award_xp(int(haul.count)*expedition.налаштування.досвід_за_цінність)
			# The parts belong to the same save as the catch they came up with.
			for part: int in haul.get("parts",[]):
				if compass_story.raise_part(part): expedition.part_banked(part)
			var pearl_landed: bool=haul.get("pearl",false) and mermaid_story.bring_aboard()
			if pearl_landed or not haul.get("parts",[]).is_empty(): ledger.water_world=water.snapshot()
			ledger.land(cargo_types, secured_chest,not _assisted_dive)
			if cargo_types.is_empty() and valuables>0: ledger.commit()
			# The story starts only from a trophy that is really on disk.
			if haul.get("tooth",false) and not ledger.persistence_blocked: boss_trophy_raised.emit.call_deferred()
			expedition.refresh_trophies()
			if progression.total_xp>previous_xp:
				catch_progressed.emit(progression.total_xp-previous_xp,progression.level-previous_rank)
			progression_changed.emit()
			treasure_recovered = ledger.treasure_recovered
			if secured_chest:
				treasure_banked_at = phase
			landed_count = ledger.total_quantity()-stock_before
			if landed_count>0:
				stock_pop_left = tuning.stock_pop_seconds
			if landed_count>0 or secured_chest or valuables>0:
				sfx.cue("deposit")
	hook = home_anchor
	vel = Vector2.ZERO
	# Direct physical docking leaves the camera free to settle gently at the shore.
	if not landed: camera_offset = surface_camera_offset()
	carry.clear()
	special_cargo.clear()
	treasure_attached = false
	caught_from.clear()
	caught_at.clear()
	trail.clear()
	_change_mode(SURFACE_AIM)
	if _line_bitten_through:
		_line_bitten_through=false
		ledger.advance_defense_story(Progression.DefenseStory.DIALOGUE,0,water.snapshot())
	call_deferred("_tutorial_check")

## The UI and both sale paths consume the same authoritative quote.
## 64-bit prices keep a doubled custom 32-bit price exact instead of wrapping.
func sale_prices() -> PackedInt64Array:
	var quoted := PackedInt64Array()
	var multiplier := maxi(1, int(rules.effective("value", ledger.upgrade_level("value"))))
	for id in range(tuning.item_prices.size()):
		var base_price:int=tuning.item_prices[id]
		quoted.append(int(base_price)*multiplier+progression.sale_bonus(id,base_price))
	return quoted

func can_sell_item(kind: int) -> bool:
	if not tutorial_allows_panel(inventory_ui) or mode!=SURFACE_AIM or not inventory_ui.is_open or kind<0 or kind>=tuning.item_prices.size():
		return false
	var price:int=sale_prices()[kind]
	return ledger.inventory[kind]>0 and price>0 and price<=CatchLedger.MAX_EXACT_INTEGER-ledger.coins

func can_sell_all_items() -> bool:
	return tutorial_allows_panel(inventory_ui) and mode==SURFACE_AIM and inventory_ui.is_open and ledger.all_sale_value(sale_prices())>0

func sell_item(kind: int, refresh_ui: bool=true, audible_ui: bool=true) -> bool:
	if not can_sell_item(kind): return false
	var current_display := wallet_shown()
	var unit_price: int = sale_prices()[kind]
	ledger.water_world = water.snapshot()
	if not ledger.sell_one(kind, unit_price):
		return false
	_record_sale(current_display, unit_price, refresh_ui, audible_ui)
	return true

func sell_all_items(refresh_ui: bool=true, audible_ui: bool=true) -> bool:
	if not can_sell_all_items(): return false
	var displayed := wallet_shown()
	ledger.water_world = water.snapshot()
	var gained := ledger.sell_all(sale_prices())
	if gained <= 0:
		return false
	_record_sale(displayed, gained, refresh_ui, audible_ui)
	return true

## Category sales share the same ledger, wallet animation, save and tutorial event.
func can_sell_category(ids:Array[int]) -> bool:
	return tutorial_allows_panel(inventory_ui) and mode==SURFACE_AIM and inventory_ui.is_open and ledger.category_sale_value(sale_prices(),ids)>0

func sell_category_items(ids:Array[int],refresh_ui:bool=true,audible_ui:bool=true) -> bool:
	if not can_sell_category(ids):return false
	var displayed:=wallet_shown()
	ledger.water_world=water.snapshot()
	var gained:=ledger.sell_category(sale_prices(),ids)
	if gained<=0:return false
	_record_sale(displayed,gained,refresh_ui,audible_ui)
	return true

func _record_sale(previous: int, gain: int, refresh_ui: bool=true, audible_ui: bool=true) -> void:
	wallet_from = previous
	wallet_to = ledger.coins
	wallet_gain = gain
	wallet_age = 0.0
	sfx.cue("sale",audible_ui)
	if refresh_ui: inventory_ui.refresh()
	hud.refresh()
	call_deferred("_tutorial_check")

## Sale prices, followed by those of the open sea finds.
func order_prices() -> PackedInt64Array:
	var prices:=sale_prices()
	for index in range(expedition.Log.OPEN_SEA.size()): prices.append(expedition.find_price(index))
	return prices

func order_reward(index: int) -> int:
	return налаштування_замовлень.coins_for(ledger.orders.board[index],order_prices())

func order_xp(index: int) -> int:
	return налаштування_замовлень.xp_for(ledger.orders.board[index])

func can_fill_order(index: int) -> bool:
	return tutorial_allows_panel(orders_ui) and mode==SURFACE_AIM and orders_ui.is_open and not ledger.persistence_blocked and ledger.orders.can_fill(index,ledger.order_stock())

func fill_order(index: int, refresh_ui: bool=true, audible_ui: bool=true) -> bool:
	if not can_fill_order(index): return false
	var displayed:=wallet_shown()
	var reward:=order_reward(index)
	ledger.orders.places=expedition.places_in_reach()
	var previous_xp:=progression.total_xp
	var previous_rank:=progression.level
	if not ledger.fill_order(index,reward,order_xp(index),налаштування_замовлень,water.snapshot()): return false
	_record_sale(displayed,reward,false,audible_ui)
	if progression.total_xp>previous_xp:
		catch_progressed.emit(progression.total_xp-previous_xp,progression.level-previous_rank)
	progression_changed.emit()
	if refresh_ui: orders_ui.refresh()
	return true

func can_use_log() -> bool:
	return tutorial_allows_panel(album_ui) and mode==SURFACE_AIM and album_ui.is_open and not ledger.persistence_blocked

func collect_purse() -> bool:
	if not can_use_log(): return false
	var displayed:=wallet_shown()
	var gained:=ledger.collect_purse(water.snapshot())
	if gained<=0: return false
	_record_sale(displayed,gained,false)
	return true

func claim_set(set_id: String) -> bool:
	if not can_use_log(): return false
	var displayed:=wallet_shown()
	var before:=ledger.coins
	if not ledger.claim_set(set_id,water.snapshot()): return false
	_record_sale(displayed,ledger.coins-before,false)
	expedition.refresh_trophies()
	return true

func can_buy_upgrade(upgrade_id: String) -> bool:
	return tutorial_allows_panel(shop_ui) and mode==SURFACE_AIM and shop_ui.can_buy_selected(upgrade_id) and ledger.can_buy(upgrade_id,rules)

func buy_upgrade(upgrade_id: String, refresh_ui: bool=true, audible_ui: bool=true) -> bool:
	if not can_buy_upgrade(upgrade_id): return false
	var displayed := wallet_shown()
	ledger.water_world = water.snapshot()
	if not ledger.buy(upgrade_id, rules):
		return false
	wallet_from = displayed
	wallet_to = ledger.coins
	wallet_gain = 0  # Spending must never produce the positive sale-credit animation.
	wallet_age = 0.0
	_sync_outfit()
	sfx.cue("purchase",audible_ui)
	if refresh_ui: shop_ui.refresh()
	hud.refresh()
	call_deferred("_tutorial_check")
	return true

## The chest is held by silt and heavier forged hoops. Only the final
## configured reinforcement safely breaks it free; the magnet itself
## may approach at lower levels, without any invisible collision wall.
func can_recover_treasure() -> bool:
	return not is_ocean_region() and ledger.upgrade_level("line") >= rules.cap("line") and not ledger.treasure_recovered

func chest_locked_nearby() -> bool:
	return not is_ocean_region() and mode==DIVING and not treasure_attached and not treasure_recovered and not can_recover_treasure() and hook.distance_to(treasure_anchor())<=налаштування_скрині.радіус_підбирання

func _collect_treasure() -> void:
	if treasure_attached or treasure_recovered or not can_recover_treasure() or cargo_count()>=capacity_limit:
		return
	if hook.distance_to(treasure_anchor())>налаштування_скрині.радіус_підбирання:
		return
	treasure_attached=true
	treasure_attach_time=phase
	pickup_pos=treasure_anchor()
	pickup_time=tuning.pickup_seconds
	sfx.cue("pickup")

const HARBOR_PICKUP_MARGIN := 160.0
func _collect() -> void:
	_collect_treasure()
	if is_hunting_region(): expedition.collect()
	# Guard before taking stock or playing any feedback. Even overlapping items
	# may never exceed the capacity available at this dive.
	if cargo_count() >= capacity_limit:
		return
	var reach := pickup_radius_effective()
	# Legal ocean loose anchors reserve visual drift and rock/decor clearance;
	# the harbour bed may lift a drifting find further, so its margin is wider.
	# Broad-phase only for LOOSE; exact position still owns every pickup.
	var nearby := reach+(48.0 if is_ocean_region() else HARBOR_PICKUP_MARGIN)
	var stock := water.sites
	for spawn in range(tuning.spawn_kinds.size()):
		var site := stock[spawn]
		if absf(site.anchor.y-hook.y)>nearby or site.stage!=WaterStock.Stage.LOOSE or hook.distance_to(site.anchor)>nearby:
			continue
		if cargo_count() >= capacity_limit:
			break
		var position_world := _item_pos(spawn)
		if hook.distance_to(position_world)>reach:
			continue
		if not water.take(spawn):
			continue
		carry.append(spawn)
		caught_from[spawn] = position_world
		caught_at[spawn] = phase
		pickup_pos = position_world
		pickup_time = tuning.pickup_seconds
		sfx.cue("pickup")

func _follow(position_world: Vector2) -> Vector2:
	return Vector2(clampf(position_world.x-VIEW.x*.5, 0, world_dimensions.x-VIEW.x),
		clampf(position_world.y-VIEW.y*tuning.camera_height_fraction, SURFACE+SURFACE_CAMERA_MARGIN, world_dimensions.y-VIEW.y))

func _track_magnet(previous: Vector2, dt: float) -> void:
	if dt <= 0.0:
		return
	# Measure actual travel after bed/cable constraints. A blocked pull must not shake the camera.
	var arrived_velocity := (hook - previous) / dt
	var lead_target := (arrived_velocity * tuning.випередження_камери).limit_length(tuning.межа_випередження)
	var response := 1.0 - exp(-tuning.camera_follow_response * dt)
	_camera_lead = _camera_lead.lerp(lead_target, response)
	var focus := _follow(hook + _camera_lead)
	focus.y = lerpf(-sky_room(),focus.y,smoothstep(SURFACE-8.0,SURFACE+100.0,hook.y))
	var margin := Vector2(tuning.вільна_зона_по_горизонталі, tuning.вільна_зона_по_вертикалі)
	# Small corrections happen inside the frame instead of moving the whole bay.
	var nearest_edge := camera_offset.clamp(focus-margin, focus+margin)
	camera_offset = camera_offset.lerp(nearest_edge, response)

func _process(delta: float) -> void:
	if voyage_in_progress or region_ready_pending:return
	# Behind the lighthouse nothing of the sea is seen or moves.
	if _finale!=null: return
	_step(delta)
	_tutorial_check()
	# The listener enters/exits with the player camera, not the instant the game mode changes.
	# Still submerged during a snap? Keep the mix wet until the view actually comes back.
	var camera_wet := smoothstep(0.0, SURFACE + SURFACE_CAMERA_MARGIN, camera_offset.y)
	var magnet_wet := smoothstep(0.0, maxf(1.0, глибина_повного_звучання), hook.y - SURFACE)
	sfx.set_submersion(camera_wet * lerpf(1.0-частка_глибини_магніту, 1.0, magnet_wet))
	# Fractional GPU translation is cheap and never changes the art's nearest-pixel filtering.
	renderer.place_camera()
	# The camera glides every frame. The 3D boat, its magnet and cable must
	# glide with it; a fixed 60 Hz pose beats against the display and shakes.
	var smooth_vessel:bool=_smooth_rig()
	if smooth_vessel:
		if is_ocean_region(): renderer.present_vessel()
		rig.present(self)
	render_timer += delta
	_rig_timer += delta
	var water_step := 1.0 / renderer.частота_малювання
	if render_timer >= water_step:
		render_timer = fmod(render_timer, water_step)
		_rig_timer = 0.0
		_draw_frame()
	elif _rig_timer >= 1.0 / RIG_PRESENTATION_HZ:
		_rig_timer = fmod(_rig_timer, 1.0 / RIG_PRESENTATION_HZ)
		if mode != SURFACE_AIM or is_ocean_region():renderer.present_motion(not smooth_vessel)
		if not smooth_vessel: rig.present(self)
		hud.refresh()

func _draw_frame() -> void:
	_refresh_map_button()
	renderer.render_frame()
	if not _smooth_rig() or not is_processing(): rig.present(self)
	hud.refresh()

## 3D scenes move on every display frame, so the magnet and cable do too.
func _smooth_rig() -> bool:
	return renderer.surface_view.uses_boat_3d() if is_ocean_region() else renderer.lively_bay()

func _step(delta: float) -> void:
	if (_treasure_modal() and not (crossing.moving() and not voyage_in_progress)) or debug_menu.visible or delta <= 0:
		return
	var steps := clampi(ceili(delta*SIMULATION_HZ), 1, MAX_SUBSTEPS)
	for i in range(steps):
		_advance(delta/steps)
	if mode == DIVING:
		# A starter dive lasts only six seconds. Leave the first two thirds quiet.
		var warning_seconds := minf(tuning.timer_urgent_seconds, dive_budget / 3.0)
		var low_time := not debug_time_enabled() and dive_left <= warning_seconds * _charge_drain()
		var wreck := is_hunting_region()
		sfx.update_dive(wreck and expedition.rival()!=null, low_time, renderer.line_hunters.integrity if wreck else 1.0, expedition.duel_score())

func _advance(dt: float) -> void:
	var previous := hook
	if mermaid.talking and mode==DIVING:
		phase+=dt
		_update_voyage_anchor()
		expedition.idle(dt)
		rig.thread_labyrinth(self)
		sfx.set_reeling(false)
		return
	if in_abyss_scene():
		phase+=dt
		_update_voyage_anchor()
		expedition.abyss.scene.advance(dt)
		expedition.idle(dt)
		expedition.abyss.tick(dt,0.0)
		voyage_overlay.dim(expedition.abyss.scene.darkness())
		_present_abyss_scene()
		sfx.set_reeling(false)
		return
	water.tick(dt, spawn_rate)
	phase += dt
	var boat_delta:=_advance_surface_boat(dt)
	var crane_was:=crane_side()
	_update_voyage_anchor()
	if mode==SURFACE_AIM and is_ocean_region() and not _cast_after_turn and crane_side()!=crane_was and signf(surface_x-(vessel_left_edge+vessel_right_edge)*.5)==crane_was:
		# The aim goes round to the other side together with the crane.
		surface_x=normalize_cast_x(vessel_left_edge+vessel_right_edge-surface_x)
	if absf(boat_delta)>0.0:
		surface_x=normalize_cast_x(surface_x+boat_delta)
		aim_marker_x+=boat_delta
	clock += dt
	wallet_age += dt
	stock_pop_left = maxf(0, stock_pop_left-dt)
	splash_time = maxf(0, splash_time-dt)
	pickup_time = maxf(0, pickup_time-dt)
	match mode:
		SURFACE_AIM:
			camera_offset = camera_offset.lerp(surface_camera_offset(),1.0-exp(-tuning.camera_return_response*dt))
			if camera_offset.distance_squared_to(surface_camera_offset())<.0225: camera_offset=surface_camera_offset()
			aim_marker_x = surface_x if tuning.плавність_мітки_закидання <= 0.0 else lerpf(aim_marker_x, surface_x, 1.0-exp(-tuning.плавність_мітки_закидання*dt))
			# The hanging magnet is a pendulum stirred by the boat itself.
			if is_ocean_region():
				hook=home_anchor+renderer.surface_view.boat_3d.magnet_swing()
				if _cast_after_turn and not _boat_turning():
					_cast_after_turn=false
					_begin_cast(normalize_cast_x(surface_x))
			else:
				hook=home_anchor+Vector2(sin(phase*1.48)*1.2,sin(phase*2.2)*.5)
			if crossing.moving(): _advance_crossing(dt)
		CASTING:
			_update_cast()
		DESCENDING:
			_update_entry()
		DIVING:
			_update_dive(dt)
		SNAPPED:
			_update_break()
	if is_hunting_region():
		renderer.line_hunters.tick(dt,_steer_axis_now if mode==DIVING else 0.0)
		expedition.tick(dt,_steer_axis_now if mode==DIVING else 0.0)
	sfx.set_storm(expedition.storm if is_open_sea() else 0.0)
	sfx.set_song(mermaid.song())
	sfx.set_reeling(mode == DIVING and lifting)
	if mermaid.wants_to_talk(): _meet_mermaid()
	_update_tow_animation(previous, dt)

func _update_cast() -> void:
	var elapsed := clampf(clock/cast_duration, 0, 1)
	var windup := tuning.cast_windup_fraction
	if elapsed<windup:
		hook = home_anchor+CAST_WINDUP*sin(PI*.5*elapsed/windup)
	else:
		var flight := (elapsed-windup)/(1.0-windup)
		var height := tuning.cast_arc_height+absf(entry.x-home_anchor.x)*tuning.cast_arc_per_pixel
		hook = (home_anchor+CAST_WINDUP).lerp(entry, smoothstep(0, 1, flight))+Vector2.UP*height*sin(PI*flight)
	hook += _cast_swing*(1.0-smoothstep(0.0,.4,elapsed))
	if renderer.surface_view.uses_boat_3d(): renderer.surface_view.boat_3d.rest_magnet()
	if elapsed >= 1:
		hook = entry
		splash_pos = entry
		splash_time = tuning.splash_seconds
		sfx.cue("water_entry")
		_change_mode(DESCENDING)

func _update_entry() -> void:
	var progress := clampf(clock/tuning.entry_seconds, 0, 1)
	var entry_depth := minf(tuning.descend_entry_depth, cable_limit)
	var arrival := entry+Vector2.DOWN*minf(entry_depth, floor_for_magnet(entry.x)-SURFACE)
	hook = entry.lerp(arrival, smoothstep(0.0, 1.0, progress))+Vector2.RIGHT*4*sin(progress*PI)
	if collision_region!=null: hook=constrain_salvage(hook,tuning.puck_radius)
	camera_offset = surface_camera_offset().lerp(_follow(arrival), smoothstep(0, 1, progress))
	if progress >= 1:
		_camera_lead = Vector2.ZERO
		vel = Vector2.ZERO
		dive_left = dive_budget
		_change_mode(DIVING)

## First physical segment contact with the bank hook's capture circle. Returns
## -1 if the integrated motion never touched the circle in this step.
func _bank_contact_fraction(from: Vector2,to: Vector2) -> float:
	var offset := from-home_anchor
	var radius: float = rig.physics.bank_contact_radius
	if offset.length_squared()<=radius*radius:
		return 0.0
	var movement := to-from
	var a := movement.length_squared()
	if a<=0.000001:
		return -1.0
	var b := 2.0*offset.dot(movement)
	var c: float = offset.length_squared()-radius*radius
	var discriminant: float = b*b-4.0*a*c
	if discriminant<0.0:
		return -1.0
	var contact := (-b-sqrt(discriminant))/(2.0*a)
	return contact if contact>=0.0 and contact<=1.0 else -1.0

func _update_dive(dt: float) -> void:
	var motion_scale := debug_speed_multiplier()
	var slice := dt / float(motion_scale)
	# Faster translation needs more contact checks, not faster charge or world time.
	for _substep in range(motion_scale):
		_integrate_dive(slice, float(motion_scale))
		if mode != DIVING:
			break

func _charge_drain() -> float:
	var drain:=1.0-0.1*progression.rank("return_reserve") if lifting else 1.0
	if deepwater_effect_active():
		drain*=1.0-clampf(deep_pressure_reduction,0.0,0.8)
	if is_ocean_region(): drain*=expedition.drain_factor()
	return drain

func _integrate_dive(dt: float, motion_scale: float) -> void:
	var unlimited:=debug_time_enabled()
	_assisted_dive=_assisted_dive or _dive_assisted()
	var drain := _charge_drain()
	if dive_left<=0.0 and not unlimited:
		if not _activate_second_wind():
			_snap()
			return
	var budget_before := dive_left
	var active_dt := dt if unlimited else minf(dt,budget_before/drain)
	if active_dt<=0.0: return
	if not unlimited: dive_left=maxf(0.0,budget_before-active_dt*drain)
	var start := hook
	var inward: Vector2 = rig.inward_rope_tangent(self)
	var distance := hook.distance_to(home_anchor)
	var steering_fade := smoothstep(rig.physics.bank_contact_radius*2.0,rig.physics.mooring_radius*5.0,distance)
	var axis := _steering_axis()
	_steer_axis_now=axis
	if not lifting and hook.x<tuning.left_water_limit: axis=maxf(axis,.65)
	var taut_outward := Vector2.ZERO
	if not lifting:
		var radial := hook-pulley_anchor
		if radial.length()>=paid_line_limit()-0.25:
			taut_outward=radial.normalized()
	var speed:=steering_speed
	if hook.y-SURFACE>cable_limit*0.5:
		speed*=1.0+0.12*progression.rank("abyss_focus")
	var cargo_drag:=1.0-0.2*progression.rank("sure_grip")
	if lifting and progression.rank("ironheart")>0: cargo_drag=0.0
	var sink_multiplier:=1.0+0.15*progression.rank("calm_descent")
	if is_ocean_region():sink_multiplier*=(1.0+maxf(0.0,deep_ballast_boost))*collision_region.множник_занурення
	var current:=water.current_field.flow_at(hook) if is_ocean_region() and hook.y>=SURFACE and not cave_line.active() else 0.0
	_update_current_hazard(current)
	vel=rig.step_motion(vel,axis,lifting,cargo_count(),active_dt,speed,tuning,inward,steering_fade,Input.is_action_pressed("sink_fast"),taut_outward,reel_multiplier*(renderer.line_hunters.reel_factor()*expedition.reel_factor() if is_ocean_region() else 1.0),cargo_drag,sink_multiplier,current)
	var proposed: Vector2 = hook+(vel+expedition.dangers.stream_at(hook))*(active_dt*motion_scale)
	hook=_bound(proposed)
	if expedition.abyss!=null and hook.y>expedition.abyss.bottom():
		hook.y=expedition.abyss.bottom()
		vel.y=minf(vel.y,0.0)
	rig.thread_labyrinth(self)
	_update_current_hazard(water.current_field.flow_at(hook) if is_ocean_region() and hook.y>=SURFACE and not cave_line.active() else 0.0)
	# The deadline remains active through the actual physical return to the
	# bank. Crossing the waterline only changes splash/audio, never inventory.
	var arrived := _bank_contact_fraction(start,hook) if lifting else -1.0
	if arrived>=0.0 and (unlimited or active_dt*arrived*drain<budget_before-0.000001):
		hook=start.lerp(hook,arrived)
		_emit_water_exit(start,hook)
		if not unlimited: dive_left=maxf(0.0,budget_before-active_dt*arrived*drain)
		_track_magnet(start,active_dt)
		_finish(true)
		return
	if lifting:
		_emit_water_exit(start,hook)
	if not unlimited and dive_left<=0.0 and not _activate_second_wind():
		_snap()
		return
	# Keep the proven shore-reel collision response unchanged. Only free
	# descent uses the new tangent-aware constraint handling.
	if lifting and collision_region==null:
		if absf(proposed.x-hook.x)>.01 and (hook.x<=minf(home_anchor.x,tuning.left_water_limit)+.01 or hook.x>=world_dimensions.x-tuning.right_edge_padding-.01 or is_equal_approx(hook.x,start.x)):
			vel.x=0.0
		if absf(proposed.y-hook.y)>.01:
			vel.y=0.0
	_track_magnet(start, active_dt)
	if hook.y>=SURFACE: _collect()

func _update_break() -> void:
	hook = abort_from+Vector2(minf(clock, 1.1)*3, minf(занурення_при_обриві, 14*clock*clock))
	if not in_labyrinth(abort_from): hook.y = minf(hook.y, floor_for_magnet(hook.x))
	if collision_region!=null: hook=constrain_salvage(hook,tuning.puck_radius)
	camera_offset = last_safe_cam.lerp(surface_camera_offset(), smoothstep(tuning.snap_hold_seconds, tuning.snap_return_seconds, clock))
	if clock >= tuning.snap_return_seconds:
		_finish(false)

func _update_tow_animation(previous: Vector2, dt: float) -> void:
	var lateral_velocity := (hook.x-previous.x)/maxf(dt, .001)
	var lean := clampf(lateral_velocity*.105, -межа_нахилу, межа_нахилу)
	tilt = lerpf(tilt, lean+sin(phase*2.5)*2, 1-exp(-згладжування_нахилу*dt))
	trail_clock += dt
	if trail_clock >= період_сліду:
		trail_clock = 0
		trail.push_front(hook)
		if trail.size()>довжина_сліду:
			trail.pop_back()

func wallet_shown() -> int:
	if wallet_to == wallet_from or wallet_age >= tuning.credit_seconds:
		return wallet_to
	var progress := clampf(wallet_age/tuning.credit_seconds, 0, 1)
	var eased := 1.0-pow(1.0-progress, SALE_EASE_POWER)
	return roundi(lerpf(float(wallet_from), float(wallet_to), eased))

func wallet_gain_pulse() -> float:
	if wallet_gain <= 0 or wallet_age >= tuning.credit_seconds:
		return 0.0
	var progress := wallet_age/tuning.credit_seconds
	return (1.0-progress)*sin(minf(1.0, progress*2.6)*PI*.86)

func _window_request(current: int, key: Key) -> int:
	var full := current == Window.MODE_FULLSCREEN or current == Window.MODE_EXCLUSIVE_FULLSCREEN
	if key == KEY_F11:
		return Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
	if key == KEY_ESCAPE and full:
		return Window.MODE_WINDOWED
	return current

func _handle_window_key(key: Key) -> void:
	if title_menu.game != null:
		if key == KEY_F11 or (key == KEY_ESCAPE and title_menu.preferences.full):
			title_menu.preferences.toggle_fullscreen()
		return
	if Engine.is_embedded_in_editor() or DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	var requested := _window_request(win.mode, key)
	if requested != win.mode:
		win.mode = requested as Window.Mode

func berth_offset(index: int) -> Vector2:
	if index < 0 or index >= renderer.berths.get_child_count():
		return Vector2.ZERO
	var marker := renderer.berths.get_child(index) as Marker2D
	var base: Vector2 = marker.get_meta("_authored_berth_position",Vector2.ZERO)
	return renderer.to_local(marker.global_position)-base

## Slots are a dock service. The current ledger remains the only owner of financial
## mutations. UI and inputs cannot silently bank cargo, clone a dive, or target slot #4.
func _open_progress(wait_for_selection := false) -> void:
	uses_slot_files = save_path in [NORMAL_SAVE,""] or not slot_directory_override.is_empty()
	if not uses_slot_files:
		slots.setup("","")
		ledger.setup(save_path)
		return
	var directory := slot_directory_override
	if directory.is_empty() and save_path != "":
		directory = SlotBook.DEFAULT_DIRECTORY
	var legacy_source := save_path if not directory.is_empty() else ""
	slots.setup(directory,legacy_source)
	ledger.setup("")
	slot_error = slots.last_error
	if not wait_for_selection and slots.active_slot != SlotBook.NO_SLOT:
		var restored := slots.load_slot(slots.active_slot)
		if restored:
			ledger = restored
		else:
			slot_error = slots.last_error

func _start_starter_slot() -> void:
	if not uses_slot_files or _tried_starter_slot or not slots.first_run or slots.active_slot != SlotBook.NO_SLOT:
		return
	_tried_starter_slot = true
	# First cast (not merely opening Godot) starts an autosave. Manual delete
	# leaves a durable tombstone: neither this code nor migration revives that run.
	var bound := slots.save_slot(0,ledger,water.snapshot())
	if bound:
		ledger = bound
	else:
		slot_error = slots.last_error

func slot_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for index in range(SlotBook.SLOT_COUNT):
		var info := slots.slot_info(index)
		var active := index == slots.active_slot
		var state: String = info.status
		if state == "ready":
			state = "active" if active else "saved"
		elif state not in ["empty","active","saved"]:
			state = "damaged"
		rows.append({"index":index,"state":state,"status":info.status,"active":active,"coins":info.coins,
			"stock":info.total_quantity,"revision":info.revision,"modified":info.modified,"label":"Slot %d" % (index+1)})
	return rows

func _checkpoint_leaving_slot() -> bool:
	if slots.active_slot == SlotBook.NO_SLOT:
		return true
	# Do not throw away a newer run silently if another window changed the file.
	ledger.save_water_world(water.snapshot())
	if ledger.persistence_blocked:
		slot_error = ledger.last_error
		return false
	return true

func _enter_saved_run(next_ledger: CatchLedger) -> void:
	if is_instance_valid(talent_ui): talent_ui.set_open(false,false)
	_second_wind_used=false
	_assisted_dive=false
	_slot_ready_epoch+=1
	region_ready_pending=true
	if is_instance_valid(map_ui) and map_ui.visible: map_ui.close_map(false,false)
	if is_instance_valid(reveal_ui) and reveal_ui.visible: reveal_ui.reset_reveal()
	# Loading another voyage restores its dock, even if the previous
	# session was paused mid-dive. Never inherit the old dive phase.
	mode = SURFACE_AIM
	_reset_debug_session()
	ledger = next_ledger
	progression_changed.emit()
	var restored_stock:=_restore_region_from_save(ledger.water_world)
	water = WaterStock.new()
	water.bind(self,restored_stock)
	phase = water.elapsed
	_update_voyage_anchor()
	has_played = false
	_tried_starter_slot = true
	hook = home_anchor
	vel = Vector2.ZERO
	surface_x = default_cast_x()
	aim_marker_x = surface_x
	entry = Vector2(surface_x,SURFACE)
	camera_offset = surface_camera_offset()
	clock = 0
	tilt = 0
	trail_clock = 0
	splash_time = 0
	pickup_time = 0
	stock_pop_left = 0
	landed_count = 0
	carry.clear()
	expedition.reset()
	treasure_attached = false
	treasure_banked_at = -100.0
	treasure_dialogue_active=false
	boat_offer_dialogue_active=false
	defense_dialogue_active=false
	orders_dialogue_active=false
	compass_dialogue_active=false
	mermaid.talking=false
	_stop_crossing()
	_stop_abyss_scene()
	crossing.given_up=false
	_line_bitten_through=false
	trail.clear()
	caught_from.clear()
	caught_at.clear()
	space_down = false
	w_down = false
	_clear_steering()
	lift_armed = true
	lifting = false
	_sync_outfit()
	wallet_from = ledger.coins
	wallet_to = ledger.coins
	wallet_gain = 0
	wallet_age = tuning.credit_seconds
	inventory_ui.refresh()
	shop_ui.refresh()
	orders_ui.refresh()
	album_ui.refresh()
	_draw_frame()
	if not title_menu.visible:
		_finish_slot_region_ready.call_deferred(_slot_ready_epoch)

func _finish_slot_region_ready(epoch:int) -> void:
	var ready:=await prepare_region_view()
	if epoch!=_slot_ready_epoch:return
	region_ready_pending=false
	if not ready:push_warning("Slot presentation did not confirm its target frame.")
	_refresh_tutorial_view()
	_refresh_map_button()
	_draw_frame()

func request_slot(action: String,index: int,confirmed: bool=false,expected_revision: String="",audible_ui: bool=true) -> bool:
	slot_error = ""
	if not save_ui.is_open or not uses_slot_files or index<0 or index>=SlotBook.SLOT_COUNT:
		return false
	var info := slots.slot_info(index)
	var occupied: bool = info.status != "empty"
	if expected_revision != "" and expected_revision != info.revision:
		slot_error = "This slot changed. Check it again."
		return false
	var next: CatchLedger
	match action:
		"save":
			if occupied and not confirmed:
				return false
			var switching_slot:=index!=slots.active_slot
			if switching_slot and mode!=SURFACE_AIM and (debug_time_enabled() or debug_line_enabled()):
				slot_error="Return to the dock before switching slots with dive cheats."
				return false
			if switching_slot:
				# Try to checkpoint the source, but never require writing it in
				# order to rescue live progress into an independently chosen slot.
				_checkpoint_leaving_slot()
			next = slots.save_slot(index,ledger,water.snapshot(),confirmed,expected_revision)
			if next:
				ledger = next
				if switching_slot:
					_reset_debug_session()
					if mode==SURFACE_AIM: _sync_outfit()
				slot_error = ""
		"load":
			if info.status != "ready" or not confirmed:
				return false
			if index != slots.active_slot and not _checkpoint_leaving_slot():
				return false
			next = slots.load_slot(index)
			if next: _enter_saved_run(next)
		"new":
			if occupied or (slots.active_slot==SlotBook.NO_SLOT and has_played and not confirmed):
				return false
			if not _checkpoint_leaving_slot():
				return false
			next = slots.new_slot(index)
			if next: _enter_saved_run(next)
		"delete":
			var was_current := slots.active_slot == index
			if not confirmed or not slots.delete_slot(index,true,expected_revision):
				slot_error = slots.last_error
				return false
			if was_current:
				# Never let the detached ledger write the deleted slot from _exit_tree.
				var blank := CatchLedger.new()
				blank.setup("")
				_enter_saved_run(blank)
			sfx.cue("delete_done",audible_ui)
			return true
		_:
			return false
	if not next:
		slot_error = slots.last_error
		return false
	sfx.cue({"save":"save_done","load":"load_done","new":"new_done"}[action],audible_ui)
	return true

## Quest UI opens only at the dock, after the actual landing and tutorial.
func _treasure_modal() -> bool:
	return voyage_in_progress or crossing.active() or region_ready_pending or (is_instance_valid(reveal_ui) and (reveal_ui.visible or map_ui.visible)) or (is_instance_valid(talent_ui) and talent_ui.is_open)

func _treasure_pending() -> bool:
	return tutorial_enforced and tutorial_stage()==Tutorial.Stage.COMPLETE and ledger.treasure_quest in [CatchLedger.TreasureQuest.DIALOGUE,CatchLedger.TreasureQuest.OPEN_CHEST]

func _treasure_check() -> void:
	if not _treasure_pending() or _treasure_modal() or dialogue.visible:
		return
	if phase-treasure_banked_at<налаштування_скрині.час_посадки: return
	close_dock_panels()
	if ledger.treasure_quest==CatchLedger.TreasureQuest.DIALOGUE:
		var pages:=налаштування_скрині.story_pages()
		if not pages.is_empty():
			treasure_dialogue_active=true
			_open_dialogue(pages,mini(ledger.treasure_page,pages.size()-1))
			return
		ledger.advance_treasure_quest(CatchLedger.TreasureQuest.OPEN_CHEST)
	_open_treasure_reveal()

func _pause_for_treasure_modal() -> void:
	_clear_steering()
	space_down=false
	w_down = false
	lifting=false
	lift_armed=true
	mouse_in_window=false
	sfx.set_reeling(false)
	set_process(false)
	renderer.process_mode=Node.PROCESS_MODE_DISABLED
	_refresh_map_button()

func _open_treasure_reveal() -> void:
	if reveal_ui.visible: return
	_pause_for_treasure_modal()
	var destination:=map_button.get_global_transform_with_canvas()* (map_button.size*.5)
	reveal_ui.open_reveal(destination)
	_refresh_tutorial_view()

func _treasure_opened() -> void:
	if ledger.treasure_quest!=CatchLedger.TreasureQuest.OPEN_CHEST: return
	ledger.water_world=water.snapshot()
	ledger.advance_treasure_quest(CatchLedger.TreasureQuest.MAP_UNLOCKED)
	_resume_after_treasure_modal()
	# Arrival at the bottom-right becomes the actual unlocked map control.
	map_button.modulate.a=0.0
	create_tween().tween_property(map_button,"modulate:a",1.0,.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## The pearl brought the boat here and both it and the chart are gone: there is
## no way back to the other waters until part one has been told to its end.
func stranded() -> bool:
	return is_far_sea() and mermaid_story.has_crossed() and not abyss_story.told()

func _refresh_map_button() -> void:
	if not is_instance_valid(map_button): return
	map_button.visible=ledger.treasure_quest==CatchLedger.TreasureQuest.MAP_UNLOCKED and not stranded() and mode==SURFACE_AIM and not _treasure_modal() and not dialogue.visible and not title_menu.visible and not dock_panel_open() and not debug_menu.visible

func _open_world_map(origin: Button=null) -> void:
	if not map_button.visible or _treasure_modal() or dialogue.visible or mode!=SURFACE_AIM: return
	if not ButtonFeedback.begin_activation(origin): return
	sfx.cue("shop_click")
	if not await ButtonFeedback.finish_activation(origin): return
	_pause_for_treasure_modal()
	map_ui.set_current_region(current_region_id)
	map_ui.set_boat_access(boat_owned(),ledger.boat_offer==CatchLedger.BoatOffer.UNSEEN and not ledger.persistence_blocked and not is_ocean_region(),налаштування_човна.study_seconds())
	map_ui.set_open_sea_unlocked(compass_story.is_unlocked())
	map_ui.set_far_sea_unlocked(mermaid_story.has_crossed())
	map_ui.open_map()
	_refresh_tutorial_view()
	_refresh_map_button()

## Save format: the active world keeps its historical stock fields. New
## optional fields name the region and store the *other* region, without
## touching inventory, quest, prices, upgrades, or older ledger versions.
func voyage_snapshot_metadata() -> Dictionary:
	if current_region_id==REGION_HARBOR and _region_snapshots.is_empty():
		return {"compass_story":compass_story.snapshot(),"mermaid_story":mermaid_story.snapshot(),"abyss_story":abyss_story.snapshot()}
	var metadata := {"compass_story":compass_story.snapshot(),"mermaid_story":mermaid_story.snapshot(),"abyss_story":abyss_story.snapshot(),"region":current_region_id,"other_regions":_region_snapshots.duplicate(true)}
	if _wreckwater_intro_page>=0:
		metadata.wreckwater_intro_page=_wreckwater_intro_page
	return metadata

func _save_wreckwater_intro_page(page: int) -> void:
	_wreckwater_intro_page=page
	ledger.save_water_world(water.snapshot())

func _plain_region_snapshot(snapshot: Dictionary) -> Dictionary:
	var plain:=snapshot.duplicate(true)
	plain.erase("region")
	plain.erase("other_regions")
	plain.erase("cave_story")
	plain.erase("compass_story")
	plain.erase("mermaid_story")
	plain.erase("abyss_story")
	plain.erase("wreckwater_intro_page")
	return plain

func _restore_region_from_save(snapshot: Dictionary) -> Dictionary:
	# The game may have closed between saving the tooth and starting the talk.
	compass_story.restore(snapshot.get("compass_story"))
	mermaid_story.restore(snapshot.get("mermaid_story"))
	abyss_story.restore(snapshot.get("abyss_story"))
	if ledger.logbook.trophy_raised: compass_story.begin()
	var wanted:=String(snapshot.get("region",REGION_HARBOR))
	_region_snapshots.clear()
	var others: Variant=snapshot.get("other_regions",{})
	var unlocked:=ledger.treasure_quest==CatchLedger.TreasureQuest.MAP_UNLOCKED
	if unlocked and others is Dictionary:
		for id in [REGION_HARBOR,REGION_WRECK,REGION_OPEN,REGION_FAR]:
			if others.get(id) is Dictionary:
				_region_snapshots[id]=_plain_region_snapshot(others[id])
	var active: Dictionary=_plain_region_snapshot(snapshot)
	if wanted!=REGION_HARBOR and (not unlocked or not _can_sail_to(wanted)):
		active=_region_snapshots.get(REGION_HARBOR,{})
		wanted=REGION_HARBOR
	_region_snapshots.erase(wanted)
	_configure_region(wanted)
	sfx.set_region_music(current_region_id)
	_wreckwater_intro_page=-1
	var intro_page: Variant=snapshot.get("wreckwater_intro_page")
	if wanted==REGION_WRECK and (intro_page is int or intro_page is float) and intro_page>=0 and intro_page<=Tutorial.MAX_COUNTER:
		_wreckwater_intro_page=int(intro_page)
	return active

var boat_pose := Transform2D.IDENTITY

func _region_profile(id: String) -> Region:
	match id:
		REGION_WRECK: return місцевість_уламків
		REGION_OPEN: return місцевість_відкритого_моря
		REGION_FAR: return місцевість_за_перлиною
	return null

func _can_sail_to(id: String) -> bool:
	if id==REGION_HARBOR: return true
	if not boat_owned() or _region_profile(id)==null: return false
	if id==REGION_OPEN: return compass_story.is_unlocked() or _debug_open_sea
	if id==REGION_FAR: return mermaid_story.has_crossed()
	return true

func _configure_region(destination: String) -> void:
	boat_travel_x=0.0
	boat_travel_velocity=0.0
	_cast_after_turn=false
	current_region_id=destination
	var profile:=_region_profile(destination)
	collision_region=profile
	cave_line.labyrinth=profile.лабіринт if profile!=null else null
	cave_line.clear()
	world_dimensions=MAP if profile==null else profile.розмір_океану
	vessel_left_edge=0.0
	vessel_right_edge=0.0
	tuning=_harbor_tuning if profile==null else profile.for_dive(_harbor_tuning)
	boat_pose=Transform2D.IDENTITY
	rig.select_region(profile!=null)
	renderer.set_voyage_region(profile)
	renderer.line_hunters.populate()
	expedition.populate()
	line_grips=renderer.line_hunters.grips
	pulley_anchor=_base_pulley
	home_anchor=_base_home
	_update_voyage_anchor()
	map_ui.set_current_region(current_region_id)

## Travel is deliberately surface-only; deck, hull and rope remain one pose.
var _cast_after_turn := false
func _boat_turning() -> bool:
	return is_ocean_region() and renderer.surface_view.uses_boat_3d() and renderer.surface_view.boat_3d.turning()

func _advance_surface_boat(dt:float)->float:
	if not is_ocean_region() or collision_region==null or mode!=SURFACE_AIM:
		boat_travel_velocity=0.0
		return 0.0
	if title_menu.visible or dialogue.visible or debug_menu.visible or dock_panel_open() or _treasure_modal() or _treasure_pending() or ButtonFeedback.has_pending_activation():
		boat_travel_velocity=0.0
		pressed.clear()
		return 0.0
	var right:bool=pressed.get(KEY_D,false) or pressed.get(KEY_RIGHT,false)
	var left:bool=pressed.get(KEY_A,false) or pressed.get(KEY_LEFT,false)
	var axis:=0.0 if _cast_after_turn else float(int(right)-int(left))
	# The boat sails bow first: it comes round before it gathers way.
	var boat=renderer.surface_view.boat_3d
	boat.steer(axis)
	var target:float=axis*collision_region.boat_cruise_speed*smoothstep(-.45,.9,boat.facing()*axis)
	var response:=collision_region.boat_acceleration if axis!=0.0 else collision_region.boat_braking
	boat_travel_velocity=lerpf(boat_travel_velocity,target,1.0-exp(-response*dt))
	if absf(boat_travel_velocity)<.05:boat_travel_velocity=0.0
	# Leave actual launch room for the entire vessel and cast on both sides.
	var reach:=maxf(0.0,float(world_dimensions.x)*.5-collision_region.boat_bank_margin)
	var before:=boat_travel_x
	boat_travel_x=clampf(before+boat_travel_velocity*dt,-reach,reach)
	if is_equal_approx(boat_travel_x,-reach) and boat_travel_velocity<0.0:boat_travel_velocity=0.0
	if is_equal_approx(boat_travel_x,reach) and boat_travel_velocity>0.0:boat_travel_velocity=0.0
	return boat_travel_x-before

func _update_voyage_anchor() -> void:
	if not is_ocean_region(): return
	if collision_region==null: return
	var wave:Vector2=renderer.boat_wave_parameters()
	# The simulation, the cable and the picture all share this one 3D pose.
	# The cable starts at the crane wheel of the visible hull.
	var surface=renderer.surface_view
	var boat=surface.boat_3d
	var drift:float=collision_region.boat_drift(phase,boat_travel_x)
	boat.set_sea_lift(surface.sea_lift())
	drift+=crossing.shift()
	boat.set_plunge(crossing.tilt(),crossing.roll(),crossing.seen_below())
	boat.follow_sea(phase,drift+collision_region.центр_човна,wave,boat_travel_velocity/maxf(1.0,collision_region.boat_cruise_speed))
	boat_pose=Transform2D(0.0,Vector2(drift,boat.heave()+crossing.sink()))
	var span:Vector2=boat.hull_span()
	vessel_left_edge=drift+span.x
	vessel_right_edge=drift+span.y
	pulley_anchor=boat_pose*boat.wheel_point()
	home_anchor=pulley_anchor+boat.HOME_DROP

func _reset_surface_for_travel() -> void:
	mode=SURFACE_AIM
	phase=water.elapsed
	_update_voyage_anchor()
	hook=home_anchor
	vel=Vector2.ZERO
	camera_offset=surface_camera_offset()
	_camera_lead=Vector2.ZERO
	last_safe_cam=surface_camera_offset()
	surface_x=default_cast_x()
	aim_marker_x=surface_x
	entry=Vector2(surface_x,SURFACE)
	clock=0.0
	tilt=0.0
	trail.clear()
	carry.clear()
	caught_from.clear()
	caught_at.clear()
	expedition.reset()
	treasure_attached=false
	splash_time=0.0
	pickup_time=0.0
	_clear_steering()
	space_down=false
	w_down = false
	lifting=false
	lift_armed=true
	_sync_outfit()

## Load target pixels, textures, lighting and weather while controls stay locked.
## Two actual presented frames are required on a visible native renderer.
## A minimized/headless viewport has a bounded CPU fallback to avoid deadlocks.
func prepare_region_view() -> bool:
	var target:=current_region_id
	var start_serial:int=renderer.region_draw_serial
	var drawn:=[0]
	var native:=DisplayServer.get_name()!="headless"
	var mark:=func():drawn[0]+=1
	if native:RenderingServer.frame_post_draw.connect(mark)
	var deadline:=Time.get_ticks_msec()+6000
	var ready:=false
	while Time.get_ticks_msec()<deadline:
		_draw_frame()
		await get_tree().process_frame
		ready=renderer.region_ready(target) and renderer.region_draw_serial>=start_serial+2
		if ready and (not native or drawn[0]>=2):break
	if native and RenderingServer.frame_post_draw.is_connected(mark):RenderingServer.frame_post_draw.disconnect(mark)
	if ready:
		last_ready_region=target
		last_ready_gpu_frames=int(drawn[0])
	return ready

func _travel_to_region(destination: String, forced: bool=false) -> void:
	if is_instance_valid(talent_ui): talent_ui.set_open(false,false)
	if not _can_sail_to(destination) or (stranded() and not forced):
		if map_ui.visible and not voyage_in_progress: map_ui.set_navigation_enabled(true)
		return
	if voyage_in_progress or region_ready_pending or not map_ui.visible or mode!=SURFACE_AIM or ledger.treasure_quest!=CatchLedger.TreasureQuest.MAP_UNLOCKED or destination==current_region_id or ledger.persistence_blocked:
		if map_ui.visible and not voyage_in_progress: map_ui.set_navigation_enabled(true)
		return
	voyage_in_progress=true
	await voyage_overlay.cover("Brasswater Harbor" if destination==REGION_HARBOR else _region_profile(destination).назва)
	if not await _change_region(destination):
		await voyage_overlay.hold_title()
		await voyage_overlay.uncover()
		voyage_in_progress=false
		map_ui.set_navigation_enabled(true)
		return
	map_ui.close_map(false,false)
	sfx.set_region_music(current_region_id)
	_sync_outfit()
	# Map-close must NOT resume rendering/input until the cover is finished.
	await prepare_region_view()
	await voyage_overlay.hold_title()
	await voyage_overlay.uncover()
	voyage_in_progress=false
	_resume_after_treasure_modal()
	_tutorial_check()

## Everything between one place and the other, under a full cover. False when
## the target could not be shown or saved: then the previous place is back.
func _change_region(destination: String, by_pearl: bool=false) -> bool:
	var previous:=water.snapshot()
	if by_pearl: mermaid_story.cross()
	var first_arrival:=tutorial_enforced and destination==REGION_WRECK and not _region_snapshots.has(destination)
	var next: Dictionary=_region_snapshots.get(destination,{})
	_region_snapshots[current_region_id]=_plain_region_snapshot(previous)
	_region_snapshots.erase(destination)
	_configure_region(destination)
	water=WaterStock.new()
	water.bind(self,next)
	_reset_surface_for_travel()
	var prepared:=await prepare_region_view()
	if prepared:
		# Start the briefing in the same checkpoint as the first arrival.
		if first_arrival: _wreckwater_intro_page=0
		# Exactly one durable travel checkpoint, after the destination is ready.
		ledger.save_water_world(water.snapshot())
	if prepared and not ledger.persistence_blocked: return true
	# Genuine load/write failures never expose a partial target region.
	ledger.water_world=previous.duplicate(true)
	var restored:=_restore_region_from_save(previous)
	water=WaterStock.new()
	water.bind(self,restored)
	_reset_surface_for_travel()
	await prepare_region_view()
	return false

func _map_closed() -> void:
	if voyage_in_progress or region_ready_pending:return
	_resume_after_treasure_modal()

func _resume_after_treasure_modal() -> void:
	if voyage_in_progress or region_ready_pending:return
	renderer.process_mode=Node.PROCESS_MODE_INHERIT
	set_process(true)
	# Dialogue/reveal hid the dock controls while modal. Re-evaluate them
	# from actual tutorial state when returning, not just the map plaque.
	_refresh_tutorial_view()
	_refresh_map_button()
	_draw_frame()

func treasure_on_dock() -> bool:
	return ledger.treasure_quest in [CatchLedger.TreasureQuest.DIALOGUE,CatchLedger.TreasureQuest.OPEN_CHEST]


## Pasha responds only after a genuine uninterrupted view of the chart.
## Visiting the new region requires the explicit outfitter transaction.
func _map_study_completed() -> void:
	if ledger.boat_offer!=CatchLedger.BoatOffer.UNSEEN or not map_ui.visible or dialogue.visible or is_ocean_region() or voyage_in_progress:
		return
	if not ledger.begin_boat_offer(water.snapshot()):
		return
	map_ui.close_map(false,false)
	_show_boat_offer_dialogue()

func _show_boat_offer_dialogue() -> void:
	if ledger.boat_offer!=CatchLedger.BoatOffer.DIALOGUE or dialogue.visible:
		return
	close_dock_panels()
	var pages:=налаштування_човна.pages()
	if pages.is_empty():
		ledger.finish_boat_offer(water.snapshot())
		_resume_after_treasure_modal()
		return
	boat_offer_dialogue_active=true
	_open_dialogue(pages,mini(ledger.boat_page,pages.size()-1))

func _show_defense_dialogue() -> void:
	close_dock_panels()
	var pages:=tutorial_tuning.defense_pages()
	if pages.is_empty():
		_open_defense_discipline()
		return
	defense_dialogue_active=true
	_open_dialogue(pages,mini(progression.defense_page,pages.size()-1))

func _open_defense_discipline() -> void:
	if ledger.advance_defense_story(Progression.DefenseStory.UNLOCKED,0,water.snapshot()):
		progression_changed.emit()
	_resume_after_treasure_modal()

## Ostap speaks only after the player explicitly opens Orders.
func request_orders_introduction() -> void:
	if ledger.orders.intro==RepairOrders.Intro.OPEN or not dock_controls_available() or not tutorial_allows_panel(orders_ui) or _treasure_pending():
		return
	close_dock_panels()
	_show_ostap_introduction()

func _show_ostap_introduction() -> void:
	if ledger.orders.intro==RepairOrders.Intro.LOCKED and not ledger.advance_orders_intro(RepairOrders.Intro.DIALOGUE,0,налаштування_замовлень,water.snapshot()):
		return
	var pages:=налаштування_замовлень.intro_pages()
	if pages.is_empty():
		_open_orders_board()
		return
	orders_dialogue_active=true
	_open_dialogue(pages,mini(ledger.orders.page,pages.size()-1),OSTAP)

func _open_orders_board() -> void:
	var completed:bool=ledger.advance_orders_intro(RepairOrders.Intro.OPEN,0,налаштування_замовлень,water.snapshot())
	_resume_after_treasure_modal()
	if completed: orders_ui.set_open(true,false)


func boat_category_available() -> bool:
	return ledger.treasure_quest==CatchLedger.TreasureQuest.MAP_UNLOCKED and ledger.boat_offer>=CatchLedger.BoatOffer.AVAILABLE

func boat_owned() -> bool:
	return ledger.treasure_quest==CatchLedger.TreasureQuest.MAP_UNLOCKED and ledger.boat_offer==CatchLedger.BoatOffer.OWNED

func boat_price() -> int:
	return налаштування_човна.price()

func can_purchase_boat() -> bool:
	return not is_ocean_region() and dock_controls_available() and tutorial_allows_panel(shop_ui) and shop_ui.is_open and not shop_ui.transition_busy and shop_ui.boat_card.is_visible_in_tree() and ledger.can_buy_boat(boat_price())

func purchase_boat(refresh_ui: bool=true, audible_ui: bool=true) -> bool:
	if not can_purchase_boat(): return false
	var displayed:=wallet_shown()
	if not ledger.buy_boat(boat_price(),water.snapshot()): return false
	wallet_from=displayed
	wallet_to=ledger.coins
	wallet_gain=0
	wallet_age=0.0
	sfx.cue("purchase",audible_ui)
	if refresh_ui: shop_ui.refresh()
	hud.refresh()
	return true
