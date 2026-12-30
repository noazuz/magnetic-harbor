extends Label
## Non-dialogue fixed-size labels: fit actual live glyphs to authors' bounds.
## No per-frame polling; dynamic text/rect changes schedule one fit.
var _base_size:int
var _last_key:=""
var _queued:=false

func _ready()->void:
	_base_size=get_theme_font_size("font_size")
	clip_text=true
	resized.connect(_schedule)
	minimum_size_changed.connect(_schedule)
	visibility_changed.connect(_schedule)
	_schedule()

func _schedule()->void:
	if _queued:return
	_queued=true
	_fit.call_deferred()

func _fit()->void:
	_queued=false
	if not is_inside_tree() or size.x<=3 or size.y<=3:return
	var key:=text+"|"+str(size)
	if key==_last_key:return
	_last_key=key
	var font:=get_theme_font("font")
	var fs:=_base_size
	while fs>7 and (font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>size.x-2.0 or font.get_height(fs)>size.y-1.0):
		fs-=1
	if get_theme_font_size("font_size")!=fs:add_theme_font_size_override("font_size",fs)
