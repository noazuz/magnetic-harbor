// Colours of the open water of the first bay, by depth in pixels.
vec3 water_colour(float depth) {
	vec3 c=mix(vec3(.318,.616,.604),vec3(.224,.525,.549),smoothstep(0.0,58.0,depth));
	c=mix(c,vec3(.176,.443,.498),smoothstep(50.0,150.0,depth));
	c=mix(c,vec3(.153,.361,.443),smoothstep(140.0,260.0,depth));
	c=mix(c,vec3(.133,.290,.384),smoothstep(250.0,470.0,depth));
	return c;
}

// The net of light that waves throw on everything below them.
float caustic(vec2 p, float t) {
	p*=.85;
	p+=vec2(sin(p.y*1.3+t*.55),cos(p.x*1.1-t*.45))*.75;
	p+=vec2(sin(p.y*2.1-t*.4),cos(p.x*2.4+t*.5))*.35;
	float net=abs(sin(p.x*1.4)*sin(p.y*1.6));
	return pow(1.0-net,7.0);
}

// The one and only moving sea: crests in units, for any point of the surface.
float swell(vec2 p, float t) {
	return .075*sin(p.x*.62-t*1.05+sin(p.y*.35)*1.1)+.050*sin(p.x*1.37-t*1.6+p.y*.9)+.030*sin(p.x*2.7+t*1.3-p.y*1.7);
}

// Open ocean keeps its blue-green mids well below the first bay's floor.
vec3 ocean_colour(float depth) {
	vec3 c = mix(vec3(.27,.56,.58),vec3(.14,.39,.46),smoothstep(0.0,260.0,depth));
	c = mix(c,vec3(.11,.32,.41),smoothstep(230.0,1040.0,depth));
	return mix(c,vec3(.089,.225,.31),smoothstep(1020.0,1960.0,depth));
}
