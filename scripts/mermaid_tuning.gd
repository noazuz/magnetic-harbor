extends Resource
## Русалка з лабіринту: її слова, місце та подорож за перлиною.
@export_group("Діалоги")
## Перша зустріч; після неї магніт несе перлину.
@export_multiline var знайомство: PackedStringArray
## Перлину загублено дорогою, русалка дає її знову.
@export_multiline var знову_перлина: PackedStringArray
## Відвідини вже після переходу.
@export_multiline var відвідини: PackedStringArray
@export_group("Місце")
## Де русалка тримається у великій залі, у світових пікселях.
@export var місце := Vector2(3078, 1988)
@export_range(0.3, 1.5, 0.05) var зріст: float = 0.8
## З якої відстані вона починає розмову.
@export_range(30.0, 160.0, 1.0, "suffix:пкс") var відстань_розмови: float = 86.0
## На якій відстані від входу до печер уже чути пісню.
@export_range(50.0, 1500.0, 10.0, "suffix:пкс") var чутність_біля_входу: float = 520.0
@export_group("Підказки")
@export var підказка_перлини: String
@export var перлина_на_магніті: String
@export var перлина_втрачена: String
@export_group("Затягування на дно")
## Під яким кутом до поверхні перлина тягне човен углиб. Якщо попереду скеля, кут трохи зміниться сам.
@export_range(20.0, 65.0, 1.0, "suffix:°") var кут_занурення: float = 42.0
## Найдовший шлях під водою; у тісному місці човен проходить менше.
@export_range(600.0, 2600.0, 10.0, "suffix:пкс") var довжина_занурення: float = 1900.0
## Наскільки корма опущена, а ніс задертий.
@export_range(10.0, 70.0, 1.0, "suffix:°") var нахил: float = 46.0
@export_range(0.0, 2.0, 0.05) var сила_тряски: float = 1.0
@export_range(2.0, 6.0, 0.1, "suffix:с") var виринання: float = 4.2

func pages(stage: int) -> Array[String]:
	var pages: Array[String] = []
	for line: String in [знайомство, знову_перлина, знову_перлина, відвідини][stage]:
		var page := line.strip_edges()
		if not page.is_empty():
			pages.append(page)
	return pages
