shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Cascade réaliste Pixar : chute d'eau rapide multi-couches, filets d'écume,
// crête blanche au sommet et bouillonnement brillant à l'impact !

uniform vec3 water_deep : source_color = vec3(0.10, 0.52, 0.64);
uniform vec3 water_bright : source_color = vec3(0.46, 0.88, 0.94);
uniform vec3 foam_color : source_color = vec3(0.96, 0.99, 1.0);
uniform float flow_speed = 2.6;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	// Légère ondulation organique de la nappe d'eau qui tombe
	float wave = sin(UV.y * 14.0 - TIME * flow_speed * 3.8 + UV.x * 8.0) * 0.14;
	float edge_mask = sin(UV.x * 3.14159);
	VERTEX.z += wave * edge_mask;
}

void fragment() {
	vec2 uv1 = vec2(UV.x * 6.5, UV.y * 2.2 - TIME * flow_speed);
	vec2 uv2 = vec2(UV.x * 13.0 + 1.7, UV.y * 4.5 - TIME * (flow_speed * 1.45));

	float n1 = vnoise(uv1);
	float n2 = vnoise(uv2);
	float streaks = smoothstep(0.36, 0.82, n1 * 0.62 + n2 * 0.55);

	// Écume intense au sommet (bord de falaise) et en bas (impact dans le bassin)
	float top_foam = smoothstep(0.16, 0.0, UV.y) * (0.65 + 0.35 * n2);
	float bottom_foam = smoothstep(0.76, 1.0, UV.y) * (0.72 + 0.28 * n1);
	float foam = clamp(streaks * 0.72 + top_foam + bottom_foam, 0.0, 1.0);

	// Fondu doux sur les bords latéraux de la cascade
	float side_alpha = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);

	vec3 col = mix(water_deep, water_bright, n1 * 0.7 + 0.25);
	col = mix(col, foam_color, foam);

	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	col += foam_color * fresnel * 0.22;

	ALBEDO = col;
	EMISSION = foam_color * (bottom_foam * 0.18 + streaks * 0.06);
	ROUGHNESS = mix(0.08, 0.42, foam);
	SPECULAR = 0.88;
	ALPHA = clamp((0.68 + foam * 0.32) * side_alpha, 0.0, 0.96);
}
