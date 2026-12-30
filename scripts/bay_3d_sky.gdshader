shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The far end of the 3D world: air, the glow around the sun and the stars.
uniform vec3 eye = vec3(35.0,2.2,65.0);
uniform vec3 tint : source_color = vec3(1.0);
uniform float stars = 0.0;
uniform float sea_time = 0.0;
// Pixels by which the sky has followed the camera.
uniform float shift = 0.0;
uniform vec2 sun_at = vec2(280.0,40.0);
uniform vec2 moon_at = vec2(280.0,40.0);
uniform float sun = 1.0;
uniform float moon = 0.0;
varying vec3 place;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

void vertex() {
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec2 seen=eye.xy+(place.xy-eye.xy)*eye.z/(eye.z-place.z);
	vec2 p=vec2(seen.x*10.0-shift,92.0-seen.y*10.0);
	// Under the water line the open sea behind the picture shows instead.
	if (p.y>92.0) discard;
	float v=p.y/88.0;
	vec3 ink=mix(vec3(.48,.48,.655),vec3(.68,.60,.68),smoothstep(-.1,.32,v));
	ink=mix(ink,vec3(.83,.655,.66),smoothstep(.28,.62,v));
	ink=mix(ink,vec3(.93,.755,.655),smoothstep(.58,.92,v));
	ink*=tint;
	float d=length((p-sun_at)*vec2(.8,1.0));
	ink+=vec3(1.0,.66,.36)*sun*(exp(-d/15.0)*.34+exp(-d/70.0)*.15);
	d=length(p-moon_at);
	ink+=vec3(.55,.72,1.0)*moon*(exp(-d/12.0)*.26+exp(-d/50.0)*.09);
	if (stars>.01) {
		vec2 cell=floor(p/7.0);
		vec2 seat=(cell+.2+.6*vec2(hash(cell),hash(cell+31.7)))*7.0;
		float bright=hash(cell+7.3);
		float size=mix(.35,.95,bright*bright);
		float shine=smoothstep(size,size*.25,length(p-seat))*step(.52,bright);
		shine*=.62+.38*sin(sea_time*(.7+bright*1.6)+bright*40.0);
		ink+=vec3(.86,.92,1.0)*shine*stars*(1.0-smoothstep(50.0,78.0,p.y));
	}
	ALBEDO=ink;
}
