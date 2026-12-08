shader_type spatial;
render_mode cull_back, diffuse_toon, specular_toon;

// Material del Tazo (rareza):
// 0 = Plástico (holográfico + diamantina), 1 = Metal (lámina impresa),
// 2 = Peluche (afelpado), 3 = Cromado (espejo tornasol)
uniform int material_mode : hint_range(0, 3) = 0;
// Parte del modelo: 0 = cara, 1 = reverso, 2 = canto/borde
uniform int part : hint_range(0, 2) = 0;
uniform vec4 art_color : source_color = vec4(1.0, 0.8, 0.2, 1.0);
uniform vec4 art_color2 : source_color = vec4(0.2, 0.5, 1.0, 1.0);
uniform sampler2D art_tex : source_color, filter_linear_mipmap;
uniform bool use_art_tex = false;
uniform float ink_ring = 0.04;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
vec3 rainbow(float t) { return 0.5 + 0.5 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67))); }

// Arte placeholder original: rayos de cómic + emblema central con contorno de tinta
vec3 face_art(vec2 uv) {
	if (use_art_tex) return texture(art_tex, uv).rgb;
	vec2 p = uv - 0.5;
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x);
	float rays = step(0.5, fract(a * 16.0 / 6.2831));
	vec3 bg = mix(art_color2.rgb, art_color2.rgb * 0.75, rays);
	vec3 col = bg;
	float emb = 0.52;
	col = mix(col, art_color.rgb, step(r, emb));
	col = mix(col, art_color.rgb * 1.25, step(r, emb * 0.55) * step(0.0, p.y - 0.02 + p.x * 0.3) * 0.6);
	col = mix(col, vec3(0.05, 0.04, 0.08), step(abs(r - emb), 0.035));
	// aro de tinta exterior estilo cómic
	col = mix(col, vec3(0.05, 0.04, 0.08), step(1.0 - ink_ring, r));
	return col;
}

varying vec3 v_world_normal;
varying vec3 v_world_pos;

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 N = normalize(v_world_normal);
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	vec3 base;
	if (part == 0) {
		base = face_art(UV);
	} else if (part == 1) {
		base = vec3(0.86, 0.85, 0.82) * (0.92 + 0.08 * step(0.5, fract((UV.x + UV.y) * 18.0)));
	} else {
		base = vec3(0.95);
	}
	ROUGHNESS = 0.6;
	METALLIC = 0.0;
	SPECULAR = 0.3;

	if (material_mode == 0) {
		// PLÁSTICO: brillo holográfico que cambia con el ángulo + diamantina
		vec3 holo = rainbow(ndv * 1.6 + UV.x * 1.3 + UV.y * 0.7);
		base = mix(base, base * 0.55 + holo * 0.65, part == 0 ? 0.32 : 0.15);
		vec2 g = floor(UV * 140.0);
		float sparkle = step(0.965, hash(g)) * step(0.55, fract(hash(g + 3.1) + ndv * 3.0));
		base += sparkle * (part == 0 ? 0.9 : 0.4);
		ROUGHNESS = 0.25;
		if (part == 2) base = vec3(0.97, 0.97, 1.0);
	} else if (material_mode == 1) {
		// METAL: tapa de lámina, impresión con brillo metálico y borde dorado/cobre
		if (part == 2) base = mix(vec3(0.86, 0.62, 0.22), vec3(0.62, 0.36, 0.20), step(0.5, fract(UV.y * 3.0)));
		if (part == 1) base = vec3(0.78, 0.78, 0.80);
		// Metálico moderado: la arena no tiene cielo que reflejar y uno alto se ve negro
		METALLIC = 0.35;
		ROUGHNESS = 0.3;
		SPECULAR = 0.8;
		base *= 0.9 + 0.1 * noise(UV * 60.0);
	} else if (material_mode == 2) {
		// PELUCHE: textura afelpada (sin brillo especular, borde suave tipo terciopelo)
		float fuzz = noise(UV * 220.0) * 0.6 + noise(UV * 70.0) * 0.4;
		if (part == 0) {
			base *= 0.62 + 0.55 * fuzz;
			base += pow(1.0 - ndv, 2.0) * 0.35; // brillo de terciopelo en el contorno
		}
		if (part == 2) base = vec3(0.92, 0.90, 0.86);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		// CROMADO (épico): espejo con bandas duras claro/oscuro (look cromo clásico) + tornasol
		vec3 R = reflect(-V, N);
		float band = R.y * 1.4 + (UV.y - 0.5) * 1.1 + (UV.x - 0.5) * 0.35;
		float stripe = smoothstep(-0.05, 0.05, sin(band * 7.0));
		vec3 env = mix(vec3(0.20, 0.18, 0.26), vec3(0.95, 0.97, 1.0), stripe);
		env = mix(env, vec3(0.55, 0.70, 0.95), 0.25 * (1.0 - stripe));
		vec3 iri = rainbow(ndv * 2.2 + UV.x + UV.y * 0.5);
		vec3 chrome = env * mix(vec3(1.0), iri, 0.4);
		base = part == 0 ? mix(chrome, base, 0.55) : chrome;
		// Parte del reflejo va como emisión: así brilla aunque la escena no tenga cielo/reflexiones
		EMISSION = chrome * 0.22;
		METALLIC = 0.2;
		ROUGHNESS = 0.12;
		SPECULAR = 1.0;
	}
	ALBEDO = base;
}
