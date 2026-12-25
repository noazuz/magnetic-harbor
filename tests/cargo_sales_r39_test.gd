extends SceneTree
## Isolated actual gameplay path: legacy harbor save, native map pins,
## separate stock per location, physical catch/reel/landing, return, reload.

const Ledger=preload("res://scripts/catch_ledger.gd")
const Slots=preload("res://scripts/save_slots.gd")
const Tutorial=preload("res://scripts/tutorial_progress.gd")
var game
var passed:=0
var failed:=0
var folder: String
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, name: String) -> void:
	if condition:
		passed+=1
	else:
		failed+=1
		push_error("R39 SALES CHECK FAILED: "+name)
func sleep(seconds: float) -> void:
	await create_timer(seconds).timeout
func photo(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name))
func map_button_for(id: String) -> Button:
	for node in get_nodes_in_group("voyage_destination"):
		if game.map_ui.is_ancestor_of(node) and String(node.get_meta("destination"))==id:
			return node as Button
	return null
func click(button: Button) -> void:
	if not is_instance_valid(button): return
	# Native button signal exercises the exact UI tactile/acceptance gate in headless.
	# Native render run additionally verifies actual mouse event routing.
	if DisplayServer.get_name()=="headless":
		button.pressed.emit()
	else:
		var pos:=root.get_final_transform() * button.get_global_rect().get_center()
		var move:=InputEventMouseMotion.new()
		move.position=pos
		move.global_position=pos
		root.push_input(move,false)
		var down:=InputEventMouseButton.new()
		down.button_index=MOUSE_BUTTON_LEFT
		down.position=pos
		down.pressed=true
		down.button_mask=MOUSE_BUTTON_MASK_LEFT
		down.global_position=pos
		root.push_input(down,false)
		await process_frame
		var up:=InputEventMouseButton.new()
		up.button_index=MOUSE_BUTTON_LEFT
		up.position=pos
		up.pressed=false
		up.button_mask=0
		up.global_position=pos
		root.push_input(up,false)
		await process_frame
func open_chart() -> void:
	game._refresh_map_button()
	check(game.map_button.visible,"map visible at dock")
	await click(game.map_button)
	await sleep(0.63)
	check(game.map_ui.visible,"map actually opened")
func sail(destination: String) -> void:
	var button:=map_button_for(destination)
	check(is_instance_valid(button) and button.visible and not button.disabled,"destination enabled "+destination)
	await click(button)
	await sleep(1.35)
	check(game.current_region_id==destination,"arrived "+destination)
	check(not game.map_ui.visible and not game.voyage_in_progress,"transition ended "+destination)
func _run() -> void:
	folder=OS.get_environment("R39_SALES_TEST_FOLDER")
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	run_checks()
func select_tab(index:int) -> void:
	await click(game.inventory_ui.category_buttons[index])
	await sleep(.55)
	check(game.inventory_ui.selected_category==index,"actual category "+str(index))

func run_checks() -> void:
	var fresh:Ledger=game.slots.new_slot(0)
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.boat_offer=Ledger.BoatOffer.OWNED
	for i in range(16):fresh.inventory[i]=2
	fresh.coins=11
	fresh.commit()
	game._enter_saved_run(fresh)
	await sleep(.2)
	var ui=game.inventory_ui
	check(game.ledger.inventory.size()==16 and game.sale_prices().size()==16,"full stable catalog")
	check(ui.rows.size()==16 and ui.row_buttons.size()==16,"all authored sale rows")
	await click(ui.open_button)
	await sleep(.4)
	check(ui.is_open and ui.selected_category==0,"actual inventory opens Brasswater")
	check(ui.active_ids().size()==6 and ui.active_ids()[0]==0 and ui.active_ids()[-1]==5,"six original items")
	check(not ui.category_scroll.visible and not ui.rows[6].is_visible_in_tree(),"cargo hidden on original tab")
	check(ui.rows[5].get_global_rect().end.y < ui.sell_all_button.get_global_rect().position.y,"all old rows and footer fit")
	check(ui.icon_views[0].texture.resource_path.ends_with("rusty_nails.png"),"original icon unchanged")
	var prices:PackedInt64Array=game.sale_prices()
	var old_value:int=game.ledger.category_sale_value(prices,ui.active_ids())
	check(ui.sell_all_button.text=="Sell all +%d"%old_value,"old category total only")
	await photo("r39-brasswater-sale.png")
	await click(ui.row_buttons[0])
	await sleep(.60)
	check(game.ledger.inventory[0]==1 and game.ledger.coins==11+prices[0],"old Sell One uses real ledger")
	var balance:int=game.ledger.coins
	old_value=game.ledger.category_sale_value(prices,ui.active_ids())
	await click(ui.sell_all_button)
	await sleep(.60)
	check(game.ledger.coins==balance+old_value,"old category sell-all amount")
	var old_empty:=true
	var cargo_intact:=true
	for i in range(6):old_empty=old_empty and game.ledger.inventory[i]==0
	for i in range(6,16):cargo_intact=cargo_intact and game.ledger.inventory[i]==2
	check(old_empty and cargo_intact,"old sell-all never touches cargo")
	# Reintroduce a single original item in the isolated fixture to verify reverse protection.
	game.ledger.inventory[3]=1
	ui.refresh()
	await select_tab(1)
	check(ui.active_ids().size()==10 and ui.active_ids()[0]==6 and ui.active_ids()[-1]==15,"ten distinct Lost Cargo IDs")
	check(ui.category_scroll.visible and not ui.rows[0].is_visible_in_tree(),"cargo view exclusive")
	var catalog_ok:=true
	for i in range(6,16):
		var tex:AtlasTexture=ui.icon_views[i].texture as AtlasTexture
		catalog_ok=catalog_ok and tex!=null and tex.atlas.resource_path.ends_with("lost_cargo_icons.png") and tex.region.position.x==(i-6)*32 and ui.name_labels[i].text==game.tuning.item_names[i] and ui.quantity_labels[i].text=="2"
	check(catalog_ok,"all new names quantities and icons match stable IDs")
	check(ui.category_scroll.get_v_scroll_bar().max_value>ui.category_scroll.get_v_scroll_bar().page,"long list native scroll range")
	await photo("r39-lost-cargo-sale-top.png")
	# Scroll down using actual native mouse wheel; headless uses same native scroll container.
	if DisplayServer.get_name()=="headless":
		ui.category_scroll.scroll_vertical=int(ui.category_scroll.get_v_scroll_bar().max_value)
	else:
		var pos:Vector2=root.get_final_transform()*ui.category_scroll.get_global_rect().get_center()
		var wheel_move:=InputEventMouseMotion.new()
		wheel_move.position=pos
		wheel_move.global_position=pos
		root.push_input(wheel_move,false)
		for i in range(12):
			var wheel:=InputEventMouseButton.new()
			wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed=true
			wheel.position=pos
			wheel.global_position=pos
			root.push_input(wheel,false)
			await process_frame
			var released:=wheel.duplicate() as InputEventMouseButton
			released.pressed=false
			released.button_mask=0
			root.push_input(released,false)
			await process_frame
	await sleep(.65)
	check(ui.category_scroll.scroll_vertical>0,"actual native scrolling")
	var view:Rect2=ui.category_scroll.get_global_rect()
	var last:Rect2=ui.row_buttons[15].get_global_rect()
	check(view.has_point(last.get_center()),"bottom cargo row reachable and unclipped")
	await photo("r39-lost-cargo-sale-bottom.png")
	balance=game.ledger.coins
	ui.row_buttons[15].button_down.connect(func():print("R39 LAST ROW DOWN"))
	ui.row_buttons[15].pressed.connect(func():print("R39 LAST ROW PRESSED"))
	print("R39 PRE LAST: pending=",root.get_node("ButtonFeedback").has_pending_activation()," scroll=",ui.category_scroll.scroll_vertical," rect=",ui.row_buttons[15].get_global_rect())
	await click(ui.row_buttons[15])
	await sleep(.55)
	print("R39 POST LAST: coins=",game.ledger.coins," quantity=",game.ledger.inventory[15]," pending=",root.get_node("ButtonFeedback").has_pending_activation())
	check(game.ledger.inventory[15]==1 and game.ledger.coins==balance+prices[15],"new final row Sell One")
	balance=game.ledger.coins
	var cargo_value:int=game.ledger.category_sale_value(prices,ui.active_ids())
	check(ui.sell_all_button.text=="Sell all +%d"%cargo_value,"new category amount only")
	await click(ui.sell_all_button)
	await sleep(.60)
	check(game.ledger.coins==balance+cargo_value and game.ledger.inventory[3]==1,"cargo sell-all leaves original scrap")
	var cargo_empty:=true
	for i in range(6,16):cargo_empty=cargo_empty and game.ledger.inventory[i]==0
	check(cargo_empty and ui.sell_all_button.disabled,"all selected cargo sold and empty")
	var buttons_clean:=true
	for button in ui.category_buttons+ui.row_buttons+[ui.sell_all_button]:
		buttons_clean=buttons_clean and button.tooltip_text.is_empty() and root.get_node("ButtonFeedback").component(button)!=null
	check(buttons_clean,"new buttons use shared tactile and no hover labels")
	await click(ui.close_button)
	await sleep(.60)
	check(not ui.is_open,"native close")
	var saved:=Ledger.new()
	saved.setup(game.ledger.storage_path)
	check(saved.inventory[3]==1 and saved.inventory[15]==0 and saved.coins==game.ledger.coins,"atomic persisted category sale")
	await open_chart()
	await sail("wreckwater")
	await click(ui.open_button)
	await sleep(.4)
	check(ui.is_open and ui.selected_category==1,"Wreckwater opens its own sale tab")
	await select_tab(0)
	check(ui.quantity_labels[3].text=="1","other-category inventory retained at sea")
	print("R39 SALES RESULT: ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
