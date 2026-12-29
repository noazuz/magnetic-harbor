shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// The near sea of the 3D bay: real rolling crests with a glassy front lip.
// It lies on the far, flat sea and melts into it with distance.
uniform float sea_time = 0.0;
uniform float strength = 1.0;
uniform float reach = 26.0;
uniform vec3 air : source_color = vec3(.80,.63,.62);
uniform float light_x = 28.0;
uniform vec4 light_ink : source_color = vec4(.92,.76,.56,0.0);
varying vec3 place;
varying float crest;
varying float lip;

#include "res://scripts/bay_3d_water.gdshaderinc"

void vertex() {
	float calm=smoothstep(-reach,-reach*.45,VERTEX.z);
	float h=swell(VERTEX.xz,sea_time)*strength;
	crest=h*calm;
	lip=UV.y;
	VERTEX.y+=h*calm*(1.0+lip*.35);
	float e=.15;
	NORMAL=normalize(vec3(-(swell(VERTEX.xz+vec2(e,0),sea_time)*strength-h)/e*2.2,1.0,-(swell(VERTEX.xz+vec2(0,e),sea_time)*strength-h)/e*2.2));
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	float away=-place.z;
	vec3 n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
	vec3 deep=vec3(.20,.50,.56);
	vec3 shallow=vec3(.44,.78,.74);
	float slope=clamp(.5+n.x*1.1+n.z*.9,0.0,1.0);
	vec3 ink=mix(deep,shallow,slope*.75+clamp(crest*2.2,-.2,.35));
	// Foam only where a crest really stands up.
	float comb=sin(place.x*3.1+sin(place.z*2.3+sea_time*.6)*1.7)*.5+.5;
	float foam=smoothstep(.075,.135,crest/max(strength,.3))*smoothstep(.25,.8,comb);
	ink=mix(ink,vec3(.93,.96,.90),foam*.75);
	float spark=pow(max(0.0,sin(place.x*4.3+sea_time*1.2+sin(place.z*6.0)*2.0)*sin(place.z*7.0-sea_time*1.7+place.x*.8)),3.0);
	float lane=exp(-pow((place.x-light_x)/(1.6+away*.10),2.0));
	vec3 glow=light_ink.rgb*light_ink.a*lane*(.22+spark*1.6);
	// A bright thread where the surface meets the glass, then clear water.
	float edge=step(.001,lip);
	ink=mix(ink,mix(vec3(.80,.96,.90),vec3(.42,.74,.71),smoothstep(.04,.30,lip)),edge*.8);
	ALBEDO=ink*.62;
	EMISSION=ink*.34+glow+air*.05;
	ALPHA=smoothstep(reach,reach*.55,away)*mix(1.0,(1.0-smoothstep(.45,1.0,lip))*.92,edge);
	ROUGHNESS=1.0;
	SPECULAR=0.0;
}

void light() {
	DIFFUSE_LIGHT+=max(dot(NORMAL,LIGHT),0.0)*LIGHT_COLOR/PI;
}
