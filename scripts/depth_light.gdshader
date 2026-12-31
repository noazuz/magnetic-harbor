shader_type canvas_item;
render_mode unshaded, blend_disabled;
// First pass, half resolution: how much light reaches every point of the water.
// The lantern's rays stop at the cliffs and lose their red first, as in a real
// sea. The square root keeps the dim end smooth in eight bits.
const int LIGHTS = 14;
const int STEPS = 14;
uniform sampler2D contours : filter_linear, repeat_disable;
uniform sampler2D floor_map : filter_linear, repeat_disable;
uniform sampler2D maze : filter_linear, repeat_disable;
uniform vec4 maze_area = vec4(0.0);
uniform vec2 world_size = vec2(1408.0, 2225.0);
uniform vec2 origin;
uniform vec2 size = vec2(720.0, 412.0);
uniform vec2 lamp;
uniform float lamp_power = 0.0;
uniform float lamp_radius = 300.0;
uniform float lamp_swing = 0.0;
uniform float elapsed = 0.0;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.76, 0.50);
uniform int light_count = 0;
// xy: place, z: radius, w: strength
uniform vec4 lights[LIGHTS];
uniform vec4 light_colors[LIGHTS];

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float wave(float a) {
	return sin(a * 3.0 + elapsed * .31) * .5 + sin(a * 7.0 - elapsed * .47 + 1.7) * .3 + sin(a * 13.0 + elapsed * .23) * .2;
}

float rock(vec2 p) {
	vec2 edge = texture(contours, vec2(.5, p.y / world_size.y)).rg;
	float bottom = texture(floor_map, vec2(p.x / world_size.x, .5)).r;
	float solid = smoothstep(-3.0, 9.0, max(max(edge.x - p.x, p.x - edge.y), p.y - bottom));
	vec2 at = (p - maze_area.xy) / max(maze_area.zw, vec2(1.0));
	if (solid > 0.0 && maze_area.z > 0.0 && at == clamp(at, 0.0, 1.0))
		solid = min(solid, smoothstep(-3.0, 9.0, (texture(maze, at).r * 255.0 - 128.0) / 4.0));
	return solid;
}

void fragment() {
	vec2 p = origin + UV * size;
	float grain = hash(floor(FRAGCOORD.xy));
	vec3 sum = vec3(0.0);
	vec2 way = p - lamp;
	float far = length(way);
	if (lamp_power > 0.0 && far < lamp_radius) {
		float solid = 0.0;
		for (int i = 0; i < STEPS; i++) solid += rock(lamp + way * (float(i) + grain) / float(STEPS));
		solid *= far / float(STEPS);
		float edge = 1.0 - far * far / (lamp_radius * lamp_radius);
		float core = lamp_radius * .31;
		float fall = edge * edge / (1.0 + far * far / (core * core));
		// Light bends into the first stones and dies inside the cliff.
		fall *= exp(-solid / 17.0);
		// The guard bars and the moving water break the glow into soft shafts.
		float angle = atan(way.y, way.x) + lamp_swing;
		fall *= 1.0 + .20 * wave(angle) * smoothstep(12.0, 90.0, far);
		sum += lamp_color * exp(-far * vec3(.0050, .0025, .0022)) * fall * lamp_power;
	}
	for (int i = 0; i < light_count; i++) {
		float reach = 1.0 - min(1.0, distance(p, lights[i].xy) / lights[i].z);
		sum += light_colors[i].rgb * reach * reach * lights[i].w;
	}
	COLOR = vec4(sqrt(clamp(sum / 2.0, 0.0, 1.0)) + (grain - .5) / 180.0, 1.0);
}
