shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Shader feuillage & canopée Pixar sensible au vent (rafales + frémissement + translucidité solaire)
// Vertex COLOR encodé dans Blender : R = souplesse vent, G = AO canopée, B = phase locale

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 shadow_tint : source_color = vec3(0.18, 0.44, 0.22);
uniform vec3 sun_tint : source_color = vec3(0.76, 1.04, 0.46);
uniform vec3 backlight_color : source_color = vec3(0.58, 0.78, 0.22);

uniform vec2 wind_dir = vec2(0.85, 0.52);
uniform float wind_strength = 0.26;
uniform float wind_speed = 1.65;
uniform float flutter_strength = 0.065;
uniform float roughness_val = 0.66;

varying float v_ao;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind_weight = clamp(COLOR.r, 0.0, 1.0);
	float phase = COLOR.b * 6.28318;
	v_ao = clamp(COLOR.g, 0.42, 1.0);

	// Rafales qui traversent toute la forêt de manière cohérente
	vec2 dir = normalize(wind_dir);
	float gust_wave = sin(TIME * wind_speed + dot(world_pos.xz, dir) * 0.28);
	float gust_boost = 0.65 + 0.35 * sin(TIME * (wind_speed * 0.43) + world_pos.x * 0.09);
	float sway = gust_wave * gust_boost * wind_strength * wind_weight;

	// Frémissement fin des grappes de feuilles
	float flutter = sin(TIME * (wind_speed * 3.1) + phase + world_pos.y * 1.7) * flutter_strength * wind_weight;

	// Déplacement en espace local (préserve l'ancrage du tronc)
	VERTEX.x += (dir.x * sway + flutter * 0.7);
	VERTEX.z += (dir.y * sway + flutter * 0.5);
	VERTEX.y += abs(sway) * -0.14 + cos(TIME * (wind_speed * 2.4) + phase) * flutter_strength * 0.45 * wind_weight;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	// Dégradé Pixar riche : cœur émeraude profond -> cime dorée ensoleillée
	vec3 pixar_grad = mix(shadow_tint, sun_tint, smoothstep(0.45, 0.98, v_ao));
	vec3 col = mix(tex, tex * pixar_grad * 1.38, 0.62);

	// Léger rim light chaud sur la silhouette (signature Pixar)
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2);
	col += sun_tint * fresnel * 0.14;

	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.65;
	ROUGHNESS = roughness_val;
	SPECULAR = 0.32;
	BACKLIGHT = backlight_color * (0.45 + 0.55 * v_ao);
}
