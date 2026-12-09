shader_type spatial;
render_mode unshaded, cull_back;
// Canicas de estilo plano con trama (halftone). `look` es la skin (rediseño dic 2026: todas
// menos Cuadros, que se queda igual). Las de vidrio dibujan su interior con paralaje.
// 0 Lisa · 1 Pastel · 2 Bola de billar · 3 Ojo de gato · 4 Gis · 5 Rayada
// 6 Cuadros · 7 Lunares · 8 Galaxia · 9 Remolino · 10 Bola ocho
// Canicas de verdad: 11 Agüita · 12 Perla · 13 Cebolla · 14 Mármol · 15 Lechosa · 16 Trebolito
// Como los Tazos: 17 Holográfica (foil arcoíris de las cartas) · 18 Metal (cromo de caricatura) · 19 Peluche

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


float fbm(vec3 p) { return vnoise(p) * 0.55 + vnoise(p * 2.07) * 0.30 + vnoise(p * 4.31) * 0.15; }

// Marco local alrededor de un eje (para dibujar "calcas" pegadas a la canica, que ruedan con ella)
vec2 decal(vec3 o, vec3 axis) {
	vec3 t1 = normalize(cross(axis, abs(axis.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	vec3 t2 = cross(axis, t1);
	return vec2(dot(o, t1), dot(o, t2));
}

// Estrellita redondeada de 5 picos: 1 dentro, 0 fuera (con orilla suave)
float star5(vec2 p, float r) {
	float a = atan(p.x, p.y);
	float k = 0.5 + 0.5 * cos(a * 5.0);
	float edge = r * (0.48 + 0.52 * k * k);
	return 1.0 - smoothstep(edge - 0.012, edge + 0.012, length(p));
}

// Anillo de tinta
float ring(vec2 p, float r, float w) {
	return 1.0 - smoothstep(w, w + 0.012, abs(length(p) - r));
}

// Aspas adentro del vidrio: nb láminas que salen del eje Y. Se corta el rayo de vista con cada
// lámina (paralaje de verdad, orillas limpias). xyz = color, w = 1 si pegó.
vec4 vanes3d(vec3 o, vec3 vo, float chord, float nb, float reach, vec3 c1, vec3 c2) {
	float best = 1e5;
	vec4 res = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		if (float(i) >= nb) { break; }
		float a = float(i) * 6.2831 / nb + 0.3;
		vec3 d = vec3(cos(a), 0.0, sin(a));
		vec3 nn = vec3(-sin(a), 0.0, cos(a));
		float den = dot(vo, nn);
		if (abs(den) < 0.0001) { continue; }
		float t = dot(o, nn) / den;
		if (t <= 0.0 || t >= chord || t >= best) { continue; }
		vec3 p = o - vo * t;
		float radial = dot(p, d);
		float lim = reach * (1.0 - p.y * p.y * 1.1);
		if (radial > 0.0 && radial < lim) {
			best = t;
			float e = smoothstep(lim - 0.14, lim - 0.02, radial);
			float shade_t = 1.0 - clamp(t / max(chord, 0.001), 0.0, 1.0) * 0.35;
			res = vec4(mix(c1, c2, e) * shade_t * (0.85 + 0.15 * abs(dot(nn, vo))), 1.0);
		}
	}
	return res;
}

// Destello de 4 picos
float glint(vec2 p, vec2 c, float s) {
	vec2 d = abs(p - c);
	float g = max(1.0 - (d.x + d.y * 7.0) / s, 0.0) + max(1.0 - (d.y + d.x * 7.0) / s, 0.0);
	return clamp(g, 0.0, 1.0);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec2 sp = n.xy;
	vec3 L = normalize(vec3(-0.45, 0.6, 0.65));
	float lam = dot(n, L);
	vec3 base = primary_color.rgb;
	vec3 sec = secondary_color.rgb;
	vec3 o = normalize(v_obj);
	mat3 mv = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	vec3 vo = normalize(transpose(mv) * VIEW);          // hacia la cámara, en espacio de la canica
	float chord = 2.0 * max(dot(o, vo), 0.0);          // largo del rayo por dentro
	vec3 cream = vec3(0.97, 0.95, 0.90);
	vec3 ink = vec3(0.07, 0.05, 0.11);
	vec3 albedo = base;
	bool glossy = true;
	bool glass = false;
	float rimlight = 0.0;
	float sparkle = 0.0;     // destellos animados (premium)

	if (look == 0) {
		// Lisa: degradado brilloso y luz de orilla del color secundario
		albedo = mix(base * 0.8, mix(base, vec3(1.0), 0.14), smoothstep(-0.7, 0.7, sp.y));
		rimlight = 1.0;
	} else if (look == 1) {
		// Pastel: mate con chispitas de colores
		vec3 pastel = mix(base, vec3(1.0), 0.22);
		vec3 q = o * 3.3;
		vec3 cell = floor(q);
		vec3 f = fract(q) - 0.5;
		float h = hash3(cell);
		float ang = h * 6.2831;
		vec2 r2 = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * f.xy;
		float spr = 1.0 - smoothstep(0.075, 0.1, length(vec2(max(abs(r2.x) - 0.2, 0.0), r2.y)));
		spr *= step(0.3, h) * (1.0 - smoothstep(0.25, 0.4, abs(f.z)));
		float pick = hash3(cell + 3.7);
		vec3 sc = pick < 0.33 ? sec : (pick < 0.66 ? vec3(1.0) : vec3(1.0, 0.55, 0.75));
		albedo = mix(pastel, sc, spr);
		float b = lam > 0.55 ? 1.0 : (lam > 0.1 ? 0.88 : 0.74);
		albedo *= b;
		glossy = false;
	} else if (look == 2 || look == 10) {
		// Bola de billar (2) / Bola ocho (10): círculo pegado a la bola, rueda con ella
		vec3 ax = normalize(vec3(0.36, 0.45, 0.82));
		vec3 axs = dot(o, ax) >= 0.0 ? ax : -ax;
		vec2 p = decal(o, axs);
		float d = length(p);
		float circle = 1.0 - smoothstep(0.40, 0.415, d);
		vec3 body = look == 2 ? base : mix(ink, base, 0.12);
		albedo = mix(body, cream, circle);
		albedo = mix(albedo, look == 2 ? ink : base, ring(p, 0.415, 0.018));
		if (look == 2) {
			albedo = mix(albedo, base, star5(p, 0.27));
		} else {
			// el 8: dos aros de tinta
			float e8 = max(ring(p - vec2(0.0, 0.085), 0.075, 0.026), ring(p + vec2(0.0, 0.095), 0.095, 0.028));
			albedo = mix(albedo, ink, e8 * circle);
		}
	} else if (look == 3 || look == 16) {
		// Ojo de gato (3) / Trebolito (16): vidrio con aspas de color ADENTRO
		glass = true;
		albedo = look == 3 ? mix(base, vec3(1.0), 0.55) * 0.9 : vec3(0.84, 0.93, 0.95);
		vec4 v;
		if (look == 3) {
			v = vanes3d(o, vo, chord, 4.0, 0.62, sec, vec3(1.0));
		} else {
			// Trebolito de verdad: 3 aspas delgadas (hélice) que salen del eje; translúcidas,
			// se ven unas detrás de otras. Eje inclinado para que en la miniatura se lean.
			vec3 ay = normalize(vec3(0.501, 0.745, 0.440));
			vec3 ax = normalize(cross(ay, vec3(0.0, 0.0, 1.0)));
			vec3 az = cross(ax, ay);
			mat3 fr = mat3(vec3(ax.x, ay.x, az.x), vec3(ax.y, ay.y, az.y), vec3(ax.z, ay.z, az.z));
			vec3 lo = fr * o;
			vec3 lv = fr * vo;
			// las 3 intersecciones, ordenadas de atrás hacia adelante
			float ts[3];
			vec3 cs[3];
			float as_[3];
			for (int i = 0; i < 3; i++) {
				ts[i] = -1.0;
				as_[i] = 0.0;
				cs[i] = vec3(0.0);
				float ang = float(i) * 2.0944 + 0.4;
				vec3 d = vec3(cos(ang), 0.0, sin(ang));
				vec3 nn = vec3(-sin(ang), 0.0, cos(ang));
				float den = dot(lv, nn);
				if (abs(den) < 0.0001) { continue; }
				float t = dot(lo, nn) / den;
				if (t <= 0.0 || t >= chord) { continue; }
				vec3 p = lo - lv * t;
				float radial = dot(p, d);
				float lim = 0.64 * (1.0 - p.y * p.y * 1.1);
				if (radial > 0.02 && radial < lim) {
					float e = smoothstep(lim - 0.12, lim - 0.02, radial);
					ts[i] = t;
					as_[i] = 0.78;
					// cada aspa con su tono (como las de verdad) y orilla clarita
					vec3 bc = i == 0 ? base : (i == 1 ? sec : mix(base, vec3(1.0), 0.45));
					cs[i] = mix(bc, vec3(1.0), e * 0.55) * (0.78 + 0.22 * abs(den));
				}
			}
			vec3 acc = albedo;
			for (int pass = 0; pass < 3; pass++) {
				// pinta primero la más lejana
				int far_i = -1;
				float far_t = -1.0;
				for (int i = 0; i < 3; i++) {
					if (ts[i] > far_t) { far_t = ts[i]; far_i = i; }
				}
				if (far_i < 0) { break; }
				acc = mix(acc, cs[far_i], as_[far_i]);
				ts[far_i] = -1.0;
			}
			v = vec4(acc, 1.0);
		}
		albedo = mix(albedo, v.rgb, v.a * 0.95);
	} else if (look == 4) {
		// Gis: grano gordito y rayones de gis de colores
		albedo = base * (0.86 + 0.16 * hash(floor(sp * 34.0)));
		float s = abs(fract(dot(o, normalize(vec3(1.0, 0.45, 0.2))) * 4.0 + fbm(o * 3.0) * 0.7) - 0.5);
		float chalk = (1.0 - smoothstep(0.05, 0.11, s)) * step(0.4, vnoise(o * 22.0));
		float pick = step(0.5, vnoise(o * 2.0));
		albedo = mix(albedo, mix(cream, sec, pick), chalk * 0.9);
		glossy = false;
	} else if (look == 5) {
		// Rayada: franja con orillas de tinta y círculo con estrella
		float band = 1.0 - smoothstep(0.40, 0.42, abs(o.y));
		albedo = mix(cream, base, band);
		albedo = mix(albedo, ink, 1.0 - smoothstep(0.012, 0.026, abs(abs(o.y) - 0.41)));
		vec3 ax = o.x >= 0.0 ? vec3(1.0, 0.0, 0.0) : vec3(-1.0, 0.0, 0.0);
		vec2 p = decal(o, ax);
		float circle = 1.0 - smoothstep(0.28, 0.295, length(p));
		albedo = mix(albedo, cream, circle);
		albedo = mix(albedo, ink, ring(p, 0.295, 0.014));
		albedo = mix(albedo, base, star5(p, 0.19));
	} else if (look == 6) {
		float c = sin(o.x * 7.0) * sin(o.y * 7.0) * sin(o.z * 7.0);
		albedo = mix(base, sec, step(0.0, c));
	} else if (look == 7) {
		// Lunares: grandes y chicos, con contorno de tinta y brillito
		albedo = base;
		for (int layer = 0; layer < 2; layer++) {
			float sc = layer == 0 ? 2.6 : 5.2;
			vec3 q = o * sc + float(layer) * 0.37;
			vec3 cell = floor(q);
			vec3 f = fract(q) - 0.5;
			float r = layer == 0 ? 0.27 : 0.22;
			float d = length(f);
			float on = step(layer == 0 ? 0.3 : 0.55, hash3(cell + float(layer) * 9.1));
			float dotm = (1.0 - smoothstep(r - 0.02, r, d)) * on;
			vec3 dc = layer == 0 ? sec : cream;
			albedo = mix(albedo, ink, (1.0 - smoothstep(r, r + 0.035, d)) * on);
			albedo = mix(albedo, dc, dotm);
			albedo = mix(albedo, vec3(1.0), (1.0 - smoothstep(0.04, 0.07, length(f.xy - vec2(-0.09, 0.09)))) * dotm * 0.8);
		}
	} else if (look == 8) {
		// Galaxia: nebulosa que se mueve y estrellas que titilan
		float tt = TIME * 0.06;
		float sw = atan(o.z, o.x) + o.y * 1.5 + tt;
		vec3 q = vec3(cos(sw), o.y * 1.6, sin(sw)) * 1.6;
		float n1 = fbm(q * 1.4 + vec3(tt * 2.0));
		float n2 = fbm(q * 2.3 - vec3(tt * 1.5) + 5.0);
		albedo = vec3(0.04, 0.02, 0.10);
		albedo += base * pow(smoothstep(0.35, 0.8, n1), 1.5) * 1.1;
		albedo += sec * pow(smoothstep(0.45, 0.85, n2), 2.0) * 0.9;
		albedo += vec3(0.8, 0.25, 0.9) * pow(smoothstep(0.55, 0.9, n1 * n2 * 1.8), 2.0) * 0.6;
		vec3 sq = o * 11.0;
		float sh = hash3(floor(sq));
		float tw = 0.45 + 0.55 * sin(TIME * 3.0 + sh * 40.0);
		float st = (1.0 - smoothstep(0.06, 0.13, length(fract(sq) - 0.5))) * step(0.84, sh);
		albedo = mix(albedo, vec3(1.0), st * tw);
		sparkle = 0.8;
	} else if (look == 9) {
		// Remolino: caramelo de 3 colores con líneas de tinta, gira despacito
		float a = atan(o.z, o.x) * 2.0 + o.y * 5.0 + TIME * 0.35;
		float k = fract(a / 6.2831 * 1.5);
		albedo = k < 0.333 ? base : (k < 0.666 ? cream : sec);
		float e = min(min(abs(k), abs(k - 0.333)), min(abs(k - 0.666), abs(k - 1.0)));
		albedo = mix(albedo, ink, 1.0 - smoothstep(0.006, 0.014, e));
	} else if (look == 11) {
		// Agüita: vidrio con burbujitas que suben (adentro) y luz que lo atraviesa
		glass = true;
		float caustic = smoothstep(-0.35, 0.5, -lam) * (1.0 - smoothstep(0.8, 0.97, length(sp)));
		albedo = mix(mix(base, vec3(0.65, 0.88, 0.95), 0.35) * 0.8, mix(base, vec3(1.0), 0.65), caustic);
		for (int k = 0; k < 3; k++) {
			float t = 0.2 + float(k) * 0.28;
			vec3 p = o - vo * chord * t + vec3(0.0, -TIME * (0.12 + float(k) * 0.04), 0.0);
			vec3 q = p * 3.2 + float(k) * 1.7;
			vec3 cell = floor(q);
			float h = hash3(cell);
			float d = length(fract(q) - 0.5 - (vec3(hash3(cell + 1.0), 0.0, hash3(cell + 2.0)) - 0.5) * 0.4);
			float r = 0.07 + h * 0.06;
			float bub = step(0.5, h) * (1.0 - smoothstep(0.014, 0.032, abs(d - r)));
			albedo = mix(albedo, vec3(1.0), bub * (0.95 - t * 0.5));
		}
	} else if (look == 12) {
		// Perla: nacar que brilla de colores según la vuelta y con un brillo que pasa
		float f = 1.0 - max(n.z, 0.0);
		float hue = f * 1.3 + dot(sp, vec2(0.6, 0.8)) * 0.6 + o.y * 0.4 + TIME * 0.08;
		vec3 iri = 0.5 + 0.5 * cos(6.2831 * (hue + vec3(0.0, 0.33, 0.67)));
		albedo = mix(vec3(0.97, 0.94, 0.90), iri, 0.28 + 0.3 * f);
		albedo = mix(albedo, base, 0.2);
		float sweep = 1.0 - smoothstep(0.0, 0.18, abs(dot(sp, vec2(0.7, -0.7)) - (fract(TIME * 0.2) * 3.0 - 1.5)));
		albedo = mix(albedo, vec3(1.0), sweep * 0.45);
	} else if (look == 13) {
		// Cebolla: listones de colores torcidos adentro del vidrio, con orilla de tinta
		glass = true;
		albedo = mix(base, vec3(1.0), 0.6) * 0.85;
		for (int k = 0; k < 4; k++) {
			float t = 0.08 + float(k) * 0.12;
			vec3 p = o - vo * chord * t;
			float a = atan(p.z, p.x) * 3.0 + p.y * 4.0 + fbm(p * 2.5) * 1.6;
			float k6 = fract(a / 6.2831 * 2.0);
			float on = step(0.12, k6) * (1.0 - step(0.88, k6));
			float stripe = fract(k6 * 4.0);
			if (on > 0.5 && stripe > 0.12) {
				int idx = int(floor(k6 * 4.0));
				vec3 c = idx == 0 ? base : (idx == 1 ? cream : (idx == 2 ? sec : mix(base, ink, 0.4)));
				albedo = c * (1.0 - t * 0.6);
				break;
			}
		}
	} else if (look == 14) {
		// Mármol: piedra con vetas oscuras y vetas de ORO que destellan
		float v = vnoise(o * 2.2) * 0.7 + vnoise(o * 5.0) * 0.3;
		float v2 = vnoise(o * 1.8 + 7.0) * 0.75 + vnoise(o * 4.0 + 3.0) * 0.25;
		albedo = mix(vec3(0.96, 0.95, 0.93), base, 0.16 + 0.12 * vnoise(o * 3.0));
		albedo = mix(albedo, mix(base, ink, 0.3), (1.0 - smoothstep(0.006, 0.02, abs(v - 0.5))) * 0.8);
		float gold = 1.0 - smoothstep(0.018, 0.04, abs(v2 - 0.5));
		float gl = 0.7 + 0.6 * pow(max(sin(TIME * 2.2 + o.x * 9.0 + o.y * 6.0), 0.0), 8.0);
		albedo = mix(albedo, vec3(1.0, 0.80, 0.30) * gl, gold);
		sparkle = 0.5;
	} else if (look == 15) {
		// Lechosa: blanca como leche con flamas de color difuminadas
		float f1 = fbm(o * 2.2 + vec3(0.0, o.y * 2.0, 0.0));
		float f2 = fbm(o * 2.6 + 11.0);
		albedo = vec3(0.97, 0.96, 0.93);
		albedo = mix(albedo, base, smoothstep(0.5, 0.6, f1));
		albedo = mix(albedo, sec, smoothstep(0.56, 0.64, f2) * 0.9);
		albedo = mix(albedo, mix(base, vec3(1.0), 0.6), (1.0 - max(n.z, 0.0)) * 0.25);
	} else if (look == 17) {
		// Holográfica: foil arcoíris como el de las cartas (bandas que se mueven + barrido de brillo)
		float x = dot(o, vec3(0.62, 0.5, 0.3)) * 1.1 + (n.x + n.y) * 0.45 + TIME * 0.18;
		vec3 rb = 0.5 + 0.5 * cos(6.2831 * (x * 1.4 + vec3(0.0, 0.33, 0.67)));
		float sweep = 0.5 + 0.5 * sin((sp.x - sp.y) * 6.0 - TIME * 2.2);
		vec3 foil = mix(mix(base, vec3(1.0), 0.2), rb, 0.3 + 0.22 * sweep * sweep);
		// granito de foil que titila
		vec3 gq = o * 26.0;
		float gh = hash3(floor(gq));
		float tw = pow(max(sin(TIME * 3.0 + gh * 30.0), 0.0), 6.0);
		foil = mix(foil, vec3(1.0), step(0.86, gh) * tw * 0.8);
		albedo = foil + vec3(1.0) * pow(sweep, 10.0) * 0.25;
		sparkle = 0.8;
	} else if (look == 18) {
		// Metálica: cromo de caricatura con un reflejo que barre y destellos
		vec3 r = reflect(vec3(0.0, 0.0, -1.0), n);
		float y = r.y;
		vec3 sky = mix(vec3(1.0, 1.0, 1.0), base * 0.45 + 0.55, smoothstep(0.08, 0.9, y));
		vec3 ground = mix(base * 0.35, vec3(0.42, 0.34, 0.30), 0.5) * (0.8 + 0.3 * smoothstep(-1.0, -0.1, y));
		albedo = y > 0.08 ? sky : (y > -0.08 ? ink : ground);
		float sweep = 1.0 - smoothstep(0.0, 0.12, abs(dot(sp, vec2(0.7, 0.7)) - (fract(TIME * 0.25) * 3.2 - 1.6)));
		albedo = mix(albedo, vec3(1.0), sweep * step(0.08, y) * 0.7);
		sparkle = 1.0;
	} else if (look == 19) {
		// Peluche: pelito, costura de pelota con puntadas
		glossy = false;
		vec3 pastel = mix(base, vec3(1.0, 0.96, 0.94), 0.3);
		float fur = vnoise(o * 38.0 + vec3(o.y * 6.0)) * 0.6 + vnoise(o * 90.0) * 0.4;
		albedo = pastel * (0.78 + 0.34 * fur);
		float phi = atan(o.z, o.x);
		float seam = o.y - 0.42 * sin(2.0 * phi);
		float groove = 1.0 - smoothstep(0.03, 0.06, abs(seam));
		albedo = mix(albedo, pastel * 0.55, groove);
		float stitch = (1.0 - smoothstep(0.06, 0.09, abs(fract(phi * 7.0) - 0.5))) * (1.0 - smoothstep(0.08, 0.12, abs(seam)));
		albedo = mix(albedo, mix(sec, vec3(1.0), 0.3), stitch);
	}

	vec3 col = (look == 1) ? albedo : shade(albedo, lam, FRAGCOORD.xy);
	if (look == 17) {
		col = mix(col, albedo, 0.5);  // el foil se ve aunque esté en sombra
	}
	if (look == 8 || look == 12) {
		col = mix(col, albedo, 0.45);  // la nebulosa y el nácar no se apagan tanto
	}
	if (glass) {
		// vidrio: la sombra pesa menos, orilla clarita y un segundo brillo
		col = mix(col, albedo, 0.5);
		col = mix(col, vec3(1.0), smoothstep(0.82, 0.96, length(sp)) * 0.35);
		float h2 = length((sp - vec2(0.30, -0.38)) * vec2(1.0, 1.6));
		col = mix(col, vec3(1.0), (1.0 - smoothstep(0.06, 0.08, h2)) * 0.7);
	}
	if (rimlight > 0.0) {
		float rl = smoothstep(0.6, 0.88, length(sp)) * smoothstep(0.15, -0.45, lam);
		col = mix(col, mix(sec, vec3(1.0), 0.2), rl * 0.85 * rimlight);
	}
	if (glossy) {
		float hd = length((sp - vec2(-0.36, 0.42)) * vec2(1.0, 1.35));
		col = mix(col, vec3(1.0), 1.0 - smoothstep(0.11, 0.13, hd));
		// arco de luz en la orilla (pulido)
		float arc = (1.0 - smoothstep(0.012, 0.026, abs(length(sp) - 0.8))) * smoothstep(0.25, 0.65, (sp.y - sp.x) * 0.7071);
		col = mix(col, vec3(1.0), arc * 0.75);
	}
	if (sparkle > 0.0) {
		// destellos que aparecen y se apagan sobre la canica
		float g = 0.0;
		for (int k = 0; k < 3; k++) {
			float ph = TIME * 0.9 + float(k) * 2.1;
			float cyc = floor(ph);
			vec2 c = vec2(hash(vec2(cyc, float(k))) - 0.5, hash(vec2(float(k), cyc + 3.0)) - 0.5) * 1.1;
			float life = sin(fract(ph) * 3.14159);
			g = max(g, glint(sp, c, 0.16 * life) * life * step(length(c), 0.75));
		}
		col = mix(col, vec3(1.0), g * sparkle);
	}
	float rim = smoothstep(0.86, 0.97, length(sp));
	if (look == 19) {
		// peluche: la orilla se ve esponjosa y clara en vez de oscura
		float fz = vnoise(o * 60.0);
		col = mix(col, mix(albedo, vec3(1.0), 0.45), smoothstep(0.78, 0.95, length(sp) + fz * 0.08));
	} else if (!glass) {
		col = mix(col, albedo * 0.35, rim);
	}
	col = mix(col, vec3(1.0), flash_amount);
	ALBEDO = col;
}
