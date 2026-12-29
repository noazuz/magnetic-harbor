shader_type spatial;
render_mode cull_disabled;
// Worn sea finds: base colour, blotchy patina, dirt and fine scratches.
uniform vec3 base : source_color = vec3(.7);
uniform vec3 wear_color : source_color = vec3(.4);
uniform float wear = .5;
uniform float rough = .6;
uniform float metal = 0.0;
uniform int pattern = 0;
uniform float glow = 1.0;
varying vec3 at;

float hash(vec3 p) {
	p = fract(p*.3183099+vec3(.1,.2,.3));
	p *= 17.0;
	return fract(p.x*p.y*p.z*(p.x+p.y+p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 p = at+vec3(3.7,9.1,5.3);
	float blotch = noise(p*3.1)*.6+noise(p*7.3)*.4;
	float grain = noise(p*17.0);
	vec3 ink = base;
	if (pattern==1) {
		// Cobalt bands and a row of petals around the belly.
		float turn = atan(at.z,at.x);
		float vine = abs(at.y-.02-.11*sin(turn*5.0));
		float petals = 1.0-smoothstep(.035,.075,vine);
		float bands = step(abs(at.y-.34),.035)+step(abs(at.y+.30),.035)+step(abs(at.y-.80),.05)+step(at.y,-.72);
		ink = mix(ink,vec3(.045,.13,.33),clamp(petals+bands,0.0,1.0)*.9);
	} else if (pattern==2) {
		float fibre = noise(vec3(p.x*2.2,p.y*26.0,p.z*26.0));
		ink *= .68+.55*fibre;
	}
	ink = mix(ink,wear_color,smoothstep(.50,.72,blotch)*wear);
	ink *= .80+.36*grain;
	ink *= mix(1.0,.62,smoothstep(.55,.25,blotch)*wear);
	// Everything has spent years under water: pull the colours together.
	ink = mix(vec3(dot(ink,vec3(.3,.59,.11))),ink,.80);
	ALBEDO = ink;
	ROUGHNESS = clamp(rough+.25*(blotch-.5),.08,1.0);
	METALLIC = metal;
	SPECULAR = .45;
	if (pattern==3) EMISSION = mix(base,wear_color,smoothstep(.1,.5,abs(at.y+.15)))*.55*glow;
}
