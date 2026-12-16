shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// Soft elliptical ground shadow for the camera-facing chibi sprite.

uniform vec4 shadow_color : source_color = vec4(0.005, 0.008, 0.02, 0.62);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p * vec2(1.0, 0.82));
	float a = smoothstep(1.0, 0.18, d);
	ALBEDO = shadow_color.rgb;
	ALPHA = shadow_color.a * a;
}
