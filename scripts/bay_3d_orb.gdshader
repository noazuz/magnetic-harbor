shader_type spatial;
render_mode unshaded, shadows_disabled;
// Sun and moon: two solid balls far behind the bay.
uniform float fade = 1.0;
uniform bool is_moon = false;
varying vec3 at;

void vertex() {
	at=normalize(VERTEX);
}

void fragment() {
	float edge=max(0.0,dot(normalize(NORMAL),normalize(VIEW)));
	if (is_moon) {
		float craters=0.0;
		for (int i=0;i<9;i++) {
			float k=float(i);
			vec3 c=normalize(vec3(sin(k*2.4)*.75,cos(k*1.7)*.75,.65+.3*sin(k*3.1)));
			float d=distance(at,c)/(.13+.11*fract(k*.618));
			craters+=smoothstep(1.0,.72,d)*.17-smoothstep(.22,.0,abs(d-1.0))*.10;
		}
		vec3 stone=vec3(.86,.91,.93)*(1.0-craters);
		ALBEDO=min(vec3(1.0),stone*1.12)*(.74+.34*smoothstep(-.35,.8,dot(at,normalize(vec3(-.55,.45,.75)))));
	} else {
		ALBEDO=mix(vec3(1.0,.70,.38),vec3(1.0,.93,.70),pow(edge,.7));
	}
	ALPHA=fade;
}
