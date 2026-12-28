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
	"Hold S to sink faster. Hold Space or W to reel the magnet straight back to shore.",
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
	"One last thing. At the surface, press K or click the compass to open your Talent Chart.",
	"Bring finds back to earn experience. Every level earns you one talent point.",
	"Magnet helps you pick up scrap and reel it in. Explorer gives you more time and line.",
	"Merchant helps you carry more, sell for more coin, and earn extra experience.",
	"Pick a talent in any branch. Unlock or upgrade it for one point per rank.",
	"Follow the links. Some talents need a certain rank in an earlier one.",
	"That's all from me for now. Take your time out there."
])

@export var прибуття_до_уламків: PackedStringArray = PackedStringArray([
	"Here we are, Wreckwater. Big fish swim under this boat, and some go straight for your line.",
	"They can bite right through it. If one latches on, steer left and right to shake it loose.",
	"The underwater currents are strong, too. They'll sweep your magnet sideways.",
	"There's good money down there, though. Even the little finds can fetch more back at the dock."
])

@export_group("Захист ліски")
## Після першого обриву ліски рибами Паша відкриває розділ «Захист».
@export var захист_ліски: PackedStringArray = PackedStringArray([
	"Bit clean through, did they? Let me see that line. Look at these tooth marks.",
	"It happens to everyone out here. Plain line won't last long against those teeth.",
	"I used to wrap mine in steel wire. They still bite, but it takes them far longer to chew through.",
	"I've added a Defense page to your Talent Chart. Press K and look for Reinforced Line.",
	"The other pages are still blank. We'll fill them in once we know what else is down there."
])

func defense_pages() -> Array[String]:
	return _story_pages(захист_ліски)

func wreckwater_pages() -> Array[String]:
	return _story_pages(прибуття_до_уламків)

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
	return _story_pages(source)

func _story_pages(source: PackedStringArray) -> Array[String]:
	var result: Array[String] = []
	for line in source:
		if not line.strip_edges().is_empty():
			result.append(line.replace("{catch_target}",str(catch_target())))
	return result
