shader_type spatial;
render_mode unshaded, cull_back;
// Canicas de estilo plano con trama (halftone). `look` es la skin (rediseño dic 2026: todas
// menos Cuadros, que se queda igual). Las de vidrio dibujan su interior con paralaje.
// 0 Lisa · 1 Pastel · 2 Bola de billar · 3 Ojo de gato · 4 Gis · 5 Rayada
// 6 Cuadros · 7 Lunares · 8 Galaxia · 9 Remolino · 10 Bola ocho
// Canicas de verdad: 11 Agüita · 12 Perla · 13 Cebolla · 14 Mármol · 15 Lechosa · 16 Trebolito
// Como los Tazos: 17 Holográfica (foil arcoíris de las cartas) · 18 Metal (cromo de caricatura) · 19 Peluche
// De artista: 20 BABYXXITA MOR · 21 Omakase (logo adentro, siempre de frente)
// Animadas (líquido de caricatura, 0.9.13): 23 Jarabe · 24 Fresas con crema · 25 Mango con chile
// 26 Lumbre · 27 Pecera · 28 Fuego fatuo · 29 Ojotes · 30 Planeta ojo

uniform int look = 0;
uniform vec4 primary_color : source_color = vec4(0.90, 0.25, 0.25, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 0.85, 0.40, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform bool eyes_3d = false;   // OJOTES con ojos de bulto (MarbleDeco): aquí solo se pinta la cuenca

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

float fbm2(vec3 p) { return vnoise(p) * 0.7 + vnoise(p * 2.03) * 0.3; }

// Líquido que se revuelve solo (domain warp que avanza con el tiempo)
vec3 flow3(vec3 p, float t) {
	return p + vec3(fbm(p * 1.7 + vec3(0.0, t, 0.0)), fbm(p * 1.7 + vec3(5.2, 1.3 - t * 0.7, 2.1)),
		fbm(p * 1.7 + vec3(2.7, 8.1, t * 0.5))) * 0.9 - 0.45;
}

// Pececito de caricatura en coordenadas (x a lo largo, y alto). 0 nada, 1 cuerpo, 2 ojo
float fish(vec2 q, float sz) {
	vec2 b = q / sz;
	float body = length(b * vec2(1.0, 1.9));
	vec2 tq = b - vec2(-1.05, 0.0);
	float tail = step(0.0, -tq.x) * step(abs(tq.y), -tq.x * 0.9 + 0.05) * step(-0.55, tq.x);
	float eye = step(length(b - vec2(0.45, 0.1)), 0.13);
	if (eye > 0.5 && body < 1.0) return 2.0;
	return max(step(body, 1.0), tail);
}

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

// ---------- Skins de artista (20 BABYXXITA MOR · 21 Omakase) ----------
// El logo flota adentro del vidrio y SIEMPRE ve a la cámara (coordenadas de pantalla);
// el fondo rueda con la canica.

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float sd_seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// La X de BABYXXITA MOR en 3D: dos anillos ovalados de cromo verde (abiertos y afilados en una
// punta), inclinados como órbitas. Se traza con rayos adentro del vidrio.
float x_ring(vec3 p, float ang, float tilt) {
	p.xy = rot2(p.xy, -ang);
	p.yz = rot2(p.yz, -tilt);
	vec2 ab = vec2(0.72, 0.26);
	float k0 = length(p.xy / ab);
	float k1 = length(p.xy / (ab * ab));
	float d2 = k0 * (k0 - 1.0) / max(k1, 0.0001);
	float th = atan(p.y / ab.y, p.x / ab.x);
	float g = abs(mod(th + 1.88 + 3.14159, 6.28318) - 3.14159);
	float w = 0.10 * smoothstep(0.15, 1.4, g) * (0.40 + 0.60 * abs(sin(th)));
	return length(vec2(d2, p.z)) - w;
}

float x_sdf(vec3 p) {
	// se balancea para que se note que es 3D
	p.xz = rot2(p.xz, 0.45 * sin(TIME * 0.7));
	p.yz = rot2(p.yz, 0.15 * sin(TIME * 0.5));
	return min(x_ring(p, 0.7854, 0.55), x_ring(p, -0.7854, -0.55));
}

vec4 x_logo3d(vec3 ro, vec3 rd, float tmax) {
	float t = 0.0;
	float hit = -1.0;
	for (int i = 0; i < 56; i++) {
		float d = x_sdf(ro + rd * t);
		if (d < 0.002) { hit = t; break; }
		t += d * 0.8;
		if (t > tmax) { break; }
	}
	if (hit < 0.0) { return vec4(0.0); }
	vec3 p = ro + rd * hit;
	vec2 e = vec2(0.003, -0.003);
	vec3 nn = normalize(e.xyy * x_sdf(p + e.xyy) + e.yyx * x_sdf(p + e.yyx) + e.yxy * x_sdf(p + e.yxy) + e.xxx * x_sdf(p + e.xxx));
	// cromo de cómic: el reflejo se parte en bandas (cielo verde claro, horizonte blanco, suelo oscuro)
	vec3 r = reflect(rd, nn);
	float y = r.y * 0.8 + (fbm(r * 1.3 + p * 1.1 + vec3(TIME * 0.15)) - 0.5) * 1.3;
	vec3 c = y > 0.50 ? vec3(0.60, 1.0, 0.48) : (y > 0.30 ? vec3(0.97, 1.0, 0.95) : (y > 0.04 ? vec3(0.08, 0.68, 0.14) : (y > -0.10 ? vec3(0.50, 0.96, 0.40) : mix(vec3(0.0, 0.16, 0.03), vec3(0.02, 0.40, 0.08), smoothstep(-1.0, -0.25, y)))));
	float spec = pow(max(dot(r, normalize(vec3(-0.5, 0.6, 0.6))), 0.0), 40.0);
	c = mix(c, vec3(1.0), step(0.5, spec));
	float edge = 1.0 - abs(dot(nn, rd));
	c = mix(c, vec3(0.0, 0.12, 0.02), smoothstep(0.58, 0.74, edge));   // contorno de cómic
	return vec4(c, 1.0);
}

// Un tentáculo enrollado (espiral logarítmica): grueso en la base, afilado en la punta y con
// ventosas por dentro. rgb + alfa.
vec4 tentacle(vec2 p, float spin) {
	float k = 0.20;
	float r = max(length(p), 0.0001);
	float a = atan(p.y, p.x) + spin;
	float n = floor((log(r / 0.1) / k - a) / 6.2831 + 0.5);
	float th = a + 6.2831 * n;
	float rs = 0.1 * exp(k * th);
	float w = min(0.40 * rs, 0.30);
	float u = (r - rs) / w;   // -1 adentro de la curva, 1 afuera
	float on = (1.0 - smoothstep(0.93, 1.0, abs(u))) * smoothstep(0.03, 0.055, rs);
	if (on <= 0.0) { return vec4(0.0); }
	float cyl = sqrt(max(1.0 - u * u, 0.0));
	// lomo rojizo, panza rosa clarita (como el pulpo)
	vec3 col = mix(vec3(1.0, 0.80, 0.76), vec3(0.84, 0.30, 0.36), smoothstep(-0.2, 0.6, u));
	col *= 0.60 + 0.40 * cyl;
	col *= 0.93 + 0.12 * vnoise(vec3(p * 40.0, 0.0));
	col = mix(col, vec3(1.0, 0.94, 0.94), (1.0 - smoothstep(0.05, 0.12, abs(u - 0.38))) * 0.6);
	// ventosas en fila por el lado de adentro (crecen con el tentáculo)
	float dth = 0.42;
	float cx = (fract(th / dth) - 0.5) * dth * 1.02;
	float cy = (r - rs) / rs + 0.17;
	float d = length(vec2(cx, cy));
	float R = 0.12;
	vec3 sk = mix(vec3(1.0, 0.90, 0.88), vec3(0.88, 0.50, 0.52), smoothstep(R * 0.4, R * 0.9, d));
	sk = mix(sk, vec3(0.50, 0.12, 0.18), 1.0 - smoothstep(R * 0.22, R * 0.32, d));
	sk = mix(sk, vec3(1.0), (1.0 - smoothstep(0.02, 0.035, length(vec2(cx, cy) - vec2(-0.04, 0.05)))) * 0.7);
	col = mix(col, vec3(0.50, 0.12, 0.18), 1.0 - smoothstep(R, R + 0.03, d));
	col = mix(col, sk, 1.0 - smoothstep(R - 0.02, R, d));
	col = mix(col, vec3(0.30, 0.04, 0.09), smoothstep(0.80, 0.93, abs(u)));   // contorno
	return vec4(col, on);
}

// Pared de atrás de Omakase: carne oscura y 4 tentáculos que se enroscan y se desenroscan
vec3 tentacles(vec3 p) {
	vec3 col = mix(vec3(0.20, 0.03, 0.06), vec3(0.42, 0.08, 0.14), fbm(p * 3.0));
	for (int i = 0; i < 4; i++) {
		vec3 ax = normalize(i == 0 ? vec3(1.0, 1.0, 1.0) : (i == 1 ? vec3(1.0, -1.0, -1.0) : (i == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(-1.0, -1.0, 1.0))));
		float f = dot(p, ax);
		if (f < 0.0) { continue; }
		vec2 q = decal(p, ax) * 1.1;
		if (i == 1 || i == 3) { q.x = -q.x; }
		float spin = 0.7 * sin(TIME * 0.5 + float(i) * 1.7) + float(i) * 1.7;
		vec4 t = tentacle(q, spin);
		col = mix(col, t.rgb, t.a * smoothstep(0.0, 0.3, f));
	}
	return col;
}

// Símbolo de Omakase  >|<
float omk_sdf(vec2 p) {
	float d = sd_seg(p, vec2(0.0, 0.64), vec2(0.0, -0.56)) - 0.095;
	vec2 q = vec2(abs(p.x), p.y);
	d = min(d, sd_seg(q, vec2(0.64, 0.34), vec2(0.20, -0.02)) - 0.085);
	d = min(d, sd_seg(q, vec2(0.20, -0.02), vec2(0.62, -0.38)) - 0.085);
	// chorreado (escurre despacito)
	float t = TIME;
	d = smin(d, sd_seg(p, vec2(0.02, -0.56), vec2(0.02, -0.70 - 0.04 * sin(t * 0.7))) - 0.035, 0.05);
	d = min(d, length(p - vec2(0.02, -0.72 - 0.04 * sin(t * 0.7))) - 0.045);
	d = smin(d, sd_seg(p, vec2(-0.52, -0.30), vec2(-0.52, -0.40 - 0.03 * sin(t * 0.9 + 1.0))) - 0.03, 0.05);
	d = min(d, length(p - vec2(-0.52, -0.42 - 0.03 * sin(t * 0.9 + 1.0))) - 0.038);
	d = smin(d, sd_seg(p, vec2(0.56, -0.34), vec2(0.56, -0.50 - 0.05 * sin(t * 0.5 + 2.0))) - 0.028, 0.05);
	d = min(d, length(p - vec2(0.56, -0.52 - 0.05 * sin(t * 0.5 + 2.0))) - 0.036);
	d = smin(d, sd_seg(p, vec2(-0.22, -0.04), vec2(-0.22, -0.12 - 0.02 * sin(t * 1.1))) - 0.025, 0.04);
	return d;
}

vec4 omk_logo(vec2 p) {
	float d = omk_sdf(p);
	float a = 1.0 - smoothstep(-0.006, 0.006, d);
	vec3 c = vec3(0.04, 0.03, 0.05);
	// ventosas grabadas en lo negro, como en la portada
	vec2 q = p * 8.5;
	vec2 cell = floor(q);
	vec2 f = fract(q) - 0.5;
	float h = hash(cell + 2.0);
	float rad = 0.26 + 0.10 * h;
	float on = step(0.30, h) * (1.0 - smoothstep(-0.08, -0.03, d));
	float dd = length(f);
	float ringm = 1.0 - smoothstep(0.03, 0.06, abs(dd - rad));
	float lit = smoothstep(-0.2, 0.6, dot(normalize(f + 0.0001), vec2(-0.7, 0.7)));
	c = mix(c, vec3(0.34, 0.31, 0.38), ringm * on * (0.35 + 0.65 * lit));
	c = mix(c, vec3(0.0), (1.0 - smoothstep(rad * 0.55, rad * 0.7, dd)) * on);
	c = mix(c, vec3(0.22, 0.20, 0.25), (1.0 - smoothstep(0.04, 0.07, dd)) * on);
	// bisel brilloso: orilla de arriba a la izquierda y un reflejo que pasa
	float bev = step(0.0, omk_sdf(p + vec2(-0.025, 0.025))) * a;
	c = mix(c, vec3(0.92, 0.90, 0.96), bev * 0.85);
	float sweep = 1.0 - smoothstep(0.0, 0.05, abs(dot(p, vec2(0.7, 0.7)) - (fract(TIME * 0.18) * 3.0 - 1.5)));
	c = mix(c, vec3(1.0), sweep * a * 0.35);
	return vec4(c, a);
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
	vec4 logo = vec4(0.0);   // logo de las skins de artista (rgb, alfa)
	float logo_shade = 0.4;  // cuánto le pega la sombra al logo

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
	} else if (look == 22) {
		// Mosca: dálmata. Blanca con manchas negras chuecas de varios tamaños (no círculos perfectos)
		albedo = mix(cream, vec3(1.0), 0.35);
		for (int layer = 0; layer < 2; layer++) {
			float sc = layer == 0 ? 2.2 : 4.6;
			vec3 q = o * sc + float(layer) * 1.73;
			vec3 cell = floor(q);
			vec3 f = fract(q) - 0.5;
			vec3 jit = vec3(hash3(cell + 1.3), hash3(cell + 2.9), hash3(cell + 4.1)) - 0.5;
			float r = (layer == 0 ? 0.26 : 0.17) * (0.7 + 0.6 * hash3(cell + 7.7));
			float d = length(f - jit * 0.35) + (vnoise(o * 11.0 + float(layer) * 3.0) - 0.5) * 0.16;
			float on = step(layer == 0 ? 0.35 : 0.4, hash3(cell + float(layer) * 5.3));
			albedo = mix(albedo, ink, (1.0 - smoothstep(r - 0.015, r + 0.015, d)) * on);
		}
	} else if (look == 23) {
		// Jarabe: líquido espeso de 3 tonos que se revuelve, con burbujitas blancas
		float tt = TIME * 0.22;
		float v = fbm2(flow3(o * 0.9, tt) * 1.5 + vec3(0.0, tt * 0.6, 0.0));
		vec3 dk = base * 0.38 + vec3(0.05, 0.0, 0.06);
		vec3 lt = mix(base, vec3(1.0), 0.6);
		albedo = v < 0.44 ? dk : (v < 0.57 ? base * 0.82 : lt);
		albedo = mix(albedo, ink, (1.0 - smoothstep(0.006, 0.013, abs(v - 0.44))) * 0.6);
		vec3 q = flow3(o * 1.2, tt * 0.5) * 6.0;
		vec3 cell = floor(q);
		vec3 f = fract(q) - 0.5;
		float hb = hash3(cell);
		float br = mix(0.08, 0.2, hash3(cell + 2.0));
		float bub = (1.0 - smoothstep(br - 0.03, br, length(f))) * step(0.62, hb);
		albedo = mix(albedo, vec3(1.0), bub * step(0.44, v));
	} else if (look == 24) {
		// Fresas con crema: crema blanca y manchas del color que se mueven como gotas, con huequitos
		float tt = TIME * 0.35;
		float v = fbm2(flow3(o * 1.0, tt) * 1.9);
		albedo = v > 0.5 ? cream : base;
		albedo = mix(albedo, base * 0.3 + ink * 0.4, step(v, 0.29));
		albedo = mix(albedo, mix(base, vec3(1.0), 0.35), (1.0 - smoothstep(0.0, 0.025, abs(v - 0.5))) * 0.0);
	} else if (look == 25) {
		// Mango con chile: pinceladas que dan vueltas (durazno, color, color oscuro) con degradado
		float ang = atan(o.z, o.x) / 6.2831;
		float w = fbm(o * 2.6 + vec3(0.0, TIME * 0.15, 0.0));
		float st = fract(ang * 2.0 + o.y * 0.8 + w * 0.4 - TIME * 0.25);
		vec3 peach = mix(mix(sec, cream, 0.55), vec3(1.0, 0.82, 0.7), 0.35);
		vec3 deep = base * 0.55 + vec3(0.05, 0.0, 0.05);
		vec3 grad = mix(base, deep, smoothstep(-0.8, 0.9, o.y));
		albedo = st < 0.42 ? peach : (st < 0.8 ? grad : deep);
		// rayitas de pincel en la parte clara
		float streak = step(0.93, vnoise(vec3(st * 40.0, o.y * 3.0, 1.0))) * step(st, 0.42);
		albedo = mix(albedo, base, streak * 0.8);
	} else if (look == 26) {
		// Lumbre: fuego por dentro que siempre sube (usa "arriba" del mundo, no de la canica)
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float v = fbm2(vec3(nw.x * 1.8, nw.y * 1.6 - TIME * 1.1, nw.z * 1.8) + fbm2(nw * 2.0 + TIME * 0.3) * 0.7);
		v += (0.25 - nw.y * 0.3) * 0.6 + sp.y * 0.15;
		// fuego del color del jugador: base -> secundario -> casi blanco
		vec3 c0 = base * 0.55 + vec3(0.04, 0.0, 0.02);
		vec3 c1 = base;
		vec3 c2 = mix(base, sec, 0.75);
		vec3 c3 = mix(sec, vec3(1.0, 0.98, 0.85), 0.65);
		albedo = v < 0.52 ? c0 : (v < 0.64 ? c1 : (v < 0.76 ? c2 : c3));
		rimlight = 1.0;
	} else if (look == 27) {
		// Pecera: agua que se queda a nivel aunque ruede, con olitas y pececitos nadando
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float ph = atan(nw.z, nw.x);
		float lvl = 0.62 + sin(ph * 3.0 + TIME * 2.0) * 0.07 + sin(ph * 5.0 - TIME * 1.3) * 0.03;
		vec3 water = mix(vec3(0.62, 0.95, 0.86), base, 0.25);
		vec3 surf = mix(vec3(0.16, 0.55, 0.64), base, 0.3);
		if (nw.y > lvl) {
			albedo = surf;
			// pececitos vistos desde arriba, nadando en círculo bajo la superficie
			for (int k = 0; k < 3; k++) {
				float fk = float(k);
				float sgn = k == 1 ? -1.0 : 1.0;
				float fa = TIME * (0.6 + fk * 0.15) * sgn + fk * 2.1;
				float fr = 0.18 + fk * 0.11;
				vec2 c = vec2(cos(fa), sin(fa)) * fr;
				vec2 tg = vec2(-sin(fa), cos(fa)) * sgn;
				vec2 d = nw.xz - c;
				vec2 fq = vec2(dot(d, tg), dot(d, vec2(-tg.y, tg.x)));
				float fsh = fish(fq, 0.11);
				vec3 fc = k == 1 ? mix(sec, vec3(1.0, 0.5, 0.3), 0.5) : vec3(1.0, 0.55, 0.35);
				albedo = fsh > 1.5 ? ink : mix(albedo, mix(fc, surf, 0.25), step(0.5, fsh));
			}
			// reflejos de la superficie (manchitas crema que se mueven)
			vec2 sq = nw.xz * 5.0 + vec2(TIME * 0.4, -TIME * 0.25);
			float cau = vnoise(vec3(sq, TIME * 0.3));
			albedo = mix(albedo, vec3(1.0, 0.95, 0.75), step(0.72, cau));
		} else {
			albedo = water;
			for (int k = 0; k < 3; k++) {
				float fk = float(k);
				float sgn = k == 1 ? -1.0 : 1.0;
				float fp = TIME * (0.5 + fk * 0.13) * sgn + fk * 2.1;
				float fy = 0.05 + fk * 0.17 + sin(TIME * 0.9 + fk) * 0.05;
				vec2 fq = vec2(mod(ph - fp + 3.14159, 6.2831) - 3.14159, nw.y - fy);
				fq.x *= sgn;
				float fsh = fish(fq, 0.24);
				vec3 fc = k == 1 ? mix(sec, vec3(1.0, 0.5, 0.3), 0.5) : vec3(1.0, 0.55, 0.35);
				albedo = fsh > 1.5 ? ink : mix(albedo, fc, step(0.5, fsh));
			}
			// burbujitas que suben
			vec3 bq = vec3(ph * 2.0, nw.y * 4.0 - TIME * 0.8, 0.0);
			vec3 bc = floor(bq);
			float bb = (1.0 - smoothstep(0.12, 0.16, length(fract(bq.xy) - 0.5))) * step(0.82, hash3(bc));
			albedo = mix(albedo, vec3(1.0), bb * 0.8);
		}
		albedo = mix(albedo, ink, 1.0 - smoothstep(0.008, 0.02, abs(nw.y - lvl)));
		glass = true;
	} else if (look == 28) {
		// Fuego fatuo: bola de color con una flama que le da vueltas y un brillo en media luna
		float r = length(sp);
		float a = atan(sp.y, sp.x) / 6.2831;
		float sw = fract(a - TIME * 0.45 + r * 0.35 + fbm(o * 2.0) * 0.12);
		vec3 deep = mix(sec, ink, 0.3);
		albedo = mix(base, vec3(1.0), 0.18);
		// la flama: lengua gruesa en la orilla que se afila
		float tongue = step(sw, 0.38) * step(0.42 + sw * 1.1, r);
		albedo = mix(albedo, deep, tongue);
		// orilla de tinta de la flama
		float edge = (1.0 - smoothstep(0.0, 0.015, abs(sw - 0.38))) * step(0.42 + 0.38 * 1.1, r);
		edge = max(edge, (1.0 - smoothstep(0.0, 0.02, abs(r - (0.42 + sw * 1.1)))) * step(sw, 0.38));
		albedo = mix(albedo, ink, edge);
		float tongue2 = step(abs(sw - 0.62), 0.07) * step(0.7, r);
		albedo = mix(albedo, mix(sec, vec3(1.0), 0.3), tongue2);
		// corazón claro (óvalo suave que late)
		vec2 cc = (sp - vec2(-0.1, 0.12)) * vec2(1.0, 1.25);
		float core = step(length(cc), 0.3 + sin(TIME * 3.0) * 0.02);
		albedo = mix(albedo, mix(base, vec3(1.0), 0.7), core * (1.0 - tongue));
		sparkle = 0.25;
	} else if (look == 29) {
		// Ojotes: nudo de listones con ojos pegados que miran para todos lados y parpadean.
		// Los listones y el fondo van en el color principal del jugador; el iris en el secundario.
		vec3 w = o * 1.9 + vec3(fbm2(o * 1.6), fbm2(o * 1.6 + 5.2), fbm2(o * 1.6 + 9.1)) * 1.7;
		float b1 = fract(dot(w, vec3(0.80, 0.50, 0.30)) * 1.5);
		float b2 = fract(dot(w, vec3(-0.30, 0.70, -0.60)) * 1.5 + 0.3);
		// funciona con los 8 colores: si el principal es casi negro (Obsidiana) los listones toman del secundario
		float lb = dot(base, vec3(0.299, 0.587, 0.114));
		float ls = dot(sec, vec3(0.299, 0.587, 0.114));
		vec3 rib = lb < 0.25 ? mix(base, sec, 0.6) : base;
		vec3 sA = mix(mix(rib, sec, 0.3), vec3(1.0), 0.45);    // listón claro
		vec3 sB = rib * 0.85;                                   // listón del color principal
		albedo = rib * 0.22;                                    // fondo oscuro del mismo tono
		float inB = step(0.12, b2) * step(b2, 0.62);
		albedo = mix(albedo, mix(sB, sB * 0.7, smoothstep(0.12, 0.62, b2)), inB);
		albedo = mix(albedo, ink, (1.0 - smoothstep(0.0, 0.025, min(abs(b2 - 0.12), abs(b2 - 0.62)))) * 0.9);
		float inA = step(0.20, b1) * step(b1, 0.64);
		albedo = mix(albedo, mix(sA, sB, smoothstep(0.25, 0.64, b1) * 0.6), inA);
		albedo = mix(albedo, vec3(1.0), (1.0 - smoothstep(0.0, 0.03, abs(b1 - 0.27))) * inA * 0.6);
		albedo = mix(albedo, ink, 1.0 - smoothstep(0.0, 0.028, min(abs(b1 - 0.20), abs(b1 - 0.64))));
		// el ojo más cercano (8 ojos, como las esquinas de un cubo)
		vec3 eyes[8] = vec3[8](vec3(1, 1, 1), vec3(-1, 1, 1), vec3(1, -1, 1), vec3(-1, -1, 1),
			vec3(1, 1, -1), vec3(-1, 1, -1), vec3(1, -1, -1), vec3(-1, -1, -1));
		float best = -2.0;
		int bi = 0;
		for (int i = 0; i < 8; i++) {
			float dd = dot(o, normalize(eyes[i]));
			if (dd > best) { best = dd; bi = i; }
		}
		vec3 ax = normalize(eyes[bi]);
		vec2 p = decal(o, ax);
		float fi = float(bi);
		float er = 0.34;
		float de = length(p);
		// párpado / cuenca: aro del listón claro con tinta
		float lip = 1.0 - smoothstep(er + 0.07, er + 0.085, de);
		albedo = mix(albedo, sA, lip);
		albedo = mix(albedo, ink, ring(p, er + 0.08, 0.012));
		float eye = 1.0 - smoothstep(er - 0.008, er + 0.008, de);
		if (eyes_3d) {
			// el ojo de bulto tapa la cuenca: solo una sombra oscura por si se asoma una orillita
			albedo = mix(albedo, ink * 1.4, eye);
			eye = 0.0;
		}
		// mira a un lado y luego a otro (saltitos, cada ojo a su ritmo)
		float ph = TIME * 0.55 + fi * 0.37;
		float k0 = floor(ph);
		vec2 g0 = vec2(hash(vec2(k0, fi)) - 0.5, hash(vec2(fi, k0 + 7.0)) - 0.5);
		vec2 g1 = vec2(hash(vec2(k0 + 1.0, fi)) - 0.5, hash(vec2(fi, k0 + 8.0)) - 0.5);
		vec2 look_at = mix(g0, g1, smoothstep(0.85, 1.0, fract(ph))) * 0.22;
		vec3 scl = mix(vec3(1.0, 0.90, 0.82), vec3(0.88, 0.72, 0.68), smoothstep(-0.1, 0.34, -p.y));
		vec3 ec = scl;
		vec2 q = p - look_at;
		float ir = 0.18;
		float iris = 1.0 - smoothstep(ir - 0.008, ir + 0.008, length(q));
		// iris: el secundario, salvo que sea muy claro (se perdería en lo blanco del ojo); entonces el principal
		vec3 irc = ls > 0.72 ? base * (lb > 0.6 ? 0.8 : 1.0) : sec;
		vec3 icol = mix(irc * 0.65, mix(irc, vec3(1.0, 0.85, 0.3), 0.25), smoothstep(ir, 0.0, length(q - vec2(0.03, 0.04))));
		ec = mix(ec, icol, iris);
		ec = mix(ec, ink, ring(q, ir, 0.01));
		ec = mix(ec, ink, 1.0 - smoothstep(0.075, 0.085, length(q)));
		ec = mix(ec, vec3(1.0, 0.85, 0.35), (1.0 - smoothstep(0.03, 0.04, length((q - vec2(0.1, 0.02)) * vec2(2.4, 1.0)))) * iris);
		ec = mix(ec, vec3(1.0), 1.0 - smoothstep(0.03, 0.038, length(q - vec2(-0.05, 0.06))));
		// parpadeo de vez en cuando
		float bl = fract(TIME * 0.21 + hash(vec2(fi, 2.0)));
		float shut = smoothstep(0.0, 0.025, bl) * (1.0 - smoothstep(0.035, 0.06, bl));
		float lid = step(er - 2.0 * er * shut, p.y);
		ec = mix(ec, sA * 0.92, lid);
		ec = mix(ec, ink, (1.0 - smoothstep(0.0, 0.012, abs(p.y - (er - 2.0 * er * shut)))) * step(0.02, shut));
		albedo = mix(albedo, ec, eye);
		albedo = mix(albedo, ink, ring(p, er, 0.012));
	} else if (look == 30) {
		// Planeta ojo: continentes del color del jugador que ruedan con la canica y una pupila
		// enorme que SIEMPRE te mira (marco de la cámara), con su brillo de puntitos.
		float v = fbm(o * 2.2 + 1.7);
		albedo = cream;
		albedo = mix(albedo, base, step(0.5, v) * (1.0 - step(0.66, v)));
		albedo = mix(albedo, mix(base, cream, 0.45), step(0.66, v));
		albedo = mix(albedo, ink, 1.0 - smoothstep(0.006, 0.014, abs(v - 0.5)));
		vec3 cd = normalize(-NODE_POSITION_VIEW);
		vec3 cr = normalize(cross(vec3(0.0, 1.0, 0.0), cd));
		vec3 cu = cross(cd, cr);
		vec2 lp = vec2(dot(n, cr), dot(n, cu));
		vec2 c = vec2(sin(TIME * 0.7), cos(TIME * 0.53)) * 0.06;
		float pr = 0.40 + 0.035 * sin(TIME * 1.3);
		float dd = length(lp - c);
		float pup = 1.0 - smoothstep(pr - 0.008, pr + 0.008, dd);
		vec3 navy = vec3(0.06, 0.12, 0.22);
		albedo = mix(albedo, navy, pup);
		float gd = length(lp - c - vec2(0.15, 0.15) * (pr / 0.4));
		float dots = step(1.0 - (1.0 - smoothstep(0.0, 0.13, gd)) * 0.85, hash(floor(lp * 70.0)));
		albedo = mix(albedo, cream, dots * pup);
		logo = vec4(albedo, pup);
		logo_shade = 0.25;
	} else if (look == 31) {
		// Cactus: costillas verticales (las espinas son piezas 3D aparte, ver MarbleDeco.gd)
		float ang = atan(o.x, o.z);
		float rib = abs(sin(ang * 4.0));
		albedo = mix(base * 0.62, mix(base, vec3(1.0), 0.08), smoothstep(0.05, 0.75, rib));
		float groove = 1.0 - smoothstep(0.035, 0.09, rib);
		albedo = mix(albedo, base * 0.35, groove * smoothstep(0.98, 0.7, abs(o.y)));
		float b = lam > 0.55 ? 1.0 : (lam > 0.1 ? 0.86 : 0.7);
		albedo *= b;
		glossy = false;
	} else if (look == 32) {
		// Erizo de mar: oscuro, con bolitas (donde nacen las púas) y un brillo húmedo
		vec3 q = o * 6.0;
		vec3 cell = floor(q);
		vec3 f = fract(q) - 0.5;
		float h = hash3(cell);
		float tub = (1.0 - smoothstep(0.16, 0.22, length(f))) * step(0.35, h);
		albedo = mix(base * 0.7, base * 1.1, smoothstep(-0.6, 0.8, sp.y));
		albedo = mix(albedo, mix(sec, vec3(1.0), 0.2), tub * 0.8);
		rimlight = 0.7;
	} else if (look == 33) {
		// Diablo BotoanaZ (la mascota de las bolsas): rojo, ojotes negros y sonrisa de dientes
		albedo = mix(base * 0.82, mix(base, vec3(1.0), 0.12), smoothstep(-0.7, 0.7, sp.y));
		if (o.z > 0.0) {
			vec2 fp = o.xy;
			float ink_w = 0.022;
			// ojos
			for (int k = 0; k < 2; k++) {
				vec2 ec = vec2(k == 0 ? -0.24 : 0.24, 0.16);
				float d = length((fp - ec) * vec2(1.0, 0.92));
				albedo = mix(albedo, ink, 1.0 - smoothstep(0.205, 0.205 + 0.01, d));
				albedo = mix(albedo, cream, 1.0 - smoothstep(0.185, 0.195, d));
				albedo = mix(albedo, ink, 1.0 - smoothstep(0.15, 0.16, d));
				float hl = length(fp - ec - vec2(-0.05, 0.05));
				albedo = mix(albedo, cream, 1.0 - smoothstep(0.035, 0.045, hl));
			}
			// boca: media luna con dientes en zigzag
			vec2 mc = vec2(0.0, -0.12);
			vec2 mq = (fp - mc) / vec2(0.46, 0.34);
			float inside = step(fp.y, mc.y) * (1.0 - smoothstep(0.97, 1.0, length(mq)));
			float edge = step(fp.y, mc.y + ink_w) * (1.0 - smoothstep(1.0, 1.0 + ink_w / 0.34 * 1.4, length(mq))) - inside;
			albedo = mix(albedo, cream, inside);
			float tri = abs(fract(fp.x / 0.15 + 0.5) - 0.5) * 2.0;
			float top_teeth = mc.y - 0.13 * (1.0 - tri);
			float bot_teeth = mc.y - 0.30 + 0.12 * (1.0 - abs(fract(fp.x / 0.15) - 0.5) * 2.0);
			float zig = (1.0 - smoothstep(ink_w * 0.5, ink_w, abs(fp.y - top_teeth))) + (1.0 - smoothstep(ink_w * 0.5, ink_w, abs(fp.y - bot_teeth)));
			albedo = mix(albedo, ink, clamp(zig, 0.0, 1.0) * inside);
			albedo = mix(albedo, ink, clamp(edge, 0.0, 1.0));
			float lid = (1.0 - smoothstep(ink_w * 0.5, ink_w, abs(fp.y - mc.y))) * step(abs(fp.x), 0.46);
			albedo = mix(albedo, ink, lid);
		}
		rimlight = 0.6;
	} else if (look == 20 || look == 21) {
		// Skins de artista: vidrio con el fondo pegado a la pared de atrás (rueda con la canica)
		// y el logo flotando en medio, siempre de frente a la cámara.
		glass = true;
		vec3 back = normalize(o - vo * chord);
		// marco centro->cámara: el logo queda centrado aunque la canica esté en la orilla de la pantalla
		vec3 cd = normalize(-NODE_POSITION_VIEW);
		vec3 cr = normalize(cross(vec3(0.0, 1.0, 0.0), cd));
		vec3 cu = cross(cd, cr);
		vec2 lp = rot2(vec2(dot(n, cr), dot(n, cu)), 0.06 * sin(TIME * 0.9));
		lp *= 1.0 + 0.30 * pow(1.0 - max(dot(n, cd), 0.0), 2.0);   // la lupa del vidrio
		if (look == 20) {
			// BABYXXITA MOR: vidrio negro con neblina y chispitas verdes, la X de cromo
			float hz = fbm(back * 2.4 + vec3(0.0, TIME * 0.05, 0.0));
			albedo = vec3(0.012, 0.03, 0.018) + vec3(0.04, 0.30, 0.07) * smoothstep(0.45, 0.85, hz) * 0.7;
			for (int k = 0; k < 2; k++) {
				vec3 pq = (o - vo * chord * (0.3 + 0.3 * float(k))) * 7.0 + float(k) * 3.1;
				float h = hash3(floor(pq));
				float tw = 0.5 + 0.5 * sin(TIME * 2.5 + h * 30.0);
				albedo = mix(albedo, vec3(0.55, 1.0, 0.45), (1.0 - smoothstep(0.05, 0.11, length(fract(pq) - 0.5))) * step(0.85, h) * tw);
			}
			albedo += vec3(0.05, 0.40, 0.08) * exp(-dot(lp, lp) * 3.0) * 0.35;
			// rayo de vista en el marco de la cámara, con un poco de refracción del vidrio
			vec3 ro = vec3(dot(n, cr), dot(n, cu), dot(n, cd));
			vec3 vv = normalize(VIEW);
			vec3 rd = refract(-vec3(dot(vv, cr), dot(vv, cu), dot(vv, cd)), ro, 0.8);
			logo = x_logo3d(ro, rd, 2.0 * max(dot(ro, -rd), 0.0));
			logo_shade = 0.0;
		} else if (look == 21) {
			// Omakase: tentáculos rosas adentro y el símbolo negro chorreando
			albedo = tentacles(back);
			float shd = 1.0 - smoothstep(0.0, 0.06, omk_sdf((lp - vec2(0.05, -0.06)) / 0.74));
			albedo *= 1.0 - 0.45 * shd;
			logo = omk_logo(lp / 0.74);
		}
		sparkle = 0.35;
		rimlight = 0.0;
	}

	vec3 col = (look == 1) ? albedo : shade(albedo, lam, FRAGCOORD.xy);
	if (look == 17) {
		col = mix(col, albedo, 0.5);  // el foil se ve aunque esté en sombra
	}
	if (look == 8 || look == 12 || look == 26 || look == 28) {
		col = mix(col, albedo, 0.45);  // la nebulosa y el nácar no se apagan tanto
	}
	if (logo.a > 0.0) {
		// el logo con la sombra a medias para que se lea siempre
		vec3 lc = mix(logo.rgb, shade(logo.rgb, lam, FRAGCOORD.xy), logo_shade);
		col = mix(col, lc, logo.a);
		albedo = mix(albedo, logo.rgb, logo.a);
	}
	if (glass) {
		// vidrio: la sombra pesa menos, orilla clarita y un segundo brillo
		col = mix(col, albedo, 0.5);
		col = mix(col, vec3(1.0), smoothstep(0.82, 0.96, length(sp)) * 0.35);
		float h2 = length((sp - vec2(0.30, -0.38)) * vec2(1.0, 1.6));
		col = mix(col, vec3(1.0), (1.0 - smoothstep(0.06, 0.08, h2)) * 0.7);
	}
	if (look == 20 || look == 21) {
		// aro delgado del color del jugador (para distinguir equipos)
		float fr = 1.0 - max(dot(n, normalize(-NODE_POSITION_VIEW)), 0.0);
		col = mix(col, mix(base, vec3(1.0), 0.15), smoothstep(0.50, 0.62, fr) * 0.85);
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
