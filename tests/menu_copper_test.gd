extends SceneTree
## Theme smoke check: validates menu assets without opening the real user save.
var verified := 0
var errors: PackedStringArray = []

func _initialize() -> void:
	var theme := load("res://balance/menu_theme.tres") as Theme
	if theme == null:
		push_error("Menu theme could not load")
		quit(1)
		return
	_style(theme, "Panel", "panel", "panel")
	_style(theme, "Button", "normal", "button")
	_style(theme, "Button", "hover", "button_hover")
	_style(theme, "Button", "pressed", "button_pressed")
	_style(theme, "Button", "hover_pressed", "button_pressed")
	_style(theme, "Button", "disabled", "button_disabled")
	_style(theme, "Button", "focus", "button_focus")
	_style(theme, "Primary", "normal", "button_hover")
	_style(theme, "Primary", "hover", "button_hover")
	_style(theme, "Primary", "pressed", "button_pressed")
	_style(theme, "HSlider", "focus", "button_focus")
	_check(theme.get_type_variation_base("MenuAction") == &"Button", "MenuAction inherits button appearance")
	_check(theme.get_type_variation_base("Primary") == &"MenuAction", "Primary inherits all button feedback")
	_check(theme.get_color("font_color", "Button").get_luminance() > 0.65, "Cream button text")
	_check(theme.get_color("font_disabled_color", "Button").get_luminance() < theme.get_color("font_color", "Button").get_luminance(), "Disabled text distinguishable")
	_check(theme.default_font != null, "Menu typography preserved")
	for scene_path in ["res://scenes/ui/title_menu.tscn", "res://scenes/ui/voyage_button.tscn"]:
		var packed := load(scene_path) as PackedScene
		if packed == null:
			errors.append("Could not load "+scene_path)
			continue
		var view := packed.instantiate() as Control
		if view == null:
			errors.append("Could not instantiate "+scene_path)
			continue
		_check(view.theme == theme, "Shared themed scene: "+scene_path)
		_walk(view)
		view.free()
	print("COPPER MENU: ", verified, " checks; ", errors.size(), " failures")
	for failure in errors:
		push_error(failure)
	quit(0 if errors.is_empty() else 1)

func _style(theme: Theme, kind: String, property: String, style_name: String) -> void:
	_check(theme.has_stylebox(property, kind), kind+"/"+property+" explicitly defined")
	var box := theme.get_stylebox(property, kind)
	var expected := "res://scenes/ui/copper/"+style_name+".tres"
	_check(box.resource_path == expected, kind+"/"+property+" uses "+style_name)

func _walk(node: Node) -> void:
	if node is Button:
		var button := node as Button
		var kind := button.theme_type_variation
		_check(kind in [&"", &"MenuAction", &"Primary"], "Supported menu button variant: "+String(node.name))
		for style in ["normal", "hover", "pressed", "disabled", "focus"]:
			_check(not button.has_theme_stylebox_override(style), "No old skin override: "+String(node.name)+"/"+style)
	for child in node.get_children():
		_walk(child)

func _check(result: bool, message: String) -> void:
	verified += 1
	if not result:
		errors.append(message)
