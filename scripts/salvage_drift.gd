extends Resource
## Рух води змінює ту саму позицію, яку використовує магніт для підбору.
## Нахил лише візуальний: радіус контакту, масштаб та координати дна сталі.
@export_group("Течія й знахідки")
@export_range(0.0,12.0,0.1,"suffix:пкс") var бічний_дрейф: float = 6.4
@export_range(0.0,8.0,0.1,"suffix:пкс") var вертикальне_погойдування: float = 3.1
@export_range(0.0,20.0,0.1,"suffix:°") var нахил_на_плаву: float = 11.5
@export_range(0.0,3.0,0.1,"suffix:°") var нахил_на_дні: float = 0.95
@export_range(0.25,2.5,0.05) var темп_течії: float = 1.25

# Visual response to currents: a heavy boot turns less than an empty can.
const DRIFT_RESPONSE := [0.72,0.48,1.0,0.68,0.82,0.88,0.58,0.40,0.56,0.46,0.45,0.65,0.28,0.55,0.26,0.63]
const GOLDEN_PHASE := 2.39996323

func _material_response(kind:int) -> float:
	return DRIFT_RESPONSE[clampi(kind,0,DRIFT_RESPONSE.size()-1)]

func offset(site:int, kind:int, clock:float, floating:bool) -> Vector2:
	if not floating: return Vector2.ZERO # Ground contact must stay tied to its actual slope.
	var phase := site*GOLDEN_PHASE
	var t := clock*темп_течії
	var drift := 0.63*sin(t*0.69+phase) + 0.37*sin(t*0.29-phase*0.7)
	var lift := 0.70*sin(t*0.90+phase*0.79) + 0.30*sin(t*0.43+phase+1.7)
	return Vector2(бічний_дрейф*drift,вертикальне_погойдування*lift)*_material_response(kind)

func lean(site:int, kind:int, clock:float, floating:bool) -> float:
	var phase := site*GOLDEN_PHASE
	var t := clock*темп_течії
	var flow := 0.7*sin(t*0.69+phase+0.7)+0.3*sin(t*0.36-phase)
	return deg_to_rad(нахил_на_плаву if floating else нахил_на_дні)*_material_response(kind)*flow
