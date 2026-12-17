shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Shader végétation photoréaliste Godot 4.8 :
// - Préserve les textures botaniques RGBA scannées (ALPHA_SCISSOR)
// - Utilise COLOR.g pour l'occlusion ambiante (AO) interne de la canopée -> profondeur 3D naturelle
// - Vent fluide + frémissement des feuilles + translucidité solaire réaliste (BACKLIGHT)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_tex = false;
uniform vec4 albedo_tint : source_color = vec4(0.92, 0.96, 0.88, 1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.42;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.62;
uniform vec3 backlight_color : source_color = vec3(0.32, 0.52, 0.14);

uniform vec2 wind_dir = vec2(0.85, 0.52);
uniform float wind_strength = 0.20;
uniform float wind_speed = 1.75;
uniform float flutter_strength = 0.048;

uniform bool enable_player_push = false;
uniform vec3 player_world_pos = vec3(0.0, -100.0, 0.0);
uniform float player_push_radius = 1.5;
uniform float player_push_strength = 0.50;

varying float v_flex;
varying float v_ao;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flex = clamp(COLOR.r, 0.0, 1.0);
	float ao = clamp(COLOR.g, 0.35, 1.0);
	float phase = COLOR.b * 6.28318;
	v_flex = flex;
	v_ao = ao;

	vec2 dir = normalize(wind_dir);
	float gust_main = sin(TIME * wind_speed + dot(world_pos.xz, dir) * 0.22);
	float gust_mod = 0.65 + 0.35 * sin(TIME * (wind_speed * 0.41) + world_pos.x * 0.07);
	vec2 sway = dir * (gust_main * gust_mod * wind_strength * flex);

	float flut_x = sin(TIME * (wind_speed * 3.3) + phase + world_pos.y * 2.2 + world_pos.x * 1.8) * flutter_strength * flex;
	float flut_y = cos(TIME * (wind_speed * 2.8) + phase * 1.3 + world_pos.z * 2.0) * flutter_strength * 0.6 * flex;

	vec3 world_disp = vec3(sway.x + flut_x, -abs(gust_main) * 0.045 * flex + flut_y, sway.y + flut_x * 0.7);

	if (enable_player_push) {
		vec3 to_v = world_pos - player_world_pos;
		float dist = length(to_v.xz);
		float push = (1.0 - smoothstep(0.18, player_push_radius, dist)) * player_push_strength * flex;
		vec2 pdir = dist > 0.001 ? normalize(to_v.xz) : vec2(1.0, 0.0);
		world_disp.x += pdir.x * push;
		world_disp.z += pdir.y * push;
		world_disp.y -= push * 0.40;
	}

	vec3 local_disp = (inverse(MODEL_MATRIX) * vec4(world_disp, 0.0)).xyz;
	VERTEX += local_disp;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	// Applique l'AO sphérique de la canopée pour un volume riche et réaliste
	vec3 col = tex.rgb * albedo_tint.rgb * mix(0.46, 1.04, v_ao);

	ALBEDO = col;
	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = 0.80;
	}
	ROUGHNESS = roughness_val;
	SPECULAR = 0.28;
	BACKLIGHT = backlight_color * (0.28 + 0.55 * v_ao);
}
