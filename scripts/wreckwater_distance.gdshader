shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://scripts/bay_3d_water.gdshaderinc"

// Opaque ocean beyond the last ridge. Reproject the waterline into the
// playing plane, so the island never appears below it during a descent.
uniform vec3 eye;
uniform vec2 camera;
// Camera of the middle of the map: there nothing is displaced sideways.
uniform float centre = 352.0;
// Share of the camera movement still seen in the remote rocks and shoals.
uniform vec2 rocks = vec2(.14,.34);
uniform vec2 shoals = vec2(.24,.45);
uniform float sea_time;
uniform sampler2D far_life : filter_linear, repeat_enable;
uniform sampler2D far_landscape : filter_linear, repeat_disable;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 shoal(vec2 p, float speed, float phase) {
	float t = sea_time;
	float drift = speed*t + sin(t*.037+phase+p.y*.003)*9.0;
	float rise = sin(t*.17+phase+p.x*.004+p.y*.002)*3.0;
	return texture(far_life, (p+vec2(drift,rise))/2048.0).rgb;
}

void fragment() {
	vec2 seen = eye.xy + (place.xy-eye.xy)*eye.z/(eye.z-place.z);
	float depth = -seen.y * 10.0;
	if (depth < 0.0) discard;
	vec2 p = vec2(seen.x*10.0, depth + 92.0);
	vec2 off = vec2(camera.x-centre,camera.y);
	vec2 uv = (p-off*(1.0-rocks)+vec2(330.0-centre*.66,30.0))/vec2(1228.8,1843.2);
	float rock = texture(far_landscape,uv).r-.502;
	vec2 q = p-off*(1.0-shoals);
	vec3 left = shoal(q,1.85,1.4);
	vec3 right = shoal(q,-2.35,.2);
	float giants = max(floor(round(right.b*255.0)/16.0),mod(round(left.b*255.0),16.0))/15.0;
	float fish = max(giants,max(left.g,right.r));
	float fade = smoothstep(12.0,145.0,depth);
	ALBEDO = ocean_colour(depth)+vec3(.61,.90,1.0)*fade*(rock*.13-fish*.047);
}
