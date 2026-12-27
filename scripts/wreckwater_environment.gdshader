shader_type canvas_item;
render_mode unshaded;

uniform sampler2D contours : filter_nearest, repeat_disable;
uniform sampler2D floor_map : filter_nearest, repeat_disable;
uniform vec2 world_size = vec2(1408.0, 2225.0);
uniform vec2 camera_position = vec2(0.0);
uniform float elapsed = 0.0;
// R56: opaque data maps, exact square-pixel foreground mask and independent
// world-space far layers. No per-fish nodes or whole-world updates.
uniform sampler2D far_mask : filter_nearest, repeat_disable;
uniform sampler2D far_landscape : filter_nearest, repeat_disable;
uniform sampler2D far_life : filter_nearest, repeat_disable;
uniform float far_landscape_strength : hint_range(0.0, 0.4) = 0.24;
uniform float far_life_strength : hint_range(0.0, 0.25) = 0.10;
uniform float rock_relief_strength : hint_range(0.0, 0.3) = 0.24;
vec2 fish_uv(vec2 pixel) {
    vec2 cell = mod(floor(pixel), 2048.0) + vec2(0.5);
    return cell / 2048.0;
}
// Two coherent slow current fields; direction and depth band determine
// cruising speed and gradual vertical meandering. Seamless integer tile
// coordinates preserve silhouettes through time and camera movement.
vec2 shoal_flow(vec2 q,float t,float rate,float phase) {
    float band=sin(q.y*.003+phase);
    float drift=rate*t+sin(t*.037+band*2.0+phase)*9.0;
    float rise=sin(t*.17+phase+q.x*.004+q.y*.002)*3.0;
    return q+vec2(drift,rise);
}

// The approved raster is the authoritative palette. Only low-amplitude
// surface light is animated over it; never redraw or blur its cliffs.
uniform float light_strength : hint_range(0.0, 0.2) = 0.035;
uniform float motion_speed : hint_range(0.0, 2.0) = 0.45;
varying vec4 tint;
void vertex() {
    tint = COLOR;
}
// R62: one continuous ambient water field behind the exact original foreground.
// Removes old baked ridge silhouettes crossing the independent distant panorama.
vec3 water_ambient(float y) {
    vec3 a=vec3(63.0,134.0,139.0);
    vec3 b=vec3(36.0,100.0,118.0);
    vec3 c=vec3(29.0,82.0,105.0);
    vec3 d=vec3(22.0,63.0,84.0);
    vec3 e=vec3(24.0,59.0,78.0);
    if (y<350.0) {
        float u=clamp((y-100.0)/250.0,0.0,1.0);
        return mix(a,b,u*u*(3.0-2.0*u))/255.0;
    }
    if (y<1140.0) return mix(b,c,(y-350.0)/790.0)/255.0;
    if (y<1640.0) return mix(c,d,(y-1140.0)/500.0)/255.0;
    return mix(d,e,smoothstep(1640.0,2000.0,y))/255.0;
}
void fragment() {
    vec4 source = texture(TEXTURE, UV);
    vec2 p = floor(UV * world_size);
    float depth = max(0.0, p.y - 92.0);
    vec2 edge = texture(contours,vec2(0.5,UV.y)).rg;
    float bottom = texture(floor_map,vec2(UV.x,0.5)).r;
    float clearance = min(min(p.x-edge.x,edge.y-p.x),bottom-p.y);
    float water = smoothstep(0.0,10.0,clearance);
    float fade = 1.0-smoothstep(150.0,max(350.0,world_size.y*.405),depth);
    float drift = sin(p.x*.009+depth*.004+sin(elapsed*motion_speed*.27)*.35);
    float spark = max(0.0,drift);
    spark *= spark;
    spark *= spark;
    vec3 subtle = vec3(.22,.45,.42)*spark*fade*fade*water*light_strength;
    vec3 masks = texture(far_mask, UV).rgb;
    vec3 color = source.rgb + subtle;
    if (masks.r > 0.5 && depth > 20.0) {
        float submerged = smoothstep(20.0, 155.0, depth);
        float depth_haze = mix(1.0, 0.64, smoothstep(world_size.y*.09, world_size.y*.88, depth));
        float open_mix=smoothstep(12.0,130.0,depth);
        float lip=smoothstep(0.0,24.0,clearance);
        color=mix(color,water_ambient(p.y)+subtle,open_mix*mix(0.86,1.0,lip));
        // q retains square source pixels; the distant ridges scroll more slowly
        // than the foreground in BOTH axes. One broad panorama, no seam/wrap.
        vec2 q = (p - camera_position * vec2(0.66, 0.42) + vec2(330.0, 30.0)) / 1.20;
        vec2 uv = (floor(q)+vec2(0.5)) / vec2(1024.0,1536.0);
        float edge_fade = smoothstep(0.0, .15, uv.x) * (1.0-smoothstep(.85, 1.0, uv.x))
                        * smoothstep(0.0, .09, uv.y) * (1.0-smoothstep(.88, 1.0, uv.y));
        float scenery = texture(far_landscape, clamp(uv,vec2(0.0),vec2(1.0))).r - 0.502;
        color += vec3(0.63,0.91,1.0) * scenery * far_landscape_strength * edge_fade * submerged * depth_haze;
        // Two packed lookups replace four independent texture fetches.
        // Large silhouettes share the local current, remaining rare and
        // naturally moving at the same depth as their distant shoal.
        vec2 shoal=p-camera_position*.45;
        float t=elapsed;
        vec3 sample_left=texture(far_life,fish_uv(shoal_flow(shoal,t,1.85,1.4))).rgb;
        vec3 sample_right=texture(far_life,fish_uv(shoal_flow(shoal,t,-2.35,0.2))).rgb;
        float great_right=floor(round(sample_right.b*255.0)/16.0)/15.0;
        float great_left=mod(round(sample_left.b*255.0),16.0)/15.0;
        float life=max(max(sample_left.g*.48,sample_right.r*.55),max(great_right*.52,great_left*.46));
        color -= vec3(0.59,0.88,1.0) * life * far_life_strength * submerged * depth_haze;
    } else if (masks.g > 0.5) {
        // Existing material grain only: subtle directional relief from real
        // strata, without repainting or changing any cliff edge/prop pixel.
        float relief = (masks.b - 0.502) * rock_relief_strength;
        // Real cliff contour supplies a directional, upward-facing rim.
        // Soft narrow light on the water-facing lip, restrained interior shade.
        float inward = max(0.0,-clearance);
        vec2 prev = texture(contours,vec2(0.5,max(0.0,UV.y-4.0/world_size.y))).rg;
        vec2 next = texture(contours,vec2(0.5,min(1.0,UV.y+4.0/world_size.y))).rg;
        float rising = p.x < edge.x ? (next.x-prev.x)*0.125 : (prev.y-next.y)*0.125;
        float slope_light = smoothstep(-0.45,0.95,rising);
        if (p.y >= bottom) slope_light = 0.85;
        float rim = exp(-inward/42.0)*(0.006+0.016*slope_light);
        float interior = (1.0-exp(-inward/175.0))*0.006;
        color += vec3(0.67,0.92,1.0) * (relief+rim-interior);
    }
    COLOR = vec4(clamp(color,vec3(0.0),vec3(1.0)), source.a)*tint;
}
