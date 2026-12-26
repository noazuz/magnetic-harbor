extends "res://tests/ui_conflicts_r57_test.gd"
## Real title, inventory, boat purchase, travel and slot switching in isolated saves.
## The selector is UI-only; legacy stored cargo is left untouched.

func enter_slot(index:int) -> void:
	await title()
	game.sfx.set_levels(0,.5)
	game.sfx.set_muted(false)
	await hit(menu.start,"Title Start")
	await wait_page()
	await hit(menu.slot_buttons[index],"Choose private slot "+str(index))
	await wait_page()
	check(not menu.visible,"Voyage ready")

func skip_story() -> void:
	if game.tutorial_stage()==Progress.Stage.COMPLETE:return
	tap(KEY_ALT)
	await hit(game.debug_menu.skip_button,"Skip fixture tutorial")
	check(game.tutorial_stage()==Progress.Stage.COMPLETE,"Private tutorial complete")

func locked(ui, label:String) -> void:
	check(ui.selected_category==0 and ui.active_ids()==[0,1,2,3,4,5],label+" only starter category IDs")
	check(not ui.category_buttons[0].visible and not ui.category_buttons[1].visible and not ui.category_rule.visible,label+" no redundant category selector")
	for tab in ui.category_buttons:
		check(tab.disabled and tab.focus_mode==Control.FOCUS_NONE,label+" hidden selector has no hit or focus")
	check(is_equal_approx(ui.rows[0].position.y,58.0),label+" starter list occupies selector space")
	check(not ui.category_scroll.visible,label+" hidden cargo scroller")
	for i in range(6,16):
		check(not ui.rows[i].is_visible_in_tree(),label+" hidden resource "+str(i))

func unlocked(ui, label:String) -> void:
	check(ui.category_buttons[0].is_visible_in_tree() and ui.category_buttons[1].is_visible_in_tree(),label+" both tabs visible")
	check(not ui.category_buttons[1].disabled and ui.category_buttons[1].focus_mode==Control.FOCUS_ALL,label+" cargo tab selectable")
	check(ui.category_rule.visible and is_equal_approx(ui.rows[0].position.y,86.0),label+" original two-tab layout restored")
	check(game.boat_owned() and ui._show_region_tabs(),label+" actual voyage gate")

func sail(destination:String) -> void:
	game._refresh_map_button()
	await hit(game.map_button,"Chart for "+destination)
	await create_timer(.4).timeout
	var pin:Button
	for node in get_nodes_in_group("voyage_destination"):
		if game.map_ui.is_ancestor_of(node) and String(node.get_meta("destination"))==destination:
			pin=node as Button
	check(is_instance_valid(pin),"Unlocked destination pin")
	if not is_instance_valid(pin):return
	await hit(pin,"Sail to "+destination)
	for i in range(500):
		if not game.voyage_in_progress and game.current_region_id==destination:break
		await process_frame
	check(game.current_region_id==destination and not game.voyage_in_progress and not game.map_ui.visible,"Arrived "+destination)

func _run() -> void:
	feedback=root.get_node("ButtonFeedback")
	root.child_entered_tree.connect(_prepare)
	await enter_slot(0)
	await skip_story()
	var ui=game.inventory_ui
	check(not game.boat_owned(),"New voyage has no boat")
	await hit(ui.open_button,"Fresh inventory")
	locked(ui,"Fresh slot")
	# Old saves can contain cargo; hide it and retain it exactly.
	var delivered:Array[int]=[0,1,6,6,13]
	game.ledger.land(delivered)
	ui.refresh()
	var hidden_presses:Array[int]=[0]
	var observer:=func():hidden_presses[0]+=1
	ui.category_buttons[1].pressed.connect(observer)
	var sound_before:int=game.sfx.ui_activations
	click_at(ui.category_buttons[1].get_global_rect().get_center())
	await create_timer(.3).timeout
	ui.category_buttons[1].pressed.disconnect(observer)
	check(hidden_presses[0]==0 and ui.selected_category==0 and game.sfx.ui_activations==sound_before,"Physical click cannot activate hidden category")
	ui._request_category(1,null)
	check(ui.selected_category==0,"Direct category request cannot select locked tab")
	await hit(ui.sell_all_button,"Visible starter Sell All")
	check(game.ledger.inventory[0]==0 and game.ledger.inventory[1]==0 and game.ledger.inventory[6]==2 and game.ledger.inventory[13]==1,"UI bulk sells only starter tier")
	var persisted:=disk(0)
	check(persisted.inventory[6]==2 and persisted.inventory[13]==1,"Locked cargo quantities persisted unchanged")
	await hit(ui.close_button,"Close locked inventory")

	var empty:Array[int]=[]
	game.ledger.land(empty,true)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.OPEN_CHEST)
	game.ledger.advance_treasure_quest(Ledger.TreasureQuest.MAP_UNLOCKED)
	check(game.ledger.treasure_quest==Ledger.TreasureQuest.MAP_UNLOCKED and not game.boat_owned(),"Chart revealed but voyage still locked")
	game._sync_outfit()
	await hit(ui.open_button,"Inventory with map only")
	locked(ui,"Map alone")
	await hit(ui.close_button,"Close map-only inventory")
	check(game.ledger.begin_boat_offer(game.water.snapshot()) and game.ledger.finish_boat_offer(game.water.snapshot()),"Private boat story progression")
	game.ledger.coins=game.boat_price()+100
	check(game.ledger.commit(),"Private offer fixture committed")
	await hit(ui.open_button,"Inventory with unpurchased boat")
	locked(ui,"Boat merely offered")
	await hit(ui.close_button,"Close offer inventory")
	var shop=game.shop_ui
	await hit(shop.open_button,"Shop from dock")
	await hit(shop.boat_category_button,"Boat category")
	await wait_shop()
	await hit(shop.boat_buy_button,"Real boat purchase")
	check(game.boat_owned() and game.ledger.coins==100,"Actual purchase unlocks destination")
	await hit(shop.close_button,"Close shop")
	await hit(ui.open_button,"Harbor inventory after purchase")
	unlocked(ui,"Boat owned in Harbor")
	await hit(ui.category_buttons[1],"New cargo tab")
	check(ui.selected_category==1 and ui.active_ids().size()==10 and ui.quantity_labels[6].text=="2" and ui.quantity_labels[13].text=="1","All cargo rows unlocked, legacy quantities intact")
	await hit(ui.row_buttons[6],"Sell unlocked cargo")
	check(game.ledger.inventory[6]==1 and game.ledger.inventory[13]==1,"Unlocked sale is usable")
	await hit(ui.close_button,"Close accessible cargo")

	await sail("wreckwater")
	await hit(ui.open_button,"Inventory in Wreckwater")
	unlocked(ui,"Wreckwater dock")
	check(ui.selected_category==1,"Ocean defaults to its own region")
	await hit(ui.category_buttons[0],"Starter category at sea")
	check(ui.selected_category==0,"Starter tier available at sea")
	await hit(ui.close_button,"Close ocean inventory")
	await sail("harbor")
	await hit(ui.open_button,"Inventory after returning to Harbor")
	unlocked(ui,"Returned Harbor")
	await hit(ui.category_buttons[1],"Cargo in Harbor after return")
	check(ui.quantity_labels[6].text=="1" and ui.quantity_labels[13].text=="1","Return keeps cargo")
	await hit(ui.close_button,"Close before complete reload")
	await enter_slot(0)
	ui=game.inventory_ui
	check(game.boat_owned(),"Unlocked voyage persisted across reload")
	await hit(ui.open_button,"Reloaded inventory")
	unlocked(ui,"Reloaded voyage")
	await hit(ui.category_buttons[1],"Reloaded Cargo")
	check(ui.quantity_labels[6].text=="1" and ui.quantity_labels[13].text=="1","Reload preserves quantities")
	await hit(ui.close_button,"Close before slot switch")

	# The old category selection belongs to that save. Loading a fresh
	# slot in the same Harbor instance must reset it even while hidden.
	await pause_load()
	await hit(game.save_ui.slot_buttons[1]["new"],"Create isolated second slot")
	await hit(game.save_ui.confirm_proceed,"Confirm second slot")
	check(game.slots.active_slot==1 and not game.boat_owned(),"Second slot independently locked")
	check(ui.selected_category==0 and not ui.category_buttons[0].visible and not ui.category_buttons[1].visible,"Closed inventory normalized immediately on slot switch")
	if not await close_resume():
		_report()
		return
	await skip_story()
	await hit(ui.open_button,"Inventory in fresh second slot")
	locked(ui,"Independent fresh slot")
	check(game.ledger.total_quantity()==0 and disk(0).inventory[6]==1 and disk(0).inventory[13]==1,"New slot and former unlocked save stay isolated")
	check(no_hover_tips(game)==0,"No hover clues added")
	await hit(ui.close_button,"Close fresh inventory")
	_report()

func _report() -> void:
	print("R59 INVENTORY UNLOCK ",checks-fails,"/",checks)
	quit(1 if fails else 0)
