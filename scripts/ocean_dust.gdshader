shader_type canvas_item;
render_mode unshaded;
// Suspended motes. One static mesh holds every legal mote of the region; the
// drift, whole-pixel snapping and depth tint are evaluated here per vertex.
// UV = grid cell of the mote. VERTEX = its rest point + quad corner.
uniform float elapsed = 0.0;
uniform float strength = 0.85;
uniform float world_height = 2225.0;

void vertex() {
    vec2 cell = UV;
    float seed = mod(cell.x * 137.0 + cell.y * 193.0, 151.0);
    vec2 rest = cell * vec2(54.0, 52.0) + vec2(mod(seed * 1.7, 35.0), mod(seed * 2.9, 31.0));
    vec2 corner = round(VERTEX - rest);
    vec2 p = round(rest + vec2(sin(elapsed * .45 + seed) * 5.0, cos(elapsed * .3 + seed) * 2.0));
    VERTEX = p + corner;
    float a = max(0.0, strength * (.17 + .10 * sin(elapsed * .55 + seed)));
    COLOR = mix(vec4(.68, .84, .80, a), vec4(.45, .63, .79, a * .75), smoothstep(world_height * .18, world_height * .81, p.y));
}

void fragment() {
    COLOR = COLOR;
}
