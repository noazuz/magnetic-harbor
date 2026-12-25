extends SceneTree
## Gameplay-specific art and surface material regressions; no persistent profile.
const SurfaceView = preload("res://scripts/surface_view.gd")
const Chart = preload("res://art/brasswater.png")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _opaque_pixels(im: Image) -> int:
	var count := 0
	for y in range(im.get_height()):
		for x in range(im.get_width()):
			if im.get_pixel(x,y).a > 0.5:
				count += 1
	return count

func _connected(im: Image) -> bool:
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	for y in range(im.get_height()):
		for x in range(im.get_width()):
			var at := Vector2i(x,y)
			if im.get_pixelv(at).a > 0.5 and queue.is_empty():
				queue.append(at)
				visited[at] = true
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		for delta: Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
			var p := at+delta
			if p.x>=0 and p.y>=0 and p.x<im.get_width() and p.y<im.get_height() and not visited.has(p) and im.get_pixelv(p).a>0.5:
				visited[p] = true
				queue.append(p)
	return visited.size() == _opaque_pixels(im) and visited.size() >= 15

func _bed(chart: Image, x: int) -> int:
	var p := chart.get_pixel(x,786)
	return p.r8+p.g8*256

func _run() -> void:
	var game = load(str(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	game.save_path = ""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	await process_frame
	var surface: SurfaceView = game.renderer.surface_view
	for flap: float in [-1.0,0.0,1.0]:
		var bird := Image.create_empty(13,11,false,Image.FORMAT_RGBA8)
		surface._paint_gull(bird,Vector2i(6,5),flap)
		_check(_connected(bird),"Every gull pose is a single continuous silhouette: "+str(flap))
	var actual := surface.pier_sprite.texture.get_image()
	var source := surface.pier
	if actual.get_format() != source.get_format():
		actual.convert(source.get_format())
	# The texture importer extends only RGB into transparent borders. Compare
	# opacity and visible content, not the unused transparent texel colours.
	var faithful := actual.get_size() == source.get_size()
	if faithful:
		for y in range(source.get_height()):
			for x in range(source.get_width()):
				var a := actual.get_pixel(x,y)
				var b := source.get_pixel(x,y)
				if a.a8 != b.a8 or (b.a8>0 and a != b):
					faithful = false
					break
			if not faithful:
				break
	_check(faithful,"Actual authored pier texture preserves all visible rebuilt artwork")
	var chart: Image = Chart.duplicate()
	var wood_contact := true
	for y in range(96,_bed(chart,6)-3):
		var x := 5
		if actual.get_pixel(x,y).a < 0.5:
			wood_contact = false
			break
	_check(wood_contact,"House stands on timber from deck to the actual seabed")
	var clear_water := 0
	var submerged := 0
	for y in range(124,_bed(chart,12)-8):
		for x in range(0,21):
			submerged += 1
			if actual.get_pixel(x,y).a < 0.4:
				clear_water += 1
	_check(clear_water > submerged * 0.60,"Open water beneath the house replaces the solid brick wall")
	for foot: int in [5,24,57,92,129]:
		var solid := 0
		for dx in range(-3,4):
			if actual.get_pixel(foot+dx,_bed(chart,foot+dx)-1).a > 0.5:
				solid += 1
		_check(solid >= 6,"Bed-attached timber footing at "+str(foot))
	var contact := surface.pier_sprite.material as ShaderMaterial
	_check(contact != null and contact.shader.resource_path.ends_with("pier_water_contact.gdshader"),"Authored dock has its own wet-contact material")
	var all_aligned := true
	for post_x: int in [5,24,57,92,129]:
		for y in range(86,106):
			if actual.get_pixel(post_x,y).a < 0.5:
				all_aligned = false
	_check(all_aligned,"Dry upper supports align directly with submerged posts, no gaps")
	var waves: ColorRect = game.renderer.wave_strip
	_check(waves.position.y == 92.0 and waves.size == Vector2(960,26),"Wave strip stays at fixed gameplay waterline")
	_check(waves.mouse_filter == Control.MOUSE_FILTER_IGNORE,"Wave material never intercepts casting clicks")
	_check((waves.material as ShaderMaterial).shader.resource_path.ends_with("gameplay_waves.gdshader"),"Separate gameplay-only wave shader")
	_check((waves.material as ShaderMaterial).get_shader_parameter("pier_mask") == surface.pier_sprite.texture,"Waves know the real dock footprint, not a rectangular fade")
	var old_limit: float = game.SURFACE
	game.phase = 7.5
	game.renderer._present_waves(Vector2i.ZERO)
	surface.present(game.phase,Vector2i.ZERO)
	_check(contact.get_shader_parameter("phase_seconds") == 7.5,"Dock wet band moves with sea phase")
	_check(waves.visible and (waves.material as ShaderMaterial).get_shader_parameter("phase_seconds") == 7.5,"Wave material tracks gameplay rather than global time")
	game.renderer._present_waves(Vector2i(0,130))
	_check(not waves.visible,"Wave strip disabled when camera is below the surface")
	game.renderer._present_waves(Vector2i.ZERO)
	_check(game.SURFACE == old_limit,"Visual wave motion has no physics effect")
	if DisplayServer.get_name() != "headless":
		var args := OS.get_cmdline_user_args()
		game._draw_frame()
		await process_frame
		await RenderingServer.frame_post_draw
		var first := root.get_texture().get_image()
		var off: Image
		waves.hide()
		await process_frame
		await RenderingServer.frame_post_draw
		off = root.get_texture().get_image()
		_check(first.get_data()!=off.get_data(),"Real native framebuffer contains the new shader")
		if not args.is_empty():
			_check(first.save_png(args[0].path_join("quay-gameplay.png"))==OK,"Native coast screenshot")
			_check(off.save_png(args[0].path_join("quay-no-waves.png"))==OK,"Shader-off comparison")
		waves.show()
		game.phase = 11.2
		game.renderer._present_waves(Vector2i.ZERO)
		await process_frame
		await RenderingServer.frame_post_draw
		var second := root.get_texture().get_image()
		_check(second.get_data()!=first.get_data(),"Native wave phase visibly advances")
		if not args.is_empty():
			_check(second.save_png(args[0].path_join("quay-phase.png"))==OK,"Second native wave phase")
	print("QUAY VISUALS ", checks-failures, "/", checks)
	quit(1 if failures else 0)

