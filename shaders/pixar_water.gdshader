shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Eau photoréaliste Godot 4.8 :
// - Profondeur réelle via DEPTH_TEXTURE (absorption lumineuse Beer-Lambert + écume de berge automatique)
// - Réfraction réelle du fond de galets via SCREEN_TEXTURE
// - Reflets Fresnel du ciel HDRI + caustiques animées + 8 ondes interactives au toucher !

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform vec3 shallow_color : source_color = vec3(0.10, 0.44, 0.42);
uniform vec3 deep_color : source_color = vec3(0.02, 0.14, 0.22);
uniform vec3 sky_reflect_color : source_color = vec3(0.46, 0.66, 0.78);
uniform vec3 foam_color : source_color = vec3(0.88, 0.94, 0.96);

uniform vec2 pond_center = vec2(22.0, -24.0);
uniform float pond_radius = 15.5;
uniform float time_sec = 0.0;
uniform vec4 ripples[8];

varying vec3 v_world_pos;
varying float v_ripple_crest;

float sample_water_height(vec2 xz, out float crest_foam) {
	float t = time_sec;
	float w = sin(xz.x * 1.45 + t * 1.75) * cos(xz.y * 1.25 - t * 1.35) * 0.024;
	w += sin((xz.x * 0.9 - xz.y * 1.6) * 2.2 + t * 2.4) * 0.013;
	w += cos((xz.x * 2.5 + xz.y * 2.1) * 1.6 - t * 2.9) * 0.008;

	crest_foam = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 rp = ripples[i];
		if (rp.w > 0.001) {
			float age = t - rp.z;
			if (age >= 0.0 && age < 3.6) {
				float dist = length(xz - rp.xy);
				float wave_front = age * 3.1;
				float band = exp(-pow((dist - wave_front) * 1.35, 2.0));
				float fade = (1.0 - age / 3.6);
				fade *= fade;
				float ring = sin((dist - wave_front) * 7.8) * band * fade * rp.w;
				w += ring * 0.13;
				crest_foam += max(0.0, ring) * 1.35;
			}
		}
	}
	return w;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float crest = 0.0;
	float h = sample_water_height(wp.xz, crest);
	VERTEX.y += h;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_ripple_crest = clamp(crest, 0.0, 1.0);
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float c0 = 0.0;
	float cx = 0.0;
	float cz = 0.0;
	float eps = 0.10;
	float hC = sample_water_height(xz, c0);
	float hX = sample_water_height(xz + vec2(eps, 0.0), cx);
	float hZ = sample_water_height(xz + vec2(0.0, eps), cz);

	vec3 world_n = normalize(vec3((hC - hX) * 6.2, 1.0, (hC - hZ) * 6.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Profondeur réelle sous la surface d'eau via DEPTH_TEXTURE
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth * 2.0 - 1.0);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;
	float water_depth = max(0.0, VERTEX.z - view_pos.z);

	// Réfraction de l'arrière-plan (galets & rochers immergés)
	vec2 refr_uv = clamp(SCREEN_UV + NORMAL.xz * clamp(water_depth * 0.018, 0.002, 0.032), vec2(0.002), vec2(0.998));
	vec3 under_col = texture(screen_tex, refr_uv).rgb;

	// Absorption physique Beer-Lambert (eau claire peu profonde -> émeraude/bleu profond)
	float absorb = 1.0 - exp(-water_depth * 0.85);
	float radial = clamp(length(xz - pond_center) / pond_radius, 0.0, 1.0);
	float depth_mix = clamp(max(absorb, smoothstep(0.95, 0.25, radial) * 0.65), 0.0, 1.0);
	vec3 tint_water = mix(shallow_color, deep_color, depth_mix);
	vec3 water_col = mix(under_col * mix(vec3(1.0), vec3(0.65, 0.92, 0.88), clamp(water_depth * 0.5, 0.0, 1.0)), tint_water, clamp(absorb * 0.82 + 0.14, 0.0, 0.92));

	// Caustiques lumineuses réalistes dans les zones peu profondes
	float caust1 = sin(xz.x * 4.2 + time_sec * 2.0 + sin(xz.y * 3.1 - time_sec * 1.5));
	float caust2 = cos(xz.y * 4.5 - time_sec * 1.8 + cos(xz.x * 3.4 + time_sec * 1.3));
	float caustics = pow(clamp((caust1 * caust2) * 0.5 + 0.5, 0.0, 1.0), 3.5);
	water_col += vec3(0.22, 0.42, 0.38) * caustics * (1.0 - depth_mix * 0.75) * 0.42;

	// Reflet Fresnel naturel du ciel
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	water_col = mix(water_col, sky_reflect_color, clamp(fresnel * 0.78, 0.04, 0.76));

	// Écume naturelle de contact au bord des rochers/berges + crête d'onde au toucher
	float shore_wave = sin(water_depth * 18.0 - time_sec * 3.0 + sin(xz.x * 2.4 + xz.y * 2.1)) * 0.5 + 0.5;
	float contact_foam = (1.0 - smoothstep(0.05, 0.42, water_depth)) * (0.45 + 0.55 * shore_wave);
	float total_foam = clamp(contact_foam * 0.72 + v_ripple_crest * 0.58, 0.0, 0.88);

	ALBEDO = mix(water_col, foam_color, total_foam);
	ROUGHNESS = mix(0.04, 0.36, total_foam);
	METALLIC = 0.04;
	SPECULAR = 0.92;
	ALPHA = clamp(smoothstep(0.0, 0.14, water_depth) * 0.94 + total_foam * 0.25 + fresnel * 0.12, 0.0, 0.98);
}
