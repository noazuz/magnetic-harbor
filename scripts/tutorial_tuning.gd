extends Resource
## All story lines and the amount of practice are editable in the Inspector.
@export_group("Завдання")
@export_range(1,100,1, "or_greater") var кількість_знахідок: int = 2
@export_group("Репліки Паші")
@export var вступ: PackedStringArray = PackedStringArray([
	"Welcome to Brasswater. I knew your father well. He sailed off owing me a great deal of money, and he never came back. Still, I'll give you a place to work.",
	"Bring me {catch_target} finds near the pier. Left-click the water to cast; A and D steer underwater.",
	"Hold S to sink faster, and Space or W to reel back. Watch the timer and line length; running out of time loses the catch."
])
@export var інвентар: PackedStringArray = PackedStringArray([
	"Good work! Open Inventory with I or its button. Sell finds for coin; there's plenty more scrap beneath these waves."
])
@export var магазин: PackedStringArray = PackedStringArray([
	"Open the shop with U. Buy an upgrade to improve your equipment; if you're short on coin, catch and sell a little more."
])
@export var прощання: PackedStringArray = PackedStringArray([
	"Bring finds back to earn experience. Each level gives a talent point; at the surface press K or open Skills to spend it.",
	"Choose a branch and follow its prerequisite links. That's all from me for now. Take your time out there."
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
