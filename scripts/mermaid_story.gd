extends RefCounted
## The mermaid of the labyrinth: she is met, her pearl is brought to the boat
## and it carries the boat to the next waters. Saved with the voyage.

enum Stage { UNMET, MET, ABOARD, CROSSED }

var stage: int = Stage.UNMET

## She has introduced herself; from now on the pearl is the player's to carry.
func meet() -> bool:
	if stage != Stage.UNMET:
		return false
	stage = Stage.MET
	return true

func offers_pearl() -> bool:
	return stage == Stage.MET

## The pearl counts only once it is on the boat.
func bring_aboard() -> bool:
	if stage != Stage.MET:
		return false
	stage = Stage.ABOARD
	return true

## Also true after the game was closed on the way: the pull starts again.
func crossing_due() -> bool:
	return stage == Stage.ABOARD

func cross() -> bool:
	if stage != Stage.ABOARD:
		return false
	stage = Stage.CROSSED
	return true

func has_crossed() -> bool:
	return stage == Stage.CROSSED

func snapshot() -> Dictionary:
	return {"stage": stage}

## Damaged or missing fields begin the story anew.
func restore(raw: Variant) -> void:
	stage = Stage.UNMET
	if not raw is Dictionary:
		return
	var value: Variant = raw.get("stage")
	if not (value is int or value is float):
		return
	var number := float(value)
	if is_finite(number) and number >= 0.0 and number <= Stage.CROSSED and floor(number) == number:
		stage = int(number)
