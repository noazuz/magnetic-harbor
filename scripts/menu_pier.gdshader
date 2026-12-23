shader_type canvas_item;
varying vec2 pier_pixel;
uniform float clock = 0.0;
uniform float tide_height = 2.4;
void vertex() {
	pier_pixel = VERTEX;
}
#include "res://scripts/menu_swells.gdshaderinc"

void fragment() {
	vec2 water_pixel = floor(pier_pixel * 1.5 + vec2(-5.0, -119.0));
	float lane = 0.0;
	float cross_sea = 0.0;
	float shelter = 0.0;
	float phase = 0.0;
	sample_swell(water_pixel, max(0.0, water_pixel.y) / 176.0, clock, lane, cross_sea, shelter, phase);
	float surface = quay_surface_height(sin(phase), cross_sea, tide_height);
	float immersion = water_pixel.y - surface;
	float wet = smoothstep(-4.0, 0.0, immersion);
	vec4 wood = COLOR;
	wood.rgb = mix(wood.rgb, wood.rgb * vec3(0.52, 0.77, 0.84), wet);
	float foam = (1.0 - smoothstep(0.1, 1.1, abs(immersion))) * smoothstep(-0.48, 0.93, sin(phase));
	wood.rgb = mix(wood.rgb, vec3(0.73, 0.80, 0.71), foam * 0.80);
	wood.a *= 1.0 - smoothstep(-0.4, 3.4, immersion);
	COLOR = wood;
}
