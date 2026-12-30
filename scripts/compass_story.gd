extends RefCounted
## The road to the open sea: Ironjaw's tooth becomes a compass needle, three
## parts of the broken storm compass are raised from Wreckwater, Ostap joins
## them and Pasha lets the boat go. Saved by the caller with the voyage.

enum Stage { LOCKED, TOOTH, SEARCH, ASSEMBLY, FAREWELL, UNLOCKED }
const PARTS := 3
const TALKS := [Stage.TOOTH, Stage.ASSEMBLY, Stage.FAREWELL]
const MAX_PAGE := 1000

var stage: int = Stage.LOCKED
var page := 0
var raised: Array[bool] = [false, false, false]
var arrival_seen := false

## The tooth is aboard. Safe to repeat for a trophy from an older save.
func begin() -> bool:
	if stage != Stage.LOCKED:
		return false
	stage = Stage.TOOTH
	page = 0
	return true

func talking() -> bool:
	return stage in TALKS

func searching() -> bool:
	return stage == Stage.SEARCH

func is_unlocked() -> bool:
	return stage == Stage.UNLOCKED

## The dialogue widget reports zero-based page indices.
func advance(index: int) -> bool:
	if not talking() or index <= page or index > MAX_PAGE:
		return false
	page = index
	return true

func finish_talk() -> bool:
	if not talking():
		return false
	stage += 1
	page = 0
	return true

## A part counts only once it is on the boat.
func raise_part(index: int) -> bool:
	if not searching() or index < 0 or index >= PARTS or raised[index]:
		return false
	raised[index] = true
	if raised_count() == PARTS:
		stage = Stage.ASSEMBLY
		page = 0
	return true

func raised_count() -> int:
	return raised.count(true)

func finish_arrival() -> bool:
	if not is_unlocked() or arrival_seen:
		return false
	arrival_seen = true
	return true

func snapshot() -> Dictionary:
	return {"stage": stage, "page": page, "raised": raised.duplicate(), "arrival_seen": arrival_seen}

## Damaged or missing fields fall back to the last safe point of the story.
func restore(raw: Variant) -> void:
	stage = Stage.LOCKED
	page = 0
	raised.assign([false, false, false])
	arrival_seen = false
	if not raw is Dictionary:
		return
	stage = _read_index(raw.get("stage"), Stage.UNLOCKED)
	if talking():
		page = _read_index(raw.get("page"), MAX_PAGE)
	var stored: Variant = raw.get("raised")
	if stored is Array and stage >= Stage.SEARCH:
		for i in range(mini(stored.size(), PARTS)):
			raised[i] = stored[i] is bool and stored[i]
	if stage == Stage.SEARCH and raised_count() == PARTS:
		stage = Stage.ASSEMBLY
	elif stage > Stage.SEARCH:
		raised.assign([true, true, true])
	var seen: Variant = raw.get("arrival_seen")
	arrival_seen = is_unlocked() and seen is bool and seen

func _read_index(value: Variant, limit: int) -> int:
	if not (value is int or value is float):
		return 0
	var number := float(value)
	if not is_finite(number) or number < 0.0 or number > limit or floor(number) != number:
		return 0
	return int(number)
