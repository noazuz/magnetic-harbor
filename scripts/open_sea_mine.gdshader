shader_type spatial;
// Old iron in dark water: rust, a wet edge, and nothing that shines by itself.
// Less than one: old iron which has lain in the dark for ages.
uniform float dull = 1.0;
void fragment() {
	vec3 iron=COLOR.rgb*dull;
	float rim=pow(1.0-max(dot(NORMAL,VIEW),0.0),3.0);
	ALBEDO=iron*vec3(.86,.96,.98);
	EMISSION=iron*.34+vec3(.12,.22,.24)*rim*dull;
	METALLIC=.25;
	ROUGHNESS=mix(.75,.35,COLOR.a);
	SPECULAR=.4;
}
