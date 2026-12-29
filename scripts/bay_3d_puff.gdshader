shader_type spatial;
render_mode cull_back, shadows_disabled, depth_draw_never;
// Small round things in one draw call: air bubbles, drops, sparks and smoke.
// INSTANCE_CUSTOM.x: 1 is a hollow bubble, 0 a solid ball. COLOR.a fades it.
uniform float sharp = 1.0;
varying vec4 ink;
varying float hollow;

void vertex() {
	ink=COLOR;
	hollow=INSTANCE_CUSTOM.x;
}

void fragment() {
	float edge=1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW)));
	float glint=smoothstep(.86,.96,dot(normalize(NORMAL),normalize(vec3(-.45,.6,.65))));
	ALBEDO=ink.rgb*.55;
	EMISSION=ink.rgb*.45+glint*vec3(.75,.85,.82)*hollow*ink.a;
	float skin=mix(1.0,clamp(.12+pow(edge,1.6)*1.1+glint,0.0,1.0),hollow);
	ALPHA=ink.a*skin*mix(smoothstep(1.0,.35,edge),1.0,max(sharp,hollow));
	SPECULAR=0.0;
	ROUGHNESS=1.0;
}
