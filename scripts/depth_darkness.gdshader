shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Second pass: the finished water picture, darkened with depth and lit again
// wherever the first pass says that light arrives.
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D light_map : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 size = vec2(720.0, 412.0);
uniform float surface_y = 92.0;
uniform float dark_from = 420.0;
uniform float dark_full = 1450.0;
uniform float darkness = 0.97;
uniform float elapsed = 0.0;
uniform vec2 lamp;
// Inside the mountain of the labyrinth no daylight is left at any depth.
uniform sampler2D floor_map : filter_linear, repeat_disable;
uniform float world_width = 1.0;
uniform vec4 maze_area = vec4(0.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Silt that is only seen where a light touches it.
float silt(vec2 p, float cell, float drift) {
	p += vec2(sin(elapsed * .13 + drift) * 14.0, elapsed * -drift);
	vec2 id = floor(p / cell);
	float seed = hash(id);
	vec2 at = (id + .2 + .6 * vec2(hash(id + 7.1), hash(id + 3.7))) * cell;
	vec2 gap = abs(floor(p) - floor(at));
	return step(max(gap.x, gap.y), .5) * step(.62, seed) * (.5 + .5 * sin(elapsed * (.6 + seed) + seed * 40.0));
}

void fragment() {
	vec2 p = origin + UV * size;
	vec3 scene = texture(screen, SCREEN_UV).rgb;
	float depth = p.y - surface_y;
	float dark = smoothstep(0.0, 1.0, (depth - dark_from) / max(1.0, dark_full - dark_from)) * darkness;
	if (maze_area.z > 0.0) {
		vec2 in_box = (p - maze_area.xy) / maze_area.zw;
		float edge = smoothstep(0.0, .05, min(min(in_box.x, 1.0 - in_box.x), min(in_box.y + .06, 1.0 - in_box.y)));
		float bed = texture(floor_map, vec2(p.x / world_width, .5)).r;
		dark = max(dark, darkness * edge * smoothstep(4.0, 80.0, p.y - bed));
	}
	vec3 light = texture(light_map, UV).rgb;
	light = light * light * 2.0 * smoothstep(-2.0, 14.0, depth);
	// Red goes first, the last thing left is a trace of blue.
	vec3 day = pow(vec3(1.0 - dark), vec3(1.45, 1.12, 1.0));
	// Stone and wood under a warm lamp show their own colour, not the sea's.
	float grey = dot(scene, vec3(.30, .55, .15));
	vec3 bare = mix(scene, vec3(grey) * vec3(1.22, 1.0, .82), .64);
	float gain = mix(.55, 2.7, dark);
	// The lamp shines past the magnet it hangs on, not into it.
	// The water around it makes up for that with a bright haze.
	float near = 1.0 - smoothstep(4.0, 74.0, distance(p, lamp));
	gain *= mix(1.0, .34, near);
	vec3 lit = scene * day + bare * light * gain;
	// The lit water itself glows a little and shows drifting silt.
	lit += light * mix(vec3(.022, .024, .020), vec3(.062, .062, .060), dark) * (1.0 + near * vec3(3.7, 2.8, 1.8) * mix(1.6, 1.0, dark));
	lit += light * (silt(p, 23.0, 3.1) * .34 + silt(p + 91.0, 37.0, 5.3) * .5) * (.35 + .65 * dark);
	// A soft shoulder keeps the centre from burning out.
	vec3 over = max(lit - .72, vec3(0.0));
	lit = min(lit, vec3(.72)) + .28 * (1.0 - exp(-over / .28));
	COLOR = vec4(lit + (hash(floor(FRAGCOORD.xy)) - .5) / 200.0, 1.0);
}
