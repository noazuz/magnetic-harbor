shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Islets in the open air: lit stone, sand and turf which fade into the same
// haze as the water around them. Everything below the waves is drawn by
// open_sea_rock.gdshader, the sheet of the sea hides it here.
#include "res://scripts/tidal_surface.gdshaderinc"
uniform vec4 ocean_motion = vec4(0.0,1.38,0.0,0.0);
uniform vec2 swell_parameters = vec2(4.0,2.4);
uniform sampler2D grain : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;
uniform vec3 eye = vec3(35.0,6.0,65.0);
uniform float sea_time = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float day = 1.0;
uniform float sway = 0.0;
uniform float lift = 24.0;
uniform vec3 horizon : source_color = vec3(.86,.76,.70);
varying vec3 place;

// The living islet swims: a slow wave that grows towards its flukes.
uniform float swim = 0.0;
void vertex() {
	if (swim>0.0) {
		float back=clamp((14.0-VERTEX.x)/48.0,0.0,1.0);
		VERTEX.y+=sin(sea_time*2.1-back*2.2)*back*back*7.0*swim;
	}
	if (sway>0.0) VERTEX.x+=UV.y*(.10+.16*storm)*sin(sea_time*(1.7+storm*2.0)+VERTEX.x*.9+VERTEX.z*.6);
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	// Behind the near sheet of water only the drowned rock is drawn.
	vec2 seen=eye.xy+(place.xy-eye.xy)*eye.z/(eye.z-place.z);
	if (92.0-seen.y*10.0>sea_line(ocean_tidal_edge(seen.x*10.0,sea_time,swell_parameters.x,swell_parameters.y,ocean_motion),lift)+1.0) discard;
	// The Compatibility renderer works in sRGB, a GLB stores linear colours.
	vec3 tint=OUTPUT_IS_SRGB?pow(COLOR.rgb,vec3(1.0/1.95)):COLOR.rgb;
	vec3 base=tint*texture(grain,UV).rgb;
	vec3 out_of=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
	if (sway<.5) {
		vec2 at=vec2(place.x+place.z*.55,mix(place.y-place.z*.45,place.z*1.2,step(.75,abs(out_of.y))));
		vec4 big=texture(bumps,at*vec2(.060,.085)+.13);
		vec4 small=texture(bumps,at*vec2(.21,.26));
		vec2 tilt=((big.xy-.5)*1.2+(small.xy-.5)*.8)*(1.0-.6*smoothstep(.6,.95,out_of.y));
		out_of=normalize(out_of+vec3(tilt.x,-tilt.y,0.0));
		NORMAL=normalize((VIEW_MATRIX*vec4(out_of,0.0)).xyz);
		base*=mix(.70,1.16,smoothstep(.12,.80,big.a*.55+small.a*.45));
	}
	// Spray keeps the foot of the rock wet and throws a broken line of foam.
	float high=place.y-lift*.1;
	float wash=.35*sin(sea_time*1.1+place.x*.55)+.22*sin(sea_time*1.7-place.x*1.3+place.z);
	float lace=texture(bumps,place.xz*.11+vec2(sea_time*.02,0.0)).a;
	float foam=smoothstep(.55,.10,abs(high-.25-wash*(.6+storm)))*smoothstep(.30,.62,lace);
	base*=mix(vec3(.62,.72,.88),vec3(1.0),day)*(1.0-.30*storm);
	base=mix(base,vec3(.86,.93,.92)*mix(.5,1.0,day),foam*.75);
	float away=max(0.0,-place.z);
	float mist=1.0-exp(-away*mix(.0052,.019,storm));
	ALBEDO=base*(1.0-mist);
	EMISSION=horizon*mist+base*(vec3(.13,.15,.18)*mix(.35,1.0,day)+vec3(.55,.66,.80)*flash)*(1.0-mist);
	ROUGHNESS=1.0;
	SPECULAR=0.0;
}

void light() {
	float facing=dot(NORMAL,LIGHT);
	DIFFUSE_LIGHT+=(max(facing,0.0)*.86+(facing*.5+.5)*.26)*LIGHT_COLOR/PI;
}
