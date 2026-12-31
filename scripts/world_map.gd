extends Control
## The chart owns route buttons; gameplay owns pause, travel, and quest state.

signal map_closed
signal button_accepted
signal destination_requested(destination: String)
signal study_completed

const ROUTE_REGIONS := ["harbor", "wreckwater", "opensea", "farsea"]

@export_group("Переходи")
@export_range(0.05, 0.6, 0.01) var open_duration: float = 0.24
@export_range(0.05, 0.6, 0.01) var close_duration: float = 0.18

@onready var _frame: Panel = $"Frame"
@onready var close_button: Button = $"Frame/Padding/Column/Header/Close"
@onready var _sea_point: Control = %OpenSeaPoint
var _region_id := "harbor"
var _navigation_enabled := false
var _destination_buttons: Array[Button] = []
var _route_control
var _boat_owned := false
var _sea_unlocked := false
var _far_unlocked := false
var _study_enabled := false
var _study_seconds := 3.0
var _study_elapsed := 0.0

var _transition: Tween
var _closing: bool = false

func _ready() -> void:
	close_button.pressed.connect(close_map.bind(true,true,close_button))
	for node in get_tree().get_nodes_in_group("voyage_destination"):
		if node is Button and is_ancestor_of(node):
			_destination_buttons.append(node)
			node.pressed.connect(_select_destination.bind(node))
	for node in get_tree().get_nodes_in_group("world_map_point"):
		if is_ancestor_of(node):
			_route_control=node.get_parent()
			break
	set_current_region(_region_id)
	set_process(false)
	hide()

func set_current_region(region_id: String) -> void:
	_region_id=region_id
	if is_instance_valid(_route_control):
		_route_control.set_current_index(ROUTE_REGIONS.find(region_id))
	_refresh_destinations()

func set_navigation_enabled(enabled: bool) -> void:
	_navigation_enabled=enabled
	close_button.disabled=not enabled
	_refresh_destinations()

## A chart can always be closed; travel and first-reading are independent.
func set_boat_access(owned: bool, watch_study: bool, seconds: float) -> void:
	_boat_owned=owned
	_study_enabled=watch_study and not owned
	_study_seconds=maxf(0.1,seconds)
	_study_elapsed=0.0
	_refresh_destinations()

## The voyage director supplies the saved story unlock when opening the chart.
func set_open_sea_unlocked(unlocked: bool) -> void:
	_sea_unlocked=unlocked
	_refresh_destinations()

## Only after the pearl has carried the boat there once.
func set_far_sea_unlocked(unlocked: bool) -> void:
	_far_unlocked=unlocked
	_refresh_destinations()

func _destination_unlocked(destination: String) -> bool:
	return destination=="harbor" or (_boat_owned and (destination=="wreckwater" or (destination=="opensea" and _sea_unlocked) or (destination=="farsea" and _far_unlocked)))

func _refresh_destinations() -> void:
	if is_instance_valid(_sea_point):
		_sea_point.visible=_sea_unlocked
	for button in _destination_buttons:
		var destination:=String(button.get_meta("destination"))
		button.visible=destination!=_region_id and _destination_unlocked(destination)
		button.disabled=not _navigation_enabled or not _destination_unlocked(destination)

func _process(delta: float) -> void:
	if not visible or _closing or not _navigation_enabled or not _study_enabled:
		return
	_study_elapsed+=delta
	if _study_elapsed>=_study_seconds:
		_study_enabled=false
		set_process(false)
		study_completed.emit()

func _select_destination(origin: Button) -> void:
	if not visible or _closing or not _navigation_enabled: return
	var destination:=String(origin.get_meta("destination"))
	if destination==_region_id or not _destination_unlocked(destination) or origin.disabled: return
	if not ButtonFeedback.begin_activation(origin): return
	button_accepted.emit()
	if not await ButtonFeedback.finish_activation(origin): return
	if not visible or _closing or not _navigation_enabled or destination==_region_id or not _destination_unlocked(destination): return
	set_navigation_enabled(false)
	destination_requested.emit(destination)

func is_map_open() -> bool:
	return visible

func open_map() -> void:
	if visible and not _closing:
		return
	_cancel_transition()
	_closing = false
	_study_elapsed=0.0
	set_process(false)
	show()
	set_navigation_enabled(false)
	modulate.a = 0.0
	_frame.pivot_offset = _frame.size * 0.5
	_frame.scale = Vector2.ONE*.8*.975
	_transition = create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_transition.tween_property(self, "modulate:a", 1.0, open_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_transition.tween_property(_frame, "scale", Vector2.ONE*.8, open_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_transition.finished.connect(_finish_open, CONNECT_ONE_SHOT)

func close_map(animated: bool = true, notify: bool = true, origin: Button=null) -> void:
	if not visible or (_closing and animated): return
	if origin!=null and not ButtonFeedback.begin_activation(origin): return
	_closing = true
	_study_elapsed=0.0
	set_process(false)
	if notify: button_accepted.emit()
	if origin!=null and not await ButtonFeedback.finish_activation(origin):
		_closing=false
		set_process(_study_enabled)
		return
	_cancel_transition()
	close_button.release_focus()
	set_navigation_enabled(false)
	if not animated:
		_finish_close(notify)
		return
	_frame.pivot_offset = _frame.size * 0.5
	_transition = create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_transition.tween_property(self, "modulate:a", 0.0, close_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_transition.tween_property(_frame, "scale", Vector2.ONE*.8*.985, close_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_transition.finished.connect(_finish_close.bind(notify), CONNECT_ONE_SHOT)

func _cancel_transition() -> void:
	if _transition and _transition.is_valid():
		_transition.kill()
	_transition = null

func _finish_open() -> void:
	_transition = null
	if not visible or _closing:
		return
	set_navigation_enabled(true)
	set_process(_study_enabled)
	close_button.grab_focus()

func _finish_close(notify: bool) -> void:
	_transition = null
	set_process(false)
	_study_elapsed=0.0
	hide()
	modulate.a = 1.0
	_frame.scale = Vector2.ONE*.8
	_frame.pivot_offset=_frame.size*.5
	_closing = false
	if notify:
		map_closed.emit()

func _input(event: InputEvent) -> void:
	if ButtonFeedback.has_pending_activation(): return
	if not visible or not _navigation_enabled:
		return
	if event.is_action_pressed("ui_cancel", false):
		get_viewport().set_input_as_handled()
		close_map()

func _unhandled_input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()
