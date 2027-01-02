shader_type spatial;
render_mode cull_disabled;
// Sunken mountains of the open sea. Rock keeps its colour near the player and
// dissolves into exactly the water that open_sea_depths.gdshader shows there.
// VEILED: drawn after the near sheet of water, sorted by its own depth.
// SHALLOWS: rock that reaches the air, cut where the near sheet of water ends.
#include "res://scripts/open_sea_colours.gdshaderinc"
#include "res://scripts/bay_3d_water.gdshaderinc"
#ifdef SHALLOWS
#include "res://scripts/tidal_surface.gdshaderinc"
uniform vec4 ocean_motion = vec4(0.0,1.38,0.0,0.0);
uniform vec2 swell_parameters = vec2(4.0,2.4);
#endif
uniform sampler2D grain : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform vec3 eye = vec3(140.0,2.2,65.0);
uniform float sea_time = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float day = 1.0;
uniform float sway = 0.0;
uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;
uniform float rough = 1.0;
// Crystals and lit windows shine by themselves.
uniform float ember = 0.0;
uniform float lift = 24.0;
varying vec3 place;

// The living islet swims: a slow wave that grows towards its flukes.
uniform float swim = 0.0;
void vertex() {
	if (swim>0.0) {
		float back=clamp((14.0-VERTEX.x)/48.0,0.0,1.0);
		VERTEX.y+=sin(sea_time*2.1-back*2.2)*back*back*7.0*swim;
	}
	if (sway>0.0) {
		// UV.y of a blade grows from its root to its tip.
		float tip=UV.y*UV.y*sway;
		VERTEX.x+=(sin(sea_time*.80+VERTEX.x*.35+UV.y*2.2)*.42+sin(sea_time*.37+VERTEX.z*.5)*.30)*tip;
		VERTEX.z+=sin(sea_time*.63+VERTEX.x*.8+UV.y*1.7)*.2*tip;
	}
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	// The Compatibility renderer works in sRGB, a GLB stores linear colours.
	vec3 tint=OUTPUT_IS_SRGB?pow(COLOR.rgb,vec3(1.0/1.95)):COLOR.rgb;
	vec3 base=tint*texture(grain,UV).rgb;
	vec3 out_of=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz;
	if (rough>.5) {
		// Two sizes of cracks, laid along the face they belong to.
		vec2 at=vec2(place.x+place.z*.55,mix(place.y-place.z*.45,place.z*1.2,step(.75,abs(out_of.y))));
		vec4 big=texture(bumps,at*vec2(.021,.030)+.13);
		vec4 small=texture(bumps,at*vec2(.083,.105));
		vec2 tilt=(big.xy-.5)*1.5+(small.xy-.5)*1.1;
		out_of=normalize(out_of+vec3(tilt.x,-tilt.y,0.0));
		NORMAL=normalize((VIEW_MATRIX*vec4(out_of,0.0)).xyz);
		base*=mix(.52,1.22,smoothstep(.12,.80,big.a*.6+small.a*.4));
	}
	float away=max(0.0,-place.z);
	float seen=eye.y+(place.y-eye.y)*eye.z/(eye.z-place.z);
#ifdef SHALLOWS
	if (seen*10.0>lift-40.0) {
		float across=eye.x+(place.x-eye.x)*eye.z/(eye.z-place.z);
		if (92.0-seen*10.0<sea_line(ocean_tidal_edge(across*10.0,sea_time,swell_parameters.x,swell_parameters.y,ocean_motion),lift)+1.5) discard;
	}
#endif
	float depth=max(-seen*10.0+lift,0.0);
	vec3 ink=sea_mood(sea_depths(depth),depth,day,storm,flash);
	// Red light is the first to be lost on the way down.
	base*=mix(vec3(.86,1.0,1.0),vec3(.50,.70,.84),smoothstep(60.0,1100.0,depth));
	base*=mix(vec3(.62,.72,.88),vec3(1.0),day)*(1.0-storm*.24*exp(-depth/700.0));
	float mist=.07+.85*(1.0-exp(-away*.046));
	// No sunbeam reaches the deep: there the net of light is not even computed.
	float sunny=exp(-depth/300.0)*day;
	vec3 glint=sunny>.003?base*caustic(place.xz*.8+vec2(place.y*.3,0.0),sea_time)*sunny*(.2+.8*max(out_of.y,0.0))*1.25*(1.0-storm*.8):vec3(0.0);
	ALBEDO=base*(1.0-mist);
	EMISSION=ink*mist+(glint+base*vec3(.34,.50,.62)*flash*exp(-depth/300.0))*(1.0-mist);
	EMISSION+=tint*ember*(1.0-mist*.6);
	ROUGHNESS=1.0;
	SPECULAR=0.0;
#ifdef VEILED
	ALPHA=1.0;
#endif
}

void light() {
	DIFFUSE_LIGHT+=max(dot(NORMAL,LIGHT),0.0)*LIGHT_COLOR/PI;
}
