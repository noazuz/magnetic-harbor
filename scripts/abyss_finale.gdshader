shader_type canvas_item;
render_mode unshaded;
// The other side of the lighthouse: there is air, and the sea hangs where the
// sky should be. `rise` lifts the picture towards that sea, lamp dims below.
uniform float time = 0.0;
uniform float rise = 0.0;
uniform float aspect = 1.78;
uniform vec2 lamp = vec2(.7,.6);
uniform float power = 1.0;
uniform float stir = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;

float fog(vec2 p) { return texture(noise,p).r*.6+texture(noise,p*2.3+.37).r*.3+texture(noise,p*5.1).r*.1; }

void fragment() {
	vec2 at=vec2((UV.x-.5)*aspect,UV.y-rise);
	// The horizon lies in the middle; over it the underside of the sea.
	float level=.40;
	float up=level-at.y;
	vec3 deep=vec3(.010,.018,.030);
	vec3 col;
	if (up>0.0) {
		float away=.22/(up+.012);
		vec2 plane=vec2(at.x*away*2.1,away*1.6);
		vec2 wave=plane*vec2(.11,.20);
		vec3 a=texture(ripples,wave+vec2(time*.010,time*.021)).xyz-.5;
		vec3 b=texture(ripples,wave*2.7-vec2(time*.017,time*.011)).xyz-.5;
		vec2 tilt=(a.xy+b.xy*.6);
		float shine=pow(clamp(.5+tilt.y*1.5+tilt.x*.5,0.0,1.0),5.0);
		vec3 sea=mix(vec3(.030,.095,.125),vec3(.10,.25,.28),clamp(.5+tilt.y*1.6,0.0,1.0));
		sea+=vec3(.42,.62,.60)*shine*.55;
		// The lamp is mirrored in it as a broken road of light.
		float road=exp(-pow((at.x-lamp.x+tilt.x*.35)/(.035+.10*up),2.0));
		sea+=vec3(1.0,.66,.30)*road*(.25+1.3*shine)*power*.55*smoothstep(.0,.12,up);
		float haze=exp(-up*5.2);
		col=mix(sea*(.35+.9*smoothstep(0.0,.5,up)),vec3(.13,.20,.215),haze);
	} else {
		float down=-up;
		col=mix(vec3(.13,.20,.215),deep,smoothstep(0.0,.42,down));
		float cloud=fog(vec2(at.x*.35+time*.004,down*.9-time*.003));
		col+=vec3(.035,.055,.062)*smoothstep(.45,.8,cloud)*exp(-down*2.2);
	}
	float near=fog(vec2(at.x*.22-time*.006,at.y*.45+time*.002));
	col=mix(col,vec3(.09,.14,.15),.28*smoothstep(.4,.85,near));
	// Halo of the lamp in the wet air, and two slow beams.
	vec2 ray=vec2(at.x-lamp.x,UV.y-lamp.y);
	float far=length(ray);
	col+=vec3(1.0,.64,.30)*power*(.055/(far+.06)-.05)*step(far,1.05)*.85;
	float turn=time*.34;
	float along=ray.x*cos(turn);
	float wide=abs(ray.y+.05*ray.x*sin(turn));
	float beam=exp(-pow(wide/(.012+.10*abs(ray.x)),2.0))*abs(cos(turn))*smoothstep(0.0,.06,along)*exp(-far*1.5);
	col+=vec3(1.0,.78,.46)*beam*power*.42;
	col=max(col,vec3(0.0));
	col=1.0-exp(-col*1.55);
	col*=1.0-.42*pow(length((UV-.5)*vec2(1.15,1.0))*1.25,2.4);
	COLOR=vec4(col,1.0);
}
