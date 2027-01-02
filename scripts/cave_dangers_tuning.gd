extends Resource
## Небезпеки лабіринту: міни на ланцюгах, дикі риби та зустрічна течія.
@export_group("Міни")
@export var міни_є: bool = true
## З якої відстані міна прокидається й починає цокати.
@export_range(30.0, 120.0, 1.0, "suffix:пкс") var чутливість: float = 50.0
## Скільки вона цокає до вибуху. Швидкий магніт встигає проскочити.
@export_range(0.2, 3.0, 0.05, "suffix:с") var запал: float = 0.85
## Дотик підриває міну одразу.
@export_range(8.0, 40.0, 1.0, "suffix:пкс") var дотик: float = 19.0
@export_range(40.0, 200.0, 1.0, "suffix:пкс") var радіус_вибуху: float = 96.0
## Частка міцності ліски, яку з'їдає вибух впритул. Таланти захисту її зменшують.
@export_range(0.0, 1.0, 0.01) var шкода: float = 0.42
@export_range(0.0, 900.0, 10.0, "suffix:пкс/с") var поштовх: float = 360.0
@export_group("Дикі риби")
## Множник очікування та відпочинку риб у печерах: менше — лютіші.
@export_range(0.1, 1.0, 0.05) var терплячість: float = 0.45
@export_group("Течія перед русалкою")
## Які покращення магазину мають бути куплені повністю, щоб здолати течію.
@export var потрібні_покращення: PackedStringArray = PackedStringArray(["line","speed","reel"])
## Що співає русалка, поки бракує покращення, у тому самому порядку.
@export var пісня_про_нестачу: PackedStringArray = PackedStringArray([
	"She sings: \"Your line is still too weak...\"",
	"She sings: \"Your magnet steers too softly...\"",
	"She sings: \"Your reel is still too slow...\""
])
## Як часто вона повторює це, поки магніт бореться з течією.
@export_range(3.0, 60.0, 1.0, "suffix:с") var пауза_пісні: float = 9.0
## Течія для човна з усіма потрібними покращеннями.
@export_range(0.0, 200.0, 5.0, "suffix:пкс/с") var течія: float = 80.0
## Течія для всіх інших: її не здолати жодним кермом.
@export_range(200.0, 900.0, 5.0, "suffix:пкс/с") var нездоланна_течія: float = 460.0
