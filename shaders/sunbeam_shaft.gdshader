shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Rayons de soleil naturels (god-rays) filtrant doucement à travers la canopée Pixar

uniform vec3 beam_color : source_color = vec3(1.0, 0.92, 0.66);
uniform float intensity = 0.16;

void fragment() {
	// Fondu doux en haut, en bas et sur les bords du cône lumineux
	float v_fade = smoothstep(0.0, 0.28, UV.y) * smoothstep(1.0, 0.20, UV.y);
	float edge_fade = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.8);
	float shimmer = 0.82 + 0.18 * sin(TIME * 0.7 + UV.x * 12.566 + UV.y * 4.0);
	float a = v_fade * edge_fade * shimmer * intensity;
	ALBEDO = beam_color;
	ALPHA = clamp(a, 0.0, 0.45);
}
