shader_type canvas_item;
render_mode unshaded;
uniform vec2 tilt = vec2(0.0);
uniform float highlight = 0.0;
uniform float thickness : hint_range(0.0, 18.0) = 10.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 extent = vec2(640.0, 164.0);
	vec2 point = (UV - 0.5) * extent;
	float yaw = tilt.x;
	float pitch = tilt.y;
	vec3 across = vec3(cos(yaw), 0.0, sin(yaw));
	vec3 down = vec3(-sin(yaw)*sin(pitch), cos(pitch), cos(yaw)*sin(pitch));
	vec3 normal = cross(across, down);
	vec3 ray = vec3(point, -440.0);
	float denominator = dot(ray, normal);
	vec3 origin = vec3(0.0, 0.0, 440.0);
	vec4 result = vec4(0.0);

	// Back-to-front sections form the sides of the raised lettering.
	for (int layer = 16; layer >= 0; layer--) {
		float depth = thickness * float(layer) / 16.0;
		vec3 hit = origin + ray * ((-depth - 440.0 * normal.z) / denominator);
		vec2 ink_uv = vec2(dot(hit, across), dot(hit, down)) / extent + 0.5;
		float inside = step(0.0, ink_uv.x) * step(ink_uv.x, 1.0) * step(0.0, ink_uv.y) * step(ink_uv.y, 1.0);
		vec4 ink = texture(TEXTURE, clamp(ink_uv, vec2(0.0), vec2(1.0))) * inside;
		if (layer > 0) {
			float rim_light = 0.5 + 0.5 * sin(yaw * 2.0 - pitch);
			ink.rgb = mix(vec3(0.075, 0.14, 0.15), vec3(0.52, 0.32, 0.12),
				rim_light * (1.0 - float(layer) / 24.0));
		} else {
			float glint = 1.0 - smoothstep(0.0, 0.11, abs(ink_uv.x + 0.12 * ink_uv.y - 0.55 - yaw));
			ink.rgb *= 0.94 + 0.06 * normal.z;
			ink.rgb += vec3(0.19, 0.14, 0.06) * glint * highlight;
		}
		result.rgb = ink.rgb * ink.a + result.rgb * (1.0 - ink.a);
		result.a = ink.a + result.a * (1.0 - ink.a);
	}
	if (result.a > 0.001) {
		result.rgb /= result.a;
	}
	COLOR = result * tint;
}
