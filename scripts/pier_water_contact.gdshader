shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/tidal_surface.gdshaderinc"

uniform float phase_seconds = 0.0;
uniform float travel_speed = 4.0;
uniform float crest_amplitude = 1.2;
uniform float waterline = 92.0;

void fragment() {
    vec4 wood = texture(TEXTURE, UV);
    vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE) + 0.5;
    float surface = waterline + tidal_edge(pixel.x,phase_seconds,travel_speed,crest_amplitude);
    float depth = pixel.y-surface;
    // Damp wood darkens gradually just beneath the water, and a narrow
    // reflected rim rises/falls with the real surface. No geometry changes.
    float wet = smoothstep(-1.0,1.2,depth)*(1.0-smoothstep(7.0,15.0,depth));
    float rim = (1.0-smoothstep(.25,1.55,abs(depth)))*.33;
    vec3 body = mix(wood.rgb,wood.rgb*vec3(.75,.95,1.02),wet*.67);
    body = mix(body,vec3(.52,.71,.68),rim);
    COLOR = vec4(body,wood.a);
}
