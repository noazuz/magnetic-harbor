shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// All of the sky over the open sea in one far sheet: air, stars, high cloud in
// perspective, heaps along the horizon, and the storm that swallows them.
uniform vec3 eye;
uniform vec3 tint : source_color = vec3(1.0);
uniform float stars = 0.0;
uniform float sea_time = 0.0;
uniform float shift = 0.0;
// Row of the horizon in pixels of the scene.
uniform float level = 30.0;
uniform vec2 sun_at = vec2(1408.0,0.0);
uniform vec2 moon_at = vec2(1408.0,0.0);
uniform float sun = 1.0;
uniform float moon = 0.0;
uniform float dusk = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float bolt = 0.0;
uniform float bolt_at = 1408.0;
uniform sampler2D billows : filter_linear, repeat_enable;
varying vec3 place;

// Lays a colour over what is already there. `cover` only matters to CLOUDS.
void lay(inout vec3 ink, inout float cover, vec3 with, float share) {
	ink=mix(ink,with,share);
	cover=1.0-(1.0-cover)*(1.0-share);
}

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

void vertex() {
	place=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

float noise(vec2 p) {
	return texture(billows,p).r;
}

// Density of the heaps: a flat base low over the water, ragged crowns above.
float heaps(vec2 p) {
	float wide=noise(vec2(p.x/1150.0-sea_time*.00022,.31));
	float crown=mix(14.0,66.0,smoothstep(.36,.68,wide));
	float body=1.0-(p.y-7.0)/crown;
	float n=noise(vec2(p.x/330.0-sea_time*.0005,p.y/170.0))*.65+noise(vec2(p.x/118.0-sea_time*.0009,p.y/64.0+sea_time*.0004))*.35;
	return min(body*.9,1.0)+(n-.5)*2.3-.62+.25*smoothstep(12.0,3.0,p.y);
}

void fragment() {
	vec2 seen=eye.xy+(place.xy-eye.xy)*eye.z/(eye.z-place.z);
	// x along the horizon, y upwards from it, in pixels.
	vec2 p=vec2(seen.x*10.0-shift,level-(92.0-seen.y*10.0));
	if (p.y<-8.0) discard;
	float up=max(p.y,0.0)/104.0;
	vec3 ink=vec3(0.0);
	float cover=0.0;
#ifndef CLOUDS
	ink=mix(vec3(.955,.800,.680),vec3(.800,.720,.730),smoothstep(0.0,.26,up));
	ink=mix(ink,vec3(.545,.620,.745),smoothstep(.16,.62,up));
	ink=mix(ink,vec3(.365,.475,.665),smoothstep(.50,1.05,up));
	ink=mix(ink,ink*vec3(1.10,.82,.80)+vec3(.05,.0,.02),dusk*.55);
	ink*=tint;
#endif
	vec2 sunny=vec2(sun_at.x,level-sun_at.y);
	vec2 moony=vec2(moon_at.x,level-moon_at.y);
	float near=length((p-sunny)*vec2(.85,1.0));
	float clear=1.0-storm;
#ifndef CLOUDS
	ink+=vec3(1.0,.66,.36)*sun*clear*(exp(-near/15.0)*.36+exp(-near/80.0)*.17);
	ink+=vec3(.55,.72,1.0)*moon*clear*(exp(-length(p-moony)/12.0)*.26+exp(-length(p-moony)/55.0)*.10);
	if (stars>.01 && storm<.95) {
		vec2 cell=floor(p/7.0);
		vec2 seat=(cell+.2+.6*vec2(hash(cell),hash(cell+31.7)))*7.0;
		float bright=hash(cell+7.3);
		float size=mix(.35,.95,bright*bright);
		float shine=smoothstep(size,size*.25,length(p-seat))*step(.52,bright);
		ink+=vec3(.86,.92,1.0)*shine*(.62+.38*sin(sea_time*(.7+bright*1.6)+bright*40.0))*stars*clear*smoothstep(8.0,40.0,p.y);
	}
#else
	vec2 glow_at=sun>=moon?sunny:moony;
	float glow=max(sun,moon*.3)*clear;
	vec2 way=normalize(glow_at-p+vec2(0.0,.01));
	if (storm<.98) {
		// High cloud lies on a plane, so it closes up towards the horizon.
		float far=1.0/(up+.16);
		vec2 v=vec2((p.x-1408.0)*far*.00105+sea_time*.0016,far*.17+sea_time*.0009);
		float high=noise(v*vec2(1.0,1.6))*.62+noise(v*vec2(3.1,4.3)+.37)*.38;
		float veil=smoothstep(.50,.72,high)*smoothstep(.02,.30,up)*.62;
		vec3 silk=mix(vec3(.93,.86,.86),vec3(1.0,.93,.84),glow*exp(-near/160.0))*mix(tint,vec3(1.0),.12);
		lay(ink,cover,silk*mix(.9,1.0,sun),veil*clear);
		float body=heaps(p);
		float thick=smoothstep(.0,.42,body);
		if (thick>.0) {
			float shade=max(0.0,heaps(p+way*7.0))+.5*max(0.0,heaps(p+vec2(0.0,6.0)));
			float lit=exp(-shade*1.25);
			vec3 cloud=mix(vec3(.560,.560,.680),vec3(1.0,.935,.870),lit);
			cloud=mix(cloud,cloud*vec3(1.12,.78,.70),dusk*.6);
			cloud*=mix(tint,vec3(1.0),.08);
			cloud+=vec3(.42,.25,.12)*glow*exp(-near/70.0)*(1.0-thick*.7);
			// Air between us and the horizon softens the lowest ones.
			lay(ink,cover,cloud,thick*clear*mix(.60,.95,smoothstep(2.0,26.0,p.y)));
		}
	}
	if (storm>.01) {
		float far=1.0/(up+.24);
		vec2 v=vec2((p.x-1408.0)*far*.0014+sea_time*.011,far*.20+sea_time*.0045);
		float roll=noise(v)*.6+noise(v*vec2(2.7,3.1)+vec2(.41,sea_time*.004))*.4;
		vec3 low=mix(vec3(.215,.250,.285),vec3(.100,.120,.155),smoothstep(.0,.55,up));
		vec3 deck=mix(low*.62,low*1.55+.035,smoothstep(.30,.70,roll));
		deck*=mix(.52,1.0,clamp(tint.g*1.05,0.0,1.0));
		// Curtains of rain hang from it far away.
		float rain=noise(vec2(p.x/210.0-p.y*.0016-sea_time*.004,.77))*smoothstep(.42,.05,up);
		deck=mix(deck,vec3(.30,.345,.375)*mix(.45,1.0,tint.g),smoothstep(.45,.75,rain+.12)*.55);
		// Lightning lights the cloud from inside, strongest around the stroke.
		float reach=abs(p.x-bolt_at);
		deck+=vec3(.62,.70,.92)*flash*(.20+.95*exp(-reach/120.0))*(.35+roll);
		if (bolt>.01 && p.y>-2.0) {
			float side=0.0;
			float size=34.0;
			for (int i=0;i<4;i++) {
				float row=p.y/size+float(i)*7.0;
				float a=hash(vec2(floor(row),bolt_at))-.5;
				float b=hash(vec2(floor(row)+1.0,bolt_at))-.5;
				side+=mix(a,b,fract(row))*size*.75;
				size*=.46;
			}
			float line=abs(p.x-bolt_at-side);
			deck+=vec3(.90,.94,1.0)*bolt*(exp(-line*1.5)*1.5+exp(-line*.16)*.28)*smoothstep(.98,.60,up);
		}
		// It climbs from the horizon and closes over the boat.
		float front=smoothstep(0.0,.35,storm*1.45-up*.42+(roll-.5)*.5-.05);
		lay(ink,cover,deck,front);
	}
	ink/=max(cover,.001);
	ALPHA=cover;
#endif
	ALBEDO=ink;
}
