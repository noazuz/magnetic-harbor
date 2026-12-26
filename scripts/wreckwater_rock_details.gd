@tool
extends Node2D
## Static drawing commands are cached by Godot between frames.
@export var region: Resource = preload("res://balance/wreckwater.tres")

func _draw() -> void:
	if region == null:
		return
	for side in [true, false]:
		var inward := -1.0 if side else 1.0
		for index in range(45):
			var depth := 310.0 + index * 81.0
			var edge: float = region.cliff_at(depth, side)
			var origin := Vector2(edge + inward * (16.0 + float(index % 4) * 7.0), depth).round()
			# Small mineral seams are embedded inside the solid rock.
			for chip in range(4):
				var point := origin + Vector2(inward * chip * 3.0, float((chip + index) % 3))
				if point.y >= region.floor_height(point.x):
					continue
				draw_rect(Rect2(point, Vector2(3, 2)), Color("#233a44"))
				draw_rect(Rect2(point, Vector2(2, 1)), Color("#62817b") if index % 3 == 0 else Color("#647178"))
			# Weathered shell clusters sit inside the visible cliff face.
			if index % 3 == 1:
				var shell := origin + Vector2(inward * 8, 8)
				draw_rect(Rect2(shell, Vector2(7, 3)), Color("#293e47"))
				draw_rect(Rect2(shell + Vector2(1, -2), Vector2(5, 3)), Color("#7b8982"))
				draw_rect(Rect2(shell + Vector2(2, -3), Vector2(3, 2)), Color("#9b9f8b"))
				draw_line(shell + Vector2(3, -2), shell + Vector2(3, 2), Color("#4b6667"), 1.0)
