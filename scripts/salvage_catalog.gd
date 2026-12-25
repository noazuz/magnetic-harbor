extends RefCounted
## Stable material identities are append-only. Saved inventory uses string IDs;
## water stock, art atlas columns and sale prices share this ordering.
const SCRAP_COUNT: int = 6
const COUNT: int = 16
const IDS: Array[String] = [
	"rusty_nails", "torn_boot", "crushed_can", "bent_fork", "tangled_wire", "bottle_shard", "rusty_kettle", "cast_iron_pan", "metal_lunch_box", "ceramic_jug_basket", "rusty_padlock", "steel_mug", "manual_typewriter", "steel_pocket_watch", "cast_iron_iron", "tin_storage_box"
]
const DEFAULT_NAMES: Array[String] = [
	"Rusty nails", "Torn boot", "Crushed can", "Bent fork", "Tangled wire", "Bottle shard", "Rusty kettle", "Cast iron pan", "Metal lunch box", "Ceramic jug in basket", "Rusty padlock", "Steel mug", "Manual typewriter", "Steel pocket watch", "Cast iron iron", "Tin storage box"
]
const DEFAULT_PRICES: Array[int] = [1, 2, 1, 2, 2, 1, 3, 3, 4, 4, 5, 3, 7, 6, 5, 4]
static func is_cargo(kind:int) -> bool:
	return kind>=SCRAP_COUNT and kind<COUNT
static func all_indices() -> Array[int]:
	var result:Array[int]=[]
	for i in range(COUNT):result.append(i)
	return result
