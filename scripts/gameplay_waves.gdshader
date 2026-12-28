shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/tidal_surface.gdshaderinc"

uniform float phase_seconds = 0.0;
uniform bool ocean_surface = false;
uniform vec4 ocean_motion = vec4(0.0,1.55,0.0,0.0);
uniform float travel_speed = 4.0;
uniform float crest_amplitude = 1.2;
uniform float sea_lift = 0.0;
uniform float crest_density = 94.0;
uniform vec2 strip_size = vec2(960.0, 26.0);
uniform vec2 pier_world_offset = vec2(0.0);
uniform float pier_roll = 0.0;
uniform sampler2D pier_mask : hint_default_transparent, filter_nearest, repeat_disable;

float post_at(float x, float y) {
    vec2 size = vec2(textureSize(pier_mask, 0));
    vec2 local = vec2(x,y)-pier_world_offset;
    local = mat2(vec2(cos(pier_roll),-sin(pier_roll)),vec2(sin(pier_roll),cos(pier_roll)))*local;
    x = local.x; y = local.y;
    if (x < 0.0 || x >= size.x || y < 0.0 || y >= size.y) { return 0.0; }
    return texture(pier_mask, (vec2(x,y) + 0.5) / size).a;
}

// Short overlapping pockets of shaded surface, with a broken crest and a
// transparent tail. The shapes are staggered rather than rows of bright lines.
float wave_patch(vec2 p, float seed, float level, float wavelength, float speed, float depth) {
    float t = phase_seconds * speed + (ocean_surface ? ocean_motion.x*.55 : 0.0);
    float x = (p.x - t) / wavelength;
    float arch = sin(x * 6.2831853 + seed);
    float envelope = smoothstep(-0.20, 0.58, sin(x * 3.57 + seed + sin(x * 0.83)));
    float ridge = level + crest_amplitude * depth * (arch * 0.92 + 0.32 * sin(x*11.4 + seed));
    float height = max(2.0, 2.7 + depth * 1.6);
    float d = p.y - ridge;
    float front = smoothstep(-0.65, 0.55, d) * (1.0 - smoothstep(1.2, height, d));
    return front * envelope;
}

void fragment() {
    vec2 p = floor(UV * strip_size) + vec2(0.5);
    float activity = smoothstep(0.0,38.0,crest_density);
    float density = mix(1.55,0.79,clamp(crest_density/140.0,0.0,1.0));
    float edge = ocean_surface ? ocean_tidal_edge(p.x,phase_seconds,travel_speed,crest_amplitude,ocean_motion) : tidal_edge(p.x,phase_seconds,travel_speed,crest_amplitude);
    if (ocean_surface && sea_lift>0.0) { edge = sea_line(edge,sea_lift)-92.0; }
    float z = p.y - edge;
    float shallow = 1.0 - smoothstep(1.0,7.0,z);
    float top = 1.0 - smoothstep(0.0,2.0,abs(z-0.6));
    float pocket = wave_patch(p,1.2,4.0,61.0*density,travel_speed*.72,.58);
    float near = wave_patch(p,3.8,10.0,88.0*density,travel_speed,1.0);
    float distant = wave_patch(p,5.2,15.5,117.0*density,travel_speed*.56,.65);
    float patches = max(pocket*.34,max(near*.48,distant*.19));
    float shadow = wave_patch(p+vec2(5.0,-2.0),3.8,10.0,88.0*density,travel_speed,1.0)*.20;

    // The pier is drawn in front of this pass, so its posts naturally occlude
    // the swells. The same authored pier alpha creates a tiny meniscus beside
    // each real post, including those behind the leading row.
    float post = post_at(p.x,92.0);
    float neighbor = max(post_at(p.x-3.0,92.0),post_at(p.x+3.0,92.0));
    float contact = clamp(neighbor-post,0.0,1.0) *
        (1.0-smoothstep(0.0,3.5,abs(z-0.9))) * (0.65+0.35*sin(p.x*.3+phase_seconds*.8));
    float lip = max(0.0,wave_patch(p+vec2(0.0,1.5),3.8,10.0,88.0*density,travel_speed,1.0)-near);
    float light = clamp(top*.19 + patches*.90 + contact*.64 + lip*.25,0.0,1.0);
    float a = clamp(shallow*.16 + light*.78 + shadow,0.0,.63)*activity;
    a *= 1.0-smoothstep(20.0,26.0,p.y);
    vec3 tint = mix(vec3(.15,.36,.39),vec3(.63,.80,.73),clamp(light*2.1+.25,0.0,1.0));
    COLOR = vec4(tint,a);
}
