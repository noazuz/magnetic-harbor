extends Control
## A native, mouse/keyboard accessible talent chart. The authoritative model
## remains the saved progression ledger; this view never mutates points itself.
const GLYPHS: Texture2D = preload("res://art/ui/talent/glyphs_r70.png")
const MEDALLIONS: Texture2D = preload("res://art/ui/brass_r102/medallions.png")
const BOOK_TAB_STYLE: StyleBox = preload("res://scenes/ui/brass_r102/button.tres")
const JOURNAL_ATLAS: Texture2D = preload("res://art/ui/variant2/talents.png")
const GRAY_GLYPHS:Texture2D=preload("res://art/ui/variant2/talents_gray.png")
const SUBTYPE_PLAQUE:StyleBox=preload("res://scenes/ui/variant2/parchment.tres")
# Each real talent has a unique normalized full-detail ink vignette;
# tree glyphs and their existing order remain entirely separate.
const DEFENSE_GLYPHS: Texture2D = preload("res://art/ui/talent/defense_electric_glyphs_r101.png")
const DEFENSE_MEDALLIONS: Texture2D = preload("res://art/ui/brass_r102/defense_medallions.png")
const DEFENSE_GLYPH_IDS := ["reinforced_line","defense_emblem","defense_unknown","electric_line","high_voltage","quick_recharge","storm_breaker"]
const DEFENSE_INDEX := 3
## Future Defense talents: drawn as question marks, never part of the catalog.
const MYSTERY_TALENTS: Array[Dictionary] = [
	{"id":"defense_unknown_2","branch":"defense","subtype":"Future","position":Vector2(2,0),"prerequisites":{},"mystery":true},
]
const BRANCH_IDS := ["magnet","explorer","merchant","defense"]
const BRANCH_NAMES := ["Magnet","Explorer","Merchant","Defense"]
const BRANCH_COLORS := [Color("#daa16f"),Color("#80c3b7"),Color("#dec480"),Color("#94aee0")]
const GLYPH_IDS := [
	"magnet_pull","steady_hand","sure_grip","swift_reel","wide_sweep","ironheart",
	"deep_breath","long_line","calm_descent","return_reserve","abyss_focus","second_wind",
	"fair_trade","appraisal","cargo_pack","bulk_dealer","salvage_scholar","master_salvor"
]
const ILLUSTRATION_IDS := [
	"magnet_pull","steady_hand","sure_grip","swift_reel","wide_sweep","ironheart",
	"deep_breath","long_line","calm_descent","return_reserve","abyss_focus","second_wind",
	"fair_trade","appraisal","cargo_pack","bulk_dealer","salvage_scholar","master_salvor",
	"reinforced_line","electric_line","high_voltage","quick_recharge","storm_breaker"
]
const DETAIL_ART_RECTS := [Rect2(9,12,238,232),Rect2(265,11,238,234),Rect2(521,13,238,229),Rect2(777,22,240,211),Rect2(1032,24,241,208),Rect2(1287,9,240,237),Rect2(17,265,224,238),Rect2(263,286,242,195),Rect2(519,266,242,233),Rect2(775,269,240,230),Rect2(1035,263,233,240),Rect2(1330,265,155,238),Rect2(9,525,238,230),Rect2(265,546,238,187),Rect2(522,521,235,240),Rect2(777,524,238,232),Rect2(1033,548,240,183),Rect2(1287,539,240,202),Rect2(9,799,238,193),Rect2(265,803,238,186),Rect2(545,775,190,240),Rect2(777,797,238,198),Rect2(1040,777,223,238)]
const DETAIL_ELECTRIC:Texture2D=preload("res://art/ui/variant2/icons/electric_line_detail.png")
const CATEGORY_EMPTY:StyleBox=preload("res://scenes/ui/variant2/empty.tres")
const LABEL_COLOR := Color("#503421")
const MUTED_COLOR := Color("#715337")
const INK_ACCENT := Color("#743920")
const POINT_COLOR := Color("#f4d28c")
const NODE_SIZE := Vector2(42,42)
# Each named subtype is a single vertical column. The view automatically fits
# the entire catalogue, even when more columns or rows are added later.
const COLUMN_PITCH := 96.0
const ROW_PITCH := 56.0
const FIRST_NODE_Y := 72.0
const CONTENT_PADDING := 7.0
const MAX_USER_ZOOM := 3.0
const WHEEL_ZOOM_STEP := 1.18
const ROOT_IDS := ["magnet_pull","deep_breath","fair_trade","reinforced_line"]
const CATEGORY_SUMMARIES := ["Magnet strength and handling","Depth, cable and dive time","Trade, cargo and bonus XP","Line protection and electric shock"]
const BOOK_OPEN_SECONDS := 0.48
const BOOK_CLOSE_SECONDS := 0.34

var game
var is_open := false
var selected_id := "magnet_pull"
var current_branch: String = ""
var opening: bool = false
var closing: bool = false
var _book_progress: float = 0.0
var _book_epoch: int = 0
var _backing_alpha: float = 0.79
var category_buttons: Dictionary = {}
var _last_branch_selection: Dictionary = {}
var back_button: Button
var branch_heading: Label
var branch_heading_count: Label
var branch_ribbon: Panel
var catalog: Array[Dictionary] = []
var talent_by_id: Dictionary = {}
var node_buttons: Dictionary = {}
var mystery_nodes: Array[Panel] = []
var rank_pips: Dictionary = {}
var centers: Dictionary = {}
var states: Dictionary = {}
var branch_totals: Dictionary = {}
var _glyph_cache: Dictionary = {}
var _locked_glyph_cache:Dictionary={}
var _medal_cache: Dictionary = {}
var _illustration_cache: Dictionary = {}
var _style_cache: Dictionary = {}
var _visual_keys: Dictionary = {}
var _reveal: Tween
var _flash: Tween
var _last_progression
var _rank_motion: Tween
var _rank_model
var _rank_key: String = ""
var _rank_target: float = -1.0
var _header_xp_motion: Tween
var _header_xp_model
var _header_xp_level: int = -1
var _header_xp_target: float = -1.0
var branch_chart_sizes:Dictionary={}
var subtype_headers:Dictionary={}
var _view_branch:String=""
var _fit_zoom:float=1.0
var _view_zoom:float=1.0
var _view_pan:Vector2=Vector2.ZERO
var _pan_active:bool=false
var _drag_last:Vector2=Vector2.ZERO

@onready var backing: ColorRect = $Backing
@onready var chart: Control = $Backing/ChartPanel
@onready var category_spread: Control = $Backing/ChartPanel/CategorySpread
@onready var opening_pages: Control = $Backing/OpeningPages
@onready var tree_viewport: Control = $Backing/ChartPanel/TreeViewport
@onready var tree_content: Control = $Backing/ChartPanel/TreeViewport/TreeContent
@onready var subtype_layer: Control = $Backing/ChartPanel/TreeViewport/TreeContent/SubtypeHeaders
@onready var nodes: Control = $Backing/ChartPanel/TreeViewport/TreeContent/TalentNodes
@onready var routes: Control = $Backing/ChartPanel/TreeViewport/TreeContent/RouteLines
@onready var tree_hint: Label = $Backing/ChartPanel/TreeControlsHint
@onready var headers: Control = $Backing/ChartPanel/BranchHeaders
@onready var close_button: Button = $Backing/ChartPanel/Close
@onready var level_well: Panel = $Backing/ChartPanel/LevelWell
@onready var point_well: Panel = $Backing/ChartPanel/PointWell
@onready var points_label: Label = $Backing/ChartPanel/Points
@onready var level_label: Label = $Backing/ChartPanel/Level
@onready var experience_label: Label = $Backing/ChartPanel/Experience
@onready var header_xp_meter: ProgressBar = $Backing/ChartPanel/HeaderExperienceBar
@onready var inspector: Control = $Backing/ChartPanel/Inspector
@onready var detail_branch: Label = $Backing/ChartPanel/Inspector/Branch
@onready var detail_name: Label = $Backing/ChartPanel/Inspector/TalentName
@onready var detail_icon: TextureRect = $Backing/ChartPanel/Inspector/Icon
@onready var detail_medal: TextureRect = $Backing/ChartPanel/Inspector/Medallion
@onready var detail_illustration: TextureRect = $Backing/ChartPanel/Inspector/Illustration
@onready var _unlearned_illustration_material: Material = detail_illustration.material
@onready var detail_rank: Label = $Backing/ChartPanel/Inspector/Rank
@onready var rank_meter: ProgressBar = $Backing/ChartPanel/Inspector/RankMeter
@onready var description: Label = $Backing/ChartPanel/Inspector/Description
@onready var requirements: RichTextLabel = $Backing/ChartPanel/Inspector/Requirements
@onready var unlock_button: Button = $Backing/ChartPanel/Inspector/Unlock
@onready var status_label: Label = $Backing/ChartPanel/Inspector/Status

# The same authoritative controls move between overview and branch header.
# Store their authored header geometry and fonts once, so branch pages retain
# the exact pre-existing UI and no duplicated XP/point state is created.
var _progression_header_rects:Dictionary={}
var _progression_header_fonts:Dictionary={}
var _progression_header_alignments:Dictionary={}
var _overview_card_layout:bool=false

func _capture_progression_layout()->void:
	for control in [level_well,point_well,level_label,experience_label,header_xp_meter,points_label]:
		_progression_header_rects[control]=Rect2(control.position,control.size)
	for label in [level_label,experience_label,points_label]:
		_progression_header_fonts[label]=label.get_theme_font_size("font_size")
		_progression_header_alignments[label]=label.horizontal_alignment

func _place_card_control(control:Control,rect:Rect2)->void:
	control.position=rect.position
	control.size=rect.size

func _layout_progression_cards(overview:bool)->void:
	if _progression_header_rects.is_empty() or _overview_card_layout==overview:return
	_overview_card_layout=overview
	if overview:
		# Right parchment page, centered horizontally and vertically with
		# generous margins. Header close control is independent and unchanged.
		level_label.add_theme_font_size_override("font_size",17)
		experience_label.add_theme_font_size_override("font_size",12)
		points_label.add_theme_font_size_override("font_size",20)
		level_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		experience_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		_place_card_control(level_well,Rect2(346,94,226,80))
		_place_card_control(level_label,Rect2(375,98,168,25))
		_place_card_control(header_xp_meter,Rect2(358,126,202,30))
		_place_card_control(experience_label,Rect2(375,157,168,15))
		_place_card_control(point_well,Rect2(346,184,226,51))
		_place_card_control(points_label,Rect2(357,192,204,34))
	else:
		for label in _progression_header_fonts:
			label.add_theme_font_size_override("font_size",int(_progression_header_fonts[label]))
			label.horizontal_alignment=_progression_header_alignments[label]
		for control in _progression_header_rects:
			_place_card_control(control,_progression_header_rects[control])
		# Label minimum size is recomputed deferred after font overrides.
		# Restore the authored rect again after that notification, before the
		# following rendered frame, rather than retaining overview-sized labels.
		_restore_header_sizes.call_deferred()

func _restore_header_sizes()->void:
	if _overview_card_layout:return
	for control in _progression_header_rects:
		_place_card_control(control,_progression_header_rects[control])

func bind(owner_game) -> void:
	game = owner_game
	_capture_progression_layout()
	_backing_alpha=backing.color.a
	# The fixed artwork/controls cross-fade over the fully unfolded leaf.
	backing.move_child(opening_pages,chart.get_index())
	catalog.assign(game.progression.catalog(game.rules))
	_last_progression = game.progression
	close_button.pressed.connect(request_close.bind(close_button))
	unlock_button.pressed.connect(_request_unlock.bind(unlock_button))
	game.progression_changed.connect(_on_progression_changed)
	_build_branches()
	_build_chart_layout()
	_build_nodes()
	_build_mystery_nodes()
	_apply_page()
	backing.hide()
	set_process(false)

func _glyph(id:String,learned:bool=true) -> AtlasTexture:
	var cache:=_glyph_cache if learned else _locked_glyph_cache
	if cache.has(id):return cache[id] as AtlasTexture
	var index:=ILLUSTRATION_IDS.find(id)
	if id=="defense_emblem":index=ILLUSTRATION_IDS.find("storm_breaker")
	if index<0:index=23
	var icon:=AtlasTexture.new()
	icon.atlas=JOURNAL_ATLAS if learned else GRAY_GLYPHS
	icon.region=Rect2((index%6)*256,floori(index/6.0)*256,256,256)
	icon.filter_clip=true
	cache[id]=icon
	return icon

func _illustration(id:String) -> Texture2D:
	if id=="electric_line":return DETAIL_ELECTRIC
	if _illustration_cache.has(id):return _illustration_cache[id] as AtlasTexture
	var index:=ILLUSTRATION_IDS.find(id)
	if index<0:return null
	var art:=AtlasTexture.new()
	art.atlas=JOURNAL_ATLAS
	art.region=DETAIL_ART_RECTS[index]
	art.filter_clip=true
	_illustration_cache[id]=art
	return art

func _medal(branch:int,state:int) -> AtlasTexture:
	var key := Vector2i(branch,state)
	if _medal_cache.has(key):return _medal_cache[key] as AtlasTexture
	var tex := AtlasTexture.new()
	tex.atlas = DEFENSE_MEDALLIONS if branch==DEFENSE_INDEX else MEDALLIONS
	tex.region = Rect2(state*152,0 if branch==DEFENSE_INDEX else branch*152,152,152)
	tex.filter_clip = true
	_medal_cache[key] = tex
	return tex

func _style(branch:int,state:int) -> StyleBoxTexture:
	var key := Vector2i(branch,state)
	if _style_cache.has(key):return _style_cache[key] as StyleBoxTexture
	var decoration := StyleBoxTexture.new()
	decoration.texture = _medal(branch,state)
	_style_cache[key] = decoration
	return decoration

func _label(parent:Node,node_name:String,rect:Rect2,text:String,font_size:int,color:Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.position = rect.position
	label.size = rect.size
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.add_theme_color_override("font_outline_color",Color("#172a33"))
	label.add_theme_constant_override("outline_size",0)
	parent.add_child(label)
	return label

func _build_branches() -> void:
	# The first spread is a real accessible category menu. The opposite
	# page displays the actual XP and skill point cards.
	for i in range(DEFENSE_INDEX):_build_category(i)

	# The single-discipline view keeps an explicit Back action and a wide,
	# branch-specific ribbon without moving the common header/inspector.
	back_button=Button.new()
	back_button.name="BackToCategories"
	back_button.position=Vector2(41,26)
	back_button.size=Vector2(65,24)
	back_button.text="< Back"
	back_button.accessibility_name="Back to talent disciplines"
	back_button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	back_button.tooltip_text=""
	headers.add_child(back_button)
	back_button.pressed.connect(_request_categories.bind(back_button))
	branch_ribbon=Panel.new()
	branch_ribbon.name="SelectedBranchRibbon"
	branch_ribbon.position=Vector2(113,26)
	branch_ribbon.size=Vector2(174,24)
	branch_ribbon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	branch_ribbon.add_theme_stylebox_override("panel",BOOK_TAB_STYLE)
	headers.add_child(branch_ribbon)
	branch_heading=_label(headers,"SelectedBranchHeading",Rect2(120,26,110,24),"Magnet",15,Color("#fbe6bd"))
	branch_heading.theme_type_variation=&"LedgerHeading"
	branch_heading.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	branch_heading_count=_label(headers,"SelectedBranchRanks",Rect2(230,26,50,24),"0 / 0",11,Color("#ebcfa6"))
	branch_heading_count.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	branch_heading_count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func _build_category(i:int) -> void:
	var branch:String=BRANCH_IDS[i]
	var button:=Button.new()
	button.name=BRANCH_NAMES[i]+"Category"
	button.position=Vector2(42.0,62.0)
	button.size=Vector2(58,235)
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	button.focus_mode=Control.FOCUS_ALL
	button.tooltip_text=""
	button.accessibility_name="Open "+BRANCH_NAMES[i]+" talents"
	button.set_meta("branch",branch)
	for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		button.add_theme_stylebox_override(state,CATEGORY_EMPTY)
	button.set_meta("r110_sculpted_hud",true)
	category_spread.add_child(button)
	category_buttons[branch]=button
	button.pressed.connect(_request_branch.bind(branch,button))
	var icon:=TextureRect.new()
	icon.name="BranchEmblem"
	icon.position=Vector2(5,0)
	icon.size=Vector2(48,44)
	icon.texture=_glyph("high_voltage" if i==DEFENSE_INDEX else ROOT_IDS[i])
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	var name_label:=_label(button,"BranchName",Rect2(0,44,58,20),BRANCH_NAMES[i],12,LABEL_COLOR)
	name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_stylebox_override("normal",SUBTYPE_PLAQUE)
	name_label.add_theme_font_override("font",preload("res://scenes/ui/variant2/heading_r111.tres"))
	var count:=_label(button,"BranchRanks",Rect2(0,218,58,16),"0 / 0",11,MUTED_COLOR)
	count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	branch_totals[branch]=count
	# Preview just one true independent subtype; a route exists only when
	# the corresponding real prerequisite is present (no pretend crosslinks).
	var root_id:String="electric_line" if i==DEFENSE_INDEX else ROOT_IDS[i]
	var preview:Array[String]=[root_id]
	var cursor_id:String=root_id
	for j in range(2):
		for item in catalog:
			if str(item.branch)==branch and item.prerequisites.has(cursor_id):
				preview.append(str(item.id))
				cursor_id=str(item.id)
				break
		if preview.size()<j+2:break
	for row in range(preview.size()):
		var id:String=preview[row]
		var y:=76.0+row*48.0
		var stem:=ColorRect.new()
		stem.name="RouteStem%d"%row
		stem.position=Vector2(27,y-12)
		stem.size=Vector2(4,15)
		stem.color=Color("#906043")
		stem.mouse_filter=Control.MOUSE_FILTER_IGNORE
		button.add_child(stem)
		var medal:=TextureRect.new()
		medal.name="PreviewMedal%d"%row
		medal.position=Vector2(8,y)
		medal.size=Vector2(42,42)
		medal.texture=_medal(i,1)
		medal.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		medal.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		medal.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		medal.mouse_filter=Control.MOUSE_FILTER_IGNORE
		medal.set_meta("preview_id",id)
		button.add_child(medal)
		var glyph:=TextureRect.new()
		glyph.name="Glyph"
		glyph.position=Vector2(7,7)
		glyph.size=Vector2(28,28)
		glyph.texture=_glyph(id,false)
		glyph.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glyph.mouse_filter=Control.MOUSE_FILTER_IGNORE
		glyph.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		medal.add_child(glyph)
	button.mouse_entered.connect(func():button.modulate=Color(1.10,1.10,1.10))
	button.mouse_exited.connect(func():button.modulate=Color.WHITE)

func _build_chart_layout() -> void:
	var all_items:Array[Dictionary]=[]
	all_items.assign(catalog)
	all_items.append_array(MYSTERY_TALENTS)
	for branch in BRANCH_IDS:
		var groups:Dictionary={}
		for item in all_items:
			if str(item.branch)!=branch:continue
			var subtype:String=str(item.get("subtype","General"))
			if not groups.has(subtype):groups[subtype]=[]
			groups[subtype].append(item)
		var column:=0
		var tallest:=0
		var heading_height:=0.0
		var labels:Array[Label]=[]
		for subtype in groups:
			var entries:Array=groups[subtype]
			entries.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.position.y<b.position.y)
			var x:=COLUMN_PITCH*(float(column)+0.5)
			var title:=_label(subtype_layer,str(subtype).to_pascal_case()+"Heading",Rect2(x-COLUMN_PITCH*.5+3,23,COLUMN_PITCH-6,18),str(subtype),13,LABEL_COLOR)
			title.theme_type_variation=&"LedgerHeading"
			title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			title.add_theme_stylebox_override("normal",SUBTYPE_PLAQUE)
			var emblem:=TextureRect.new()
			emblem.name="SubtypeEmblem"
			emblem.position=Vector2((COLUMN_PITCH-6)*.5-18.5,-32.0)
			emblem.size=Vector2(37,34)
			emblem.texture=_glyph(str(entries[0].id))
			emblem.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			emblem.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			emblem.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
			emblem.mouse_filter=Control.MOUSE_FILTER_IGNORE
			title.add_child(emblem)
			labels.append(title)
			heading_height=maxf(heading_height,title.get_combined_minimum_size().y)
			tallest=maxi(tallest,entries.size())
			column+=1
		# Allow the real font's measured line height, plus generous clearance.
		# This avoids a label's minimum-size expansion touching a medallion.
		var first_y:=maxf(FIRST_NODE_Y,heading_height+NODE_SIZE.y*.5+7.0)
		var ordered_groups:Array=groups.values()
		for i in range(ordered_groups.size()):
			var entries:Array=ordered_groups[i]
			var x:=COLUMN_PITCH*(float(i)+0.5)
			for row in range(entries.size()):
				centers[entries[row].id]=Vector2(x,first_y+ROW_PITCH*row)
		subtype_headers[branch]=labels
		branch_chart_sizes[branch]=Vector2(maxf(COLUMN_PITCH,column*COLUMN_PITCH),first_y+ROW_PITCH*maxi(0,tallest-1)+NODE_SIZE.y*.5+CONTENT_PADDING)

func _clamp_pan(wanted:Vector2) -> Vector2:
	var extra:=tree_viewport.size-tree_content.size*_view_zoom
	return Vector2(
		extra.x*.5 if extra.x>=0.0 else clampf(wanted.x,extra.x,0.0),
		extra.y*.5 if extra.y>=0.0 else clampf(wanted.y,extra.y,0.0))

func _apply_view() -> void:
	_view_pan=_clamp_pan(_view_pan)
	tree_content.scale=Vector2.ONE*_view_zoom
	tree_content.position=_view_pan

func _fit_chart() -> void:
	if current_branch.is_empty():return
	tree_content.size=branch_chart_sizes.get(current_branch,Vector2(1,1))
	_fit_zoom=minf(1.0,minf(tree_viewport.size.x/tree_content.size.x,tree_viewport.size.y/tree_content.size.y))
	_view_zoom=_fit_zoom
	_view_pan=(tree_viewport.size-tree_content.size*_view_zoom)*.5
	_apply_view()

func _zoom_at(point:Vector2,factor:float) -> void:
	var previous:=_view_zoom
	var next:=clampf(previous*factor,_fit_zoom,maxf(_fit_zoom,MAX_USER_ZOOM))
	if is_equal_approx(previous,next):return
	var anchor:=(point-_view_pan)/previous
	_view_zoom=next
	_view_pan=point-anchor*next
	_apply_view()

func _focus_node(id:String) -> void:
	# Keyboard navigation also works on enlarged/future long trees. Mouse
	# presses on already exposed nodes never move the target under the cursor.
	if current_branch.is_empty() or not centers.has(id):return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or _pan_active:return
	var center:Vector2=centers[id]*_view_zoom+_view_pan
	var half:=NODE_SIZE*.5*_view_zoom
	var min_point:=center-half
	var max_point:=center+half
	var offset:=Vector2.ZERO
	for axis in range(2):
		if min_point[axis]<0:offset[axis]=-min_point[axis]
		elif max_point[axis]>tree_viewport.size[axis]:offset[axis]=tree_viewport.size[axis]-max_point[axis]
	if offset!=Vector2.ZERO:
		_view_pan+=offset
		_apply_view()

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:_pan_active=false

func _input(event:InputEvent) -> void:
	if not is_open or opening or closing or current_branch.is_empty():
		_pan_active=false
		return
	if not event is InputEventMouse:return
	# Input events are in viewport coordinates. Convert through the actual
	# canvas transform so pan and zoom stay correct at every window scale.
	var point:Vector2=tree_viewport.get_global_transform_with_canvas().affine_inverse()*event.position
	var inside:=Rect2(Vector2.ZERO,tree_viewport.size).has_point(point)
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			if event.pressed and inside:
				_pan_active=not event.double_click
				_drag_last=point
				if event.double_click:_fit_chart()
				get_viewport().set_input_as_handled()
			elif not event.pressed and (_pan_active or inside):
				_pan_active=false
				get_viewport().set_input_as_handled()
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and (inside or _pan_active):
			if event.pressed:_zoom_at(point,WHEEL_ZOOM_STEP if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/WHEEL_ZOOM_STEP)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pan_active:
		_view_pan+=point-_drag_last
		_drag_last=point
		_apply_view()
		get_viewport().set_input_as_handled()

## The Defense card exists only after Pasha's briefing; the first three cards
## keep their authored places until then and close up to make room afterwards.
func _layout_categories() -> void:
	var revealed:bool=game.progression.branch_available("defense")
	if revealed and not category_buttons.has("defense"):_build_category(DEFENSE_INDEX)
	var count:=4 if revealed else 3
	var pitch:=62.0 if revealed else 81.0
	for branch in category_buttons:
		var card:Button=category_buttons[branch]
		card.visible=branch!="defense" or revealed
		card.position=Vector2(41.0+(pitch-58.0)*.5+pitch*BRANCH_IDS.find(branch),66.0)
		card.size=Vector2(58,235)

func _build_mystery_nodes() -> void:
	for item in MYSTERY_TALENTS:
		var frame:=Panel.new()
		frame.name=str(item.id).to_pascal_case()
		frame.position=centers[item.id]-NODE_SIZE*.5
		frame.size=NODE_SIZE
		frame.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
		frame.add_theme_stylebox_override("panel",_style(DEFENSE_INDEX,0))
		var mark:=TextureRect.new()
		mark.position=Vector2(5,5)
		mark.size=Vector2(28,28)
		mark.texture=_glyph("defense_unknown")
		mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
		frame.add_child(mark)
		nodes.add_child(frame)
		mystery_nodes.append(frame)

func _apply_page() -> void:
	var category:=current_branch.is_empty()
	_layout_categories()
	_pan_active=false
	if _view_branch!=current_branch:
		_view_branch=current_branch
		if not category:_fit_chart()
	for branch in subtype_headers:
		for title in subtype_headers[branch]:
			title.visible=not category and branch==current_branch
	tree_viewport.visible=not category
	tree_hint.visible=not category
	for frame in mystery_nodes:frame.visible=current_branch=="defense"
	category_spread.visible=category
	_layout_progression_cards(false)
	headers.visible=not category
	nodes.visible=not category
	routes.visible=not category
	inspector.visible=true
	for branch in category_buttons:
		var card:Button=category_buttons[branch]
		card.disabled=not category
		card.focus_mode=Control.FOCUS_ALL if category else Control.FOCUS_NONE
	for id in node_buttons:
		var button:Button=node_buttons[id]
		var allowed:bool=not category and str(talent_by_id[id].branch)==current_branch and game.ledger.talent_available(id)
		button.visible=allowed
		button.disabled=not allowed
		button.focus_mode=Control.FOCUS_ALL if allowed else Control.FOCUS_NONE
	back_button.disabled=category
	back_button.focus_mode=Control.FOCUS_NONE if category else Control.FOCUS_ALL

func _focus_current_page() -> void:
	if current_branch.is_empty():
		var category:Button=category_buttons["magnet"]
		category.grab_focus()
	elif is_instance_valid(node_buttons.get(selected_id)):
		node_buttons[selected_id].grab_focus()

# Inspecting or buying a talent changes visible content in place. No global
# navigation lock is necessary, so its tactile recoil never delays the real
# operation or the next legal click. Persistence remains synchronous.
func _in_place_feedback(origin:Button=null) -> bool:
	if ButtonFeedback.has_pending_activation():return false
	if origin==null:return true
	if not is_instance_valid(origin) or not origin.is_visible_in_tree() or origin.disabled:return false
	var motion=ButtonFeedback.attach_button(origin)
	if is_instance_valid(motion):motion.ensure_activation_release()
	return true

func _request_branch(branch:String,origin:Button=null) -> void:
	if not is_open or opening or closing or not current_branch.is_empty() or branch not in BRANCH_IDS or not game.progression.branch_available(branch):return
	if not _in_place_feedback(origin):return
	game.sfx.cue("shop_click")
	current_branch=branch
	var index:=BRANCH_IDS.find(branch)
	selected_id=str(_last_branch_selection.get(branch,"electric_line" if branch=="defense" else ROOT_IDS[index]))
	if not game.ledger.talent_available(selected_id): selected_id=ROOT_IDS[index]
	_reset_meter_presentation()
	_apply_page()
	refresh()
	_focus_current_page()

func _request_categories(origin:Button=null) -> void:
	if not is_open or opening or closing or current_branch.is_empty():return
	if not _in_place_feedback(origin):return
	game.sfx.cue("panel_close")
	_last_branch_selection[current_branch]=selected_id
	current_branch=""
	_reset_meter_presentation()
	_apply_page()
	refresh()
	_focus_current_page()

func _build_nodes() -> void:
	for item:Dictionary in catalog:
		var id:String = item.id
		talent_by_id[id] = item
		var center:Vector2=centers[id]
		var button := Button.new()
		button.name = id.capitalize().replace(" ","")+"Talent"
		button.position = center-NODE_SIZE*.5
		button.size = NODE_SIZE
		button.icon = _glyph(id)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		button.add_theme_constant_override("icon_max_width",32)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.focus_mode = Control.FOCUS_ALL
		button.tooltip_text = ""
		button.set_meta("talent_id",id)
		button.pressed.connect(_request_selection.bind(id,button))
		button.focus_entered.connect(_focus_node.bind(id))
		nodes.add_child(button)
		node_buttons[id] = button
		var pips:Array[ColorRect]=[]
		var cap:int = item.max_rank
		for rank_index in range(cap):
			var pip := ColorRect.new()
			pip.name = "RankPip%d" % (rank_index+1)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pip.position = Vector2(NODE_SIZE.x*.5-(cap*5.0-1.0)*.5+rank_index*5.0,36.0)
			pip.size = Vector2(4,2)
			pip.color = Color("#314456")
			button.add_child(pip)
			pips.append(pip)
		rank_pips[id]=pips
	_relink_talent_focus()

var _focus_line_available := -1
func _relink_talent_focus() -> void:
	# Skip hidden Long Line in native keyboard navigation, restoring links after travel.
	_focus_line_available=int(game.ledger.talent_available("long_line"))
	for id in node_buttons:
		var button:Button=node_buttons[id]
		for pair in [["focus_neighbor_left",Vector2.LEFT],["focus_neighbor_right",Vector2.RIGHT],["focus_neighbor_top",Vector2.UP],["focus_neighbor_bottom",Vector2.DOWN]]:
			var neighbor := _nearest_direction(id,pair[1])
			button.set(pair[0],button.get_path_to(node_buttons[neighbor]) if neighbor!="" else NodePath(""))

func _nearest_direction(id:String, axis:Vector2) -> String:
	var origin:Vector2=centers[id]
	var best:=INF
	var target:=""
	for other in centers:
		if other==id or not talent_by_id.has(other) or str(talent_by_id[other].branch)!=str(talent_by_id[id].branch) or not game.ledger.talent_available(str(other)):continue
		var delta:Vector2=centers[other]-origin
		var forward:=delta.dot(axis)
		if forward<5.0:continue
		var sideways:=absf(delta.cross(axis))
		var metric:=forward+sideways*2.8
		if metric<best:best=metric;target=other
	return target

func _prereq_met(item:Dictionary) -> bool:
	var req:Dictionary=item.get("prerequisites",{})
	for previous in req.keys():
		if game.progression.rank(str(previous))<int(req[previous]):return false
	return true

func _on_progression_changed() -> void:
	if game==null:return
	if _last_progression!=game.progression:
		_last_progression=game.progression
		selected_id="magnet_pull"
		current_branch=""
		_last_branch_selection.clear()
		_reset_meter_presentation()
		_apply_page()
	if is_open:refresh()

func refresh() -> void:
	if game==null or catalog.is_empty():return
	var model = game.progression
	if _focus_line_available!=int(game.ledger.talent_available("long_line")): _relink_talent_focus()
	if not current_branch.is_empty() and not game.ledger.talent_available(selected_id):
		selected_id=ROOT_IDS[BRANCH_IDS.find(current_branch)]
	for id in node_buttons:
		var button:Button=node_buttons[id]
		var available:bool=not current_branch.is_empty() and str(talent_by_id[id].branch)==current_branch and game.ledger.talent_available(id)
		button.visible=available
		button.disabled=not available
		button.focus_mode=Control.FOCUS_ALL if available else Control.FOCUS_NONE
	var xp_cap:int=model.next_level_xp()
	level_label.text="Level %d" % model.level
	experience_label.text="%d / %d XP" % [model.xp,xp_cap] if xp_cap>0 else "MAX LEVEL"
	_present_header_xp(model,xp_cap)
	points_label.text="%d skill point%s" % [model.points,"" if model.points==1 else "s"]
	points_label.add_theme_color_override("font_color",POINT_COLOR if model.points>0 else (Color("#d4c4a6")))
	var reached:Dictionary={}
	var capacity:Dictionary={}
	for item:Dictionary in catalog:
		var id:String=item.id
		var branch:String=item.branch
		var index:=maxi(0,BRANCH_IDS.find(branch))
		var accent:Color=BRANCH_COLORS[index]
		var rank:int=model.rank(id)
		var cap:int=item.max_rank
		var unlocked:=_prereq_met(item)
		if not game.ledger.talent_available(id):
			states.erase(id)
			continue
		states[id]={"rank":rank,"available":unlocked,"can_buy":model.can_unlock(id)}
		reached[branch]=int(reached.get(branch,0))+rank
		capacity[branch]=int(capacity.get(branch,0))+cap
		var button:Button=node_buttons[id]
		var normal_state:=4 if rank>=cap else (2 if rank>0 else (1 if unlocked else 0))
		var displayed:=3 if selected_id==id else normal_state
		# The authoritative states above stay current for all 18 talents.
		# But hidden pages and unchanged visible medallions must not rebuild
		# expensive theme/tactile Controls on every rank or selection update.
		if not button.is_visible_in_tree():
			_visual_keys.erase(id)
			continue
		var visual_key:=Vector4i(displayed,normal_state,rank,cap)
		if _visual_keys.get(id,Vector4i(-1,-1,-1,-1))==visual_key:continue
		_visual_keys[id]=visual_key
		button.icon=_glyph(id,rank>0)
		button.add_theme_stylebox_override("normal",_style(index,displayed))
		button.add_theme_stylebox_override("hover",_style(index,displayed if selected_id==id else maxi(1,normal_state)))
		button.add_theme_stylebox_override("pressed",_style(index,displayed))
		button.add_theme_stylebox_override("hover_pressed",_style(index,displayed))
		button.add_theme_color_override("icon_normal_color",Color.WHITE if unlocked or rank>0 else Color(.68,.72,.73,.99))
		button.add_theme_color_override("icon_hover_color",Color.WHITE if unlocked or rank>0 else Color(.90,.91,.92,1))
		button.add_theme_color_override("icon_pressed_color",Color.WHITE if unlocked or rank>0 else Color(.80,.81,.83,1))
		var pips:Array=rank_pips[id]
		for i in range(pips.size()):
			var pip:ColorRect=pips[i]
			pip.color=Color("#86c7b3") if i<rank else Color("#435263")
		var state_name:="mastered" if rank>=cap else ("learned" if rank>0 else ("available" if unlocked else "locked"))
		button.accessibility_name="%s, %s, rank %d of %d" % [str(item.name),state_name,rank,cap]
		var motion=ButtonFeedback.component(button)
		if is_instance_valid(motion):motion.sync_visual(true)
	for branch in branch_totals:
		var count:Label=branch_totals[branch]
		count.text="%d / %d" % [int(reached.get(branch,0)),int(capacity.get(branch,0))]
		for medal in category_buttons[branch].get_children():
			if not medal.has_meta("preview_id"):continue
			var id:String=str(medal.get_meta("preview_id"))
			var allowed:bool=game.ledger.talent_available(id)
			medal.visible=allowed
			var stem:Node=category_buttons[branch].get_node_or_null(str(medal.name).replace("PreviewMedal","RouteStem"))
			if stem!=null:stem.visible=allowed
			var rank:int=model.rank(id)
			var unlocked:bool=_prereq_met(talent_by_id[id])
			medal.texture=_medal(BRANCH_IDS.find(branch),2 if rank>0 else (1 if unlocked else 0))
			medal.get_node("Glyph").texture=_glyph(id,rank>0)
	var active_catalog:Array[Dictionary]=[]
	if not current_branch.is_empty():
		var index:=BRANCH_IDS.find(current_branch)
		branch_heading.text=BRANCH_NAMES[index]
		branch_heading.add_theme_color_override("font_color",BRANCH_COLORS[index].lightened(.2))
		branch_heading_count.text="%d / %d" % [int(reached.get(current_branch,0)),int(capacity.get(current_branch,0))]
		for item in catalog:
			if str(item.branch)==current_branch and game.ledger.talent_available(str(item.id)):active_catalog.append(item)
		if current_branch=="defense":active_catalog.append_array(MYSTERY_TALENTS)
	var visible_centers:=centers.duplicate()
	if not game.ledger.talent_available("long_line"): visible_centers.erase("long_line")
	routes.present(active_catalog,visible_centers,states,selected_id)
	_refresh_inspector()

func _present_header_xp(model, xp_cap:int) -> void:
	var target:=clampf(float(model.xp)/float(xp_cap),0.0,1.0) if xp_cap>0 else 1.0
	var fresh:bool=_header_xp_model!=model or _header_xp_level<0
	var new_level:bool=_header_xp_level!=model.level
	if not fresh and not new_level and is_equal_approx(_header_xp_target,target):return
	if _header_xp_motion!=null and _header_xp_motion.is_valid():_header_xp_motion.kill()
	if fresh or ButtonFeedback.reduced_motion:
		if fresh:header_xp_meter.call("reset_compass")
		header_xp_meter.value=target
	else:
		if new_level:
			header_xp_meter.value=0.0
			if model.level>_header_xp_level:header_xp_meter.call("celebrate_level")
		_header_xp_motion=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_header_xp_motion.tween_property(header_xp_meter,"value",target,.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_header_xp_model=model
	_header_xp_level=model.level
	_header_xp_target=target

func _present_rank_meter(model,id:String,rank:int,cap:int,accent:Color) -> void:
	var fresh:bool=_rank_model!=model or _rank_key!=id or _rank_target<0.0
	if fresh:
		rank_meter.max_value=float(cap)
		rank_meter.set("segments",cap)
		rank_meter.set("accent",Color("#53d9c8"))
	if not fresh and is_equal_approx(_rank_target,float(rank)):return
	if _rank_motion!=null and _rank_motion.is_valid():_rank_motion.kill()
	if fresh or ButtonFeedback.reduced_motion or rank<_rank_target:
		rank_meter.value=float(rank)
	else:
		_rank_motion=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_rank_motion.tween_property(rank_meter,"value",float(rank),.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_rank_model=model
	_rank_key=id
	_rank_target=float(rank)

func _reset_meter_presentation() -> void:
	if _rank_motion!=null and _rank_motion.is_valid():_rank_motion.kill()
	if _header_xp_motion!=null and _header_xp_motion.is_valid():_header_xp_motion.kill()
	_rank_key=""
	_rank_target=-1.0
	_rank_model=null
	_header_xp_model=null
	_header_xp_level=-1
	_header_xp_target=-1.0

func _refresh_inspector() -> void:
	if not talent_by_id.has(selected_id) or not game.ledger.talent_available(selected_id):return
	var item:Dictionary=talent_by_id[selected_id]
	var model=game.progression
	var branch:=maxi(0,BRANCH_IDS.find(str(item.branch)))
	var accent:Color=BRANCH_COLORS[branch]
	var rank:int=model.rank(selected_id)
	var cap:int=item.max_rank
	var prereq_ok:=_prereq_met(item)
	detail_branch.text=str(item.get("subtype",BRANCH_NAMES[branch])).to_upper()
	detail_branch.add_theme_color_override("font_color",accent.darkened(.52))
	detail_name.text=str(item.name)
	detail_illustration.texture=_illustration(selected_id)
	# The full-color original artwork belongs only to a truly learned rank.
	# Re-evaluate the selected talent on every inspector refresh/slot change.
	detail_illustration.material=null if rank>0 else _unlearned_illustration_material
	detail_icon.texture=_glyph(selected_id,rank>0)
	detail_icon.modulate=Color.WHITE if prereq_ok or rank>0 else Color(.88,.89,.90,1)
	detail_medal.texture=_medal(branch,3)
	detail_rank.text="Rank %d / %d" % [rank,cap]
	_present_rank_meter(model,selected_id,rank,cap,accent)
	# Use the current world-to-meters scale, including edited tuning.
	description.text=str(model.talent(selected_id,game.rules).description)
	# Every manuscript description shares its measured two-line writing
	# space. The normalized detail vignette always occupies one fixed slot;
	# font wrapping can no longer move or scale the art into another field.
	var req:Dictionary=item.get("prerequisites",{})
	if req.is_empty():
		requirements.text="[color=#466b4b]No required talents[/color]"
	else:
		var rows:=PackedStringArray()
		for previous in req.keys():
			var needed:int=req[previous]
			var met:bool=model.rank(str(previous))>=needed
			if not game.ledger.talent_available(str(previous)):
				rows.append("[color=#91492e]Reach Wreckwater[/color]")
				continue
			var req_title:String=str(talent_by_id.get(previous,{}).get("name",previous))
			rows.append("[color=%s]%s %s  R%d[/color]" % ["#37634b" if met else "#91492e","+" if met else "-",req_title,needed])
		requirements.text="
".join(rows)
	unlock_button.disabled=not model.can_unlock(selected_id) or game.ledger.persistence_blocked or not game.ledger.talent_available(selected_id)
	status_label.add_theme_color_override("font_color",MUTED_COLOR if unlock_button.disabled else INK_ACCENT)
	if rank>=cap:
		unlock_button.text="Mastered"
		status_label.text=""
	elif not prereq_ok:
		unlock_button.text="Locked  |  1 point"
		status_label.text=""
	elif model.points<1:
		unlock_button.text="Unlock  |  1 point" if rank==0 else "Upgrade  |  1 point"
		status_label.text=""
	elif game.ledger.persistence_blocked:
		unlock_button.text="Save unavailable"
		status_label.text="Load a writable save to continue"
	else:
		unlock_button.text="Unlock  |  1 point" if rank==0 else "Upgrade  |  1 point"
		status_label.text=""
	if current_branch.is_empty():
		unlock_button.disabled=true
		unlock_button.text="Choose discipline"
		status_label.text=""
	unlock_button.accessibility_name="%s, %s" % [unlock_button.text,str(item.name)]

func _request_selection(id:String,origin:Button) -> void:
	if not is_open or opening or closing or current_branch.is_empty() or not talent_by_id.has(id) or str(talent_by_id[id].branch)!=current_branch or not game.ledger.talent_available(id):return
	if not _in_place_feedback(origin):return
	game.sfx.cue("shop_click")
	selected_id=id
	_last_branch_selection[current_branch]=id
	refresh()
	if not ButtonFeedback.reduced_motion:
		if _flash!=null and _flash.is_valid():_flash.kill()
		_flash=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_flash.tween_property(detail_icon,"modulate:a",1.0,.16).from(.56)
		_flash.parallel().tween_property(detail_illustration,"modulate:a",1.0,.18).from(.25)

func _request_unlock(origin:Button) -> void:
	if not is_open or opening or closing or current_branch.is_empty() or str(talent_by_id.get(selected_id,{}).get("branch",""))!=current_branch or not game.progression.can_unlock(selected_id) or game.ledger.persistence_blocked or not game.ledger.talent_available(selected_id):return
	var id:=selected_id
	if not _in_place_feedback(origin):return
	# Spend the actual saved point now, in the native pressed callback.
	# Recoil and the already-present rank tween are independent visuals.
	game.sfx.cue("shop_click")
	if game.purchase_talent(id):
		# purchase_talent emits progression_changed synchronously; the bound
		# listener already refreshed the true rank, points and animated meter.
		status_label.text="Talent learned!" if game.progression.rank(id)==1 else "Talent improved!"
		status_label.add_theme_color_override("font_color",Color("#326241"))
		if not ButtonFeedback.reduced_motion:
			if _flash!=null and _flash.is_valid():_flash.kill()
			var base_color:Color=detail_icon.modulate
			_flash=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_flash.tween_property(detail_icon,"modulate",base_color,.34).from(Color(1.0,.88,.55,1.0))
			_flash.parallel().tween_property(points_label,"modulate",Color.WHITE,.34).from(Color(1,.83,.45,1))
	else:
		status_label.text="Could not save this talent"
		status_label.add_theme_color_override("font_color",Color("#a0402d"))

func request_open(origin:Button=null) -> void:
	if is_open or game==null or not game.can_open_talents():return
	if not _in_place_feedback(origin):return
	if origin!=null:game.sfx.cue("shop_click")
	set_open(true,origin==null)

func request_toggle() -> void:
	# K is a true toggle. ESC only dismisses, so two ESC presses during
	# closing cannot accidentally reopen the chart or open ordinary Pause.
	if closing:
		game.sfx.cue("shop_click")
		_animate_book(true)
	elif is_open:
		request_close()
	else:
		request_open()

func request_close(origin:Button=null) -> void:
	if not is_open or closing:return
	if not _in_place_feedback(origin):return
	game.sfx.cue("panel_close")
	_animate_book(false)

func _stop_book_motion() -> void:
	_book_epoch+=1
	if _reveal!=null and _reveal.is_valid():_reveal.kill()
	_reveal=null

func _present_book_progress(value:float) -> void:
	_book_progress=clampf(value,0.0,1.0)
	opening_pages.set("progress",_book_progress)
	opening_pages.modulate.a=smoothstep(0.0,.12,_book_progress)
	backing.color.a=_backing_alpha*smoothstep(0.0,.26,_book_progress)
	# Once the physical pages have settled, let their actual interactive
	# ink emerge over the exact same image. Hit handlers remain guarded.
	var ink:=smoothstep(.86,1.0,_book_progress)
	chart.visible=ink>0.0
	chart.modulate.a=ink

func _finish_opening(epoch:int) -> void:
	if epoch!=_book_epoch or not is_open:return
	opening=false
	closing=false
	_present_book_progress(1.0)
	opening_pages.hide()
	chart.show()
	_apply_page()
	refresh()
	_focus_current_page()

func _finish_closing(epoch:int) -> void:
	if epoch!=_book_epoch:return
	is_open=false
	_pan_active=false
	opening=false
	closing=false
	_book_progress=0.0
	opening_pages.set("progress",0.0)
	opening_pages.hide()
	chart.hide()
	chart.modulate.a=1.0
	backing.hide()
	backing.color.a=_backing_alpha
	_reset_meter_presentation()
	game.hud.refresh()

func _animate_book(open_book:bool) -> void:
	_stop_book_motion()
	var epoch:=_book_epoch
	opening=open_book
	closing=not open_book
	_pan_active=false
	game._clear_steering()
	# Do not leave a focused skill or Close button underneath the cover.
	var focus:=get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus) and chart.is_ancestor_of(focus):focus.release_focus()
	if ButtonFeedback.reduced_motion:
		if open_book:_finish_opening(epoch)
		else:_finish_closing(epoch)
		return
	opening_pages.show()
	_present_book_progress(_book_progress)
	var target:=1.0 if open_book else 0.0
	var duration:float=(BOOK_OPEN_SECONDS if open_book else BOOK_CLOSE_SECONDS)*absf(target-_book_progress)
	if duration<=.001:
		if open_book:_finish_opening(epoch)
		else:_finish_closing(epoch)
		return
	_reveal=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_reveal.tween_method(_present_book_progress,_book_progress,target,duration).set_trans(Tween.TRANS_LINEAR)
	if open_book:
		_reveal.tween_callback(_finish_opening.bind(epoch))
	else:
		_reveal.tween_callback(_finish_closing.bind(epoch))

func set_open(value:bool,audible:bool=true) -> void:
	if game==null:return
	if value:
		if is_open or not game.can_open_talents():return
		is_open=true
		_reset_meter_presentation()
		current_branch=""
		selected_id="electric_line" if game.progression.branch_available("defense") else "magnet_pull"
		_last_branch_selection.clear()
		_apply_page()
		refresh()
		_book_progress=0.0
		backing.show()
		if audible:game.sfx.cue("shop_click")
		_animate_book(true)
		game.hud.refresh()
	else:
		# Slot/travel/title lifecycle uses silent immediate cleanup; an ordinary
		# user dismissal always uses request_close and the real hinge animation.
		if not is_open:return
		if audible:
			request_close()
			return
		_stop_book_motion()
		if _flash!=null and _flash.is_valid():_flash.kill()
		detail_icon.modulate=Color.WHITE
		detail_illustration.modulate.a=1.0
		points_label.modulate=Color.WHITE
		_finish_closing(_book_epoch)
