shader_type spatial;
render_mode cull_back, shadows_disabled;
// Far clouds: warm from the side of the sun, cool below.
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 toward_sun = vec3(-.5,.6,.6);
varying vec3 n;

void vertex() {
	n=normalize(mat3(MODEL_MATRIX)*(NORMAL/vec3(1.0,1.0,1.0)));
}

void fragment() {
	float lit=smoothstep(-.35,.85,dot(normalize(n),normalize(toward_sun)));
	vec3 ink=mix(vec3(.66,.57,.68),vec3(.99,.84,.77),lit);
	ALBEDO=vec3(0.0);
	EMISSION=ink*tint;
	SPECULAR=0.0;
	ROUGHNESS=1.0;
	ALPHA=COLOR.a;
}
