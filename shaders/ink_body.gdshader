shader_type spatial;
render_mode unshaded, cull_back;
// Matte ink-black figure with a high-contrast Fresnel rim that stays readable
// against both wet basalt and HDR explosions.
uniform vec4 body_color : source_color = vec4(0.012, 0.016, 0.025, 1.0);
uniform vec4 rim_color : source_color = vec4(0.5, 0.85, 1.0, 1.0);
uniform float rim_power = 2.3;
uniform float rim_energy = 1.65;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, rim_power);
	// Slight top light so limbs keep some volume even away from the rim.
	float volume = 0.012 + 0.025 * clamp(normalize(NORMAL).y * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = body_color.rgb + rim_color.rgb * rim * rim_energy + vec3(volume) * rim_color.rgb * 0.18;
	col += flash_color.rgb * flash * 2.0;
	ALBEDO = col;
}
