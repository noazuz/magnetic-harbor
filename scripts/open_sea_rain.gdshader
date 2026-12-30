shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// One curtain of slanting rain. Several stand one behind another in the sea,
// so the waves hide the far ones exactly where they should.
uniform vec3 eye;
uniform float sea_time = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float density = 1.0;
varying vec3 place;

float hash(float n) {
	return fract(sin(n*127.1)*43758.5453);
}

void vertex() {
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec2 p=place.xy*vec2(2.6,.105)*density;
	p.x+=place.y*.42*density;
	float column=floor(p.x);
	float seed=hash(column+density*31.0);
	float fall=p.y+sea_time*(2.3+seed*1.1)+seed*17.0;
	float drop=fract(fall);
	float body=smoothstep(.0,.05,drop)*smoothstep(.34,.06,drop);
	float thin=1.0-smoothstep(.02,.13,abs(fract(p.x)-.5));
	float some=step(hash(column+floor(fall)*3.7),.30+.45*storm);
	ALBEDO=vec3(.70,.79,.86)+flash*.3;
	ALPHA=body*thin*some*storm*.50*step(0.0,place.y);
}
