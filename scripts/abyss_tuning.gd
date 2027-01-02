extends Resource
## Безодня четвертої локації: вугри, акула в ланцюгах, звільнення острівця та фінал.
@export_group("Акула в ланцюгах")
## Нижче цієї глибини (у світових пікселях) прокидається охоронниця.
@export var межа_охорони: float = 6980.0
## Вище цієї глибини вона далі не женеться.
@export var стеля_охорони: float = 6420.0
## Розмір: 1 — мальований тексель; 6.3 дає довжину близько 26 м.
@export_range(2.0,9.0,.1) var розмір: float = 6.3
@export var ривків_за_фазу := PackedInt32Array([8,9,10,11,13])
@export var тяга_за_фазу := PackedFloat32Array([150.0,165.0,180.0,195.0,215.0])
@export var кидок_за_фазу := PackedFloat32Array([430.0,470.0,510.0,550.0,600.0])
@export_range(0.0,1.0,.01) var шкода_укусу_боса: float = .15
@export_range(0.0,.5,.005) var шкода_хватки_боса: float = .024
@export_range(0.0,1.0,.01) var шкода_удару_об_скелю: float = .08
@export var час_хватки_боса: float = 8.0
@export var терпіння_боса: float = 100000.0
@export var пауза_між_зціпленнями := PackedFloat32Array([2.2,2.0,1.8,1.6,1.4])
@export var тривалість_зціплення: float = .75
@export var попередження_зціплення: float = .5
@export var покарання_за_ривок: float = 2.0
@export var повторних_кидків := PackedInt32Array([0,1,1,2,3])
@export var доворот_кидка := PackedFloat32Array([.35,.42,.5,.58,.66])
@export var промахів_за_фазу: int = 4
@export var полегшення_за_промах: float = 1.5
@export var випередження_кидка := PackedFloat32Array([.3,.45,.6,.75,.85])
@export var радіус_приманки: float = 300.0
## Удар якорем, що волочиться за акулою.
@export_range(0.0,1.0,.01) var шкода_якоря: float = .09
## Скільки ліски повертається після кожної виграної фази.
@export_range(0.0,.5,.01) var перепочинок: float = .12
@export var нагорода_за_акулу: int = 1500
## Нагадування на палубі, доки дороги назад немає.
@export var підказка_без_карти: String = "The chart is gone. The only way is down"
@export_group("Вугри")
## Лігва: x, y у світі та напрям отвору (1 — праворуч, -1 — ліворуч).
@export var лігва: Array[Vector3] = [Vector3(3600,3420,1),Vector3(5010,4870,-1),Vector3(5462,5800,-1)]
@export var назви: PackedStringArray = ["Gold-banded eel","Blind eel","Iron eel"]
## Зорова підказка під час першої зустрічі.
@export var підказки: PackedStringArray = ["A giant eel! Dodge its strikes, shake with A / D","It is blind: it hunts what moves. Hold still","It strikes twice! Keep moving"]
@export var розмір_вугра: PackedFloat32Array = [.50,.52,.60]
@export var сягає: PackedFloat32Array = [520.0,500.0,600.0]
@export var кидок_вугра: PackedFloat32Array = [560.0,600.0,660.0]
@export var витривалість: PackedInt32Array = [3,4,5]
@export var ривків_вугра: PackedInt32Array = [5,6,8]
@export_range(0.0,1.0,.01) var шкода_вугра: float = .10
@export_range(0.0,.5,.005) var шкода_хватки_вугра: float = .02
@export var нагорода_за_вугра: PackedInt32Array = [250,400,600]
@export_group("Кайдани острівця")
@export var кайдани: Array[Vector2] = [Vector2(3900,7992),Vector2(4215,8000),Vector2(4890,7996)]
@export_range(.3,6.0,.1,"suffix:с") var час_розкриття: float = 2.2
@export_group("Фінал")
@export_range(0.0,2.0,.05) var сила_тряски: float = 1.0
## Слова батька. Порядок і зміст — у STORY.md.
@export var батько: PackedStringArray = [
	"You should not have come here, son...",
	"I lit it to find my way home. And it found me.",
	"It keeps me here. While the light burns, it sleeps.",
	"You pull well. Better than I ever did.",
	"Let go, son. No? Then I will."]
@export var кінець: String = "End of part one"
