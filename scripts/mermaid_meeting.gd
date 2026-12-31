extends RefCounted
## Finds the mermaid for the player: how far her song carries, when she speaks,
## what the plate says about the pearl. Nothing on the screen tells where she lives. Rules of the story live in mermaid_story.gd.
const Tuning = preload("res://scripts/mermaid_tuning.gd")
const State = preload("res://scripts/dive_state.gd")

var tuning: Tuning = preload("res://balance/mermaid.tres")
var game
var talking := false
## One conversation a dive: she does not begin again at every turn.
var greeted := false
var _lengths := PackedFloat32Array()

func _init(owner_game) -> void:
	game = owner_game

func here() -> bool:
	return game.current_region_id == State.REGION_OPEN and game.cave_line.labyrinth != null

func place() -> Vector2:
	return tuning.місце + Vector2(0, 3.0 * sin(game.phase * .7))

## The way to her through the passages, in pixels.
func way_from(point: Vector2) -> float:
	var maze = game.cave_line.labyrinth
	if _lengths.is_empty(): _lengths = maze.walk_lengths(maze.grotto)
	return maze.walk_from(point, _lengths)

func mouth() -> Vector2:
	return game.cave_line.labyrinth.center(0)

## 0 where nothing is heard, 1 beside her.
func song() -> float:
	if not here() or game.mode != State.DIVING or game.title_menu.visible: return 0.0
	if game.in_labyrinth(game.hook):
		return lerpf(1.0, .16, clampf(way_from(game.hook) / maxf(1.0, _lengths[0]), 0.0, 1.0))
	return .16 * (1.0 - smoothstep(0.0, tuning.чутність_біля_входу, game.hook.distance_to(mouth())))

func wants_to_talk() -> bool:
	return here() and not greeted and not talking and game.mode == State.DIVING and game.in_labyrinth(game.hook) and game.hook.distance_to(tuning.місце) < tuning.відстань_розмови and not game.dialogue.visible and not game.pearl_on_magnet()

func objective() -> String:
	if not here() or game.mermaid_story.has_crossed() or not game.compass_story.arrival_seen: return ""
	if game.pearl_on_magnet(): return tuning.підказка_перлини
	if game.mermaid_story.crossing_due(): return ""
	return ""
