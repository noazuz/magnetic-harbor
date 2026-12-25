extends Resource
## All story lines and the amount of practice are editable in the Inspector.
@export_group("Завдання")
@export_range(1,100,1, "or_greater") var кількість_знахідок: int = 2
@export_group("Репліки Паші")
@export var вступ: PackedStringArray = PackedStringArray([
	"Ah, there you are. Welcome to Brasswater. Your father and I go back a long way.",
	"I'm afraid the news isn't good. Your father owes a great deal of money.",
	"Things at home are getting worse. I run this harbor, and I can give you a place to work.",
	"There's plenty of scrap under these waves. Bring it to shore and sell it to earn coin.",
	"Click the water with the left mouse button to cast. A and D steer the magnet underwater.",
	"Hold S to sink faster. Hold Space to reel the magnet straight back to shore.",
	"Watch the timer and your line length. If time runs out, you lose the catch.",
	"Bring me {catch_target} finds close to the pier, and I'll show you what comes next."
])
@export var інвентар: PackedStringArray = PackedStringArray([
	"Good work! You've brought back your first scrap.",
	"Open Inventory with I or its button. Sell one find or use Sell All to turn scrap into coin."
])
@export var магазин: PackedStringArray = PackedStringArray([
	"Now open the shop with U. Improve your line, dive time, steering or magnet capacity.",
	"Buy an upgrade you can afford. If you're short on coin, catch and sell a little more."
])
@export var прощання: PackedStringArray = PackedStringArray([
	"That's all I can teach you for now. You've got a way to earn money here.",
	"Look after that magnet, and take your time. I'll leave you to it."
])

func catch_target() -> int:
	return maxi(1,кількість_знахідок)

func pages_for(stage: int) -> Array[String]:
	const Progress = preload("res://scripts/tutorial_progress.gd")
	var source: PackedStringArray
	match stage:
		Progress.Stage.INTRO: source=вступ
		Progress.Stage.INVENTORY_INTRO: source=інвентар
		Progress.Stage.SHOP_INTRO: source=магазин
		Progress.Stage.FAREWELL: source=прощання
		_: return []
	var result: Array[String] = []
	for line in source:
		if not line.strip_edges().is_empty():
			result.append(line.replace("{catch_target}",str(catch_target())))
	return result
