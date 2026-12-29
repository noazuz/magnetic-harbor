extends Resource

@export var trophy_dialogue: PackedStringArray
@export var arrival_dialogue: PackedStringArray

func trophy_pages() -> Array[String]:
	return _pages(trophy_dialogue)

func arrival_pages() -> Array[String]:
	return _pages(arrival_dialogue)

func _pages(lines: PackedStringArray) -> Array[String]:
	var pages: Array[String] = []
	for line in lines:
		var page := line.strip_edges()
		if not page.is_empty():
			pages.append(page)
	return pages
