shader_type canvas_item;
// The viewport picture already carries premultiplied edges.
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/tidal_surface.gdshaderinc"

uniform vec2 frame_size = vec2(250.0,150.0);
uniform vec2 world_origin = vec2(0.0);
uniform float phase_seconds = 0.0;
uniform vec4 ocean_motion = vec4(0.0,1.55,0.0,0.0);
uniform float travel_speed = 4.0;
uniform float crest_amplitude = 1.2;

uniform float sea_lift = 0.0;
uniform float sunk_depth = 15.0;
// How much of the hull colour the water takes away.
uniform float sea_tint = .72;
uniform bool pixel_art = true;
// Ship pixels per game pixel.
uniform float grid = 1.0;
uniform float colour_steps = 18.0;
const vec3 INK = vec3(.055,.050,.070);

// One ship pixel: four bilinear taps average the finer picture beneath it.
vec4 cell(sampler2D picture, vec2 at) {
    vec2 size = frame_size*grid;
    vec4 sum = textureLod(picture,(at+vec2(.25,.25))/size,0.0);
    sum += textureLod(picture,(at+vec2(.75,.25))/size,0.0);
    sum += textureLod(picture,(at+vec2(.25,.75))/size,0.0);
    sum += textureLod(picture,(at+vec2(.75,.75))/size,0.0);
    return sum*.25;
}

// Same waterline treatment as pier_water_contact, for a finer picture.
void fragment() {
    // Four taps per screen pixel keep thin edges calm in slow motion.
    vec2 a = dFdx(UV)*.25;
    vec2 b = dFdy(UV)*.25;
    vec4 ship = (texture(TEXTURE,UV+a+b)+texture(TEXTURE,UV+a-b)+texture(TEXTURE,UV-a+b)+texture(TEXTURE,UV-a-b))*.25;
    vec2 p = world_origin + UV*frame_size;
    if (pixel_art) {
        vec2 at = floor(UV*frame_size*grid);
        p = world_origin + (at + .5)/grid;
        ship = cell(TEXTURE,at);
        float solid = step(.26,ship.a);
        // Hard silhouette with a dark rim, like the painted sprites.
        float beside = max(max(cell(TEXTURE,at+vec2(1.0,0.0)).a,cell(TEXTURE,at-vec2(1.0,0.0)).a),
            max(cell(TEXTURE,at+vec2(0.0,1.0)).a,cell(TEXTURE,at-vec2(0.0,1.0)).a));
        vec3 paint = floor(ship.rgb/max(ship.a,.001)*colour_steps+.5)/colour_steps;
        ship = solid>.5 ? vec4(paint,1.0) : vec4(INK,1.0)*step(.85,beside);
    }
    float depth = p.y - sea_line(ocean_tidal_edge(p.x,phase_seconds,travel_speed,crest_amplitude,ocean_motion),sea_lift);
    vec3 body = ship.rgb/max(ship.a,.001);
    float submerged = smoothstep(-0.15,3.2,depth);
    body = mix(body,vec3(.23,.49,.51),submerged*sea_tint);
    float opacity = ship.a*(1.0-smoothstep(1.0,sunk_depth,depth));
    float foam = (1.0-smoothstep(.1,1.3,abs(depth-.5)))*(.5+.18*sin(p.x*.32+phase_seconds*1.1+ocean_motion.z));
    body = mix(body,vec3(.56,.77,.72),foam);
    COLOR = vec4(body*opacity,opacity);
}
