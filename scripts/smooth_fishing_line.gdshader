shader_type canvas_item;
render_mode unshaded;

uniform vec4 dry_ink : source_color = vec4(0.549,0.51,0.459,1.0);
uniform vec4 wet_ink : source_color = vec4(0.533,0.647,0.62,1.0);
uniform float water_y=92.0;
uniform bool clip_foreground=false;
uniform bool rock_only=false;
uniform vec2 world_size=vec2(1408.0,2225.0);
uniform sampler2D foreground_mask : filter_nearest, repeat_disable;
varying vec2 local_world;

void vertex() {
    // The dedicated rope canvas occupies world coordinates, independent
    // of the camera and display stretch. Geometry retains real floats.
    local_world=VERTEX;
}

void fragment() {
    if (clip_foreground && local_world.y>=water_y) {
        vec2 cell=floor(local_world)+vec2(0.5);
        if (cell.x<0.0 || cell.y<0.0 || cell.x>=world_size.x || cell.y>=world_size.y) {
            discard;
        }
        // In 3D the cable passes in front of scenery. Only solid rock
        // (green) occludes it. Red also cuts out the old painted props.
        vec2 mask = texture(foreground_mask,cell/world_size).rg;
        if (rock_only ? mask.g>0.5 : mask.r<=0.5) {
            discard;
        }
    }
    // Only a tiny smooth color transition, not a second overlapping rope.
    float wet=smoothstep(water_y-0.65,water_y+0.65,local_world.y);
    COLOR*=mix(dry_ink,wet_ink,wet);
}
