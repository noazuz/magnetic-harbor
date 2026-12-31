shader_type spatial;
render_mode cull_disabled;
// The mermaid of the labyrinth. Tail, fins and hair move by their place in the
// figure alone, so neighbouring parts always move together.
uniform float sea_time = 0.0;
uniform vec3 eye = vec3(0.0);
uniform float hair = 0.0;

void vertex() {
	float down=max(0.0,.4-VERTEX.y)+max(0.0,VERTEX.x-1.2)*.45;
	float wave=sin(sea_time*1.7-down*.75);
	VERTEX.z+=wave*down*down*.030;
	VERTEX.x+=cos(sea_time*1.7-down*.75)*down*.045;
	VERTEX.y+=sin(sea_time*1.7-down*.75+1.2)*down*down*.012;
	// A slow greeting with the raised hand.
	float hand=smoothstep(-1.35,-2.0,VERTEX.x)*step(1.9,VERTEX.y)*(1.0-hair);
	VERTEX.x+=hand*sin(sea_time*2.1)*.13*(VERTEX.y-2.2);
	float loose=hair*smoothstep(4.4,1.2,VERTEX.y);
	VERTEX.x+=loose*(sin(sea_time*.9+VERTEX.y*1.4)*.20+sin(sea_time*1.5+VERTEX.z*2.0)*.06);
	VERTEX.z+=loose*sin(sea_time*.7+VERTEX.y*1.1+VERTEX.x)*.16;
}

void fragment() {
	// The sculptor stores the colours just as they are seen.
	vec3 tint=COLOR.rgb;
	float rim=pow(1.0-max(dot(NORMAL,VIEW),0.0),2.6);
	ALBEDO=tint*vec3(.62,.74,.76);
	EMISSION=tint*vec3(.10,.13,.14)+vec3(.22,.62,.58)*rim*.26;
	ROUGHNESS=.55;
	SPECULAR=.25;
}
