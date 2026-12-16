shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 glow_color : source_color = vec4(0.5, 0.85, 1.0, 1.0);
uniform float intensity = 2.0;
uniform float fade = 1.0;
void fragment() {
	ALBEDO = glow_color.rgb * intensity;
	ALPHA = clamp(glow_color.a * fade, 0.0, 1.0);
}
