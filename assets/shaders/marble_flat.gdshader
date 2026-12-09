shader_type spatial;
render_mode unshaded, cull_back;
// Canica de estilo plano (menos brillo que marble_styles). `look` elige el acabado:
// 0 = Plano 2 tonos   (color liso + media luna de sombra + puntito de brillo)
// 1 = Mate pastel     (3 bandas suaves, sin reflejo)
// 2 = Bola de billar  (color liso + círculo blanco al centro)
// 3 = Ojo de gato     (vidrio mate con una veta de color secundario)
// 4 = Gis / tiza      (plano con grano tipo gis)

uniform int look = 0;
uniform vec4 primary_color : source_color = vec4(0.90, 0.25, 0.25, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 0.85, 0.40, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 n = normalize(NORMAL);              // espacio de vista: z hacia la cámara
	vec2 sp = n.xy;                          // disco visto desde arriba
	vec3 L = normalize(vec3(-0.45, 0.6, 0.65));
	float lam = dot(n, L);
	vec3 base = primary_color.rgb;
	vec3 col = base;

	if (look == 0) {
		// Plano 2 tonos + trama de puntos (halftone) en la transición, como el resto del juego
		float shadow = 1.0 - smoothstep(-0.03, 0.03, lam + 0.05);
		vec2 cell = FRAGCOORD.xy / 5.0;
		vec2 g = fract(cell) - 0.5;
		float band = clamp((0.45 - lam) / 0.5, 0.0, 1.0);      // 0 en la luz, 1 hacia la sombra
		float dotr = band * 0.62;
		float ht = 1.0 - smoothstep(dotr - 0.08, dotr + 0.08, length(g));
		vec3 dark = base * 0.60 + vec3(0.02, 0.0, 0.06);
		col = mix(base, dark, max(shadow, ht * step(0.05, band)));
		// brillo: gota blanca chica con contorno, nada de reflejo grande
		float hd = length((sp - vec2(-0.36, 0.42)) * vec2(1.0, 1.35));
		col = mix(col, vec3(1.0), 1.0 - smoothstep(0.11, 0.13, hd));
	} else if (look == 1) {
		vec3 pastel = mix(base, vec3(1.0), 0.18);
		float b = lam > 0.55 ? 1.0 : (lam > 0.1 ? 0.88 : 0.74);
		col = pastel * b;
	} else if (look == 2) {
		float shadow = 1.0 - smoothstep(-0.05, 0.05, lam - 0.05);
		col = mix(base, base * 0.68, shadow);
		float d = length(sp - vec2(-0.05, 0.08));
		float dotc = 1.0 - smoothstep(0.30, 0.33, d);
		col = mix(col, vec3(0.97, 0.96, 0.92), dotc);
		float ring = 1.0 - smoothstep(0.0, 0.03, abs(d - 0.33));
		col = mix(col, base * 0.5, ring * 0.6);
		float hl = 1.0 - smoothstep(0.07, 0.10, length(sp - vec2(-0.45, 0.45)));
		col = mix(col, vec3(1.0), hl * 0.8);
	} else if (look == 3) {
		vec3 glass = mix(base, vec3(1.0), 0.12) * (0.80 + 0.2 * clamp(lam, 0.0, 1.0));
		// veta curva en coordenadas de objeto (gira con la canica)
		float w = v_obj.x * 3.2 + sin(v_obj.y * 4.0 + v_obj.z * 3.0) * 0.6;
		float vein = 1.0 - smoothstep(0.18, 0.30, abs(w));
		col = mix(glass, secondary_color.rgb, vein * 0.95);
		float hl = 1.0 - smoothstep(0.08, 0.11, length(sp - vec2(-0.40, 0.42)));
		col = mix(col, vec3(1.0), hl * 0.7);
	} else {
		float shadow = 1.0 - smoothstep(-0.05, 0.05, lam - 0.05);
		col = mix(base, base * 0.7, shadow);
		float g = hash(floor(sp * 40.0));
		col *= 0.9 + 0.12 * g;
	}
	// contorno suave en el borde del disco
	float rim = smoothstep(0.86, 0.97, length(sp));
	col = mix(col, base * 0.35, rim);
	col = mix(col, vec3(1.0), flash_amount);
	ALBEDO = col;
}
