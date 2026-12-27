shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/tidal_surface.gdshaderinc"

uniform float phase_seconds = 0.0;
uniform vec4 ocean_motion = vec4(0.0,1.55,0.0,0.0);
uniform float travel_speed = 4.0;
uniform float crest_amplitude = 1.2;
uniform float waterline = 92.0;
uniform bool ocean_hull = false;
uniform vec2 world_origin = vec2(0.0);
uniform float boat_roll = 0.0;

void fragment() {
    vec4 wood = texture(TEXTURE, UV);
    vec2 pixel = floor(UV / TEXTURE_PIXEL_SIZE) + 0.5;
    float surface = waterline + tidal_edge(pixel.x,phase_seconds,travel_speed,crest_amplitude);
    float depth = pixel.y-surface;
    if (ocean_hull) {
        vec2 world_pixel = world_origin + mat2(vec2(cos(boat_roll),sin(boat_roll)),vec2(-sin(boat_roll),cos(boat_roll))) * pixel;
        depth = world_pixel.y - (92.0 + ocean_tidal_edge(world_pixel.x,phase_seconds,travel_speed,crest_amplitude,ocean_motion));
    }
    // Damp wood darkens gradually just beneath the water, and a narrow
    // reflected rim rises/falls with the real surface. No geometry changes.
    float wet = smoothstep(-1.0,1.2,depth)*(1.0-smoothstep(7.0,15.0,depth));
    float rim = (1.0-smoothstep(.25,1.55,abs(depth)))*.33;
    vec3 body = mix(wood.rgb,wood.rgb*vec3(.75,.95,1.02),wet*.67);
    body = mix(body,vec3(.52,.71,.68),rim);
    float opacity = wood.a;
    if (ocean_hull) {
        // The submerged timber is seen through the surface, not a solid dark reflection.
        // Preserve the authored hull and narrow contact rim at the live crest; let the
        // water tint and then conceal the deeper pixels instead of drawing a hard oval.
        float submerged = smoothstep(-0.15,3.2,depth);
        body = mix(body,vec3(.23,.49,.51),submerged*.84);
        opacity *= 1.0-smoothstep(0.55,7.25,depth);
        float foam=(1.0-smoothstep(.1,1.3,abs(depth-.5)))*(.45+.16*sin(pixel.x*.32+phase_seconds*1.1+ocean_motion.z));
        body=mix(body,vec3(.49,.72,.67),foam);
    }
    COLOR = vec4(body,opacity);
}
