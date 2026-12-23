shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scenery : hint_screen_texture, repeat_disable, filter_nearest;
uniform float clock = 0.0;
uniform float sun_x = 475.0;
uniform float strength = 1.0;
uniform float tide_height = 2.4;
uniform float sunlight = 0.9;
uniform vec4 horizon : source_color = vec4(0.42, 0.58, 0.62, 1.0);
uniform vec4 deep : source_color = vec4(0.045, 0.17, 0.22, 1.0);
uniform vec4 glint : source_color = vec4(1.0, 0.85, 0.57, 1.0);

// Quantize the waves on the same grid as the dock, even in fullscreen.
float noise_at(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

#include "res://scripts/menu_swells.gdshaderinc"

void fragment() {
	vec2 pixel = floor(UV * vec2(640.0, 176.0));
	float depth = UV.y;
	// Compress the spacing near the horizon. Cross swells bend the ridges into arcs.
	float lane = 0.0;
	float cross_sea = 0.0;
	float shelter = 0.0;
	float phase = 0.0;
	sample_swell(pixel, depth, clock, lane, cross_sea, shelter, phase);
	float swell = sin(phase);
	float crest = sin(phase + 0.54 * swell);
	float seed = noise_at(floor(vec2(pixel.x / 11.0, lane * 0.33)));
	float offset = (swell + cross_sea * 0.42) * strength;
	float drift = floor(offset * (2.0 + 10.0 * depth));
	float distance_up = max(1.0, pixel.y * 0.79 + offset * 5.0);
	vec2 reflection = SCREEN_UV + vec2(drift, -pixel.y - distance_up) / vec2(640.0, 360.0);
	vec3 sky = texture(scenery, reflection).rgb;
	vec3 sea = mix(horizon.rgb, deep.rgb, pow(depth, 0.56));
	sea = mix(sea, sky, mix(0.55, 0.025, smoothstep(0.0, 0.87, depth)));
	float facing = cos(phase + 0.54 * swell);
	float relief = strength * mix(0.32, 1.0, smoothstep(0.02, 0.85, depth));
	relief *= 1.0 - 0.40 * shelter;
	float shoulder = floor(smoothstep(-0.25, 0.94, facing) * 4.0) / 4.0;
	float trough = smoothstep(0.0, 0.90, -facing);
	sea *= 1.0 - 0.36 * trough * relief;
	sea += vec3(0.048, 0.098, 0.101) * shoulder * relief;
	sea += vec3(0.11, 0.14, 0.12) * smoothstep(0.89, 1.0, crest) * smoothstep(0.15, 0.94, cross_sea) * relief;

	// The broken ribbon of gold widens toward the viewer.
	float spread = 21.0 + 59.0 * depth;
	float sun = 1.0 - smoothstep(0.0, spread, abs(pixel.x + drift * 1.85 - sun_x));
	float flash = smoothstep(0.49, 0.84, crest + seed * 0.42);
	float trail = sun * (flash + 0.28) * (1.0 - depth * 0.80);
	sea = mix(sea, glint.rgb, clamp(sunlight * trail, 0.0, 1.0));
	float fleck = step(0.965, crest) * step(0.57, seed);
	sea += vec3(0.18, 0.23, 0.21) * fleck * (1.0 - depth * 0.7);
	// The same passing crest brightens into foam as it reaches the quay.
	float waterline = quay_surface_height(swell, cross_sea, tide_height);
	float wash = 1.0 - smoothstep(0.5, 4.0, abs(pixel.y - waterline));
	float foam = shelter * wash * smoothstep(-0.48, 0.93, crest);
	sea = mix(sea, mix(horizon.rgb, glint.rgb, 0.48), foam * 0.68 * clamp(strength, 0.0, 1.0));
	COLOR = vec4(sea, COLOR.a);
}
