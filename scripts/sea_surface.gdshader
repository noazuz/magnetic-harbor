shader_type canvas_item;
// The living edge between sea and sky. Drawn over the horizon and behind the
// vessel, it uses the very same swell that carries the hull.
render_mode unshaded;
#include "res://scripts/tidal_surface.gdshaderinc"

uniform vec2 strip_origin = vec2(0.0,66.0);
uniform vec2 strip_size = vec2(1408.0,46.0);
uniform float phase_seconds = 0.0;
uniform vec4 ocean_motion = vec4(0.0,1.38,0.0,0.0);
uniform float travel_speed = 4.0;
uniform float crest_amplitude = 1.2;
uniform float sea_lift = 4.0;
uniform vec4 water : source_color = vec4(.251,.529,.549,1.0);
uniform vec4 crest : source_color = vec4(.50,.735,.71,1.0);
uniform vec4 haze : source_color = vec4(.56,.67,.68,1.0);
uniform vec4 foam : source_color = vec4(.82,.91,.85,1.0);

float near_edge(float x) {
    return sea_line(ocean_tidal_edge(x,phase_seconds,travel_speed,crest_amplitude,ocean_motion),sea_lift);
}

// Distant swell: shorter, slower and flatter, as seen towards the horizon.
float far_edge(float x) {
    float t = phase_seconds;
    return 92.0-sea_lift-2.7+.85*sin(x*.047+t*.62+1.0)+.5*sin(x*.093-t*.81)+.28*sin(x*.19+t*1.1+2.0);
}

void fragment() {
    vec2 p = strip_origin+UV*strip_size;
    float soft = max(fwidth(p.y),.05);
    float edge = near_edge(p.x);
    float slope = near_edge(p.x+1.5)-near_edge(p.x-1.5);
    float depth = p.y-edge;
    float cover = smoothstep(-soft*.7,soft*.7,depth);
    float back_depth = p.y-far_edge(p.x);
    float back = smoothstep(-soft*1.6,soft*1.6,back_depth);

    vec3 behind = mix(haze.rgb,water.rgb,smoothstep(0.0,6.5,back_depth)*.8);
    // Backlit thin water at the crest, falling into the body of the sea.
    float height = clamp((92.0-sea_lift-edge)/4.0,-1.0,1.0);
    float glow = exp(-max(depth,0.0)/(2.6+1.4*height))*(.50+.26*height);
    float face = clamp(slope*1.9,-1.0,1.0);
    vec3 front = mix(water.rgb,crest.rgb,clamp(glow,0.0,1.0));
    front *= 1.0+.10*face*exp(-max(depth,0.0)/7.0);
    // Foam gathers on tall crests only and breaks into soft runs.
    float run = sin(p.x*.083-phase_seconds*1.1)+.7*sin(p.x*.21+phase_seconds*.6+1.7)+.4*sin(p.x*.47-phase_seconds*.9);
    float cap = smoothstep(.1,1.3,run+height*1.5)*smoothstep(-.35,.55,height);
    float thread = smoothstep(-soft*.5,soft*.5,depth)*(1.0-smoothstep(.45,1.55,depth));
    front = mix(front,foam.rgb,thread*(.20+.62*cap));

    // Below the old waterline this strip dissolves into the painted sea.
    float fade = 1.0-smoothstep(94.0,108.0,p.y);
    float a = mix(back*.86,1.0,cover)*fade;
    COLOR = vec4(mix(behind,front,cover),a)*COLOR;
}
