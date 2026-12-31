extends RefCounted
## The line inside a labyrinth. It remembers the halls the magnet has swum
## through and lies taut from bend to bend; the reel pulls towards the last
## bend, so the magnet always comes back the way it went.
const Labyrinth = preload("res://scripts/sea_labyrinth.gd")
const LINE_GAP := 3.0
const RELAX := 3
var labyrinth: Labyrinth
var halls := PackedInt32Array()
var bends := PackedVector2Array()

func clear() -> void:
	halls.clear()
	bends.clear()

func active() -> bool:
	return not halls.is_empty()

## from: the last bend of the line above the entrance.
func follow(state, from: Vector2) -> void:
	var hook: Vector2 = state.hook
	var radius: float = state.tuning.puck_radius
	if labyrinth == null or not labyrinth.near(hook) or not labyrinth.holds(hook, radius - 1.5) or state.collision_region.contains_water(hook, radius):
		clear()
		return
	var fresh := halls.is_empty()
	if fresh: halls = labyrinth.way_to(0, hook, radius - 1.5)
	elif not labyrinth.joins(halls[-1], hook, radius - 1.5):
		for hall in labyrinth.way_to(halls[-1], hook, radius - 1.5):
			var seen := halls.find(hall)
			if seen >= 0:
				# A loop closed round a pillar slips off it.
				halls.resize(seen + 1)
				bends.resize(seen + 1)
			else: halls.append(hall)
	if halls.is_empty(): return
	while halls.size() > 1 and labyrinth.room_in(labyrinth.passage_between(halls[-2], halls[-1]), hook) >= radius - 1.5:
		halls.remove_at(halls.size() - 1)
		if bends.size() > halls.size(): bends.resize(halls.size())
	while bends.size() < halls.size():
		var hall := halls[bends.size()]
		bends.append(labyrinth.inside_hall(hall, hook, LINE_GAP))
	for turn in range(40 if fresh else RELAX):
		for i in range(bends.size() - 1, -1, -1):
			var above := from if i == 0 else bends[i - 1]
			var below := hook if i == bends.size() - 1 else bends[i + 1]
			bends[i] = labyrinth.inside_hall(halls[i], Geometry2D.get_closest_point_to_segment(bends[i], above, below), LINE_GAP)

## Where the reel drags the magnet: the last bend, where the magnet itself fits.
func pull_point(radius: float) -> Vector2:
	return labyrinth.inside_hall(halls[-1], bends[-1], radius + 1.0)

## From the entrance to the magnet, without the bends that changed nothing.
func path() -> PackedVector2Array:
	return bends.duplicate()
