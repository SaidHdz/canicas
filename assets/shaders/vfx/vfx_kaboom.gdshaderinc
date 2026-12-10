// KABOOM de caricatura (bomba): chispazo -> nube de bolas cremosas con contorno ciruela y rayones
// de velocidad -> se calienta a naranja -> queda un aro de humo oscuro que se deshace.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec3 hot : source_color = vec3(1.0, 0.98, 0.86);
uniform vec3 warm : source_color = vec3(1.0, 0.84, 0.36);
uniform vec3 fire : source_color = vec3(1.0, 0.55, 0.16);
uniform vec3 smoke : source_color = vec3(0.4, 0.2, 0.36);
uniform vec3 ink : source_color = vec3(0.2, 0.08, 0.18);
uniform int variant = 2;   // 2 pocas bolas grandes (la elegida); 0 bolas encimadas y 1 estrella quedan de prueba

// 1) estrella de caricatura: picos de largo distinto, bandas que siguen la forma de la estrella
vec4 star_shape(vec2 p, float R, float t) {
	float a = atan(p.y, p.x) + seed;
	float n = 9.0;
	float f = a / TAU * n;
	float id = floor(f);
	float tri = 1.0 - abs(fract(f) * 2.0 - 1.0);          // 0 en el valle, 1 en la punta
	float len = mix(0.75, 1.15, vh(vec2(id, 21.0), seed)) * (1.0 + 0.04 * sin(t * 26.0 + id));
	float rr = R * mix(0.55, len, pow(tri, 1.4));
	float l = length(p);
	return vec4(l - rr, 1.0 - l / max(R, 0.001), 0.0, l / max(rr, 0.001));
}

// 2) pocas bolas grandes, sin contorno por dentro: las bandas siguen la orilla de toda la nube
vec4 big_puffs(vec2 p, float R, float t) {
	float d = length(p) - R * 0.62;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float a = fi / 5.0 * TAU + seed + (vh(vec2(fi, 31.0), seed) - 0.5) * 0.6;
		vec2 c = vec2(cos(a), sin(a)) * R * 0.5;
		float r = R * mix(0.4, 0.5, vh(vec2(fi, 32.0), seed)) * (1.0 + 0.04 * sin(t * 24.0 + fi));
		// unión suave: las bolas se funden sin rayas entre ellas
		float di = length(p - c) - r;
		float h = clamp(0.5 + 0.5 * (di - d) / (R * 0.12), 0.0, 1.0);
		d = mix(di, d, h) - R * 0.12 * h * (1.0 - h);
	}
	float depth = clamp(-d / (R * 0.75), 0.0, 1.0);
	return vec4(d, 1.0 - length(p) / max(R, 0.001), 0.0, 1.0 - depth);
}

// nube de bolas ENCIMADAS (como burbujas): .x distancia con signo a toda la nube (negativa adentro),
// .y qué tan al centro de la nube, .z = 1 en la orilla de la bola que queda encima (su contorno),
// .w qué tan a la orilla de la bola de encima (0 centro, 1 orilla)
vec4 puffs(vec2 p, float R, float t, float px) {
	float d = 1e3;
	float own = 1.0;
	float edge = 0.0;
	for (int i = 0; i < 13; i++) {
		float fi = float(i);
		vec2 c;
		float r;
		if (i == 0) {
			c = vec2(0.0);
			r = R * 0.55;
		} else if (i < 10) {
			// anillo de bolas grandes
			float a = (fi - 1.0) / 9.0 * TAU + (vh(vec2(fi, 1.0), seed) - 0.5) * 0.5;
			c = vec2(cos(a), sin(a)) * R * mix(0.45, 0.7, vh(vec2(fi, 2.0), seed));
			r = R * mix(0.3, 0.46, vh(vec2(fi, 3.0), seed));
		} else {
			// bolitas encima, más al centro (dan el volumen de "montón")
			float a = vh(vec2(fi, 4.0), seed) * TAU;
			c = vec2(cos(a), sin(a)) * R * mix(0.12, 0.38, vh(vec2(fi, 5.0), seed));
			r = R * mix(0.24, 0.34, vh(vec2(fi, 6.0), seed));
		}
		r *= 1.0 + 0.05 * sin(t * 30.0 + fi);
		float l = length(p - c);
		d = min(d, l - r);
		if (l < r) {
			own = l / r;
			edge = (r - l) < px * 1.8 ? 1.0 : 0.0;
		}
	}
	return vec4(d, 1.0 - length(p) / max(R, 0.001), edge, own);
}

vec4 kaboom(vec2 p, float t, float px) {
	vec4 col = vec4(0.0);
	// 1) chispazo: estrella picuda que dura un instante
	float st = t / 0.1;
	if (st < 1.0) {
		float a = atan(p.y, p.x);
		float spikes = 0.5 + 0.5 * cos(a * 8.0 + seed);
		float rr = mix(0.12, 0.42, ease_out3(st)) * (0.45 + 0.55 * spikes * spikes);
		if (length(p) < rr) col = vec4(st < 0.5 ? hot : warm, 1.0);
	}
	// 2) la nube crece, 3) se calienta, 4) se vuelve aro de humo
	float g = clamp((t - 0.05) / 0.3, 0.0, 1.0);
	if (g > 0.0) {
		float R = mix(0.15, 0.62, ease_back(g)) + smoothstep(0.5, 1.0, t) * 0.12;
		vec4 pf = variant == 1 ? star_shape(p, R, t) : (variant == 2 ? big_puffs(p, R, t) : puffs(p, R, t, px));
		float hole = smoothstep(0.62, 1.0, t) * R * 1.05;           // se abre el centro al final
		float holen = (vnoise(p * 9.0 + seed, seed) - 0.5) * 0.08;
		bool in_hole = length(p) < hole + holen;
		float heat = smoothstep(0.75, 0.3, t);                     // 1 al principio, 0 al final
		if (pf.x < 0.0 && !in_hole) {
			float c = pf.y;
			// cada bola tiene su propio centro: blanco, luego amarillo, orilla naranja (se ven bolas, no una
			// mancha); la de en medio es la más caliente y con el tiempo el humo se come todo
			float ball_k = 1.0 - pf.w;
			float k = c * 0.45 + ball_k * 0.55 + heat * 0.5 - 0.22 + (vnoise(p * 6.0 + t * 2.0, seed) - 0.5) * 0.08;
			vec3 cc = k > 0.78 ? hot : (k > 0.56 ? warm : (k > 0.36 ? fire : (k > 0.22 ? mix(fire, smoke, 0.55) : smoke)));
			// brillito en cada bola (media luna clara arriba a la izquierda) mientras está caliente
			if (variant == 0 && heat > 0.6 && pf.w > 0.55 && pf.w < 0.8 && p.x - p.y < 0.0 && k > 0.45) cc = mix(cc, hot, 0.7);
			// sombrita de cada bola (lado de abajo a la derecha)
			if (pf.x > -0.025 && dot(normalize(p + 0.0001), vec2(0.6, 0.8)) > 0.2) cc = mix(cc, ink, 0.25);
			// contorno de cada bola encimada mientras está caliente (se ve el montón de burbujas)
			if (pf.z > 0.5 && heat > 0.55) cc = ink;
			col = vec4(cc, 1.0);
		} else if (pf.x < px * 2.2 && !(in_hole && length(p) < hole - px * 2.0 + holen)) {
			col = vec4(ink, 1.0);
		}
		// rayones curvos alrededor (como en las explosiones de caricatura)
		float sw = smoothstep(0.08, 0.18, t) * (1.0 - smoothstep(0.35, 0.5, t));
		if (sw > 0.0 && col.a < 0.5) {
			for (int j = 0; j < 3; j++) {
				float fj = float(j);
				float rr = R * (1.25 + fj * 0.12);
				float a = atan(p.y, p.x) + fj * 2.1 + seed;
				float arc = step(0.0, sin(a)) * step(sin(a * 1.0), 0.95);
				float w = px * 1.6 * sw;
				if (abs(length(p * vec2(1.0, 1.0 + fj * 0.15)) - rr) < w && fract(a / TAU + fj * 0.3) < 0.28)
					col = vec4(ink, 1.0);
			}
		}
	}
	// pedacitos de humo que salen volando al final
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float tt = clamp((t - 0.35) / 0.65, 0.0, 1.0);
		if (tt <= 0.0) break;
		float a = vh(vec2(fi, 11.0), seed) * TAU;
		vec2 c = vec2(cos(a), sin(a)) * mix(0.6, 0.92, ease_out3(tt));
		float r = 0.06 * (1.0 - tt) * mix(0.7, 1.3, vh(vec2(fi, 12.0), seed));
		float d = length(p - c);
		if (d < r) col = vec4(smoke, 1.0);
		else if (d < r + px * 2.0 && r > 0.004) col = vec4(ink, 1.0);
	}
	col.a *= 1.0 - smoothstep(0.92, 1.0, t);
	return col;
}
