extends Resource
## Усі тексти історії про штормовий компас: діалоги, підказки й назви деталей.
## Порядок деталей скрізь однаковий: картушка, карданове кільце, скляний корпус.
@export_group("Діалоги")
## Паша: зуб на палубі, компас розбитий.
@export_multiline var зуб: PackedStringArray
## Остап збирає компас у гавані.
@export_multiline var збирання: PackedStringArray
## Паша відпускає у відкрите море.
@export_multiline var прощання: PackedStringArray
## Перше прибуття у відкрите море.
@export_multiline var прибуття: PackedStringArray
@export_group("Деталі компаса")
@export var назви_деталей: PackedStringArray
## Глибина кожної деталі у світових пікселях (20 пкс = 1 м). Якщо ліска ще
## коротка, деталь лежатиме вище, щоб історія не зайшла в глухий кут.
@export var глибини_деталей: PackedFloat32Array = PackedFloat32Array([420.0, 860.0, 1320.0])
## Частка довжини ліски, глибше якої деталь не опускається.
@export var частка_ліски: PackedFloat32Array = PackedFloat32Array([0.42, 0.66, 0.88])
## Місце по ширині ущелини: 0 — лівий край, 1 — правий.
@export var місця_деталей: PackedFloat32Array = PackedFloat32Array([0.74, 0.26, 0.60])
@export_group("Підказки")
## %s — назва деталі, %d — метри вниз, друге %s — напрямок.
@export var підказка_пошуку: String
@export var підказка_в_гавані: String
@export var підказка_остапа: String
@export var деталь_на_магніті: String
@export var деталь_на_борту: String
@export var деталь_втрачено: String

func pages(stage: int) -> Array[String]:
	return _pages([зуб, зуб, [], збирання, прощання, прибуття][stage])

func _pages(lines: Variant) -> Array[String]:
	var pages: Array[String] = []
	for line: String in lines:
		var page := line.strip_edges()
		if not page.is_empty():
			pages.append(page)
	return pages
