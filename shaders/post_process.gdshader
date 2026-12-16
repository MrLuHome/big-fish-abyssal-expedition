shader_type canvas_item;
// One full-screen pass owned exclusively by PostProcessDirector.
// Order: heat refraction -> chromatic split -> radial blur -> impact frame -> danger vignette.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float impact : hint_range(0.0, 1.0) = 0.0;
uniform float chromatic : hint_range(0.0, 1.5) = 0.0;
uniform float radial_blur : hint_range(0.0, 1.5) = 0.0;
uniform float heat : hint_range(0.0, 1.5) = 0.0;
uniform float danger : hint_range(0.0, 1.0) = 0.0;
uniform float ult_strength : hint_range(0.0, 1.0) = 0.0;
uniform float ult_time = 0.0;
uniform float ult_duration = 2.0;
uniform float ult_style = 0.0;
uniform vec3 ult_color = vec3(0.45, 0.68, 1.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 center = vec2(0.5);
	vec2 d = uv - center;
	float radius = length(d);

	if (heat > 0.001) {
		vec2 wobble = vec2(
			sin(uv.y * 47.0 + TIME * 10.5),
			cos(uv.x * 39.0 - TIME * 8.0)
		);
		uv += wobble * heat * 0.0038 * smoothstep(0.05, 0.5, radius);
		uv = clamp(uv, vec2(0.001), vec2(0.999));
	}

	vec3 col;
	if (chromatic > 0.001) {
		vec2 dir = radius > 0.0001 ? d / radius : vec2(1.0, 0.0);
		vec2 off = dir * chromatic * 0.012 * smoothstep(0.02, 0.62, radius);
		col.r = texture(screen_texture, clamp(uv + off, vec2(0.001), vec2(0.999))).r;
		col.g = texture(screen_texture, uv).g;
		col.b = texture(screen_texture, clamp(uv - off, vec2(0.001), vec2(0.999))).b;
	} else {
		col = texture(screen_texture, uv).rgb;
	}

	if (radial_blur > 0.001) {
		vec3 acc = col;
		float weight_sum = 1.0;
		for (int i = 1; i <= 8; i++) {
			float t = float(i) / 8.0;
			float w = 1.0 - t * 0.72;
			vec2 sample_uv = clamp(uv - d * radial_blur * 0.11 * t, vec2(0.001), vec2(0.999));
			acc += texture(screen_texture, sample_uv).rgb * w;
			weight_sum += w;
		}
		col = mix(col, acc / weight_sum, clamp(radial_blur, 0.0, 1.0));
	}

	if (impact > 0.001) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		// Posterized ink: shadows to pure black, the brightest slash cores to
		// incandescent white, everything between crushed into graphic steps.
		// Threshold calibrated for the tonemapped HDR scene: ordinary basalt,
		// limbs and mid-tone fog crush to black; only slash cores, sparks,
		// explosion hot-spots and rim highlights survive as pure white ink.
		float threshold = smoothstep(0.93, 1.08, lum);
		vec3 ink = mix(vec3(0.0), vec3(1.3, 1.27, 1.2), threshold);
		col = mix(col, ink, impact);
	}

	if (danger > 0.001) {
		float edge = smoothstep(0.32, 0.92, radius);
		float pulse = 0.72 + 0.28 * sin(TIME * 4.5);
		col = mix(col, col * vec3(1.0, 0.42, 0.38) + vec3(0.16, 0.012, 0.008), edge * danger * 0.48 * pulse);
	}

	// 终式全屏 overlay: a screen-space energy sigil layered under the HUD.
	// style 0 = sword (spinning blade rays), 1 = gun (starburst + scan rings),
	// style 2 = fist (concentric shock rings + molten spokes).
	if (ult_strength > 0.001) {
		float prog = clamp(ult_time / max(ult_duration, 0.001), 0.0, 1.0);
		float env = smoothstep(0.0, 0.07, prog) * (1.0 - smoothstep(0.74, 1.0, prog));
		vec2 q = d * vec2(1.0, 0.78);
		float rr = length(q);
		float ang = atan(q.y, q.x);
		float lines = 0.0;
		if (ult_style < 0.5) {
			float spin = ang + ult_time * 1.35;
			lines += pow(max(0.0, sin(spin * 7.0 + rr * 17.0)), 10.0) * smoothstep(0.09, 0.40, rr);
			lines += 0.62 * pow(max(0.0, sin(rr * 26.0 - ult_time * 10.0)), 8.0) * smoothstep(0.10, 0.44, rr);
			lines += 0.42 * pow(max(0.0, sin(ang * 3.0 + ult_time * 0.6)), 4.0) * smoothstep(0.22, 0.78, rr);
		} else if (ult_style < 1.5) {
			float rays = pow(abs(cos(ang * 6.0 + 0.3)), 36.0);
			lines += rays * (0.55 + 0.45 * sin(ult_time * 5.0)) * smoothstep(0.12, 0.33, rr);
			lines += 0.55 * pow(max(0.0, sin(rr * 32.0 - ult_time * 15.0)), 12.0);
			lines += 0.26 * smoothstep(0.52, 0.9, rr);
		} else {
			lines += pow(max(0.0, sin(rr * 20.0 - ult_time * 11.0)), 10.0) * (1.0 - rr * 0.52);
			lines += 0.36 * pow(max(0.0, cos(ang * 8.0 + ult_time * 1.2)), 14.0) * smoothstep(0.10, 0.4, rr);
		}
		vec3 glow = ult_color * lines * 0.92 + vec3(1.0, 0.97, 0.92) * pow(lines, 3.0) * 0.075;
		col += glow * env * ult_strength * 0.52;
		col *= 1.0 - 0.16 * env * ult_strength * smoothstep(0.42, 0.82, radius);
	}

	COLOR = vec4(clamp(col, vec3(0.0), vec3(4.0)), 1.0);
}
