extends RefCounted
## One voyage's story state, persisted by the caller with the voyage snapshot.

enum Stage { LOCKED, DIALOGUE, UNLOCKED }
const MAX_PAGE := 1000

var stage: int = Stage.LOCKED
var page: int = 0
var arrival_seen := false

## Start the briefing once, including when replaying a saved trophy event.
func begin() -> bool:
	if stage != Stage.LOCKED:
		return false
	stage = Stage.DIALOGUE
	page = 0
	return true

## The dialogue widget reports zero-based page indices.
func advance(index: int) -> bool:
	if stage != Stage.DIALOGUE or index <= page or index > MAX_PAGE:
		return false
	page = index
	return true

func finish() -> bool:
	if stage != Stage.DIALOGUE:
		return false
	stage = Stage.UNLOCKED
	page = 0
	return true

func is_unlocked() -> bool:
	return stage == Stage.UNLOCKED

## Call after dismissing the first-arrival line in the cave.
func finish_arrival() -> bool:
	if not is_unlocked() or arrival_seen:
		return false
	arrival_seen = true
	return true

func snapshot() -> Dictionary:
	return {"stage": stage, "page": page, "arrival_seen": arrival_seen}

func restore(raw: Variant) -> void:
	stage = Stage.LOCKED
	page = 0
	arrival_seen = false
	if not raw is Dictionary:
		return
	stage = _read_index(raw.get("stage"), Stage.UNLOCKED)
	if stage == Stage.DIALOGUE:
		page = _read_index(raw.get("page"), MAX_PAGE)
	var seen: Variant = raw.get("arrival_seen")
	arrival_seen = is_unlocked() and seen is bool and seen

func _read_index(value: Variant, limit: int) -> int:
	if not (value is int or value is float):
		return 0
	var number := float(value)
	if not is_finite(number) or number < 0.0 or number > limit or floor(number) != number:
		return 0
	return int(number)
