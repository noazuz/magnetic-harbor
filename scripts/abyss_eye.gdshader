shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always;
// The eye of the living islet: an amber iris, a long pupil, a wet glint.
uniform float open = 1.0;
varying vec3 at;
void vertex() { at=VERTEX; }
void fragment() {
	vec2 p=at.xy/vec2(1.4375,1.25);
	float r=length(p);
	float ring=atan(p.y,p.x);
	float threads=.5+.5*sin(ring*34.0+sin(ring*9.0)*2.0);
	vec3 iris=mix(vec3(.92,.66,.22),vec3(.36,.20,.07),smoothstep(.18,.74,r))*(.78+.34*threads*smoothstep(.2,.5,r));
	vec3 col=mix(iris,vec3(.50,.55,.47),smoothstep(.70,.80,r));
	col=mix(col,vec3(.05,.07,.06),smoothstep(.60,.72,r)*(1.0-smoothstep(.72,.82,r))*.8);
	float slit=length(p*vec2(1.15,mix(4.2,2.3,open)));
	col=mix(vec3(.006,.012,.016),col,smoothstep(.50,.60,slit));
	col*=mix(1.0,.18,smoothstep(.80,1.0,r));
	// The upper lid shades it.
	col*=1.0-.55*smoothstep(.25,.95,p.y);
	col+=vec3(.9,1.0,.96)*smoothstep(.15,.07,length(p-vec2(-.26,.30)))+vec3(.25,.3,.28)*smoothstep(.10,.03,length(p-vec2(.27,-.26)));
	ALBEDO=mix(col,vec3(.07,.27,.32),.20);
	ALPHA=1.0;
}
