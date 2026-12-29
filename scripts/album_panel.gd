extends "res://scripts/dock_panel.gd"
## The expedition log: the purse, five sets of finds and their rewards.
## Checks and the saved payments stay in the game.
const Log = preload("res://scripts/expedition_log.gd")
const Orders = preload("res://scripts/orders_panel.gd")
const Catalog = preload("res://scripts/salvage_catalog.gd")
const FINDS := preload("res://art/expedition-finds-icons.png")
const HUNTERS := preload("res://art/scene/wreckwater-line-hunters.png")
const TOOTH_CELL := 4
const UNKNOWN := Color(.02,.05,.10,.55)
const READY_COLOR := Color("#a9d8a4")
const ICON := 21.0
const FISH_WIDTH := 44.0
var purse_label: Label
var collect_button: Button
var _icons: Dictionary = {}

func _open_cue() -> String:
	return "inventory_open"

func _bind_rows() -> void:
	purse_label=panel.get_node("Purse")
	collect_button=panel.get_node("Collect")
	collect_button.pressed.connect(_collect)
	extra_focus_buttons.append(collect_button)
	for index in range(Log.SETS.size()):
		var info: Dictionary=Log.SETS[index]
		var row: Control=panel.get_node("Set%d" % index)
		row.get_node("Name").text=info.name
		var button: Button=row.get_node("Claim")
		button.pressed.connect(_claim.bind(info.id,button))
		row_buttons.append(button)
		var x:=0.0
		for id in Log.entries(info.id):
			var picture:=TextureRect.new()
			picture.texture=_texture(id)
			picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
			picture.position=Vector2(x,0)
			picture.size=Vector2(FISH_WIDTH if id in Log.FISH else ICON,ICON)
			row.get_node("Icons").add_child(picture)
			_icons[id]=picture
			x+=picture.size.x+6.0

func _cut(atlas: Texture2D, region: Rect2) -> Texture2D:
	var cell:=AtlasTexture.new()
	cell.atlas=atlas
	cell.region=region
	return cell

func _texture(id: String) -> Texture2D:
	if id==Log.TOOTH: return _cut(FINDS,Rect2(TOOTH_CELL*32,0,32,32))
	if id in Log.VALUABLES: return _cut(FINDS,Rect2(Log.VALUABLES.find(id)*32,0,32,32))
	if id in Log.FISH: return _cut(HUNTERS,Rect2(0,Log.FISH.find(id)*48,96,48))
	var kind:=Catalog.IDS.find(id)
	return Orders.SCRAP_ICONS[kind] if kind<Catalog.SCRAP_COUNT else _cut(Orders.CARGO_ICONS,Rect2((kind-Catalog.SCRAP_COUNT)*32,0,32,32))

func refresh() -> void:
	if not _refresh_shell(): return
	var book=game.ledger.logbook
	open_button.add_theme_color_override("font_color",GOLD_COLOR if book.waiting() else TEXT_COLOR)
	if not is_open: return
	purse_label.text=str(book.purse)
	collect_button.disabled=book.purse<=0 or not game.can_use_log()
	for index in range(Log.SETS.size()):
		var info: Dictionary=Log.SETS[index]
		var row: Control=panel.get_node("Set%d" % index)
		var claimed: bool=book.claimed.has(info.id)
		row.get_node("Reward").text="%d / %d   %s" % [book.progress(info.id),Log.entries(info.id).size(),info.reward]
		row.get_node("Reward").add_theme_color_override("font_color",READY_COLOR if book.complete(info.id) else MUTED_COLOR)
		row_buttons[index].text="Claimed" if claimed else "Claim"
		row_buttons[index].disabled=not book.can_claim(info.id) or not game.can_use_log()
		for id in Log.entries(info.id): _icons[id].modulate=Color.WHITE if book.has(id) else UNKNOWN
	_warn_or_note("Valuables you bring home also stand on your boat.")

func _collect() -> void:
	if not ButtonFeedback.begin_activation(collect_button): return
	var paid: bool=game.collect_purse()
	if not await ButtonFeedback.finish_activation(collect_button): return
	_after_payment(paid,collect_button)

func _claim(set_id: String, origin: Button) -> void:
	if not ButtonFeedback.begin_activation(origin): return
	var paid: bool=game.claim_set(set_id)
	if not await ButtonFeedback.finish_activation(origin): return
	_after_payment(paid,origin)

func _after_payment(paid: bool, origin: Button) -> void:
	if paid: _stamp_visual(origin)
	refresh()
	if paid: _pulse_label(balance_label)
	if origin.disabled: close_button.grab_focus()
