shader_type canvas_item;
render_mode unshaded;
uniform float elapsed=0.0;
uniform float flow=30.0;
uniform float variation=1.0;
uniform vec2 dimensions=vec2(200.0,90.0);
float rnd(float n) {return fract(sin(n*127.1+variation*13.7)*43758.5453);}
void fragment() {
	vec2 p=UV*dimensions;
	vec2 ellipse=(UV-.5)*2.0;
	float edge=1.0-smoothstep(.18,1.0,dot(ellipse,ellipse));
	// Long independent curving broken streamlets, moving continuously with
	// the same signed flow as the simulation. End caps and envelope fade.
	float row=floor(p.y/8.0);
	float curl=sin(p.x*.036+row*.72+variation+elapsed*.31)*2.1 + sin(p.x*.014+row*1.7)*2.6;
	float y=p.y+curl;
	row=floor(y/8.0);
	float dy=abs(mod(y,8.0)-4.0);
	float lane=rnd(row+5.0);
	float cell_width=72.0+42.0*lane;
	float dx=mod(p.x-flow*elapsed*(.70+.33*lane)+lane*91.0,cell_width)/cell_width;
	float tail=smoothstep(.04,.20,dx)*(1.0-smoothstep(.48,.83,dx));
	float stroke=(1.0-smoothstep(.35,1.25,dy))*tail*(.35+.65*lane);
	// A handful of tiny suspended glints, not a dense particle emitter.
	float bx=p.x-flow*elapsed*.63;
	float by=p.y+sin(elapsed*.65+floor(bx/39.0))*.9;
	vec2 cell=floor(vec2(bx,by)/vec2(39.,23.));
	float k=rnd(cell.x*13.+cell.y*29.+71.);
	vec2 q=mod(vec2(bx,by),vec2(39.,23.))-vec2(8.+k*23.,4.+rnd(k*93.)*14.);
	float spark=(1.0-smoothstep(.4,1.25,length(q)))*step(.64,k);
	float alpha=edge*(stroke*.24+spark*.19);
	COLOR=vec4(mix(vec3(.58,.81,.77),vec3(.78,.9,.83),spark),alpha);
}
