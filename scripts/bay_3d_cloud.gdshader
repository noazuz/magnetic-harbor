shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Soft clouds of the 3D bay on one far sheet: heaps with ragged crowns and flat
// bases, smaller towards the horizon, and a thin high veil. They are lit from
// the place of the sun or the moon.
uniform sampler2D billows : filter_linear, repeat_enable;
uniform vec3 eye = vec3(35.0,2.2,65.0);
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 light_at = vec2(280.0,40.0);
uniform float glow = 1.0;
uniform float sea_time = 0.0;
// Pixels by which the sky has followed the camera.
uniform float shift = 0.0;
varying vec3 place;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

void vertex() {
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

// One row of heaps. shape: height of the row, half width, half height, spacing.
float heaps(vec2 p, vec4 shape, float wind, float row) {
	vec2 q=vec2(p.x-sea_time*wind,p.y);
	if (abs(q.y-shape.x)>shape.z*2.4) return -1.0;
	float cell=floor(q.x/shape.w);
	float body=-1.0;
	for (int i=-1;i<=1;i++) {
		vec2 id=vec2(cell+float(i),row);
		if (hash(id+3.1)<.16) continue;
		vec2 middle=vec2((id.x+.5+(hash(id)-.5)*.6)*shape.w,shape.x+(hash(id+7.7)-.5)*shape.z*1.1);
		float size=.55+.75*hash(id+13.3);
		vec2 d=(q-middle)/(shape.yz*vec2(size,.6+.4*size));
		if (d.y>0.0) d.y*=2.3;
		body=max(body,1.0-length(d));
	}
	if (body<-.75) return -1.0;
	float grain=shape.z*9.0;
	float n=texture(billows,q/vec2(grain*1.7,grain)+vec2(row*.37,sea_time*.0011)).r*.62;
	n+=texture(billows,q/vec2(grain*.52,grain*.34)+vec2(sea_time*.0023,row*.61)).r*.38;
	return body*.95+(n-.5)*1.8+(row<2.5?.26:.04);
}

float heap(vec2 p) {
	float d=heaps(p,vec4(63.0,44.0,6.5,104.0),.45,1.0);
	d=max(d,heaps(p,vec4(27.0,80.0,14.0,186.0),.85,2.0));
	return max(d,heaps(p,vec4(-14.0,125.0,21.0,290.0),1.3,3.0));
}

void fragment() {
	vec2 seen=eye.xy+(place.xy-eye.xy)*eye.z/(eye.z-place.z);
	vec2 p=vec2(seen.x*10.0-shift,92.0-seen.y*10.0);
	if (p.y>90.0) discard;
	vec2 way=light_at-p;
	float far=length(way);
	float body=heap(p);
	float thick=smoothstep(.02,.80,body);
	float shade=max(0.0,heap(p+way/max(far,1.0)*5.0))+.45*max(0.0,heap(p+vec2(0.0,-4.0)));
	float lit=exp(-shade*.95);
	vec3 ink=mix(vec3(.71,.61,.71),vec3(1.0,.90,.83),lit);
	// Thin edges let the light through when it stands behind them.
	ink+=vec3(.45,.26,.12)*glow*exp(-far/75.0)*(1.0-thick*.8);
	// The veil high above everything.
	vec2 v=vec2(p.x-sea_time*.35,p.y);
	// Long combed streaks, broken by broad gaps.
	float streak=texture(billows,vec2(v.x/900.0,v.y/88.0+v.x/2600.0)).r*.6;
	streak+=texture(billows,vec2(v.x/330.0+.3,v.y/34.0+v.x/900.0)).r*.4;
	float gaps=texture(billows,v/vec2(1300.0,420.0)+.55).r;
	float veil=smoothstep(.46,.86,streak)*smoothstep(.34,.66,gaps)*smoothstep(76.0,20.0,p.y)*.5;
	float cover=thick*mix(.92,.62,smoothstep(30.0,80.0,p.y));
	float all=cover+veil*(1.0-cover);
	ALBEDO=mix(vec3(.96,.80,.77)+vec3(.2,.1,.04)*glow*exp(-far/90.0),ink,cover/max(all,.001))*tint;
	ALPHA=all;
}
