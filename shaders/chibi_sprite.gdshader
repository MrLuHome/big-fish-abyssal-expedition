shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, blend_mix;
// Camera-facing chibi cutout with a soft-but-crisp outline (derived from the
// alpha mask, no second texture), 3D hit flash, invincibility shimmer and a
// ground-contact alpha cut. Positioned by FishRig on a camera-aligned quad.

uniform sampler2D tex : source_color, repeat_disable, filter_linear_mipmap;
uniform vec4 flash_color : source_color = vec4(1.0, 0.99, 0.94, 1.0);
uniform vec4 outline_color : source_color = vec4(0.025, 0.045, 0.12, 1.0);
uniform vec4 invincible_color : source_color = vec4(1.0, 0.86, 0.48, 1.0);
uniform float flash = 0.0;
uniform float invincible : hint_range(0.0, 1.0) = 0.0;
uniform float outline_px = 1.7;
uniform float alpha_cut : hint_range(0.0, 0.9) = 0.28;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 c = texture(tex, UV);
	vec2 px = vec2(1.0 / 600.0, 1.0 / 690.0) * outline_px;
	if (c.a < alpha_cut) {
		float o = 0.0;
		o = max(o, texture(tex, UV + vec2(px.x, 0.0)).a);
		o = max(o, texture(tex, UV + vec2(-px.x, 0.0)).a);
		o = max(o, texture(tex, UV + vec2(0.0, px.y)).a);
		o = max(o, texture(tex, UV + vec2(0.0, -px.y)).a);
		o = max(o, texture(tex, UV + vec2(px.x, px.y) * 0.72).a);
		o = max(o, texture(tex, UV + vec2(-px.x, px.y) * 0.72).a);
		o = max(o, texture(tex, UV + vec2(px.x, -px.y) * 0.72).a);
		o = max(o, texture(tex, UV + vec2(-px.x, -px.y) * 0.72).a);
		if (o > 0.42) {
			vec3 oc = outline_color.rgb + invincible_color.rgb * invincible * 0.85;
			ALBEDO = oc * (1.0 + invincible * 0.25);
			ALPHA = 0.96;
		} else {
			discard;
		}
	} else {
		vec3 col = c.rgb;
		// Warm/cool invincibility shimmer along the silhouette + a gentle lift.
		col = mix(col, invincible_color.rgb, invincible * 0.10);
		col += invincible_color.rgb * invincible * 0.16;
		col = mix(col, flash_color.rgb, clamp(flash, 0.0, 1.0) * 0.88);
		ALBEDO = col;
		ALPHA = c.a * alpha_mul;
	}
}
