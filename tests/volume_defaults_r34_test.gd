
extends SceneTree
## Isolated new and existing preferences via actual game entry point.
const Tuning := preload("res://scripts/menu_tuning.gd")
var game
var menu
var checks := 0
var fails := 0
var test_prefix := "user://volume-default-test-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
var active_path := ""

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(label)

func _prepare(node: Node) -> void:
	if node.get_script() != null and node.get_script().resource_path == "res://scripts/harbor.gd":
		node.save_path = ""
		node.slot_directory_override = test_prefix + "-slots"
		for panel in node.find_children("*","Panel",true,false):
			if panel.get_script() != null and panel.get_script().resource_path == "res://scripts/menu_settings.gd":
				panel.config_path = active_path
				break

func load_profile(suffix: String, expected_music: float, expected_effects: float, expected_full: bool = true, expected_reduced: bool = false) -> void:
	active_path = test_prefix + "-" + suffix + ".cfg"
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	game = current_scene
	menu = game.title_menu
	await process_frame
	var prefs = menu.preferences
	check(prefs.config_path == active_path,suffix + " isolated profile bound")
	check(is_equal_approx(prefs.music.value,expected_music),suffix + " music slider")
	check(is_equal_approx(prefs.effects.value,expected_effects),suffix + " effects slider")
	check(is_equal_approx(game.sfx.music_level,expected_music/100.0),suffix + " music audio gain")
	check(is_equal_approx(game.sfx.effects_level,expected_effects/100.0),suffix + " effects audio gain")
	check(prefs.full == expected_full and prefs.reduced == expected_reduced,suffix + " display prefs preserved")
	check(is_equal_approx(game.sfx.base_volume.shop_click,db_to_linear(-21.0)),suffix + " R34 button click gain remains -21")
	check(is_equal_approx(game.sfx.voices.shop_click.volume_linear,db_to_linear(-21.0)*expected_effects/100.0),suffix + " shared click scales by effects slider")
	var labels: Array[String] = []
	for child in prefs.find_children("*","Label",true,false):
		labels.append(child.text)
	check(labels.has("%d%%" % expected_music) and labels.has("%d%%" % expected_effects),suffix + " displayed percentages")

func persist_fixture(suffix: String, values: Dictionary) -> void:
	var config := ConfigFile.new()
	for k in values:
		var pair: PackedStringArray = k.split("/")
		config.set_value(pair[0],pair[1],values[k])
	check(config.save(test_prefix+"-"+suffix+".cfg") == OK,suffix + " fixture saved privately")

func _run() -> void:
	root.child_entered_tree.connect(_prepare)
	var defaults := Tuning.new()
	check(defaults.music_volume == 50 and defaults.effects_volume == 50,"Resource code defaults 50/50")
	await load_profile("fresh",50,50)
	check(not FileAccess.file_exists(active_path),"Fresh defaults don't write a preference on startup")
	menu.preferences.music.value = 30
	menu.preferences.effects.value = 65
	menu.preferences.flush()
	var saved := ConfigFile.new()
	check(saved.load(active_path)==OK and saved.get_value("audio","music")==30 and saved.get_value("audio","effects")==65,"User customization still persists")
	await load_profile("fresh",30,65)
	persist_fixture("explicit",{"audio/music":0,"audio/effects":70,"display/fullscreen":false,"display/reduced_motion":true})
	await load_profile("explicit",0,70,false,true)
	persist_fixture("partial",{"audio/effects":0})
	await load_profile("partial",50,0)
	persist_fixture("invalid",{"audio/music":"bad-value","audio/effects":75})
	await load_profile("invalid",50,75)
	# Existing pause/mute state remains controlled by the old audio policy.
	game.sfx.set_muted(true)
	check(game.sfx.muted,"Mute control still works")
	print("R34 volume defaults/persistence %d/%d checks; %d failed" % [checks-fails,checks,fails])
	quit(0 if fails == 0 else 1)

