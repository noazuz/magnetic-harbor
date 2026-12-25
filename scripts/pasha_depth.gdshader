shader_type canvas_item;
render_mode unshaded;
// All original texture poses remain on the same native pixel grid. Pull
// a nearest source texel from the depth field, never interpolate the face.
uniform sampler2D depth_map : filter_nearest, repeat_disable;
uniform float yaw : hint_range(-1.0, 1.0) = 0.0;
uniform float pitch : hint_range(-1.0, 1.0) = 0.0;
uniform float lean : hint_range(-1.0, 1.0) = 0.0;
uniform float relief : hint_range(0.0, 1.0) = 1.0;
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec2 grid = vec2(104.0, 105.0);
	vec2 p = floor(UV * grid);
	vec2 uv0 = (p + vec2(.5)) / grid;
	vec4 original = texture(TEXTURE, uv0);
	vec4 depth = texture(depth_map, uv0);
	// Outside the silhouette the falloff remains coherent with the nearest
	// shoulder/head region, so shifting the silhouette never tears a hole.
	float head = mix(1.0 - smoothstep(.61, .92, uv0.y), depth.g, depth.a);
	float z = mix(.5, depth.r, depth.a);
	vec2 center = mix(vec2(52.0, 89.0), vec2(52.0, 45.0), head);
	vec2 local = p - center;
	float face_relief = z - .5;
	// Rigid head/shoulder differential motion and small relief-based yaw.
	// A mild near/far perspective changes the head breadth as it leans.
	float turn_x = yaw * (0.30 + 2.90 * head + 1.25 * face_relief);
	float turn_y = pitch * (0.30 + 1.55 * head + .65 * face_relief);
	float perspective = lean * (.018 + .045 * head);
	float side_perspective = yaw * local.x * .014 * head;
	vec2 pull = vec2(turn_x + side_perspective, turn_y) + local * perspective;
	// Preserve the independently drawn eyelids and lips as one rigid
	// facial core, with volume change flowing into the temples/scarf.
	float core_radius = length((p - vec2(52.0,46.0)) / vec2(29.0,31.0));
	float core = 1.0 - smoothstep(.79,1.16,core_radius);
	vec2 rigid_face = vec2(yaw*2.65, pitch*1.35-lean*1.25);
	pull = mix(pull,rigid_face,core);
	// Feather warp to zero near the outer silhouette. This prevents a
	// duplicated ear/hair edge when an inverse sample approaches alpha.
	vec2 ex = vec2(1.0/grid.x,0.0);
	vec2 ey = vec2(0.0,1.0/grid.y);
	float edge_one = min(min(texture(depth_map,uv0+ex).a,texture(depth_map,uv0-ex).a),min(texture(depth_map,uv0+ey).a,texture(depth_map,uv0-ey).a));
	float edge_three = min(min(texture(depth_map,uv0+3.0*ex).a,texture(depth_map,uv0-3.0*ex).a),min(texture(depth_map,uv0+3.0*ey).a,texture(depth_map,uv0-3.0*ey).a));
	pull *= .45*edge_one+.55*edge_three;
	vec2 q = floor(p - pull * relief + vec2(.5));
	vec4 sample_color = vec4(0.0);
	if (q.x >= 0.0 && q.y >= 0.0 && q.x < grid.x && q.y < grid.y) {
		sample_color = texture(TEXTURE, (q + vec2(.5)) / grid);
	}
	// Keep an intact silhouette where the inverse map approaches the
	// boundary. Internal facial pixels never become transparent seams.
	if (original.a > .5 && sample_color.a < .5) {
		sample_color = original;
	}
	// The artist baked a soft lateral surface normal in the blue channel.
	float light_direction = mix(clamp((uv0.x - .5) * 2.0, -1.0, 1.0), (depth.b-.5)*2.0, .70);
	float light = (yaw * light_direction * .055 + lean * (.035 + .035 * face_relief) + pitch * .020 * (head - .5)) * relief;
	// Tiny quantized brightness bands evoke changing nautical light.
	light = floor(light * 32.0 + .5) / 32.0;
	sample_color.rgb *= 1.0 + light;
	// Keep the exact authored silhouette, independent of yaw or viseme.
	sample_color.a = original.a;
	COLOR = sample_color * sprite_tint;
}
