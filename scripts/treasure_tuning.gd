extends Resource
## Unique salvage challenge; no ordinary stock/save ID and no automatic sale.
@export_group("Затонула скриня")
## Позиція в найдальшій правій ділянці; висота обчислюється з реального рельєфу.
@export_range(170.0,950.0,1.0,"suffix:пкс") var координата_скрині := 934.0
@export_range(5.0,32.0,1.0,"suffix:пкс") var радіус_підбирання := 19.0
@export_range(0.0,4.0,0.25,"suffix:пкс") var проміжок_над_дном := 0.0
@export_range(0.1,1.0,0.05,"suffix:с") var час_підчеплення := 0.32
## Допоміжне місце під магнітом; звичайний вантаж не змішується зі скринею.
@export_range(12.0,40.0,1.0,"suffix:пкс") var відступ_вантажу := 21.0
@export_group("")

@export_group("Анімація скрині")
@export_range(0.0,8.0,0.1) var бічне_гойдання := 3.0
@export_range(0.0,10.0,0.1) var кут_гойдання := 5.0
@export_range(0.3,3.0,0.05,"suffix:с") var час_посадки := 1.35
@export_multiline var діалог_знахідки: String = "Whoa, a chest! It must have been down there for years."
@export_multiline var діалог_відкрити: String = "I wonder what's inside. Go on, open it!"
func story_pages() -> Array[String]:
	var pages: Array[String] = []
	for line in [діалог_знахідки,діалог_відкрити]:
		if not line.strip_edges().is_empty(): pages.append(line)
	return pages
