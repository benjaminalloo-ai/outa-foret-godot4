shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Cascade photoréaliste multi-couches :
// Eau transparente rapide + filets d'écume naturelle + bouillonnement au sommet et à l'impact

uniform vec3 water_deep : source_color = vec3(0.08, 0.34, 0.42);
uniform vec3 water_bright : source_color = vec3(0.32, 0.62, 0.68);
uniform vec3 foam_color : source_color = vec3(0.86, 0.92, 0.95);
uniform float flow_speed = 2.8;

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
	float wave = sin(UV.y * 15.0 - TIME * flow_speed * 3.8 + UV.x * 9.0) * 0.16;
	float edge_mask = sin(UV.x * 3.14159);
	VERTEX.z += wave * edge_mask;
}

void fragment() {
	vec2 uv1 = vec2(UV.x * 7.5, UV.y * 2.0 - TIME * flow_speed);
	vec2 uv2 = vec2(UV.x * 16.0 + 2.3, UV.y * 4.8 - TIME * (flow_speed * 1.42));
	vec2 uv3 = vec2(UV.x * 26.0 - 1.1, UV.y * 7.5 - TIME * (flow_speed * 1.85));

	float n1 = vnoise(uv1);
	float n2 = vnoise(uv2);
	float n3 = vnoise(uv3);
	float streaks = smoothstep(0.42, 0.85, n1 * 0.50 + n2 * 0.35 + n3 * 0.25);

	float top_foam = smoothstep(0.14, 0.0, UV.y) * (0.55 + 0.45 * n2);
	float bottom_foam = smoothstep(0.78, 1.0, UV.y) * (0.65 + 0.35 * n1);
	float foam = clamp(streaks * 0.68 + top_foam * 0.85 + bottom_foam * 0.95, 0.0, 0.94);

	float side_alpha = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	// Coupe organique en haut et en bas pour éviter un bord géométrique droit
	float top_cut = smoothstep(0.0, 0.06, UV.y + (n2 - 0.5) * 0.04);

	vec3 col = mix(water_deep, water_bright, n1 * 0.65 + 0.20);
	col = mix(col, foam_color, foam);

	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	col += foam_color * fresnel * 0.14;

	ALBEDO = col;
	ROUGHNESS = mix(0.06, 0.42, foam);
	SPECULAR = 0.88;
	ALPHA = clamp((0.52 + foam * 0.46) * side_alpha * top_cut, 0.0, 0.94);
}
