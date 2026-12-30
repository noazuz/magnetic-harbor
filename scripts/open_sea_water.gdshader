shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_always;
// The surface of the open ocean in one sheet, from the cut at the boat to the
// horizon. Its front row is the very water line that carries the hull; behind
// it the same waves run on obliquely, so nothing ever parts at the seam.
#include "res://scripts/tidal_surface.gdshaderinc"
uniform float sea_time = 0.0;
uniform vec3 eye = vec3(35.0,6.0,65.0);
uniform vec4 ocean_motion = vec4(0.0,1.38,0.0,0.0);
uniform vec2 swell_parameters = vec2(4.0,2.4);
uniform float lift = 24.0;
uniform float half_width = 38.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float day = 1.0;
uniform vec3 horizon : source_color = vec3(.86,.76,.70);
uniform vec3 zenith : source_color = vec3(.42,.52,.68);
uniform float light_x = 35.0;
uniform vec4 light_ink : source_color = vec4(1.0,.81,.58,1.0);
uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D billows : filter_linear_mipmap, repeat_enable;
varying vec3 place;
varying float crest;

float height(vec2 p) {
	float away=-p.y;
	float x=p.x*10.0;
	float tide=ocean_tidal_edge(x-away*5.2,sea_time,swell_parameters.x,swell_parameters.y,ocean_motion);
	// Seas from other quarters build up behind the first row.
	float back=smoothstep(0.0,14.0,away)*swell_parameters.y;
	tide+=back*(2.3*sin(away*.205+p.x*.085-sea_time*1.05)+1.5*sin(away*.33-p.x*.17-sea_time*1.45+1.3)+.7*sin(away*.71+p.x*.31-sea_time*2.1));
	return (92.0-sea_line(tide,lift))*.1;
}

void vertex() {
	float away=-VERTEX.z;
	vec2 p=vec2(eye.x+VERTEX.x*half_width*(eye.z+away)/eye.z,VERTEX.z);
	float h=height(p);
	float e=.35+away*.012;
	float dx=(height(p+vec2(e,0.0))-h)/e;
	float dz=(height(p+vec2(0.0,-e))-h)/e;
	NORMAL=normalize(vec3(-dx,1.0,dz));
	crest=h-lift*.1;
	VERTEX=vec3(p.x,h,p.y);
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(place,1.0);
}

void fragment() {
	float away=-place.z;
	vec3 n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
	n*=sign(n.y+.0001);
	vec2 q=place.xz;
	vec2 a=texture(ripples,q*vec2(.050,.085)+vec2(sea_time*.021,sea_time*.016)).xy-.5;
	vec2 b=texture(ripples,q*vec2(.151,.21)-vec2(sea_time*.043,-sea_time*.027)).xy-.5;
	vec2 rough=(a*1.15+b*.75)*mix(.55,1.05,storm)*exp(-away*.0045);
	n=normalize(n+vec3(rough.x,0.0,rough.y));
	vec3 look=normalize(eye-place);
	float facing=max(dot(n,look),0.0);
	float mirror=.05+.80*pow(1.0-facing,3.6);
	vec3 bounce=reflect(-look,n);
	vec3 sky=mix(horizon*mix(vec3(.66,.90,1.08),vec3(1.0),storm),zenith,smoothstep(.02,.62,bounce.y));
	vec3 deep=mix(vec3(.050,.215,.290),vec3(.050,.110,.140),storm)*mix(.42,1.0,day);
	vec3 thin=mix(vec3(.17,.60,.58),vec3(.16,.37,.37),storm)*mix(.40,1.0,day);
	float amplitude=swell_parameters.y*.55;
	// Light passes through the top of a wave that leans towards us.
	float glass=smoothstep(.05,1.35,crest/amplitude)*(.35+.65*clamp(n.z*1.5+.35,0.0,1.0));
	vec3 ink=mix(mix(deep,thin,glass*.85),sky,mirror*mix(.62,.60,storm));
	// Foam: broken caps on the crests, long streaks down the wind in a storm.
	float grain=texture(billows,q*vec2(.034,.075)+vec2(sea_time*.010,0.0)).r;
	float lace=texture(billows,q*vec2(.13,.24)-vec2(sea_time*.021,sea_time*.012)).r;
	float cap=smoothstep(mix(1.05,.42,storm),mix(1.75,1.35,storm),crest/amplitude+(grain-.5)*2.2);
	float foam=cap*smoothstep(.42,.62,lace+cap*.16);
	float streak=texture(billows,vec2(q.x*.016+sea_time*.012,q.y*.21)).r;
	foam=max(foam,storm*.55*smoothstep(.60,.74,streak)*smoothstep(.40,.66,lace));
	foam*=exp(-away*.006);
	ink=mix(ink,vec3(.88,.94,.93)*mix(.50,1.0,day)*mix(1.0,.80,storm),clamp(foam,0.0,1.0)*.88);
	// The lane of the sun or the moon, broken by every ripple.
	float lane_x=eye.x+(light_x-eye.x)*(eye.z+away)/eye.z;
	float lane=exp(-pow((place.x-lane_x)/(4.0+away*.105),2.0));
	float glint=smoothstep(.10,.42,rough.y+rough.x*.4+n.z*.35);
	ink+=light_ink.rgb*light_ink.a*lane*(.30+1.5*glint*(1.0-foam))*(1.0-storm*.92);
	float mist=1.0-exp(-away*mix(.0013,.0085,storm));
	ink=mix(ink,horizon,mist*mix(.80,.94,storm));
	ink+=vec3(.55,.66,.80)*flash*(.12+.55*mirror);
	ALBEDO=ink;
}
