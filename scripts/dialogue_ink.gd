extends RichTextEffect
## Fades newly revealed glyphs in without shifting previously laid-out text.
var bbcode := "ink"
var revealed_at := PackedFloat32Array()
var elapsed := 0.0
var fade_seconds := 0.09
var complete := false

func _process_custom_fx(char_fx: CharFXTransform) -> bool:
	if complete:
		return true
	var i := char_fx.relative_index
	if i >= 0 and i < revealed_at.size():
		var alpha := clampf((elapsed - revealed_at[i]) / maxf(fade_seconds, 0.001), 0.0, 1.0)
		char_fx.color.a *= smoothstep(0.0, 1.0, alpha)
	return true
