shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
// Procedural slash ribbon: HDR incandescent core, coloured edge, moving noise
// carve-out and a quick reveal that sweeps the full arc in a few frames.
uniform vec4 core_color : source_color = vec4(0.95, 0.99, 1.0, 1.0);
uniform vec4 edge_color : source_color = vec4(0.35, 0.8, 1.0, 1.0);
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float intensity = 2.8;
uniform float seed = 0.0;
uniform float softness = 1.7;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	// UV.x runs along the sweep, UV.y across the blade (0 inner … 1 outer).
	float across = clamp(UV.y, 0.0, 1.0);
	if (UV.x > reveal + 0.015) {
		discard;
	}
	float leading = exp(-pow((UV.x - reveal) * 26.0, 2.0));
	float taper = pow(clamp(across, 0.0, 1.0), 0.42) * smoothstep(1.0, 0.82, across);
	float center = 1.0 - abs(across * 2.0 - 1.0);
	float inner = pow(clamp(center, 0.0, 1.0), softness);
	float hot = pow(clamp(center, 0.0, 1.0), softness * 5.0);
	// travelling airy streaks near the outer edge
	float streak = sin(across * 38.0 + UV.x * 21.0 + seed * 3.0) * 0.5 + 0.5;
	float noise = hash21(floor(vec2(UV.x * 44.0, across * 18.0)) + seed);
	float cut = smoothstep(noise * 0.85, noise * 0.85 + 0.22, fade * 1.15);
	vec3 col = edge_color.rgb * (0.42 + inner * 0.68) + core_color.rgb * hot * 1.05 + core_color.rgb * leading * 1.35;
	float alpha = taper * (0.2 + inner * 0.62 + leading * 0.9) * cut * fade;
	alpha += streak * 0.045 * taper * cut;
	ALBEDO = col * intensity;
	ALPHA = clamp(alpha + hot * 0.24 * cut, 0.0, 1.0);
}
