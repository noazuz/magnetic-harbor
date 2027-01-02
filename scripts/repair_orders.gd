extends RefCounted
## Ostap's repair orders for one voyage. Items are saved by stable catalog IDs.
const Catalog = preload("res://scripts/salvage_catalog.gd")
const Log = preload("res://scripts/expedition_log.gd")
const Tuning = preload("res://scripts/orders_tuning.gd")
## He stays unknown until the introduction, which resumes at its saved page.
enum Intro { LOCKED, DIALOGUE, OPEN }
## After the catalog come the finds of the open sea, in the order of the log.
const FIRST_FIND := Catalog.COUNT
const BOARD_SIZE := 3
const MAX_LINES := 2
const MAX_QUANTITY := 99
const MAX_COMPLETED := 1000000
var intro: int = Intro.LOCKED
var page: int = 0
var completed: int = 0
## Each order is an array of Vector2i(material, quantity).
var board: Array[Array] = []
## Places of the open sea the present line can reach. Set by the game, not saved.
var places: Array[int] = []

static func item_id(kind: int) -> String:
	return Catalog.IDS[kind] if kind<FIRST_FIND else Log.OPEN_SEA[kind-FIRST_FIND]

static func item_index(id: String) -> int:
	var kind:=Catalog.IDS.find(id)
	if kind>=0: return kind
	kind=Log.OPEN_SEA.find(id)
	return kind+FIRST_FIND if kind>=0 else -1

static func is_find(kind: int) -> bool:
	return kind>=FIRST_FIND

## How many of this open sea find the board still asks for.
func wants_find(index: int) -> int:
	var count:=0
	for order in board:
		for line in order: count+=line.y if line.x==FIRST_FIND+index else 0
	return count

func fill(tuning: Tuning, deep: bool) -> void:
	while board.size()<BOARD_SIZE:
		board.append(_draft(tuning,deep))

func replace(index: int, tuning: Tuning, deep: bool) -> void:
	# The filled order still counts as wanted, so the next one always differs.
	board[index]=_draft(tuning,deep)

func _draft(tuning: Tuning, deep: bool) -> Array:
	var wanted: Dictionary={}
	for order in board:
		for line in order: wanted[line.x]=true
	# Never more than one such order, so the board cannot fill up with them.
	if not places.is_empty() and not wanted.keys().any(is_find) and randf()<tuning.шанс_знахідки_моря:
		var finds: Array[int]=[]
		for index in range(Log.OPEN_SEA.size()):
			if Log.OPEN_SEA_PLACES[index] in places: finds.append(FIRST_FIND+index)
		if not finds.is_empty(): return [Vector2i(finds.pick_random(),1)]
	var cargo:=deep and randf()<tuning.шанс_глибоководного
	var kinds: Array[int]=[]
	for kind in Catalog.all_indices():
		if Catalog.is_cargo(kind)==cargo and not wanted.has(kind): kinds.append(kind)
	kinds.shuffle()
	var lines:=MAX_LINES if completed>=tuning.подвійні_після and randf()<tuning.шанс_подвійного else 1
	var order: Array=[]
	for i in range(mini(lines,kinds.size())):
		order.append(Vector2i(kinds[i],tuning.quantity(cargo,completed)))
	return order

func can_fill(index: int, inventory: Array[int]) -> bool:
	if intro!=Intro.OPEN or index<0 or index>=board.size() or board[index].is_empty(): return false
	for line in board[index]:
		if inventory[line.x]<line.y: return false
	return true

func any_ready(inventory: Array[int]) -> bool:
	for index in range(board.size()):
		if can_fill(index,inventory): return true
	return false

func snapshot() -> Dictionary:
	var orders: Array=[]
	for order in board:
		var lines: Array=[]
		for line in order: lines.append({"item":item_id(line.x),"quantity":line.y})
		orders.append(lines)
	return {"intro":intro,"page":page,"completed":completed,"board":orders}

## Saves from before Ostap have no record. A damaged entry only loses that
## order; it never makes the player's coins and inventory unreadable.
func restore(raw: Variant) -> void:
	intro=Intro.LOCKED
	page=0
	completed=0
	board.clear()
	if not raw is Dictionary: return
	intro=_count(raw.get("intro"),Intro.OPEN)
	page=_count(raw.get("page"),1000) if intro==Intro.DIALOGUE else 0
	completed=_count(raw.get("completed"),MAX_COMPLETED)
	var stored: Variant=raw.get("board")
	if intro!=Intro.OPEN or not stored is Array: return
	for entry in stored:
		var order:=_read_order(entry)
		if not order.is_empty() and board.size()<BOARD_SIZE: board.append(order)

func _read_order(raw: Variant) -> Array:
	var order: Array=[]
	if not raw is Array or raw.size()>MAX_LINES: return order
	for line in raw:
		if not line is Dictionary: return []
		var kind:=item_index(str(line.get("item")))
		var quantity:=_count(line.get("quantity"),MAX_QUANTITY)
		if kind<0 or quantity<1: return []
		order.append(Vector2i(kind,quantity))
	return order

func _count(value: Variant, limit: int) -> int:
	if not (value is int or value is float) or not is_finite(float(value)): return 0
	return clampi(int(value),0,limit)
