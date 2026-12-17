shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Terrain Pixar multi-couches : herbe moussue + sentier terre dorée + berge humide autour de l'étang
// Vertex COLOR : R = sentier/clairière, G = herbe luxuriante, B = berge humide étang

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap, repeat_enable;

uniform sampler2D path_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D path_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float uv_scale = 0.16;
uniform float detail_uv_scale = 0.045;
uniform vec3 tint_grass : source_color = vec3(0.95, 1.04, 0.88);
uniform vec3 tint_path : source_color = vec3(1.04, 0.94, 0.80);
uniform vec3 tint_wet_shore : source_color = vec3(0.42, 0.36, 0.28);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_main = v_world_pos.xz * uv_scale;
	vec2 uv_macro = v_world_pos.xz * detail_uv_scale;

	vec3 g_col = texture(grass_albedo, uv_main).rgb * tint_grass;
	vec3 g_macro = texture(grass_albedo, uv_macro).rgb;
	// Variation macro douce pour éviter toute répétition visible (style peinture Pixar)
	g_col = mix(g_col, g_col * (0.78 + 0.44 * g_macro), 0.38);

	vec3 p_col = texture(path_albedo, uv_main * 1.15).rgb * tint_path;

	float w_path = clamp(COLOR.r, 0.0, 1.0);
	float w_wet = clamp(COLOR.b, 0.0, 1.0);

	vec3 col = mix(g_col, p_col, w_path);
	// Sol foncé et humide au bord de l'étang
	col = mix(col, col * tint_wet_shore * 1.55, w_wet * 0.78);

	vec3 n_grass = texture(grass_normal, uv_main).rgb;
	vec3 n_path = texture(path_normal, uv_main * 1.15).rgb;
	NORMAL_MAP = mix(n_grass, n_path, w_path);
	NORMAL_MAP_DEPTH = mix(0.85, 0.45, w_wet);

	float r_base = mix(0.82, 0.94, texture(grass_roughness, uv_main).r);
	ROUGHNESS = mix(r_base, 0.16, w_wet);
	SPECULAR = mix(0.32, 0.68, w_wet);
	ALBEDO = col;
}
