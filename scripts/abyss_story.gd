extends RefCounted
## The last sea of part one: who has been driven off, which chains are open,
## and how far the story has gone. Saved with the voyage.
enum Stage { ARRIVED, GUARD_BEATEN, ISLET_FREE, TOLD }
const LAIRS := 3
const SHACKLES := 3
var stage: int = Stage.ARRIVED
## One bit for every eel that will not come out again, and for every open shackle.
var eels := 0
var shackles := 0

func guard_due() -> bool:
	return stage == Stage.ARRIVED

func beat_guard() -> bool:
	if stage != Stage.ARRIVED: return false
	stage = Stage.GUARD_BEATEN
	return true

func beat_eel(index: int) -> bool:
	if eel_beaten(index): return false
	eels |= 1 << index
	return true

func eel_beaten(index: int) -> bool:
	return eels >> index & 1

func can_open() -> bool:
	return stage == Stage.GUARD_BEATEN

func open_shackle(index: int) -> bool:
	if not can_open() or is_open(index): return false
	shackles |= 1 << index
	if shackles == (1 << SHACKLES) - 1: stage = Stage.ISLET_FREE
	return true

func is_open(index: int) -> bool:
	return shackles >> index & 1

func islet_free() -> bool:
	return stage >= Stage.ISLET_FREE

## The pearl comes for the magnet, also after the game was closed on the way.
func pearl_due() -> bool:
	return stage == Stage.ISLET_FREE

func tell() -> bool:
	if stage != Stage.ISLET_FREE: return false
	stage = Stage.TOLD
	return true

func told() -> bool:
	return stage == Stage.TOLD

func snapshot() -> Dictionary:
	return {"stage": stage, "eels": eels, "shackles": shackles}

## Damaged or missing fields begin the story anew.
func restore(raw: Variant) -> void:
	stage = Stage.ARRIVED
	eels = 0
	shackles = 0
	if not raw is Dictionary: return
	stage = _whole(raw.get("stage"), Stage.TOLD)
	eels = _whole(raw.get("eels"), (1 << LAIRS) - 1)
	shackles = _whole(raw.get("shackles"), (1 << SHACKLES) - 1)
	if stage < Stage.GUARD_BEATEN: shackles = 0
	elif stage >= Stage.ISLET_FREE: shackles = (1 << SHACKLES) - 1
	elif shackles == (1 << SHACKLES) - 1: stage = Stage.ISLET_FREE

static func _whole(value: Variant, most: int) -> int:
	if not (value is int or value is float): return 0
	var number := float(value)
	return int(number) if is_finite(number) and number >= 0.0 and number <= most and floor(number) == number else 0
