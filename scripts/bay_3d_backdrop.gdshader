shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/bay_3d_water.gdshaderinc"
// Open water behind the 3D bay, or only its slow shafts of light above it.
uniform vec2 size = vec2(960.0,528.0);
uniform float sea_time = 0.0;
uniform bool shafts_only = false;
// Pixels by which the shafts have followed the camera.
uniform float shift = 0.0;

float shaft(float x, float width, float seed) {
	float cell=x/width+seed;
	float edge=abs(fract(cell)-.5)*2.0;
	float strength=fract(sin(floor(cell)*43.17+seed*7.0)*913.7);
	return smoothstep(.62,.20,edge)*smoothstep(.45,1.0,strength);
}

void fragment() {
	vec2 p=UV*size;
	float slant=p.x-shift+p.y*.34;
	float light=shaft(slant+sin(sea_time*.11)*7.0,74.0,.3)*.7+shaft(slant-sin(sea_time*.08)*9.0,43.0,1.7)*.5;
	light*=exp(-p.y/210.0)*(.8+.2*sin(sea_time*.4+slant*.02));
	if (shafts_only) {
		COLOR=vec4(.62,.86,.78,light*.17);
	} else {
		COLOR=vec4(water_colour(p.y),1.0);
	}
}
