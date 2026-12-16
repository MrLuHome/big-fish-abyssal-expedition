shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
// Camera-facing flat health/poise bar quad, drawn without lighting or fog.
uniform vec4 bar_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float opacity = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	ALBEDO = bar_color.rgb;
	ALPHA = clamp(bar_color.a * opacity, 0.0, 1.0);
}
