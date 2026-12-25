shader_type canvas_item;
// Each painted star lies safely inside a 16px cell, so its halo twinkles
// coherently, using independent continuous phase/speed. No position changes.
void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	vec2 cell = floor(pixel / 16.0);
	float seed = fract(sin(dot(cell, vec2(12.9898,78.233))) * 43758.5453);
	float phase = seed * 6.283185;
	float breathe = .86 + .12 * sin(TIME * (.40 + seed*.35) + phase)
                   + .025 * sin(TIME*.92 + phase*1.4);
	COLOR.a *= breathe;
}
