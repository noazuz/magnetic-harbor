extends SceneTree
const Tuning = preload("res://scripts/harbor_tuning.gd")
const Rules = preload("res://scripts/upgrade_rules.gd")
const DiveState = preload("res://scripts/dive_state.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func expect(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)
func fields(obj: Object) -> Dictionary:
	var result: Dictionary = {}
	for p in obj.get_property_list():
		result[String(p.name)] = p
	return result
func verify_aliases(obj: Object, aliases: Dictionary, label: String) -> void:
	var props := fields(obj)
	for key in aliases:
		var alias: String = aliases[key]
		if not props.has(key) or not props.has(alias):
			expect(false, label + " missing " + key)
			continue
		var native: Dictionary = props[key]
		var ua: Dictionary = props[alias]
		expect((native.usage & PROPERTY_USAGE_STORAGE) != 0 and (native.usage & PROPERTY_USAGE_EDITOR) == 0, label + " hidden native field " + key)
		expect((ua.usage & PROPERTY_USAGE_STORAGE) == 0 and (ua.usage & PROPERTY_USAGE_EDITOR) != 0 and native.type == ua.type, label + " actual inspector alias " + alias)
		var expected: Variant = obj.get(key)
		if obj is Rules and key in ["line_base","line_increment","speed_base","speed_increment"]:
			expected = obj.meters(float(expected))
		expect(expected == obj.get(alias), label + " equivalent value in displayed unit " + key)
func _run() -> void:
	var tuning: Tuning = preload("res://balance/harbor_tuning.tres").duplicate(true)
	var rules: Rules = preload("res://balance/upgrade_rules.tres").duplicate(true)
	expect(tuning.valid() and rules.valid(),"Original balance .tres values load with old keys")
	verify_aliases(tuning,{"sink_speed":"швидкість_занурення","sink_response":"плавність_занурення","steering_response":"реакція_на_керування","braking_response":"реакція_гальмування","load_drag_per_find":"уповільнення_від_знахідки","mouse_dead_zone":"мертва_зона_миші","full_steer_distance":"дистанція_повного_керування","pickup_radius":"радіус_підбирання","floor_clearance":"відстань_від_дна","puck_radius":"радіус_магніту","cast_reach_per_line_pixel":"множник_дальності_закидання","descend_entry_depth":"глибина_входу_у_воду","entry_seconds":"тривалість_входу_у_воду","cast_base_seconds":"основний_час_закидання","cast_seconds_per_pixel":"час_закидання_на_піксель","cast_windup_fraction":"частка_замаху","cast_arc_height":"висота_траєкторії","cast_arc_per_pixel":"приріст_висоти_дуги","dock_lift_seconds":"час_підйому_на_причал","snap_return_seconds":"час_повернення_після_обриву","snap_hold_seconds":"пауза_після_обриву","camera_follow_response":"плавність_слідування_камери","camera_return_response":"плавність_повернення_камери","camera_height_fraction":"положення_магніту_на_екрані","keyboard_cast_step":"крок_прицілу_клавіатурою","waterline_click_slop":"допуск_натискання_біля_води","left_water_limit":"ліва_межа_води","cast_min_x":"мінімальна_точка_закидання","right_edge_padding":"відступ_від_правого_краю","splash_seconds":"тривалість_сплеску","pickup_seconds":"тривалість_підбирання","credit_seconds":"тривалість_анімації_монет","stock_pop_seconds":"тривалість_анімації_запасів","timer_urgent_seconds":"поріг_попередження_таймера","item_names":"назви_знахідок","item_prices":"ціни_знахідок","spawn_kinds":"типи_знахідок_на_місцях","spawn_x":"координати_місць_знахідок","height_above_bed":"висота_знахідок_над_дном","suspended_depth":"глибина_плаваючих_знахідок","spawn_interval":"інтервал_появи_знахідок","emerge_seconds":"тривалість_появи_знахідки","arrival_drift":"зміщення_під_час_появи","spawn_scatter":"розкид_місця_появи","lost_item_sink_speed":"швидкість_загубленої_знахідки","loss_sink_distance":"відстань_падіння_знахідки","loss_fade_seconds":"тривалість_згасання_знахідки","loss_relocation":"відстань_повторної_появи","initial_debris_sites":"початкові_місця_знахідок","shallow_drift_sites":"пріоритетні_мілководні_місця"}, "Tuning")
	var tuning_fields := fields(tuning)
	for key in ["reel_speed", "reel_base_seconds", "surface_collar"]:
		expect(tuning_fields.has(key) and (tuning_fields[key].usage & PROPERTY_USAGE_STORAGE) != 0 and (tuning_fields[key].usage & PROPERTY_USAGE_EDITOR) == 0, "Deprecated parameter retained only for compatibility: " + key)
	expect(not tuning_fields.has("швидкість_змотування") and not tuning_fields.has("основний_час_змотування") and not tuning_fields.has("відступ_від_поверхні"), "Obsolete parameters are absent from inspector")
	verify_aliases(rules,{"line_base":"початкове_значення_волосіні","line_increment":"приріст_волосіні","line_cap":"максимальний_рівень_волосіні","line_first_price":"перша_ціна_волосіні","line_price_growth":"множник_зростання_ціни_волосіні","time_base":"початкове_значення_часу","time_increment":"приріст_часу","time_cap":"максимальний_рівень_часу","time_first_price":"перша_ціна_часу","time_price_growth":"множник_зростання_ціни_часу","speed_base":"початкове_значення_швидкості","speed_increment":"приріст_швидкості","speed_cap":"максимальний_рівень_швидкості","speed_first_price":"перша_ціна_швидкості","speed_price_growth":"множник_зростання_ціни_швидкості","value_multiplier":"множник_ціни_знахідок","value_first_price":"ціна_покращення_вартості","value_cap":"максимальний_рівень_вартості","spawn_base":"початкове_значення_появи","spawn_multiplier":"множник_прискорення_появи","spawn_cap":"максимальний_рівень_появи","spawn_first_price":"перша_ціна_появи","spawn_price_growth":"множник_зростання_ціни_появи"}, "Rules")
	tuning.set("швидкість_занурення",31.0)
	tuning.set("ціни_знахідок",PackedInt32Array([2,3,4,5,6,7]))
	rules.set("перша_ціна_появи",55)
	expect(tuning.sink_speed==31.0 and tuning.item_prices[5]==7 and rules.spawn_first_price==55,"Localized setter updates actual tuning")
	expect(tuning.duplicate(true).sink_speed==31.0 and rules.duplicate(true).price("spawn",0)==55,"Resource duplication preserves stable storage")
	var file := "user://mh-tuning-locale-" + str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec()) + ".tres"
	assert(not FileAccess.file_exists(file))
	expect(ResourceSaver.save(tuning,file)==OK,"Save edited tuning resource")
	var serialized := FileAccess.get_file_as_string(file)
	expect("sink_speed = 31.0" in serialized and "швидкість_занурення" not in serialized and "ціни_знахідок" not in serialized,"Serialized resource keeps stable English storage keys only")
	var loaded: Tuning = ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_IGNORE)
	expect(loaded!=null and loaded.sink_speed==31.0 and loaded.item_prices[0]==2 and loaded.valid(),"Resource reload honors edits")
	DirAccess.remove_absolute(file)
	var state := DiveState.new()
	var state_fields := fields(state)
	expect(state_fields.has("налаштування_гавані") and (state_fields["налаштування_гавані"].usage & PROPERTY_USAGE_EDITOR) != 0 and state_fields.has("правила_покращень") and (state_fields["правила_покращень"].usage & PROPERTY_USAGE_EDITOR) != 0,"Scene resource selectors exposed in Ukrainian")
	state.set("налаштування_гавані", tuning)
	state.set("правила_покращень", rules)
	expect(state.tuning==tuning and state.rules==rules,"Scene inspector selectors preserve director API")
	state.tuning=loaded
	expect(state.get("налаштування_гавані")==loaded,"Programmatic legacy resource setter remains compatible")
	state.free()
	print("TUNING_LOCALE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
