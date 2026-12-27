shader_type canvas_item;
render_mode unshaded;
// The detailed source atlas and alpha are retained; only this illustration
// panel renders monochrome. Small talent icons retain their original colors.
void fragment() {
	vec4 src = COLOR;
	float luma = dot(src.rgb, vec3(0.2126, 0.7152, 0.0722));
	float ink = clamp((luma - 0.5) * 1.12 + 0.5, 0.0, 1.0);
	COLOR = vec4(vec3(ink), src.a);
}

