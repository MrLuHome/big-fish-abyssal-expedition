shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// Ground danger / targeting telegraph. Shape and UV protocol agree with the
// real AttackResolver hit shape: circle (r,a), cone (r,a), line (length,width),
// ring (radial a→b). Always shows a crisp border, a scanning leading front and
// rhythmic inner stripes so it never relies on red colour alone.
uniform vec4 fill_color : source_color = vec4(1.0, 0.34, 0.24, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.86, 0.68, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float flash = 0.0;
uniform int shape_mode = 0;
uniform float intensity = 1.55;
uniform float opacity = 1.0;

void fragment() {
	float fill_mask = 0.0;
	float border = 0.0;
	float wave = 0.0;
	float scans = 0.0;
	float radial = UV.x;
	float across = UV.y;
	if (shape_mode == 0) {
		// circle: UV.x radial 0..1, UV.y angle 0..1
		fill_mask = 1.0 - smoothstep(progress - 0.006, progress + 0.012, radial);
		border = smoothstep(0.935, 0.965, radial);
		wave = exp(-pow((radial - progress) * 16.0, 2.0)) * step(0.001, progress);
		scans = 0.5 + 0.5 * sin(radial * 60.0 - TIME * 5.5);
	} else if (shape_mode == 1) {
		// cone: UV.x radial 0..1, UV.y angular 0..1
		float side = min(across, 1.0 - across) * 2.0;
		fill_mask = (1.0 - smoothstep(progress - 0.006, progress + 0.012, radial));
		border = max(smoothstep(0.93, 0.97, radial), 1.0 - smoothstep(0.008, 0.035, side));
		wave = exp(-pow((radial - progress) * 16.0, 2.0)) * step(0.001, progress);
		scans = 0.5 + 0.5 * sin(radial * 44.0 + across * 14.0 - TIME * 4.0);
		// chevrons pointing along the wedge
		border = max(border, smoothstep(0.86, 0.92, fract(radial * 7.0 - TIME * 0.35)) * 0.28);
	} else if (shape_mode == 2) {
		// line: UV.x forward 0..1, UV.y across 0..1
		float edge_dist = min(across, 1.0 - across) * 2.0;
		fill_mask = 1.0 - smoothstep(progress - 0.008, progress + 0.008, radial);
		border = 1.0 - smoothstep(0.0, 0.055, edge_dist);
		border = max(border, smoothstep(0.976, 1.0, radial));
		wave = exp(-pow((radial - progress) * 20.0, 2.0)) * step(0.001, progress);
		scans = 0.5 + 0.5 * sin(radial * 52.0 - TIME * 6.0);
	} else {
		// ring: UV.x radial inner→outer 0..1, UV.y angle 0..1
		float rim = smoothstep(0.0, 0.08, radial) * smoothstep(0.0, 0.08, 1.0 - radial);
		fill_mask = 1.0;
		border = 1.0 - rim;
		wave = exp(-pow((radial - fract(TIME * 0.8)) * 7.0, 2.0));
		scans = 0.5 + 0.5 * sin(radial * 34.0 + across * 12.0 - TIME * 5.0);
	}
	float pulse = 0.82 + 0.18 * sin(TIME * (7.0 + progress * 8.0));
	float alpha = fill_mask * (0.05 + 0.12 * progress + scans * 0.04) + border * 0.80 + wave * 0.30;
	alpha = clamp(alpha, 0.0, 1.0) * opacity * pulse;
	vec3 col = mix(fill_color.rgb, edge_color.rgb, clamp(border + wave, 0.0, 1.0));
	col += edge_color.rgb * flash * 1.8;
	ALBEDO = col * (intensity + flash * 2.2);
	ALPHA = alpha;
}
