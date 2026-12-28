shader_type canvas_item;
// A finely rendered 3D picture with premultiplied edges. Four taps inside
// each screen pixel keep thin edges calm while it moves by fractions.
render_mode unshaded, blend_premul_alpha;
uniform float fade = 1.0;

void fragment() {
    vec2 a = dFdx(UV)*.25;
    vec2 b = dFdy(UV)*.25;
    vec4 c = texture(TEXTURE,UV+a+b)+texture(TEXTURE,UV+a-b)+texture(TEXTURE,UV-a+b)+texture(TEXTURE,UV-a-b);
    COLOR = c*.25*fade;
}
