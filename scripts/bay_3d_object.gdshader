shader_type spatial;
render_mode cull_disabled;
// Finds, animals and fittings of the 3D bay. Colours come from the vertices,
// COLOR.a is the shine. Water tints everything by depth, exactly as it does
// with the sea bed, and a thin rim keeps small things readable.
uniform float sea_time = 0.0;
uniform float grime = 1.0;
uniform float swim = 0.0;
uniform float flap = 0.0;
uniform float drown = 1.0;
uniform vec4 flash : source_color = vec4(1.0,.86,.55,0.0);
varying vec3 place;
varying vec3 at;

#include "res://scripts/bay_3d_water.gdshaderinc"

float hash(vec3 p) {
	p=fract(p*.3183099+vec3(.1,.2,.3))*17.0;
	return fract(p.x*p.y*p.z*(p.x+p.y+p.z));
}
float noise(vec3 p) {
	vec3 i=floor(p);
	vec3 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}

void vertex() {
	at=VERTEX;
	if (swim>0.0) {
		// A wave runs from the still head to the beating tail.
		float tail=smoothstep(.30,-.50,VERTEX.x);
		float along=VERTEX.x;
		VERTEX.z+=sin(INSTANCE_CUSTOM.x+along*5.5)*swim*INSTANCE_CUSTOM.y*tail*tail;
		// In a turn the whole body bends towards it.
		VERTEX.z-=INSTANCE_CUSTOM.z*along*along;
	}
	if (flap>0.0) {
		float wing=abs(VERTEX.z);
		VERTEX.y+=(sin(INSTANCE_CUSTOM.x-wing*.9)*flap*INSTANCE_CUSTOM.y+INSTANCE_CUSTOM.z)*wing;
		VERTEX.z*=1.0-.12*wing;
	}
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 ink=COLOR.rgb*.74;
	ink=mix(vec3(dot(ink,vec3(.3,.59,.11))),ink,.84);
	if (grime>0.0) {
		vec3 p=at+vec3(3.7,9.1,5.3);
		float blotch=noise(p*4.1)*.6+noise(p*11.0)*.4;
		ink*=mix(1.0,.48+.90*blotch,grime);
	}
	float under=(1.0-smoothstep(-.2,.2,place.y))*drown;
	float depth=clamp(-place.y/46.0,0.0,1.0);
	vec3 sea=water_colour(-place.y*10.0);
	ink=mix(ink,ink*vec3(.62,.88,.94),under*(.45+.55*depth));
	float haze=under*(.10+.26*depth)+under*(1.0-exp(min(0.0,place.z)*.09))*.8;
	float rim=pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),2.5);
	ALBEDO=ink*(1.0-haze);
	EMISSION=sea*haze+rim*mix(vec3(.30,.27,.24),sea*1.1+.06,under)*.26;
	if (under>.0 && place.y>-30.0) EMISSION+=ink*under*caustic(place.xz+vec2(place.y*.3,0.0),sea_time)*exp(place.y*.07)*.55;
	EMISSION=mix(EMISSION,flash.rgb,flash.a);
	SPECULAR=COLOR.a;
	ROUGHNESS=1.0;
}

void light() {
	float facing=dot(NORMAL,LIGHT);
	float shade=mix(1.0,ATTENUATION,place.y<-.4?.30:1.0);
	// Wrapped light: the dark side of a small thing never sinks into black.
	DIFFUSE_LIGHT+=(max(facing,0.0)*.82+(facing*.5+.5)*.34)*shade*LIGHT_COLOR/PI;
	vec3 middle=normalize(LIGHT+VIEW);
	SPECULAR_LIGHT+=pow(max(dot(NORMAL,middle),0.0),26.0)*SPECULAR_AMOUNT*.30*shade*LIGHT_COLOR/PI;
}
