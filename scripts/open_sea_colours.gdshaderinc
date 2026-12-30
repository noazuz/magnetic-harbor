// The body of the open sea by depth in pixels: clear turquoise, then blue, then
// the black of water nobody has measured.
vec3 sea_depths(float depth) {
	vec3 c=mix(vec3(.180,.520,.570),vec3(.095,.370,.470),smoothstep(0.0,170.0,depth));
	c=mix(c,vec3(.060,.245,.370),smoothstep(140.0,560.0,depth));
	c=mix(c,vec3(.040,.150,.260),smoothstep(480.0,1300.0,depth));
	return mix(c,vec3(.022,.075,.145),smoothstep(1200.0,2700.0,depth));
}
