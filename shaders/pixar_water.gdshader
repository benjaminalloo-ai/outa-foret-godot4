shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Eau Pixar réaliste avec vagues au vent, caustiques, reflets Fresnel, écume de rive
// et jusqu'à 8 ondes circulaires interactives au toucher (doigt sur tablette + pas d'Outa) !

uniform vec3 shallow_color : source_color = vec3(0.18, 0.74, 0.72);
uniform vec3 deep_color : source_color = vec3(0.05, 0.30, 0.44);
uniform vec3 sky_reflect_color : source_color = vec3(0.74, 0.90, 0.98);
uniform vec3 foam_color : source_color = vec3(0.95, 0.99, 1.0);

uniform vec2 pond_center = vec2(16.0, -12.0);
uniform float pond_radius = 7.8;
uniform float time_sec = 0.0;

// 8 ondes interactives : xy = position monde XZ, z = temps de départ, w = intensité (0 = inactif)
uniform vec4 ripples[8];

varying vec3 v_world_pos;
varying float v_ripple_crest;

// Hauteur procédurale des petites vagues naturelles + ondes interactives au toucher
float sample_water_height(vec2 xz, out float crest_foam) {
	float t = time_sec;
	// Vagues naturelles multi-directionnelles (vent sur l'étang)
	float w = sin(xz.x * 1.45 + t * 1.85) * cos(xz.y * 1.25 - t * 1.45) * 0.028;
	w += sin((xz.x * 0.9 - xz.y * 1.6) * 2.1 + t * 2.6) * 0.015;
	w += cos((xz.x * 2.3 + xz.y * 1.9) * 1.5 - t * 3.1) * 0.009;

	crest_foam = 0.0;
	// Ondes concentriques interactives (toucher tactile + pas d'Outa)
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
				w += ring * 0.14;
				crest_foam += max(0.0, ring) * 1.45;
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
	float eps = 0.12;
	float hC = sample_water_height(xz, c0);
	float cx = 0.0;
	float cz = 0.0;
	float hX = sample_water_height(xz + vec2(eps, 0.0), cx);
	float hZ = sample_water_height(xz + vec2(0.0, eps), cz);

	// Normale analytique fluide pour des reflets réalistes du soleil et des ondes de toucher
	vec3 world_n = normalize(vec3((hC - hX) * 5.2, 1.0, (hC - hZ) * 5.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Profondeur radiale de l'étang (clair & turquoise sur les bords -> profond émeraude au centre)
	float radial = clamp(length(xz - pond_center) / pond_radius, 0.0, 1.0);
	float depth_t = smoothstep(0.96, 0.18, radial);
	vec3 water_col = mix(shallow_color, deep_color, depth_t);

	// Caustiques lumineuses sous-marines subtiles dans les zones peu profondes
	float caust1 = sin(xz.x * 3.8 + time_sec * 2.1 + sin(xz.y * 2.9 - time_sec * 1.6));
	float caust2 = cos(xz.y * 4.2 - time_sec * 1.9 + cos(xz.x * 3.1 + time_sec * 1.4));
	float caustics = pow(clamp((caust1 * caust2) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	water_col += vec3(0.28, 0.58, 0.52) * caustics * (1.0 - depth_t * 0.65) * 0.45;

	// Reflet Fresnel réaliste du ciel
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
	water_col = mix(water_col, sky_reflect_color, clamp(fresnel * 0.85, 0.05, 0.82));

	// Écume douce animée au bord de la berge + crête scintillante sur les ondes au toucher
	float shore_wave = sin(radial * 24.0 - time_sec * 3.0 + sin(xz.x * 2.0 + xz.y * 2.0)) * 0.5 + 0.5;
	float shore_foam = smoothstep(0.84, 0.97, radial) * (0.45 + 0.55 * shore_wave);
	float total_foam = clamp(shore_foam * 0.78 + v_ripple_crest * 0.65, 0.0, 0.92);

	ALBEDO = mix(water_col, foam_color, total_foam);
	ROUGHNESS = mix(0.055, 0.38, total_foam);
	METALLIC = 0.08;
	SPECULAR = 0.95;
	ALPHA = clamp(mix(0.68, 0.92, depth_t) + total_foam * 0.25 + fresnel * 0.15, 0.55, 0.97);
}
