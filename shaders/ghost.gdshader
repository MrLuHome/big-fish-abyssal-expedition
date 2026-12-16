shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
// Afterimage ghost mesh: fresnel silhouette that dissolves from the ground up.
uniform vec4 tint : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
varying float local_height;

void vertex() {
	local_height = VERTEX.y;
}

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 1.7);
	float cut = progress * 2.25;
	float dissolve = smoothstep(cut - 0.10, cut + 0.28, local_height);
	float edge_glow = exp(-pow((local_height - cut) / 0.16, 2.0)) * (1.0 - progress);
	float fade = (1.0 - progress) * (1.0 - progress);
	ALBEDO = (tint.rgb * (0.3 + rim * 1.55) + vec3(1.0) * edge_glow * 0.6) * 1.2;
	ALPHA = clamp((0.32 + rim * 0.68) * dissolve * fade + edge_glow * 0.5, 0.0, 1.0);
}
