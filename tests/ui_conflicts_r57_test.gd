extends "res://tests/button_actions_r30_test.gd"
## Native GUI hit-tests on the shipped scene. Never use pressed.emit().
## Regression: pause->save->new/load held region readiness would block CLOSE/RESUME.

func _prepare(node: Node) -> void:
	super._prepare(node)
	if node.get_script()!=null and node.get_script().resource_path=="res://scripts/harbor.gd":
		for child in node.find_children("*","Control",true,false):
			if child.get_script()!=null and child.get_script().resource_path=="res://scripts/title_menu.gd":
				child.tuning=child.tuning.duplicate()
				child.tuning.fullscreen=false
			elif child.get_script()!=null and child.get_script().resource_path=="res://scripts/menu_settings.gd":
				child.config_path=""

func hit(button: Button, label: String) -> void:
	check(button.is_visible_in_tree() and not button.disabled,label+" enabled and visible")
	var point := root.get_final_transform() * button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position=point
	motion.global_position=point
	root.push_input(motion,false)
	var target := root.gui_get_hovered_control()
	check(target==button or (is_instance_valid(target) and button.is_ancestor_of(target)),label+" hit-test, hovered="+str(target))
	var sound_before: int=game.sfx.ui_activations
	var played_before: int=game.sfx.ui_playbacks
	var audible: bool=not game.sfx.muted
	var signal_count: Array[int]=[0]
	var observe:=func():signal_count[0]+=1
	button.pressed.connect(observe)
	click(button)
	button.pressed.disconnect(observe)
	check(signal_count[0]==1,label+" real native pressed signal")
	await create_timer(.35).timeout
	check(not feedback.has_pending_activation(),label+" activation freed after recoil")
	check(game.sfx.ui_activations==sound_before+1,label+" accepted once with one click cue")
	if audible:
		check(game.sfx.ui_playbacks==played_before+1,label+" single shared audio playback")

func opt_button(container: Node, name: String) -> Button:
	for button: Button in container.find_children("*","Button",true,false):
		if not button.has_meta("button_feedback_visual") and button.text.strip_edges()==name:
			return button
	return null

func pause_load() -> void:
	tap(KEY_ESCAPE)
	await wait_page()
	var opener := opt_button(menu.pause_panel,"Load")
	if opener==null: opener=opt_button(menu.pause_panel,"Saves")
	check(opener!=null,"Pause Save/Load action exists")
	if opener==null:return
	await hit(opener,"Pause Load")
	check(game.save_ui.is_open,"Pause Load opens panel")

func close_resume() -> bool:
	var saves=game.save_ui
	await hit(saves.close_button,"Close Saves after slot switch")
	check(not saves.is_open and menu.pause_panel.visible,"Save panel closes to Pause")
	if saves.is_open: return false
	var resume:=opt_button(menu.pause_panel,"Resume")
	check(resume!=null,"Pause Resume exists")
	if resume==null:return false
	await hit(resume,"Resume after slot switch")
	await create_timer(menu.tuning.fade_seconds+.7).timeout
	check(not menu.visible and not game.region_ready_pending,"Resume uncovers ready region and restores input")
	return not menu.visible

func click_at(point: Vector2) -> void:
	var pos:=root.get_final_transform()*point
	var motion:=InputEventMouseMotion.new()
	motion.position=pos
	motion.global_position=pos
	root.push_input(motion,false)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=pos
		e.global_position=pos
		e.pressed=down
		root.push_input(e,false)

func slider_test(slider: HSlider, label: String) -> void:
	var old:=slider.value
	var before: int=game.sfx.ui_activations
	var box:=slider.get_global_rect()
	var fraction:=.85 if old<50.0 else .15
	click_at(box.position+Vector2(box.size.x*fraction,box.size.y*.5))
	await process_frame
	check(not is_equal_approx(old,slider.value),label+" actual slider click changes value")
	check(game.sfx.ui_activations==before,label+" slider silent")

func _run() -> void:
	feedback=root.get_node("ButtonFeedback")
	root.child_entered_tree.connect(_prepare)
	await title()
	game.sfx.set_levels(0,.5)
	game.sfx.set_muted(false)
	feedback.set_reduced_motion(false)
	await hit(menu.start,"Title Start")
	await wait_page()
	game.sfx.set_muted(true)
	await hit(menu.slot_buttons[0],"Title Slot 1")
	await wait_page()
	var dialog=game.dialogue
	check(dialog.visible,"Mandatory dialogue shown")
	var start_page: int=dialog.current_page
	if not dialog.can_advance():
		var before: int=game.sfx.ui_activations
		tap(KEY_ENTER)
		check(dialog.current_page==start_page and game.sfx.ui_activations==before,"Early Continue rejected silently")
	for step in range(1000):
		if dialog.can_advance():break
		await process_frame
	check(dialog.can_advance(),"Real dialogue completes and reveals actual Continue")
	if dialog.can_advance():
		game.sfx.set_muted(false)
		await hit(dialog.continue_button,"Ready Dialogue Continue")
		check(dialog.current_page==start_page+1,"Exactly one dialogue page advanced")
	game.sfx.set_muted(false)
	tap(KEY_ALT)
	check(game.debug_menu.visible,"Initial tutorial opens debug")
	await hit(game.debug_menu.skip_button,"Debug Skip")
	check(not game.dialogue.visible and not paused,"Skip returns dock")
	await pause_load()
	var saves=game.save_ui
	if not saves.is_open:
		_report()
		return
	await hit(saves.slot_buttons[1]["new"],"New Voyage Row")
	check(saves.confirm_open,"New voyage confirms")
	await hit(saves.confirm_proceed,"Confirm new voyage")
	check(game.slots.active_slot==1,"New voyage switches real disk slot")
	check(game.region_ready_pending and menu.visible,"Correctly holds region readiness while paused")
	if not await close_resume():
		_report()
		return
	tap(KEY_ALT)
	await hit(game.debug_menu.skip_button,"Skip second tutorial")
	await pause_load()
	await hit(saves.slot_buttons[0]["load"],"Load first slot")
	await hit(saves.confirm_proceed,"Confirm load")
	check(game.slots.active_slot==0 and game.region_ready_pending,"Load selected slot under cover")
	if not await close_resume():
		_report()
		return
	var inventory=game.inventory_ui
	var shop=game.shop_ui
	for i in range(3):
		await hit(shop.open_button,"Repeated shop opener "+str(i))
		await hit(shop.chooser_buttons[0],"Equipment chooser "+str(i))
		await wait_shop()
		await hit(shop.back_button,"Shop back "+str(i))
		await wait_shop()
		await hit(shop.close_button,"Shop close "+str(i))
		await hit(inventory.open_button,"Repeated inventory opener "+str(i))
		await hit(inventory.close_button,"Inventory close "+str(i))

	# A panel that disappears while its native button is recoiling must
	# immediately relinquish the global activation. Reopening in the same
	# frame may give even the same physical button a new activation.
	await hit(shop.open_button,"Shop before forced lifecycle")
	click(shop.chooser_buttons[0])
	check(feedback.has_pending_activation(),"Actual accepted chooser holds the recoil")
	shop.set_open(false,false)
	check(not feedback.has_pending_activation(),"Hidden source immediately releases global lock")
	shop.set_open(true,false)
	click(shop.chooser_buttons[1])
	check(feedback.has_pending_activation(),"Reopened panel accepts a new action")
	await create_timer(.5).timeout
	check(shop.is_open and shop.category==shop.Category.ECONOMY and not shop.transition_busy,"Old chooser cannot steal newer category transition")
	await hit(shop.close_button,"Close after interrupted and reopened shop")


	# Test actual enabled trade buttons and a different inventory category
	# on an isolated ledger. No mock pressed() signal and no real saves.
	var delivered: Array[int]=[0,1,6]
	game.ledger.land(delivered)
	game.ledger.coins=100000
	check(game.ledger.commit(),"Private trade fixture")
	await hit(inventory.open_button,"Inventory with stock")
	var qty: int=game.ledger.inventory[0]
	await hit(inventory.row_buttons[0],"Sell first scrap row")
	check(game.ledger.inventory[0]==qty-1,"Actual row sale charged once")
	await hit(inventory.sell_all_button,"Sell remaining scrap")
	check(game.ledger.inventory[1]==0 and game.ledger.inventory[6]>0,"Sell-all affects selected category only")
	check(not inventory.category_buttons[1].visible,"Locked region's tab hidden despite stored stock")
	# Unlock the later category in this private fixture before its real sale.
	var empty: Array[int]=[]
	game.ledger.land(empty,true)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.OPEN_CHEST)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.MAP_UNLOCKED)
	game.ledger.boat_offer=Ledger.BoatOffer.OWNED
	check(game.ledger.commit(),"Private boat fixture")
	game._sync_outfit()
	inventory.refresh()
	await hit(inventory.category_buttons[1],"Cargo category")
	await hit(inventory.row_buttons[6],"Sell first scroll-container cargo row")
	check(game.ledger.inventory[6]==0,"Cargo sale reaches actual ledger")
	await hit(inventory.close_button,"Trade inventory close")
	await hit(shop.open_button,"Shop with affordable upgrades")
	await hit(shop.chooser_buttons[0],"Choose equipment for purchase")
	await wait_shop()
	var old_line: int=game.ledger.upgrade_level("line")
	await hit(shop.row_buttons[0],"Buy line upgrade")
	check(game.ledger.upgrade_level("line")==old_line+1,"Real purchase applied once")
	await hit(shop.back_button,"Back from line")
	await wait_shop()
	await hit(shop.chooser_buttons[1],"Choose economy for purchase")
	await wait_shop()
	var old_value: int=game.ledger.upgrade_level("value")
	await hit(shop.row_buttons[4],"Buy economy upgrade")
	check(game.ledger.upgrade_level("value")==old_value+1,"Economy purchase applied once")
	await hit(shop.close_button,"Trade shop close")

	# Native sliders and title/settings overlays remain accessible.
	tap(KEY_ESCAPE)
	await wait_page()
	await hit(opt_button(menu.pause_panel,"Settings"),"Pause Settings")
	await wait_page()
	await slider_test(menu.preferences.music,"Music")
	await slider_test(menu.preferences.effects,"Effects")
	await hit(opt_button(menu.preferences,"Back"),"Settings Back")
	await wait_page()
	await hit(opt_button(menu.pause_panel,"Resume"),"Settings Resume")
	await wait_page()

	# The private boat fixture was already unlocked for Cargo trade.
	game._draw_frame()
	await hit(game.map_button,"Chart from HUD")
	await create_timer(.35).timeout
	check(game.map_ui.visible,"Chart opens")
	await hit(game.map_ui.close_button,"Close chart")
	await create_timer(.35).timeout
	check(not game.map_ui.visible and game.map_button.visible,"Chart close returns HUD")
	for destination in ["wreckwater","harbor"]:
		await hit(game.map_button,"Reopen chart for "+destination)
		await create_timer(.35).timeout
		var pin: Button
		for node in get_nodes_in_group("voyage_destination"):
			if game.map_ui.is_ancestor_of(node) and String(node.get_meta("destination"))==destination:
				pin=node as Button
		check(is_instance_valid(pin),"Destination button exists "+destination)
		if not is_instance_valid(pin):break
		await hit(pin,"Sail to "+destination)
		for i in range(500):
			if not game.voyage_in_progress and game.current_region_id==destination:break
			await process_frame
		check(not game.voyage_in_progress and game.current_region_id==destination and not game.map_ui.visible,"Travel completes and hides modal "+destination)
		check(game.dock_controls_available(),"Dock re-enabled "+destination)
		await hit(inventory.open_button,"Inventory after travel "+destination)
		await hit(inventory.close_button,"Close after travel "+destination)

	check(no_hover_tips(game)==0,"No hover labels after repeated panel lifecycle")
	_report()

func _report() -> void:
	print("R57 UI CONFLICTS ",checks-fails,"/",checks)
	quit(1 if fails else 0)
