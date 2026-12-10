// Lógica del GOLPE CON POLVO (la usan la versión 2D y la 3D).
//  - cuñas blancas que salen hacia `dir` (hacia atrás del golpe)
//  - el golpe TRASPASA la canica golpeada: una media luna de choque la cruza y salen cuñas por el otro lado
//  - tierra que se levanta cargada hacia adelante (hacia donde sale la golpeada), en bocanadas redondas
// Todo se mide en radios de canica (`ball_r`, en unidades del cuadro: el cuadro va de -1 a 1).
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec2 dir = vec2(-1.0, 0.0);     // hacia atrás del golpe, en pantalla (y hacia abajo)
uniform float power : hint_range(0.0, 1.0) = 0.6;
uniform float ball_r = 0.15;
uniform vec3 line_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 line_shade : source_color = vec3(0.78, 0.8, 0.86);
uniform vec3 dust_light : source_color = vec3(0.98, 0.93, 0.8);
uniform vec3 dust_mid : source_color = vec3(0.86, 0.77, 0.6);
uniform vec3 dust_dark : source_color = vec3(0.62, 0.52, 0.4);
uniform vec3 ink : source_color = vec3(0.12, 0.09, 0.1);
uniform float outline = 1.0;      // 0 = sin contorno
uniform float shards = 4.0;
uniform float crown = 1.0;        // 0 = solo cuñas
uniform float pierce = 1.0;       // 0 = sin el golpe que traspasa
const float SQ = 0.5;              // el piso se ve achatado por la cámara

// Abanico de cuñas que sale de `o` hacia `ax0`. 0 nada, 1 lado con sombra, 2 blanco.
float fan(vec2 p, vec2 o, vec2 ax0, float n, float cone, float lmin, float lmax, float t0, float t, float so) {
	float tt = t - t0;
	if (tt <= 0.0) return 0.0;
	float life = 1.0 - smoothstep(0.08, 0.26, tt);
	if (life <= 0.0) return 0.0;
	float best = 0.0;
	for (int i = 0; i < 8; i++) {
		if (float(i) >= n) break;
		float fi = float(i);
		float spread = n > 1.0 ? (fi / (n - 1.0) - 0.5) * 2.0 : 0.0;
		float ang = spread * cone + (vh(vec2(fi, 9.0 + so), seed) - 0.5) * 0.35;
		vec2 ax = rot2(ax0, ang);
		vec2 pr = vec2(-ax.y, ax.x);
		float L = ball_r * mix(lmin, lmax, vh(vec2(fi, 8.0 + so), seed)) * (1.0 - abs(spread) * 0.35) * mix(0.75, 1.15, power);
		L *= ease_out3(tt / 0.07);
		float r0 = ball_r * (0.3 + smoothstep(0.09, 0.26, tt) * 2.0);   // al final se despegan
		vec2 d = p - o;
		float u = dot(d, ax) - r0;
		float v = dot(d, pr);
		float k = u / max(L - r0 * 0.4, 0.001);
		float w = ball_r * 0.5 * mix(0.6, 1.2, vh(vec2(fi, 7.0 + so), seed)) * life;
		if (u > 0.0 && k < 1.0 && abs(v) < w * (1.0 - k))
			best = max(best, v > w * (1.0 - k) * 0.25 ? 1.0 : 2.0);
	}
	return best;
}

float shard_mask(vec2 p, float t) {
	vec2 back = normalize(dir);
	vec2 fwd = -back;
	// atrás: el fogonazo del golpe
	float best = fan(p, vec2(0.0), back, shards, 0.95, 2.3, 5.2, 0.0, t, 0.0);
	// líneas delgadas de velocidad hacia atrás
	float life = 1.0 - smoothstep(0.08, 0.28, t);
	for (int j = 0; j < 5; j++) {
		float fj = float(j);
		vec2 ax = rot2(back, (vh(vec2(fj, 11.0), seed) - 0.5) * 2.4);
		vec2 pr = vec2(-ax.y, ax.x);
		float u = dot(p, ax);
		float st = ball_r * (2.0 + t * 16.0);
		float k = (u - st) / (ball_r * 2.0);
		if (k > 0.0 && k < 1.0 && abs(dot(p, pr)) < ball_r * 0.08 * (1.0 - k) * life * 1.6) best = max(best, 2.0);
	}
	if (pierce > 0.5) {
		// media luna de choque que cruza la canica golpeada (queda tapada mientras pasa por detrás de ella)
		float tw = t / 0.2;
		if (tw > 0.0 && tw < 1.0) {
			float rho = ball_r * (0.6 + ease_out3(tw) * 4.6);
			float r = length(p);
			float a = acos(clamp(dot(p / max(r, 0.0001), fwd), -1.0, 1.0));
			float span = 0.95;
			float th = ball_r * 0.32 * (1.0 - tw) * (1.0 - a / span);
			if (a < span && abs(r - rho) < th) best = max(best, abs(r - rho) < th * 0.45 ? 2.0 : 1.0);
		}
		// cuñas que salen por el otro lado de la canica golpeada, un instante después
		best = max(best, fan(p, fwd * ball_r * 2.0, fwd, max(shards - 1.0, 3.0), 0.55, 1.8, 3.8, 0.035, t, 20.0));
	}
	return best;
}

// 0 nada, 1 sombra, 2 medio, 3 claro
// Tierra que levanta la golpeada al agarrar vuelo: pared de tierra en abanico DETRÁS de ella (por donde
// llegó el golpe); adelante, por donde sale disparada, queda libre.
float dust(vec2 p, float t) {
	vec2 fwd = -normalize(dir);
	vec2 kick = -fwd;
	float grow = ease_out3(t * 2.4);
	float R = ball_r * mix(0.7, 1.9, grow) * mix(0.8, 1.15, power);
	vec2 o = fwd * ball_r;   // donde estaba la golpeada
	vec2 q = p - o;
	float H = ball_r * 1.6 * mix(0.65, 1.2, power) * smoothstep(0.0, 0.2, t) * (1.0 - 0.4 * smoothstep(0.45, 1.0, t));
	float eat = smoothstep(0.3, 1.0, t);
	float best = 0.0;
	for (int k = 0; k < 3; k++) {
		float r = R * (0.86 + 0.08 * float(k));
		float c = q.x / r;
		if (abs(c) > 1.0) continue;
		float s = sqrt(1.0 - c * c);
		for (int side = 0; side < 2; side++) {
			float sn = side == 0 ? -s : s;
			float th = atan(sn, c);
			float face = dot(vec2(c, sn), kick) + (vnoise(vec2(th * 3.0, 0.0), seed + 9.0) - 0.5) * 0.25;
			if (face < 0.05) continue;
			float dirk = 1.35 * smoothstep(0.05, 0.75, face);
			// borde de arriba en bolas redondas (nube), no en picos
			float cells = 9.0;
			float f = fract(th / TAU * cells);
			float lump = sqrt(max(0.0, 1.0 - pow(f * 2.0 - 1.0, 2.0)));
			float big = vh(vec2(floor(th / TAU * cells + 20.0), 5.0), seed);
			float h = H * dirk * (0.55 + 0.25 * lump + 0.35 * big * lump);
			float y = r * SQ * sn - q.y;
			if (y > 0.0 && y < h) {
				float u = y / max(h, 0.001);
				float hole = vnoise(vec2(th * 5.0, u * 3.0 - t * 2.0) + seed, seed + 3.0);
				if (hole < eat * (0.55 + u)) continue;
				float shade = side == 0 ? (u < 0.5 ? 1.0 : 2.0) : 3.0;   // atrás se ve el lado de adentro
				if (side == 1 && u < 0.3) shade = 2.0;
				if (u > 0.82 && lump > 0.5) shade = 3.0;
				best = max(best, shade);
			}
		}
	}
	// bocanadas que se desprenden de la pared, suben y se inflan
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		float ts = mix(0.12, 0.4, vh(vec2(fi, 21.0), seed));
		float tt = (t - ts) / 0.5;
		if (tt <= 0.0 || tt >= 1.0) continue;
		float a = mix(-1.2, 1.2, vh(vec2(fi, 22.0), seed));
		vec2 ad = rot2(kick, a);
		vec2 base = o + vec2(ad.x * R, ad.y * R * SQ) - vec2(0.0, H * 0.9);
		vec2 c = base + vec2(ad.x, ad.y * SQ) * ball_r * 1.2 * tt - vec2(0.0, ball_r * 1.6 * tt);
		float rad = ball_r * mix(0.35, 0.6, vh(vec2(fi, 23.0), seed)) * sin(min(tt * 1.6, 1.0) * PI * 0.5 + 0.2) * (1.0 - tt * 0.7);
		vec2 dd = p - c;
		if (length(dd) < rad) best = max(best, dot(dd, vec2(-0.6, -0.8)) > rad * 0.1 ? 3.0 : 2.0);
	}
	// piedritas de tierra que salen hacia atrás y caen
	for (int i = 0; i < 8; i++) {
		float fi = float(i);
		float a = (vh(vec2(fi, 1.0), seed) - 0.5) * 2.6;
		vec2 ad = rot2(kick, a);
		float sp = ball_r * mix(3.0, 5.5, vh(vec2(fi, 2.0), seed)) * mix(0.8, 1.2, power);
		float tt = clamp(t * 1.3 - 0.06, 0.0, 1.0);
		vec2 c = o + vec2(ad.x, ad.y * SQ) * sp * ease_out3(tt * 1.5) - vec2(0.0, sin(tt * PI) * ball_r * 1.5);
		float rad = ball_r * 0.33 * (1.0 - tt) * mix(0.7, 1.2, vh(vec2(fi, 3.0), seed));
		if (tt > 0.0 && length(p - c) < rad) best = max(best, 2.0 + step(0.5, vh(vec2(fi, 4.0), seed)));
	}
	return best;
}

vec4 golpe_color(vec2 p, float t, float px) {
	float sh = shard_mask(p, t);
	float du = crown > 0.5 ? dust(p, t) : 0.0;
	vec4 col = vec4(0.0);
	if (du > 0.5) {
		col = vec4(du > 2.5 ? dust_light : du > 1.5 ? dust_mid : dust_dark, 1.0);
	}
	if (sh > 0.5) {
		col = vec4(sh > 1.5 ? line_color : line_shade, 1.0);
	}
	// contorno de tinta (estilo caricatura)
	if (outline > 0.5 && col.a < 0.5) {
		float o = 0.0;
		for (int k = 0; k < 4; k++) {
			vec2 off = vec2(k == 0 ? px : k == 1 ? -px : 0.0, k == 2 ? px : k == 3 ? -px : 0.0);
			o = max(o, max(shard_mask(p + off, t), crown > 0.5 ? dust(p + off, t) : 0.0));
		}
		if (o > 0.5) col = vec4(ink, 1.0);
	}
	return col;
}
