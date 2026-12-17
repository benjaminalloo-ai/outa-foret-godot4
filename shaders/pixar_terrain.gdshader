shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Terrain photoréaliste PBR 4 couches (textures Poly Haven CC0) :
// 1. Sol forestier feuillu/moussu (anti-répétition multi-échelles)
// 2. Sentier forestier terre & feuilles mortes (COLOR.r)
// 3. Galets de rivière & berge humide brillante autour du lac (COLOR.b)
// 4. Falaise rocheuse moussue en projection TRIPLANAIRE automatique sur les pentes raides !

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap, repeat_enable;

uniform sampler2D path_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D path_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D path_roughness : filter_linear_mipmap, repeat_enable;

uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_roughness : filter_linear_mipmap, repeat_enable;

uniform sampler2D pebble_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D pebble_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D pebble_roughness : filter_linear_mipmap, repeat_enable;

uniform float uv_scale = 0.22;
uniform float cliff_uv_scale = 0.14;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 sample_triplanar(sampler2D tex, vec3 p, vec3 n_weights, float sc) {
	vec3 cx = texture(tex, p.zy * sc).rgb;
	vec3 cy = texture(tex, p.xz * sc).rgb;
	vec3 cz = texture(tex, p.xy * sc).rgb;
	return cx * n_weights.x + cy * n_weights.y + cz * n_weights.z;
}

void fragment() {
	vec2 uv_main = v_world_pos.xz * uv_scale;
	// Rotation anti-tiling pour casser toute répétition sur de grandes plaines
	vec2 uv_rot = vec2(
		v_world_pos.x * 0.052 - v_world_pos.z * 0.031,
		v_world_pos.x * 0.031 + v_world_pos.z * 0.052
	);

	// 1. Sol forestier naturel (teinte vert forêt/mousse riche pour éviter l'effet sable au loin)
	vec3 g_col = texture(grass_albedo, uv_main).rgb * vec3(0.62, 0.84, 0.46);
	vec3 g_macro = texture(grass_albedo, uv_rot).rgb;
	g_col = mix(g_col, g_col * (0.68 + 0.64 * g_macro), 0.42);
	vec3 g_norm = texture(grass_normal, uv_main).rgb;
	float g_rough = texture(grass_roughness, uv_main).r;

	// 2. Sentier forestier naturel
	vec3 p_col = texture(path_albedo, uv_main * 1.12).rgb * vec3(0.95, 0.90, 0.84);
	vec3 p_norm = texture(path_normal, uv_main * 1.12).rgb;
	float p_rough = texture(path_roughness, uv_main * 1.12).r;

	// 3. Galets de rivière & berge humide
	vec3 peb_col = texture(pebble_albedo, uv_main * 1.45).rgb;
	vec3 peb_norm = texture(pebble_normal, uv_main * 1.45).rgb;
	float peb_rough = texture(pebble_roughness, uv_main * 1.45).r;

	// 4. Roche moussue en projection triplanaire sur les pentes raides (falaises des cascades !)
	vec3 wn = abs(normalize(v_world_normal));
	vec3 tri_w = pow(wn, vec3(4.0));
	tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 0.0001);

	vec3 c_col = sample_triplanar(cliff_albedo, v_world_pos, tri_w, cliff_uv_scale) * 0.86;
	vec3 c_norm = sample_triplanar(cliff_normal, v_world_pos, tri_w, cliff_uv_scale);
	float c_rough = sample_triplanar(cliff_roughness, v_world_pos, tri_w, cliff_uv_scale).r;

	// Poids de mélange
	float w_path = clamp(COLOR.r, 0.0, 1.0);
	float w_wet = clamp(COLOR.b, 0.0, 1.0);
	float slope = smoothstep(0.84, 0.56, clamp(v_world_normal.y, 0.0, 1.0));

	vec3 col = mix(g_col, p_col, w_path);
	vec3 nrm = mix(g_norm, p_norm, w_path);
	float rgh = mix(g_rough, p_rough, w_path);

	// Transition vers les galets humides au bord & fond du lac
	col = mix(col, peb_col, w_wet * 0.85);
	nrm = mix(nrm, peb_norm, w_wet * 0.85);
	rgh = mix(rgh, peb_rough, w_wet * 0.85);

	// Assombrissement réaliste de la pierre/terre mouillée + brillance d'eau
	col = mix(col, col * vec3(0.46, 0.44, 0.40), w_wet * 0.72);
	rgh = mix(rgh, 0.14, w_wet * 0.85);

	// Projection de falaise rocheuse sur toutes les pentes raides (supprime tout étirement)
	col = mix(col, c_col, slope);
	nrm = mix(nrm, c_norm, slope);
	rgh = mix(rgh, c_rough, slope);

	ALBEDO = col * 0.88;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = mix(1.05, 0.65, w_wet);
	ROUGHNESS = clamp(rgh, 0.12, 0.96);
	SPECULAR = mix(0.32, 0.72, w_wet);
}
