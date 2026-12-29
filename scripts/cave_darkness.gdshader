shader_type canvas_item;
render_mode unshaded;

uniform vec2 light_center = vec2(761.0, 81.0);
uniform float light_radius = 110.0;

varying vec2 cave_position;

void vertex() {
	cave_position = VERTEX;
}

void fragment() {
	float distance_to_magnet = distance(cave_position, light_center);
	float darkness = smoothstep(light_radius * 0.68, light_radius, distance_to_magnet);
	COLOR = vec4(0.0, 0.0, 0.0, darkness);
}
