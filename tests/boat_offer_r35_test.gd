extends SceneTree
## Focused player path: timed chart reading, Pasha, shop purchase, persisted
## boat ownership and actual return travel. Only isolated test slots.
const Ledger=preload("res://scripts/catch_ledger.gd")
const Tutorial=preload("res://scripts/tutorial_progress.gd")
const Slots=preload("res://scripts/save_slots.gd")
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
		push_error("R35 BOAT FAILED: "+name)
func sleep(seconds: float) -> void:
	await create_timer(seconds).timeout
func photo(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name))
func click(button: Button) -> void:
	if not is_instance_valid(button): return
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
		down.global_position=pos
		root.push_input(down,false)
		await process_frame
		var up:=InputEventMouseButton.new()
		up.button_index=MOUSE_BUTTON_LEFT
		up.position=pos
		up.pressed=false
		up.global_position=pos
		root.push_input(up,false)
		await process_frame
func pin(id: String) -> Button:
	for node in get_nodes_in_group("voyage_destination"):
		if game.map_ui.is_ancestor_of(node) and String(node.get_meta("destination"))==id:
			return node as Button
	return null
func open_chart() -> void:
	game._refresh_map_button()
	check(game.map_button.visible,"dock map button visible")
	await click(game.map_button)
	await sleep(.65)
	check(game.map_ui.visible,"chart actually opened")
func wait_continue() -> bool:
	for i in range(600):
		if not game.dialogue.visible:return false
		if game.dialogue.can_advance():return true
		await sleep(.025)
	return false
func write_old(path: String, raw: Dictionary) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
func verify_legacy(fresh: Ledger) -> void:
	var raw: Dictionary=JSON.parse_string(fresh._encode())
	raw.erase("boat_offer")
	raw.erase("boat_page")
	raw.water_world={}
	var path:=folder.path_join("legacy-map-only.json")
	write_old(path,raw)
	var old:=Ledger.new()
	old.setup(path)
	check(not old.persistence_blocked and old.boat_offer==Ledger.BoatOffer.UNSEEN,"old map-only save gets new boat offer")
	raw.water_world={"region":"wreckwater"}
	path=folder.path_join("legacy-visited-active.json")
	write_old(path,raw)
	old=Ledger.new()
	old.setup(path)
	check(not old.persistence_blocked and old.boat_offer==Ledger.BoatOffer.OWNED and old.coins==fresh.coins,"legacy active sea grandfathered without charge")
	raw.water_world={"region":"harbor","other_regions":{"wreckwater":{}}}
	path=folder.path_join("legacy-visited-returned.json")
	write_old(path,raw)
	old=Ledger.new()
	old.setup(path)
	check(not old.persistence_blocked and old.boat_offer==Ledger.BoatOffer.OWNED and old.coins==fresh.coins,"legacy returned voyage grandfathered without charge")
func verify_transactions() -> void:
	var path:=folder.path_join("conflict-fixture.json")
	var account:=Ledger.new()
	account.setup(path)
	account.treasure_recovered=true
	account.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	account.coins=100
	check(account.commit(),"conflict fixture saved")
	check(account.begin_boat_offer({}) and account.advance_boat_offer(1,{}) and account.finish_boat_offer({}),"valid offer transitions")
	var external:=FileAccess.open(path,FileAccess.WRITE)
	external.store_string(account._encode()+" ")
	external.close()
	check(not account.buy_boat(100,{}) and account.coins==100 and account.boat_offer==Ledger.BoatOffer.AVAILABLE,"conflicting write rolls back debit and access")
	var mem:=Ledger.new()
	mem.setup("")
	mem.treasure_recovered=true
	mem.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	mem.coins=100
	check(mem.begin_boat_offer({}) and not mem.begin_boat_offer({}),"one reading transition")
	check(mem.advance_boat_offer(1,{}) and not mem.advance_boat_offer(0,{}),"page monotonic")
	check(mem.finish_boat_offer({}) and not mem.finish_boat_offer({}),"one offer completion")
	check(mem.buy_boat(100,{}) and mem.coins==0 and not mem.buy_boat(100,{}),"one exact purchase")
	var slots:=Slots.new()
	slots.setup("","")
	var cloned:=slots.save_slot(0,mem,{})
	check(cloned!=null and cloned.boat_offer==Ledger.BoatOffer.OWNED and cloned.coins==0,"slot copy preserves ownership")
func _run() -> void:
	folder=OS.get_environment("R35_BOAT_TEST_FOLDER")
	if folder.is_empty():
		push_error("Set isolated R35_BOAT_TEST_FOLDER")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=""
	game.slot_directory_override=folder.path_join("slots")
	root.add_child(game)
	await process_frame
	verify_transactions()
	var fresh: Ledger=game.slots.new_slot(0)
	check(fresh!=null,"isolated slot created")
	fresh.tutorial_progress=Tutorial.completed()
	fresh.treasure_recovered=true
	fresh.treasure_quest=Ledger.TreasureQuest.MAP_UNLOCKED
	fresh.coins=99
	fresh.water_world=game.water.snapshot()
	check(fresh.commit(),"unseen chart checkpoint")
	verify_legacy(fresh)
	game._enter_saved_run(fresh)
	game.tutorial_enforced=true
	game.dialogue.letters_per_second=70.0
	await sleep(.25)
	check(game.boat_price()==100 and not game.boat_category_available() and not game.boat_owned(),"initial 100 coin offer gated")
	game.shop_ui.set_open(true,false)
	await sleep(.25)
	check(not game.shop_ui.boat_category_button.visible and game.shop_ui.chooser_buttons[0].size.x==166.0,"existing two original category cards unchanged")
	game.shop_ui.set_open(false,false)
	await open_chart()
	check(not pin("wreckwater").visible and pin("wreckwater").disabled,"first region locked before offer")
	await sleep(1.0)
	await click(game.map_ui.close_button)
	await sleep(.5)
	check(not game.map_ui.visible and not game.dialogue.visible,"closed chart before three seconds")
	await sleep(2.4)
	check(game.ledger.boat_offer==Ledger.BoatOffer.UNSEEN and not game.dialogue.visible,"closed map timer did not continue")
	await open_chart()
	await sleep(2.0)
	check(game.ledger.boat_offer==Ledger.BoatOffer.UNSEEN and not game.dialogue.visible,"still before uninterrupted threshold")
	await sleep(1.0)
	check(game.ledger.boat_offer==Ledger.BoatOffer.DIALOGUE and game.dialogue.visible and not game.map_ui.visible,"first genuine chart study opens Pasha")
	check(game.ledger.coins==99 and not game.boat_owned(),"narration never charges coins")
	check("treasure map" in game.dialogue.dialogue_text.to_lower(),"Pasha recognizes treasure map")
	await photo("r35-boat-dialogue.png")
	if not await wait_continue():
		check(false,"Pasha continue gate opens")
		quit(1)
		return
	await click(game.dialogue.continue_button)
	await sleep(.3)
	check(game.ledger.boat_page==1 and game.dialogue.current_page==1,"second price page persisted")
	var saved:=Ledger.new()
	saved.setup(game.ledger.storage_path)
	check(saved.boat_offer==Ledger.BoatOffer.DIALOGUE and saved.boat_page==1 and saved.coins==99,"disk contains unfinished dialogue page")
	game.dialogue.close_for_debug()
	game._enter_saved_run(saved)
	game.resume_harbor()
	await sleep(.25)
	check(game.dialogue.visible and game.dialogue.current_page==1 and "100 coins" in game.dialogue.dialogue_text,"reload resumes exact price page")
	if not await wait_continue():
		check(false,"resumed Pasha continue gate opens")
		quit(1)
		return
	await click(game.dialogue.continue_button)
	await sleep(.35)
	check(game.boat_category_available() and not game.boat_owned() and game.ledger.coins==99,"shop offer becomes available without charge")
	check(game.shop_ui.open_button.visible and game.inventory_ui.open_button.visible,"dock controls restored")
	await open_chart()
	check(not pin("wreckwater").visible,"still locked until purchase")
	await sleep(3.2)
	check(not game.dialogue.visible and game.ledger.boat_offer==Ledger.BoatOffer.AVAILABLE,"reopened chart never repeats story")
	await click(game.map_ui.close_button)
	await sleep(.45)
	await click(game.shop_ui.open_button)
	await sleep(.45)
	check(game.shop_ui.is_open and game.shop_ui.boat_category_button.visible,"third shop category exists")
	check(game.shop_ui.chooser_buttons[0].size.x==116.0 and game.shop_ui.chooser_buttons[1].size.x==116.0,"three equal spaced icon cards")
	await photo("r35-boat-categories.png")
	await click(game.shop_ui.boat_category_button)
	await sleep(.5)
	check(game.shop_ui.boat_card.visible and game.shop_ui.back_button.visible,"boat page opens with shared Back")
	check(game.shop_ui.boat_buy_button.disabled and "100" in game.shop_ui.boat_buy_button.text,"99 coins not enough")
	await photo("r35-boat-shop-need.png")
	await click(game.shop_ui.boat_buy_button)
	await sleep(.25)
	check(game.ledger.coins==99 and not game.boat_owned(),"disabled purchase never charges")
	game.ledger.coins=105
	check(game.ledger.commit(),"test fixture earns 6 coins")
	game.shop_ui.refresh()
	check(not game.shop_ui.boat_buy_button.disabled and "100" in game.shop_ui.boat_buy_button.text,"real 100 coin button enabled")
	await photo("r35-boat-shop-buy.png")
	await click(game.shop_ui.boat_buy_button)
	await sleep(.4)
	check(game.ledger.coins==5 and game.boat_owned(),"actual button charges exactly 100")
	check(game.shop_ui.boat_buy_button.disabled and game.shop_ui.boat_buy_button.text=="Owned","owned button locked")
	await click(game.shop_ui.boat_buy_button)
	await sleep(.2)
	check(game.ledger.coins==5,"second purchase impossible")
	saved=Ledger.new()
	saved.setup(game.ledger.storage_path)
	check(saved.coins==5 and saved.boat_offer==Ledger.BoatOffer.OWNED,"ownership persisted atomically")
	await photo("r35-boat-shop-owned.png")
	await click(game.shop_ui.close_button)
	await sleep(.5)
	await open_chart()
	check(pin("wreckwater").visible and not pin("wreckwater").disabled,"gold first route pin unlocked")
	await click(pin("wreckwater"))
	await sleep(1.55)
	check(game.current_region_id=="wreckwater" and not game.map_ui.visible and game.ledger.coins==5,"purchased boat sails")
	await open_chart()
	check(pin("harbor").visible and not pin("harbor").disabled,"return harbor available")
	await click(pin("harbor"))
	await sleep(1.55)
	check(game.current_region_id=="harbor" and game.boat_owned() and game.ledger.coins==5,"return preserves boat and balance")
	print("R35 BOAT RESULT ",passed," PASS, ",failed," FAIL")
	game.queue_free()
	await process_frame
	quit(0 if failed==0 else 1)
