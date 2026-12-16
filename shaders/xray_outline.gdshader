shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_front, depth_draw_never, blend_mix;
// Silhouette outline halo rendered through VFX and particles. The expanded
// inverted hull is discarded wherever an opaque surface (the character itself
// or an occluder) is in front, so only the crisp outer rim is drawn. This keeps
// silhouettes readable inside bright effects without whitening the body.
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec4 outline_color : source_color = vec4(0.45, 0.83, 1.0, 1.0);
uniform float grow = 0.022;
uniform float intensity = 1.25;
uniform float opacity = 0.72;

void vertex() {
	VERTEX += NORMAL * grow;
}

void fragment() {
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float scene_z = -(view.z / view.w);
	float frag_z = -VERTEX.z;
	if (scene_z < frag_z - 0.035) {
		discard;
	}
	ALBEDO = outline_color.rgb * intensity;
	ALPHA = opacity;
}
