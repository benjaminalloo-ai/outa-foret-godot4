shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Shader végétation haute précision (feuilles individuelles, aiguilles, fougères, herbes, fleurs)
// Conserve la texture botanique RGBA exacte du modèle Poly Haven (ALPHA_SCISSOR) tout en animant
// chaque branche et chaque feuille sous le vent + translucidité solaire Pixar !

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_tex = false;
uniform vec4 albedo_tint : source_color = vec4(1.06, 1.08, 0.98, 1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.42;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.58;
uniform vec3 backlight_color : source_color = vec3(0.55, 0.78, 0.24);

uniform vec2 wind_dir = vec2(0.85, 0.52);
uniform float wind_strength = 0.22;
uniform float wind_speed = 1.85;
uniform float flutter_strength = 0.055;

// Optionnel (activé pour l'herbe/fougères/fleurs) : écartement au passage d'Outa
uniform bool enable_player_push = false;
uniform vec3 player_world_pos = vec3(0.0, -100.0, 0.0);
uniform float player_push_radius = 1.5;
uniform float player_push_strength = 0.52;

varying float v_flex;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// COLOR.r encodé dans Blender = souplesse vent (0 racine/base -> 1 pointe feuille/cime)
	float flex = clamp(COLOR.r, 0.0, 1.0);
	float phase = COLOR.b * 6.28318;
	v_flex = flex;

	vec2 dir = normalize(wind_dir);
	// 1. Onde de vent globale qui traverse plaines et forêts
	float gust_main = sin(TIME * wind_speed + dot(world_pos.xz, dir) * 0.24);
	float gust_mod = 0.65 + 0.35 * sin(TIME * (wind_speed * 0.41) + world_pos.x * 0.07);
	vec2 sway = dir * (gust_main * gust_mod * wind_strength * flex);

	// 2. Frémissement individuel des feuilles/brins
	float flut_x = sin(TIME * (wind_speed * 3.4) + phase + world_pos.y * 2.3 + world_pos.x * 1.9) * flutter_strength * flex;
	float flut_y = cos(TIME * (wind_speed * 2.9) + phase * 1.3 + world_pos.z * 2.1) * flutter_strength * 0.65 * flex;

	vec3 world_disp = vec3(sway.x + flut_x, -abs(gust_main) * 0.05 * flex + flut_y, sway.y + flut_x * 0.7);

	// 3. Interaction au passage d'Outa pour herbe/fougères/fleurs
	if (enable_player_push) {
		vec3 to_v = world_pos - player_world_pos;
		float dist = length(to_v.xz);
		float push = (1.0 - smoothstep(0.18, player_push_radius, dist)) * player_push_strength * flex;
		vec2 pdir = dist > 0.001 ? normalize(to_v.xz) : vec2(1.0, 0.0);
		world_disp.x += pdir.x * push;
		world_disp.z += pdir.y * push;
		world_disp.y -= push * 0.42;
	}

	vec3 local_disp = (inverse(MODEL_MATRIX) * vec4(world_disp, 0.0)).xyz;
	VERTEX += local_disp;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	vec3 col = tex.rgb * albedo_tint.rgb;
	// Subtile chaleur Pixar sur la silhouette éclairée
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	col += backlight_color * fresnel * 0.14;

	ALBEDO = col;
	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = 0.75;
	}
	ROUGHNESS = roughness_val;
	SPECULAR = 0.34;
	BACKLIGHT = backlight_color * (0.42 + 0.58 * v_flex);
}
