shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, depth_draw_never, depth_test_disabled, cull_disabled;
// The soft halo of a buoy lamp. It always faces the camera.
uniform vec3 ink = vec3(1.0);
uniform float power = 0.0;

void vertex() {
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}

void fragment() {
	float d=length(UV-.5)*2.0;
	float fall=max(0.0,1.0-d);
	ALBEDO=mix(ink,vec3(1.0,.96,.88),smoothstep(.86,1.0,fall))*(fall*fall*fall*.75+smoothstep(.86,.95,fall)*.7)*power;
}
