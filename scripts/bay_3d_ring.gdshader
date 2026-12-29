shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 ink : source_color = vec4(.9,.95,.88,1.0);

void fragment() {
	ALBEDO=ink.rgb;
	ALPHA=ink.a;
}
