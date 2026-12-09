shader_type spatial;
render_mode unshaded, cull_back;
// Canicas de estilo plano con trama (halftone). `look` es la skin:
// 0 Lisa · 1 Pastel · 2 Bola de billar · 3 Ojo de gato · 4 Gis · 5 Rayada
// 6 Cuadros · 7 Lunares · 8 Galaxia · 9 Remolino · 10 Bola ocho

uniform int look = 0;
uniform vec4 primary_color : source_color = vec4(0.90, 0.25, 0.25, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 0.85, 0.40, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

// Sombra de 2 tonos + trama de puntos en la transición (el look del juego)
vec3 shade(vec3 c, float lam, vec2 fc) {
	float shadow = 1.0 - smoothstep(-0.03, 0.03, lam + 0.05);
	vec2 g = fract(fc / 5.0) - 0.5;
	float band = clamp((0.45 - lam) / 0.5, 0.0, 1.0);
	float dotr = band * 0.62;
	float ht = 1.0 - smoothstep(dotr - 0.08, dotr + 0.08, length(g));
	vec3 dark = c * 0.60 + vec3(0.02, 0.0, 0.06);
	return mix(c, dark, max(shadow, ht * step(0.05, band)));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec2 sp = n.xy;
	vec3 L = normalize(vec3(-0.45, 0.6, 0.65));
	float lam = dot(n, L);
	vec3 base = primary_color.rgb;
	vec3 sec = secondary_color.rgb;
	vec3 o = normalize(v_obj);
	vec3 albedo = base;
	bool glossy = true;

	if (look == 1) {
		vec3 pastel = mix(base, vec3(1.0), 0.18);
		float b = lam > 0.55 ? 1.0 : (lam > 0.1 ? 0.88 : 0.74);
		albedo = pastel * b;
		glossy = false;
	} else if (look == 2) {
		float d = length(sp - vec2(-0.05, 0.08));
		albedo = mix(base, vec3(0.97, 0.96, 0.92), 1.0 - smoothstep(0.30, 0.33, d));
	} else if (look == 3) {
		float w = v_obj.x * 3.2 + sin(v_obj.y * 4.0 + v_obj.z * 3.0) * 0.6;
		albedo = mix(mix(base, vec3(1.0), 0.12), sec, (1.0 - smoothstep(0.18, 0.30, abs(w))) * 0.95);
	} else if (look == 4) {
		albedo = base * (0.9 + 0.12 * hash(floor(sp * 40.0)));
		glossy = false;
	} else if (look == 5) {
		albedo = mix(vec3(0.97, 0.96, 0.92), base, 1.0 - smoothstep(0.40, 0.44, abs(o.y)));
	} else if (look == 6) {
		float c = sin(o.x * 7.0) * sin(o.y * 7.0) * sin(o.z * 7.0);
		albedo = mix(base, sec, step(0.0, c));
	} else if (look == 7) {
		vec3 q = o * 3.0;
		vec3 cell = floor(q);
		vec3 f = fract(q) - 0.5;
		float dotm = 1.0 - smoothstep(0.24, 0.28, length(f));
		albedo = mix(base, sec, dotm * step(0.35, hash3(cell)));
	} else if (look == 8) {
		albedo = mix(base * 0.35, vec3(0.08, 0.04, 0.18), 0.5);
		vec3 q = o * 9.0;
		float st = hash3(floor(q));
		float sd = length(fract(q) - 0.5);
		albedo = mix(albedo, sec, (1.0 - smoothstep(0.08, 0.14, sd)) * step(0.82, st));
		albedo = mix(albedo, base, 0.25 * (1.0 - smoothstep(0.0, 0.9, abs(o.y - 0.2))));
	} else if (look == 9) {
		float a = atan(o.z, o.x) * 3.0 + o.y * 6.0;
		albedo = mix(base, sec, step(0.0, sin(a)));
	} else if (look == 10) {
		vec3 ink = vec3(0.09, 0.08, 0.13);
		float d = length(sp - vec2(-0.05, 0.08));
		albedo = mix(ink, vec3(0.97, 0.96, 0.92), 1.0 - smoothstep(0.28, 0.31, d));
		albedo = mix(albedo, base, (1.0 - smoothstep(0.0, 0.03, abs(d - 0.31))) * 0.0 + (1.0 - smoothstep(0.10, 0.13, d)) * 0.9);
	}

	vec3 col = (look == 1) ? albedo : shade(albedo, lam, FRAGCOORD.xy);
	if (glossy) {
		float hd = length((sp - vec2(-0.36, 0.42)) * vec2(1.0, 1.35));
		col = mix(col, vec3(1.0), 1.0 - smoothstep(0.11, 0.13, hd));
	}
	float rim = smoothstep(0.86, 0.97, length(sp));
	col = mix(col, albedo * 0.35, rim);
	col = mix(col, vec3(1.0), flash_amount);
	ALBEDO = col;
}
