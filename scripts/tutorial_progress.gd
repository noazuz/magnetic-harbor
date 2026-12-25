extends RefCounted
## Persisted per-voyage checkpoints, independent of the scene tree and UI.
enum Stage { INTRO, CATCH, INVENTORY_INTRO, SELL, SHOP_INTRO, BUY, FAREWELL, COMPLETE }
const MAX_COUNTER := 1000000

static func fresh() -> Dictionary:
	return {"stage":Stage.INTRO,"page":0,"banked":0,"sold":0,"bought":0}

static func completed() -> Dictionary:
	var result := fresh()
	result.stage=Stage.COMPLETE
	return result

static func normalized(value: Variant) -> Dictionary:
	# Older or malformed tutorial metadata must never destroy a valid ledger.
	# An existing voyage is never forced back through introductory training.
	if not value is Dictionary:
		return completed()
	var result := fresh()
	for key in result:
		var raw: Variant=value.get(key)
		if not (raw is int or raw is float) or not is_finite(float(raw)) or float(raw)!=floor(float(raw)) or raw<0 or raw>MAX_COUNTER:
			return completed()
		result[key]=int(raw)
	if result.stage>Stage.COMPLETE:
		return completed()
	return result

static func increment(state: Dictionary, stage: Stage, key: String, amount: int) -> void:
	if state.stage==stage and amount>0:
		state[key]=mini(MAX_COUNTER,int(state[key])+amount)
