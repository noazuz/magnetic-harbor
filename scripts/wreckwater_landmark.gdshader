shader_type canvas_item;
render_mode unshaded;
uniform sampler2D contours : filter_nearest, repeat_disable;
uniform sampler2D floor_map : filter_nearest, repeat_disable;
uniform vec2 world_size = vec2(1408.0, 4450.0);
uniform vec2 origin = vec2(0.0);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
varying vec2 world_pixel;
void vertex() {
    world_pixel = VERTEX + origin;
}
void fragment() {
    vec2 uv = world_pixel / world_size;
    vec2 banks = texture(contours, vec2(0.5, uv.y)).rg;
    float floor_y = texture(floor_map, vec2(uv.x, 0.5)).r;
    float clearance = min(min(world_pixel.x - banks.x, banks.y - world_pixel.x), floor_y - world_pixel.y);
    float depth = clamp((world_pixel.y - 92.0) / 4100.0, 0.0, 1.0);
    vec3 water_ink = mix(vec3(0.17, 0.34, 0.36), vec3(0.065, 0.12, 0.17), depth);
    float rock = 1.0 - smoothstep(-8.0, 6.0, clearance);
    float fog = 0.13 + depth * 0.26 + rock * 0.055;
    // The original texture silhouette and its clear openings remain exact.
    // Buried basal pixels merge into the actual stone, not a navy rectangle.
    float contact = rock * smoothstep(0.78, 1.0, UV.y);
    COLOR.rgb = mix(COLOR.rgb, water_ink, fog);
    COLOR.a *= opacity * (1.0 - 0.22 * contact);
}
