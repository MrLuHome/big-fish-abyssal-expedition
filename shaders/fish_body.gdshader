shader_type spatial;
render_mode unshaded, cull_back;
// Stylised unshaded "fat fish" material: bright deep-sea colours that stay
// readable in the dark basalt arena. A world-up gradient fakes soft top light,
// a fresnel rim pops the silhouette, and flash is shared with hit feedback.

uniform vec4 body_color : source_color = vec4(0.20, 0.31, 0.83, 1.0);
uniform vec4 rim_color : source_color = vec4(0.55, 0.74, 1.0, 1.0);
uniform float rim_power = 2.2;
uniform float rim_energy = 0.66;
uniform float top_light = 0.26;
uniform float stripe_amount = 0.0;
uniform float glow = 0.0;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 world_normal;
varying vec3 local_world;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	local_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	float up = clamp(world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 low = body_color.rgb * 0.58;
	vec3 high = body_color.rgb * 1.22 + vec3(top_light) * body_color.rgb;
	vec3 col = mix(low, high, smoothstep(0.08, 0.95, up));
	// Two soft cel bands keep the volume graphic rather than flat.
	float band = floor(up * 4.0) / 3.0;
	col = mix(col, mix(low, high, clamp(band, 0.0, 1.0)), 0.22);
	// Optional horizontal belly stripes along the body.
	if (stripe_amount > 0.001) {
		float bands = smoothstep(0.46, 0.54, fract(local_world.y * 1.7 + local_world.z * 0.25));
		col = mix(col, body_color.rgb * 1.55, bands * stripe_amount * 0.35);
	}
	float rim = pow(1.0 - ndv, rim_power);
	col += rim_color.rgb * rim * rim_energy;
	col += body_color.rgb * glow;
	col += flash_color.rgb * flash * 1.9;
	ALBEDO = col;
}
