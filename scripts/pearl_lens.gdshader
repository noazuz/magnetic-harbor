shader_type canvas_item;
// The lens of the pearl scene, over the finished picture: it leans in, rolls
// with the hull, smears what rushes past and closes the frame.
render_mode unshaded;
uniform sampler2D picture : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 middle = vec2(.5);
uniform float zoom = 1.0;
uniform float roll = 0.0;
uniform float aspect = 1.7778;
uniform float bars = 0.0;
uniform vec2 blur = vec2(0.0);
uniform float rush = 0.0;
uniform float split = 0.0;
uniform float flash = 0.0;
uniform float vignette = 0.0;
uniform float streaks = 0.0;
uniform vec2 way = vec2(1.0,0.0);
uniform float travelled = 0.0;
uniform float dark = 0.0;
uniform vec2 hull = vec2(0.0);
uniform vec2 pearl = vec2(0.0);
uniform float bar_height = .115;
const int TAPS = 9;

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }

// Threads of bubbles flying against the way of the hull.
float threads(vec2 p, float size, float seed) {
    vec2 along = vec2(dot(p,way),dot(p,vec2(-way.y,way.x)));
    vec2 cell = vec2((along.x+travelled*(.7+.3*seed))/(size*13.0),along.y/size);
    float row = floor(cell.y);
    cell.x += hash(vec2(row,seed))*17.0;
    float here = hash(vec2(floor(cell.x),row+seed*31.0));
    vec2 f = vec2(fract(cell.x),fract(cell.y)-.5);
    float body = smoothstep(.0,.55,f.x)*smoothstep(1.0,.82,f.x)*smoothstep(.16,.0,abs(f.y));
    return body*step(.80,here)*(here-.55)*2.2;
}

void fragment() {
    vec2 p = (SCREEN_UV-.5)*vec2(aspect,1.0);
    float c = cos(roll), s = sin(roll);
    vec2 uv = middle+vec2(c*p.x-s*p.y,s*p.x+c*p.y)/zoom/vec2(aspect,1.0);
    vec2 out_from = SCREEN_UV-.5;
    // The hull and the pearl stay sharp: the sea is what rushes.
    float apart = min(length(p-hull)/.30,length(p-pearl)/.12);
    vec2 smear = (blur/vec2(aspect,1.0)*2.0+out_from*rush)*(.10+.90*smoothstep(.55,1.5,apart));
    vec2 fringe = out_from*split*.012;
    vec3 sum = vec3(0.0);
    float jitter = hash(FRAGCOORD.xy)-.5;
    // A calm picture is not smeared: all taps would read the same place.
    bool calm = split<.001 && rush<.0001 && dot(blur,blur)<1e-9;
    if (calm) sum = textureLod(picture,uv,0.0).rgb*float(TAPS);
    else for (int i=0;i<TAPS;i++) {
        vec2 at = uv+smear*((float(i)+jitter)/float(TAPS-1)-.5);
        sum += vec3(textureLod(picture,at+fringe,0.0).r,textureLod(picture,at,0.0).g,textureLod(picture,at-fringe,0.0).b);
    }
    vec3 ink = sum/float(TAPS);
    if (streaks>.01) {
        float edge = smoothstep(.10,.55,length(p));
        ink += vec3(.62,.88,.92)*(threads(p,.016,1.0)+.7*threads(p,.030,2.0))*streaks*edge*.42;
    }
    float from_pearl = length(p-pearl);
    ink += vec3(.62,.90,1.0)*flash*(1.25*exp(-from_pearl*from_pearl*9.0)+.22);
    // At last nothing is left but the pearl.
    float burn = 1.0-.75*dark;
    ink *= mix(1.0,exp(-from_pearl*from_pearl/(.16*burn*burn)),dark);
    ink *= 1.0-vignette*smoothstep(.35,1.05,length(p));
    float edge_y = min(SCREEN_UV.y,1.0-SCREEN_UV.y);
    ink *= smoothstep(-.0015,.0015,edge_y-bar_height*bars);
    COLOR = vec4(ink,1.0);
}
