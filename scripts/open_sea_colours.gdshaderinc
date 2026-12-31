// The body of the open sea by depth in pixels: clear turquoise, then blue, then
// the black of water nobody has measured.
vec3 sea_depths(float depth) {
	vec3 c=mix(vec3(.180,.520,.570),vec3(.095,.370,.470),smoothstep(0.0,170.0,depth));
	c=mix(c,vec3(.060,.245,.370),smoothstep(140.0,560.0,depth));
	c=mix(c,vec3(.040,.150,.260),smoothstep(480.0,1300.0,depth));
	return mix(c,vec3(.022,.075,.145),smoothstep(1200.0,2700.0,depth));
}

// The same water at night, under a storm and in a stroke of lightning.
vec3 sea_mood(vec3 ink, float depth, float day, float storm, float flash) {
	ink*=mix(vec3(.70,.80,.94),vec3(1.0),day);
	ink*=1.0-storm*.26*exp(-depth/700.0);
	return ink+vec3(.34,.50,.62)*flash*exp(-depth/240.0)*.55;
}
