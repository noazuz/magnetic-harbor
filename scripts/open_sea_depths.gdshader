shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://scripts/tidal_surface.gdshaderinc"
// Endless water below the cut of the sea, whose edge is the line that carries
// the boat: a bright thread, thin green water, then colour by depth, shafts of light
// that live and die with the weather, far shoals and now and then a whale.
#include "res://scripts/open_sea_colours.gdshaderinc"
uniform vec3 eye;
uniform vec2 camera;
uniform float centre = 1056.0;
uniform float sea_time = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float day = 1.0;
uniform vec4 ocean_motion = vec4(0.0,1.38,0.0,0.0);
uniform vec2 swell_parameters = vec2(4.0,2.4);
uniform float lift = 24.0;
uniform sampler2D far_life : filter_linear, repeat_enable;
varying vec3 place;

void vertex() {
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

vec3 shoal(vec2 p, float speed, float phase) {
	float t=sea_time;
	float drift=speed*t+sin(t*.037+phase+p.y*.003)*9.0;
	float rise=sin(t*.17+phase+p.x*.004+p.y*.002)*3.0;
	return texture(far_life,(p+vec2(drift,rise))/2048.0).rgb;
}

float shaft(float x, float width, float seed) {
	float cell=x/width+seed;
	float edge=abs(fract(cell)-.5)*2.0;
	return smoothstep(.70,.10,edge)*smoothstep(.35,1.0,fract(sin(floor(cell)*43.17+seed*7.0)*913.7));
}

// Silhouette of a great whale, one unit long, swimming along +x.
float whale(vec2 p, float beat) {
	p.y-=.028*sin(p.x*5.0-beat)*smoothstep(.15,-.55,p.x);
	float along=clamp((p.x+.5),0.0,1.0);
	float girth=.105*pow(sin(3.14159*pow(along,.72)),.75)+.008;
	float body=abs(p.y+.012*sin(along*3.1))-girth*step(-.5,p.x)*step(p.x,.5);
	if (abs(p.x)>.5) body=1.0;
	vec2 f=p-vec2(-.50,-.006*sin(beat));
	float fluke=max(abs(f.x+.02)-.05,abs(f.y+f.x*.3)-.012-.05*smoothstep(.05,-.06,f.x));
	vec2 w=p-vec2(.16,.10);
	w=vec2(w.x*.86+w.y*.5,-w.x*.5+w.y*.86);
	float fin=length(w*vec2(1.0,3.2))-.085;
	return min(min(body,fluke),fin);
}

void fragment() {
	vec2 seen=eye.xy+(place.xy-eye.xy)*eye.z/(eye.z-place.z);
	vec2 p=vec2(seen.x*10.0,92.0-seen.y*10.0);
	float edge=1000.0;
	if (p.y<170.0) edge=p.y-sea_line(ocean_tidal_edge(p.x,sea_time,swell_parameters.x,swell_parameters.y,ocean_motion),lift);
	float soft=fwidth(p.y);
	if (edge<-soft) discard;
	float depth=max(p.y-92.0+lift,0.0);
	vec2 off=vec2(camera.x-centre,camera.y);
	vec3 ink=sea_depths(depth);
	float fade=smoothstep(12.0,150.0,depth)*(1.0-smoothstep(1500.0,2500.0,depth));
	vec2 q=p-off*vec2(.78,.58);
	vec3 left=shoal(q,1.85,1.4);
	vec3 right=shoal(q+vec2(611.0,377.0),-2.35,.2);
	ink-=vec3(.050,.066,.062)*fade*max(left.g,right.r)*.75;
	// It passes every couple of minutes, a little deeper each time.
	float turn=floor(sea_time/96.0);
	float way=mod(turn,2.0)<.5?1.0:-1.0;
	vec2 at=vec2(way*(fract(sea_time/96.0)*1900.0-950.0)+centre+352.0,330.0+mod(turn*173.0,520.0));
	vec2 r=(p-off*vec2(.86,.70)-at+vec2(0.0,14.0*sin(sea_time*.13)))/330.0;
	if (abs(r.x)<.7 && abs(r.y)<.3) {
		float far=whale(vec2(r.x*way,r.y),sea_time*1.1);
		ink=mix(ink,ink*vec3(.62,.70,.76),smoothstep(.016,-.012,far)*.72);
	}
	// Slow blades of light from the surface; clouds put them out.
	float slant=p.x-off.x*.60+depth*.30;
	float light=shaft(slant+sin(sea_time*.13)*9.0,118.0,.3)*.7+shaft(slant-sin(sea_time*.09)*12.0,61.0,1.7)*.5;
	light*=exp(-depth/330.0)*(.78+.22*sin(sea_time*.37+slant*.013));
	ink+=vec3(.30,.50,.46)*light*.30*(1.0-storm*.88)*mix(.25,1.0,day);
	ink*=mix(vec3(.70,.80,.94),vec3(1.0),day);
	ink*=1.0-storm*.26*exp(-depth/700.0);
	ink+=vec3(.34,.50,.62)*flash*exp(-depth/240.0)*.55;
	if (edge<60.0) {
		vec3 thin=mix(vec3(.42,.86,.82),vec3(.36,.62,.61),storm)*mix(.45,1.0,day);
		ink=mix(ink,thin,.62*exp(-max(edge,0.0)/5.5)+.10*exp(-max(edge,0.0)/20.0));
		ink=mix(ink,vec3(.86,.96,.93)*mix(.5,1.0,day),(1.0-smoothstep(.4,1.7,edge))*.75);
	}
	ALPHA=smoothstep(-soft*.6,soft*.6,edge);
	ALBEDO=ink;
}
