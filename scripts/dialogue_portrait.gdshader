shader_type spatial;
render_mode cull_back;
// One painter for the whole bust. COLOR.rgb is the paint, COLOR.a the baked
// occlusion. The mouth is a place of the face: the jaw really sinks, and the
// opening is painted between the lips, so there is no seam to show.
uniform int kind = 0; // 0 skin, 1 hair, 2 wool, 3 cloth, 4 metal, 5 eye
uniform float mouth_open = 0.0;
uniform float mouth_width = .18;
uniform float smile = .5;
uniform vec3 lip : source_color = vec3(.62,.33,.26);
uniform float blink = 0.0;
uniform vec2 look = vec2(0.0);
uniform vec3 lid : source_color = vec3(.80,.55,.38);
uniform vec3 iris : source_color = vec3(.30,.17,.09);
varying vec3 at;
varying vec3 now;
varying float gleam;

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
	if (kind<2) {
		float front=smoothstep(-.05,.50,VERTEX.z);
		float jaw=smoothstep(-.475,-.535,VERTEX.y)*front;
		VERTEX.y-=jaw*mouth_open;
		VERTEX.z-=jaw*mouth_open*.30;
	}
	now=VERTEX;
}

void fragment() {
	vec3 ink=COLOR.rgb;
	float shade=COLOR.a;
	float rough=.62;
	float shine=.22;
	vec3 light_up=vec3(0.0);
	if (kind==0) {
		ink*=.95+.10*noise(at*42.0);
		if (at.z>.45 && at.y<-.30 && at.y>-.75) {
			float x=now.x/mouth_width;
			float corner=smile*.052*x*x-.010;
			float middle=-.490-mouth_open*.46+corner;
			float y=now.y-middle;
			float arch=sqrt(max(0.0,1.0-x*x));
			float half_open=mouth_open*.52*arch;
			float inside=1.0-smoothstep(-.004,.006,abs(y)-half_open);
			inside*=step(.008,mouth_open)*step(abs(x),1.0);
			float full=max(0.0,1.0-pow(abs(x)*.93,2.4));
			float bow=.040-.010*exp(-pow(now.x/.030,2.0));
			float above=1.0-smoothstep(bow*full,bow*full+.014,y-half_open);
			float below=1.0-smoothstep(.052*full,.052*full+.018,-y-half_open);
			float lips=above*below*step(abs(x),1.06);
			ink=mix(ink,lip*(y>0.0?.86:1.08),lips*.62);
			// A thin dark line where closed lips meet, and its soft corners.
			float seam=exp(-pow((abs(y)-half_open)/.0085,2.0))*smoothstep(1.16,.92,abs(x));
			ink=mix(ink,vec3(.20,.075,.06),seam*.85);
			shine=mix(shine,.42,lips);
			rough=mix(rough,.40,lips);
			// Teeth hang from the upper lip, the tongue lies on the floor.
			vec3 deep=vec3(.115,.030,.030);
			float teeth=smoothstep(-.004,.008,y-half_open+min(.034,mouth_open*.42))*smoothstep(1.0,.72,abs(x));
			float tongue=smoothstep(.012,-.022,y+half_open*.52)*smoothstep(.85,.35,abs(x));
			deep=mix(deep,vec3(.42,.14,.13),tongue*.8);
			deep=mix(deep,vec3(.80,.74,.66),teeth*.92);
			ink=mix(ink,deep,inside);
			shade=mix(shade,1.0,inside);
		}
	} else if (kind==1) {
		float strand=noise(vec3(at.x*34.0,at.y*7.0,at.z*34.0));
		ink*=.72+.52*strand;
		rough=.46;
		shine=.34;
	} else if (kind==2) {
		// Ribs of a hand-knitted scarf.
		float turn=atan(at.z+.1,at.x);
		vec2 k=at.y>-1.72||at.z<.3?vec2(turn*17.0,at.y*24.0):vec2(at.x*24.0,at.y*24.0);
		float knit=abs(sin(k.x*1.0+sin(k.y*2.0)*.55));
		ink*=.66+.46*pow(knit,.6)+.10*noise(at*30.0);
		rough=.95;
		shine=.04;
	} else if (kind==3) {
		float weave=sin(at.x*150.0)*sin(at.y*150.0+at.z*60.0);
		ink*=.86+.22*noise(at*vec3(16.0,11.0,16.0))+.045*weave;
		rough=.80;
		shine=.12;
	} else if (kind==4) {
		ink*=.85+.25*noise(at*20.0);
		rough=.30;
		shine=.8;
	} else {
		vec3 p=normalize(at);
		vec2 eye=p.xy-look;
		float r=length(eye);
		ink=mix(vec3(.90,.87,.82),vec3(.80,.60,.54),smoothstep(.30,.85,abs(p.x))*.55);
		vec3 ring=iris*(.62+.75*noise(vec3(atan(eye.y,eye.x)*5.0,r*5.0,2.0)))*(1.0+.8*smoothstep(.1,-.3,eye.y));
		ink=mix(ink,ring,1.0-smoothstep(.40,.44,r));
		ink=mix(ink,vec3(.03,.02,.02),smoothstep(.33,.42,r)*(1.0-smoothstep(.42,.47,r))*.75);
		ink=mix(ink,vec3(.012),1.0-smoothstep(.17,.21,r));
		// The upper lid throws its shadow on the ball.
		ink*=mix(.42,1.0,smoothstep(.46,.10,p.y));
		light_up=vec3(1.0,.96,.90)*(1.0-smoothstep(.055,.095,length(p.xy-vec2(-.16,.20)-look*.6)))*(1.0-blink);
		float edge=mix(.62,-.30,blink);
		float covered=smoothstep(edge-.02,edge+.02,p.y);
		float low=mix(-.62,-.36,blink);
		covered=max(covered,1.0-smoothstep(low-.02,low+.02,p.y));
		ink=mix(ink,lid*(.80+.25*p.y),covered);
		light_up*=1.0-covered;
		float lash=exp(-pow((p.y-edge)/.075,2.0))*smoothstep(.02,.25,blink);
		ink=mix(ink,vec3(.09,.05,.045),lash*.9);
		rough=mix(.12,.6,covered);
		shine=mix(.55,.2,covered);
		shade=1.0;
	}
	float rim=pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	vec3 up=(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz;
	ALBEDO=ink;
	EMISSION=light_up+ink*rim*vec3(.48,.66,.72)*shade*.55+ink*vec3(.30,.17,.12)*max(0.0,-up.y)*.35*shade;
	AO=shade;
	AO_LIGHT_AFFECT=.62;
	ROUGHNESS=rough;
	SPECULAR=.5;
	gleam=shine;
}

void light() {
	float facing=dot(NORMAL,LIGHT);
	float soft=kind==0||kind==5?.34:.18;
	float wrap=clamp((facing+soft)/(1.0+soft),0.0,1.0);
	// A little red bleeds into the terminator of living skin.
	vec3 warm=kind==0?mix(vec3(1.0,.70,.58),vec3(1.0),smoothstep(0.0,.45,wrap)):vec3(1.0);
	DIFFUSE_LIGHT+=wrap*warm*mix(1.0,ATTENUATION,kind==0?.45:.8)*LIGHT_COLOR/PI;
	float gloss=mix(90.0,9.0,ROUGHNESS);
	SPECULAR_LIGHT+=pow(max(dot(NORMAL,normalize(LIGHT+VIEW)),0.0),gloss)*SPECULAR_AMOUNT*ATTENUATION*LIGHT_COLOR/PI*(kind==5?1.0:.55)*gleam;
}
