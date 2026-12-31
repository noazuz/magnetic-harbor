shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Black smoke of a hot vent, rolling upwards and thinning out into the sea.
uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;
uniform float sea_time = 0.0;
uniform vec3 eye;
uniform float own = 0.0;

void fragment() {
	float up=1.0-UV.y;
	float bend=sin(sea_time*.31+own+up*3.0)*.16*up+sin(sea_time*.83+up*8.0+own)*.03;
	float side=(UV.x-.5+bend)*2.0;
	float wide=.12+.62*pow(up,.8);
	vec2 at=vec2(side*.22/wide*.6+own*.17,-up*.55+sea_time*.055);
	float roll=texture(bumps,at).a*.6+texture(bumps,at*2.1+vec2(.3,sea_time*.03)).a*.4;
	float body=smoothstep(1.0,.15,abs(side)/wide+(roll-.5)*.8);
	ALBEDO=mix(vec3(.10,.095,.10),vec3(.30,.27,.25),roll*roll);
	ALPHA=body*smoothstep(0.0,.05,up)*pow(1.0-up,1.3)*.72;
}
