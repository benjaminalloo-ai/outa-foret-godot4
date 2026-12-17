shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Herbe & fougères Pixar : ondes de vent + écartement interactif autour des pas d'Outa + translucidité
// Vertex COLOR encodé dans Blender : R = hauteur^1.5 (0 racine -> 1 pointe), G = AO, B = phase

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 root_color : source_color = vec3(0.16, 0.42, 0.15);
uniform vec3 tip_color : source_color = vec3(0.68, 0.98, 0.36);
uniform vec3 backlight_color : source_color = vec3(0.62, 0.86, 0.24);

uniform vec2 wind_dir = vec2(0.85, 0.52);
uniform float wind_strength = 0.24;
uniform float wind_speed = 2.15;

// Position temps réel d'Outa pour courber l'herbe sous ses pas !
uniform vec3 player_world_pos = vec3(0.0, -100.0, 0.0);
uniform float player_push_radius = 1.45;
uniform float player_push_strength = 0.55;

varying float v_tip;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flex = clamp(COLOR.r, 0.0, 1.0);
	float phase = COLOR.b * 6.28318;
	v_tip = clamp(COLOR.g, 0.35, 1.0);

	// 1. Onde de vent organique qui balaie la prairie
	vec2 dir = normalize(wind_dir);
	float wave1 = sin(TIME * wind_speed + dot(world_pos.xz, dir) * 0.55);
	float wave2 = sin(TIME * (wind_speed * 2.3) + phase + world_pos.x * 1.4) * 0.35;
	float gust = 0.6 + 0.4 * sin(TIME * 0.75 + world_pos.z * 0.15);
	vec2 wind_offset = dir * (wave1 + wave2) * gust * wind_strength * flex;

	// 2. Courbure interactive quand Outa traverse l'herbe ou les fougères !
	vec3 to_blade = world_pos - player_world_pos;
	float dist = length(to_blade.xz);
	float push = (1.0 - smoothstep(0.18, player_push_radius, dist)) * player_push_strength * flex;
	vec2 push_dir = dist > 0.001 ? normalize(to_blade.xz) : vec2(1.0, 0.0);

	vec3 world_disp = vec3(
		wind_offset.x + push_dir.x * push,
		-push * 0.45 - abs(wave1) * 0.06 * flex,
		wind_offset.y + push_dir.y * push
	);

	// Convertir le déplacement monde en espace local de l'instance
	vec3 local_disp = (inverse(MODEL_MATRIX) * vec4(world_disp, 0.0)).xyz;
	VERTEX += local_disp;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 grad = mix(root_color, tip_color, smoothstep(0.40, 1.0, v_tip));
	ALBEDO = mix(grad, tex * grad * 1.45, 0.48);
	ROUGHNESS = 0.58;
	SPECULAR = 0.38;
	BACKLIGHT = backlight_color * v_tip;
}
