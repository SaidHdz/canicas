shader_type spatial;
render_mode unshaded, cull_back;
// Canicas de estilo plano con trama (halftone). `look` es la skin:
// 0 Lisa · 1 Pastel · 2 Bola de billar · 3 Ojo de gato · 4 Gis · 5 Rayada
// 6 Cuadros · 7 Lunares · 8 Galaxia · 9 Remolino · 10 Bola ocho
// Canicas de verdad: 11 Agüita · 12 Perla · 13 Cebolla · 14 Mármol · 15 Lechosa · 16 Trebolito
// Como los Tazos: 17 Holográfica (foil cosmos) · 18 Metal (cromo de caricatura) · 19 Peluche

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

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x), mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x), mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y);
	return mix(a, b, f.z);
}

// Vetas de color "dentro" del vidrio (trébol de 3 aspas)
float vanes(vec3 o, float n, float w) {
	float a = atan(o.z, o.x) * n + o.y * 2.2;
	return 1.0 - smoothstep(w, w + 0.06, abs(sin(a * 0.5)));
}

// Foil cosmos: figuritas en celdas 3D de la canica; cada una se enciende completa con un color
// de la rejilla de difracción según hacia dónde mira (cambia al rodar).
vec3 spectrum(float lam) {
	float t = clamp((lam - 400.0) / 300.0, 0.0, 1.0);
	vec3 c;
	c.r = smoothstep(0.45, 0.62, t) + smoothstep(0.18, 0.0, t) * 0.55;
	c.g = smoothstep(0.12, 0.38, t) * (1.0 - smoothstep(0.62, 0.86, t));
	c.b = 1.0 - smoothstep(0.30, 0.50, t);
	return clamp(c, 0.0, 1.0);
}
vec4 grating(vec3 g, vec3 L, vec3 V) {
	float x = 1400.0 * abs(dot(L, g) - dot(V, g));
	for (int k = 1; k <= 8; k++) {
		float lam = x / float(k);
		if (lam >= 400.0 && lam <= 700.0) {
			float hue = floor((lam - 400.0) / 300.0 * 12.0) / 12.0;
			return vec4(spectrum(400.0 + (hue + 0.04) * 300.0), 1.0 - float(k - 1) / 8.0);
		}
	}
	return vec4(0.0);
}
vec3 cosmos_marble(vec3 o, vec3 n, vec3 L, vec3 base, mat3 mv) {
	vec3 col = mix(vec3(0.74, 0.74, 0.88), base, 0.25);
	vec4 film = grating(normalize(n + vec3(0.3, 0.1, 0.0)), L, vec3(0.0, 0.0, 1.0));
	col = mix(col, film.rgb * 0.7 + 0.3, film.a * 0.3);
	for (int layer = 0; layer < 2; layer++) {
		float cell = 2.2 + float(layer) * 1.1;
		vec3 p = o * cell;
		vec3 id = floor(p);
		vec3 q = fract(p) - 0.5;
		float h = hash3(id + float(layer) * 7.1);
		if (h > 0.62) { continue; }
		vec3 jit = (vec3(hash3(id + 1.3), hash3(id + 5.9), hash3(id + 9.4)) - 0.5) * 0.4;
		float rad = 0.2 + hash3(id + 3.3) * 0.14;
		float d = length(q - jit);
		int kind = int(floor(hash3(id * 1.7 + 2.0) * 3.0));
		float inside = kind == 1 ? step(abs(d - rad), 0.05) : step(d, rad);
		if (inside > 0.5) {
			float ga = hash3(id + 11.0) * 6.2831;
			vec3 g = normalize(vec3(cos(ga), sin(ga), 0.35));
			// normal del CENTRO de la figurita: toda se enciende del mismo color
			vec3 nc = normalize(mv * normalize((id + 0.5 + jit) / cell));
			vec4 gc = grating(g, L, nc);
			col = gc.a > 0.0 ? gc.rgb * (0.55 + gc.a * 0.5) + 0.1 : col * 1.08 + 0.03;
		}
	}
	return col;
}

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

	bool glass = false;
	if (look == 11) {
		// Agüita: vidrio transparente; la luz atraviesa y brilla del lado contrario
		glass = true;
		float caustic = smoothstep(-0.35, 0.5, -lam) * (1.0 - smoothstep(0.8, 0.97, length(sp)));
		albedo = mix(mix(base, vec3(0.6, 0.85, 0.9), 0.35) * 0.8, mix(base, vec3(1.0), 0.6), caustic);
		float bub = 1.0 - smoothstep(0.035, 0.05, length(fract(o * 2.3 + 0.3) - 0.5));
		albedo = mix(albedo, vec3(1.0), bub * step(0.7, hash3(floor(o * 2.3 + 0.3))) * 0.6);
	} else if (look == 12) {
		// Perla: nacarada, cambia de tono según la vuelta
		float ang = dot(sp, vec2(0.7, 0.7)) * 3.0 + o.y * 2.0;
		vec3 iri = 0.5 + 0.5 * cos(6.2831 * (ang * 0.25 + vec3(0.0, 0.33, 0.67)));
		albedo = mix(vec3(0.95, 0.92, 0.88), iri, 0.22);
		albedo = mix(albedo, base, 0.18);
	} else if (look == 13) {
		// Cebolla: muchas capitas de color que se tuercen
		float a = atan(o.z, o.x) * 4.0 + o.y * 5.0 + vnoise(o * 3.0) * 2.0;
		float k = fract(a / 6.2831 * 3.0);
		albedo = k < 0.33 ? base : (k < 0.66 ? sec : vec3(0.97, 0.95, 0.9));
	} else if (look == 14) {
		// Mármol: piedra clarita con vetas sinuosas
		float v = vnoise(o * 3.5) * 0.65 + vnoise(o * 9.0) * 0.35;
		float vein = 1.0 - smoothstep(0.015, 0.05, abs(v - 0.5));
		albedo = mix(mix(vec3(0.93, 0.91, 0.87), base, 0.12), base * 0.55, vein);
	} else if (look == 15) {
		// Lechosa: blanca como leche con una cinta de color
		float band = abs(sin(atan(o.z, o.x) * 1.0 + o.y * 3.0));
		albedo = mix(vec3(0.96, 0.95, 0.92), base, 1.0 - smoothstep(0.22, 0.28, band));
		albedo = mix(albedo, sec, (1.0 - smoothstep(0.06, 0.1, abs(band - 0.25))) * 0.0);
	} else if (look == 16) {
		// Trebolito: vidrio clarito con trébol de color adentro
		glass = true;
		float caustic = smoothstep(0.1, 0.8, -lam);
		albedo = mix(vec3(0.80, 0.88, 0.90), vec3(0.97, 1.0, 1.0), caustic);
		float ta = atan(sp.y, sp.x) * 1.5 + (o.x + o.y) * 1.6;
		float clover = (1.0 - smoothstep(0.38, 0.45, abs(sin(ta)))) * (1.0 - smoothstep(0.55, 0.72, length(sp)));
		albedo = mix(albedo, base * 0.85, clover);
	} else if (look == 17) {
		// Holográfica: foil cosmos como los Tazos holo
		albedo = cosmos_marble(o, n, L, base, mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX));
	} else if (look == 18) {
		// Metal: cromo de caricatura (cielo claro arriba, línea de horizonte oscura, suelo cálido)
		vec3 r = reflect(vec3(0.0, 0.0, -1.0), n);
		float y = r.y;
		vec3 sky = mix(vec3(0.92, 0.95, 1.0), base * 0.4 + 0.6, 0.35);
		vec3 ground = mix(vec3(0.45, 0.38, 0.32), base * 0.6, 0.4);
		albedo = y > 0.08 ? sky : (y > -0.12 ? base * 0.25 + 0.05 : ground);
		albedo = mix(albedo, albedo * 0.85, step(0.5, fract((sp.x + sp.y) * 3.0)) * step(0.08, y) * 0.3);
	} else if (look == 19) {
		// Peluche: pastel con pelito (hebras de ruido) y orilla esponjosa clara
		glossy = false;
		vec3 pastel = mix(base, vec3(1.0, 0.96, 0.94), 0.3);
		float fur = vnoise(o * 38.0 + vec3(o.y * 6.0)) * 0.6 + vnoise(o * 90.0) * 0.4;
		albedo = pastel * (0.78 + 0.34 * fur);
	}


	vec3 col = (look == 1) ? albedo : shade(albedo, lam, FRAGCOORD.xy);
	if (look == 17) {
		col = mix(col, albedo, 0.5);  // el foil se ve aunque esté en sombra
	}
	if (glass) {
		// vidrio: la sombra pesa menos y tiene un segundo brillo
		col = mix(col, albedo, 0.45);
		float h2 = length((sp - vec2(0.30, -0.38)) * vec2(1.0, 1.6));
		col = mix(col, vec3(1.0), (1.0 - smoothstep(0.06, 0.08, h2)) * 0.7);
	}
	if (glossy) {
		float hd = length((sp - vec2(-0.36, 0.42)) * vec2(1.0, 1.35));
		col = mix(col, vec3(1.0), 1.0 - smoothstep(0.11, 0.13, hd));
	}
	float rim = smoothstep(0.86, 0.97, length(sp));
	if (look == 19) {
		// peluche: la orilla se ve esponjosa y clara en vez de oscura
		float fz = vnoise(o * 60.0);
		col = mix(col, mix(albedo, vec3(1.0), 0.45), smoothstep(0.78, 0.95, length(sp) + fz * 0.08));
	} else {
		col = mix(col, albedo * 0.35, rim);
	}
	col = mix(col, vec3(1.0), flash_amount);
	ALBEDO = col;
}
