shader_type spatial;
render_mode cull_disabled;
// Every material of the 3D harbor: vertex colours times a small grey tile,
// water haze by distance and soft air perspective for the far shore.
uniform sampler2D grain : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform vec3 eye = vec3(35.0,2.2,65.0);
uniform float glow = 0.0;
uniform bool offshore = false;
uniform bool is_water = false;
uniform float sea_time = 0.0;
uniform float sway = 0.0;
// How far the ripples of the remote sea follow the camera, at one eye distance.
uniform float follow = 0.0;
uniform float living = 0.0;
uniform float light_x = 28.0;
uniform vec4 light_ink : source_color = vec4(.92,.76,.56,0.0);
uniform vec3 air : source_color = vec3(.80,.63,.62);
varying vec3 place;

#include "res://scripts/bay_3d_water.gdshaderinc"

void vertex() {
	if (sway>0.0) {
		// UV.y of a blade of weed grows from its root to its tip.
		float tip=UV.y*UV.y*sway;
		VERTEX.x+=(sin(sea_time*.95+VERTEX.x*.35+UV.y*2.2)*.30+sin(sea_time*.41+VERTEX.z*.5)*.18)*tip;
		VERTEX.z+=sin(sea_time*.73+VERTEX.x*.8+UV.y*1.7)*.16*tip;
	}
	// The rolling near sea brings its own front lip; the flat one steps back.
	if (is_water && living>0.0) VERTEX.y=max(VERTEX.y,0.0)-.12;
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	// The Compatibility renderer works in sRGB, a GLB stores linear colours.
	vec3 tint=OUTPUT_IS_SRGB?pow(COLOR.rgb,vec3(1.0/1.95)):COLOR.rgb;
	vec3 base=tint*texture(grain,UV).rgb;
	float away=max(0.0,-place.z);
	if (is_water) {
		// Long lazy streaks; the opaque sheet hides nothing of the game plane.
		float x=place.x-follow*away/eye.z;
		float a=sin(x*.55+sea_time*.5+sin(place.z*.9)*1.4)*sin(place.z*2.3-sea_time*.35+x*.12);
		base=mix(base,vec3(.34,.62,.60),smoothstep(.45,.95,a)*.38*exp(-away*.02));
		base=mix(base,air*.86,smoothstep(20.0,320.0,away)*.62);
		float spark=pow(max(0.0,sin(x*2.3+sea_time*1.1+sin(place.z*.7)*2.0)*sin(place.z*1.9-sea_time*1.5)),2.0);
		base+=light_ink.rgb*light_ink.a*exp(-pow((place.x-light_x*(1.0+away/eye.z)+eye.x*away/eye.z)/(1.6+away*.05),2.0))*(.12+spark*.75)*living;
	}
	// Height at which this point shows in the plane of the game.
	float shown=eye.y+(place.y-eye.y)*eye.z/(eye.z-place.z);
	float under=1.0-smoothstep(-.5,.05,place.y);
	float haze=under;
	haze*=1.0-exp(-max(0.0,away-1.2)*.085);
	float veil=is_water?0.0:(1.0-haze)*smoothstep(14.0,85.0,away)*.34*step(0.0,place.y);
	vec3 far_colour=mix(air,water_colour(-shown*10.0),under);
	if (offshore && !is_water) {
		if (under>0.0) {
			float deep = smoothstep(20.0,125.0,-shown);
			base *= mix(vec3(.74,.96,1.0),vec3(.56,.77,.90),deep);
			far_colour = ocean_colour(-shown*10.0);
			haze = .09 + .91*(1.0-exp(-away*.072));
		} else {
			veil = smoothstep(24.0,220.0,away)*.52*(1.0-glow);
		}
	}
	float mist=clamp(haze+veil,0.0,1.0);
	ALBEDO=base*(1.0-mist)*(1.0-glow);
	EMISSION=far_colour*mist+base*glow*1.25*(1.0-mist);
	if (living>0.0 && !is_water && under>0.0 && mist<.9 && place.y>-30.0) {
		vec3 up=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz;
		EMISSION+=base*(1.0-mist)*under*living*caustic(place.xz+vec2(place.y*.3,0.0),sea_time)*exp(place.y*.07)*(.35+.65*abs(up.y))*.8;
	}
	ROUGHNESS=1.0;
	SPECULAR=0.0;
#ifdef SOFT_EDGE
	// Only the foam is see-through: anything else must write depth.
	ALPHA=COLOR.a;
#endif
}

void light() {
	// Water scatters light: shadows on the sea bed are only a hint.
	float shade=mix(1.0,ATTENUATION,place.y<-.4?.30:1.0);
	DIFFUSE_LIGHT+=max(dot(NORMAL,LIGHT),0.0)*shade*LIGHT_COLOR/PI;
}
