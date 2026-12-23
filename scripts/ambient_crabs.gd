@tool
extends Resource
## Дві маленькі декоративні істоти на далекій підводній полиці.
## Не використовують фізичне дно, не мають колізій і не збираються магнітом.
## Координати та висоту дна передає окремий фоновий шар.

@export_group("Далекі краби")
@export var показувати_крабів: bool = true
@export_range(0, 2, 1) var кількість_крабів: int = 2
## Для кожного краба X та Y — початок і кінець його короткої ділянки по горизонталі.
## Однакові координати залишають істоту на місці.
@export var ділянки_руху: PackedVector2Array = PackedVector2Array([Vector2(310,326), Vector2(489,499)])
## Середня швидкість короткого бокового переміщення, пікселів за секунду.
@export_range(0.2, 4.0, 0.1, "suffix:пікс/с") var швидкість_ходьби: float = 1.2
## Базова тривала пауза між переміщеннями; у кожної істоти свій ритм.
@export_range(4.0, 30.0, 0.5, "suffix:с") var пауза_між_рухами: float = 12.0
## Довжина піксельного кроку визначає чергування опорних лап.
@export_range(2.0, 5.0, 0.25, "suffix:пікс") var довжина_кроку: float = 3.0
## Прозорість приглушеного силуету в далекому шарі.
@export_range(0.1, 1.0, 0.05) var прозорість_силуетів: float = 0.62

const ROUTES := [Vector2(310,326), Vector2(489,499)]
const START_OFFSETS := [5.0, 20.0]
const LEFT_REST_FACTORS := [1.05, 1.65]
const RIGHT_REST_FACTORS := [1.35, 1.90]
const SHELL_COLORS := [Color("#708985"), Color("#657e88")]
const WATER_SHADE := Color("#486d7b")
const MAX_HABITAT_SPAN := 22.0
const WORLD_LEFT := 16.0
const WORLD_RIGHT := 944.0
const MAX_LEG_HEIGHT := 6
const BODY_HALF_WIDTH := 3
const BODY_CLEARANCE := 3
const STANCE_FRACTION := 0.68

func _patrol(index: int) -> Vector2:
	if index < 0 or index >= ROUTES.size():
		return Vector2.ZERO
	var route: Vector2 = ROUTES[index]
	if index < ділянки_руху.size():
		var selected: Vector2 = ділянки_руху[index]
		if is_finite(selected.x) and is_finite(selected.y):
			route = Vector2(minf(selected.x, selected.y), maxf(selected.x, selected.y))
	# Inspector editing cannot accidentally create a roaming creature that
	# traverses the whole coastline. A zero-width habitat is valid.
	var left := clampf(route.x, WORLD_LEFT, WORLD_RIGHT)
	var right := clampf(route.y, WORLD_LEFT, WORLD_RIGHT)
	var middle := (left + right) * 0.5
	var half_span := minf((right-left)*0.5, MAX_HABITAT_SPAN*0.5)
	return Vector2(middle-half_span, middle+half_span)

## Centre of the fixed local patch, in the distant shelf's world coordinates.
func patrol_center_x(index: int) -> float:
	var route := _patrol(index)
	return (route.x + route.y) * 0.5

## Convenience for an art layer already prepared by its owner.
func paint(im: Image, phase: float, floor_at: Callable, origin: Vector2i = Vector2i.ZERO) -> void:
	for slot in range(ROUTES.size()):
		paint_one(im, slot, phase, floor_at, origin)

## Called on a small, reusable transparent patch. The owner clears the patch
## and positions it at origin; every point below converts world → patch.
func paint_one(im: Image, index: int, phase: float, floor_at: Callable, origin: Vector2i = Vector2i.ZERO) -> void:
	if not показувати_крабів or index < 0 or index >= mini(кількість_крабів, ROUTES.size()) or not floor_at.is_valid():
		return
	var route := _patrol(index)
	var width := route.y-route.x
	var speed := maxf(0.2, швидкість_ходьби)
	var travel := maxf(1.0, width/speed)
	var idle := maxf(4.0, пауза_між_рухами)
	var left_rest := idle * float(LEFT_REST_FACTORS[index])
	var right_rest := idle * float(RIGHT_REST_FACTORS[index])
	var cycle := left_rest + right_rest + travel * 2.0
	var local := fposmod(phase + float(START_OFFSETS[index]), cycle)
	var moving := false
	var facing := 1
	var progress := 0.0
	var travelled := 0.0
	if width > 0.1:
		if local < left_rest:
			facing = -1 if local < left_rest * 0.68 else 1
		elif local < left_rest + travel:
			progress = smoothstep(0.0,1.0,(local-left_rest)/travel)
			travelled = progress * width
			moving = true
		elif local < left_rest + travel + right_rest:
			progress = 1.0
			facing = -1 if local > left_rest + travel + right_rest * 0.65 else 1
		else:
			var back := smoothstep(0.0,1.0,(local-left_rest-travel-right_rest)/travel)
			progress = 1.0-back
			travelled = back * width
			moving = true
			facing = -1
	var x := lerpf(route.x, route.y, progress)
	_draw_crab(im, floor_at, origin, x, index, local, travelled, moving, facing)

func _floor_y(floor_at: Callable, x: float) -> float:
	var sample: Variant = floor_at.call(x)
	if not (sample is int or sample is float) or not is_finite(float(sample)):
		return INF
	return float(sample)

func _draw_crab(im: Image, floor_at: Callable, origin: Vector2i, x: float, variant: int,
		local: float, travelled: float, moving: bool, facing: int) -> void:
	var center_x := roundi(x)
	var floor_top := _floor_y(floor_at,x)
	if not is_finite(floor_top):
		return
	for dx in range(-BODY_HALF_WIDTH, BODY_HALF_WIDTH+1):
		var sample := _floor_y(floor_at,x+dx)
		if not is_finite(sample):
			return
		floor_top = minf(floor_top,sample)
	var center_y := floori(floor_top)-BODY_CLEARANCE
	var c := Vector2i(center_x,center_y)
	var base: Color = SHELL_COLORS[variant].lerp(WATER_SHADE,0.36)
	var edge := base.darkened(0.29)
	var shade := base.darkened(0.14)
	var high := base.lightened(0.13)
	var opacity := clampf(прозорість_силуетів,0.0,1.0)
	var step_length := maxf(1.5, довжина_кроку)
	var claw_pose := sin(local * 0.69 + variant * 1.9)

	# Two tripod groups alternate. During stance the foot's horizontal
	# offset cancels the body's progress, keeping its planted world position.
	# Swinging feet lift only a pixel, then land on the sampled distant shelf.
	for side: int in [-1,1]:
		for leg: int in range(3):
			var offset := 0.0
			var lift := 0
			if moving:
				var group_phase := 0.5 if (leg + (1 if side > 0 else 0)) % 2 else 0.0
				var gait := fposmod(travelled/step_length + group_phase,1.0)
				var half_stance := step_length*STANCE_FRACTION*0.5
				if gait < STANCE_FRACTION:
					offset = float(facing)*(half_stance-step_length*gait)
				else:
					var swing := smoothstep(0.0,1.0,(gait-STANCE_FRACTION)/(1.0-STANCE_FRACTION))
					offset = float(facing)*lerpf(-half_stance,half_stance,swing)
					lift = roundi(sin(PI*swing))
			var root := c + Vector2i(side*(2+leg%2),leg >> 1)
			var wanted_x := roundi(x + side*(4.0+leg) + offset)
			var toe := _foot(floor_at, wanted_x, center_x+side*2, center_y, lift)
			if toe.x == -100000:
				continue
			var knee := Vector2i(roundi(lerpf(root.x,toe.x,0.54)), mini(root.y, toe.y-1))
			_line(im,floor_at,origin,root,knee,edge,opacity)
			_line(im,floor_at,origin,knee,toe,shade,opacity)
			_pixel(im,floor_at,origin,toe,high,opacity*0.72)

	# Compact front-facing shell; crabs shuffle sideways and pause rather
	# than snapping mirrored sprites every time they reverse.
	_stroke(im,floor_at,origin,c+Vector2i(-2,-3),5,edge,opacity)
	_stroke(im,floor_at,origin,c+Vector2i(-3,-2),7,edge,opacity)
	_stroke(im,floor_at,origin,c+Vector2i(-2,-2),5,high,opacity)
	_stroke(im,floor_at,origin,c+Vector2i(-3,-1),7,edge,opacity)
	_stroke(im,floor_at,origin,c+Vector2i(-2,-1),5,base,opacity)
	_stroke(im,floor_at,origin,c+Vector2i(-3,0),7,edge,opacity)
	_stroke(im,floor_at,origin,c+Vector2i(-2,0),5,shade,opacity)
	_stroke(im,floor_at,origin,c+Vector2i(-2,1),5,edge,opacity)
	for side: int in [-1,1]:
		var reach := 1 if claw_pose*side > 0.55 else 0
		var arm := c + Vector2i(side*3,-1)
		var claw := c + Vector2i(side*(4+reach),-2-reach)
		_line(im,floor_at,origin,arm,claw,base,opacity)
		_pixel(im,floor_at,origin,claw,high,opacity)
		_pixel(im,floor_at,origin,claw+Vector2i(side,-1),shade,opacity)
		_pixel(im,floor_at,origin,claw+Vector2i(side,1),edge,opacity)
		_pixel(im,floor_at,origin,c+Vector2i(side,-3),base.lightened(0.08),opacity*0.9)

func _foot(floor_at: Callable, wanted_x: int, inner_x: int, body_y: int, lift: int) -> Vector2i:
	# On a pronounced slope choose a closer reachable contact. Never extend an
	# artificial giant leg or hover a planted toe above the terrain.
	for attempt in range(5):
		var x := roundi(lerpf(wanted_x,inner_x,float(attempt)/4.0))
		var ground := _floor_y(floor_at,float(x))
		if is_finite(ground):
			var foot_y := floori(ground)-1
			if absf(float(foot_y-body_y)) <= MAX_LEG_HEIGHT:
				return Vector2i(x,foot_y-lift)
	return Vector2i(-100000,0)

func _pixel(im: Image, floor_at: Callable, origin: Vector2i, p: Vector2i, tint: Color, opacity: float) -> void:
	var local := p-origin
	if local.x < 0 or local.y < 0 or local.x >= im.get_width() or local.y >= im.get_height():
		return
	var floor_y := _floor_y(floor_at,float(p.x))
	if not is_finite(floor_y) or p.y >= floor_y:
		return
	im.set_pixelv(local,im.get_pixelv(local).lerp(tint,clampf(opacity,0.0,1.0)))

func _stroke(im: Image, floor_at: Callable, origin: Vector2i, start: Vector2i, count: int, tint: Color, opacity: float) -> void:
	for i in range(count):
		_pixel(im,floor_at,origin,start+Vector2i(i,0),tint,opacity)

func _line(im: Image, floor_at: Callable, origin: Vector2i, a: Vector2i, b: Vector2i, tint: Color, opacity: float) -> void:
	var length := maxi(absi(b.x-a.x),absi(b.y-a.y))
	if length<=0:
		_pixel(im,floor_at,origin,a,tint,opacity)
		return
	for i in range(length+1):
		var p := Vector2i(Vector2(a).lerp(Vector2(b),float(i)/length).round())
		_pixel(im,floor_at,origin,p,tint,opacity)
