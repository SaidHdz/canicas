shader_type canvas_item;
render_mode blend_mix, unshaded;
// HONGO NUCLEAR visto desde arriba (como la cámara del juego), estilo caricatura con contorno:
//  destello -> onda en el piso con falda de polvo -> tronco corto que se inclina hacia la cámara ->
//  sombrero redondo que se enrolla (anillo caliente), se enfría a humo y se deshace.
// El hoyo queda en UV (0.5, ORIGIN_Y).
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
const float ORIGIN_Y = 0.62;
const vec3 INK = vec3(0.13, 0.07, 0.08);

vec3 fire_band(float heat) {
	// bandas planas (cel): humo gris, humo café, rojo, naranja, amarillo, blanco
	if (heat > 0.86) return vec3(1.0, 0.98, 0.86);
	if (heat > 0.68) return vec3(1.0, 0.85, 0.3);
	if (heat > 0.5) return vec3(1.0, 0.52, 0.12);
	if (heat > 0.34) return vec3(0.86, 0.24, 0.1);
	if (heat > 0.18) return vec3(0.42, 0.25, 0.22);
	return vec3(0.3, 0.27, 0.3);
}

void fragment() {
	float t = progress;
	vec2 q = (UV - vec2(0.5, ORIGIN_Y)) * 2.0;
	float px = fwidth(q.x) * 2.5;
	vec4 col = vec4(0.0);

	// --- onda en el piso + falda de polvo (elipse por la cámara)
	vec2 g = q / vec2(1.0, 0.78);
	float gr = length(g);
	float rw = ease_out3(t * 1.7) * 0.98;
	float wave_a = 1.0 - smoothstep(0.25, 0.6, t);
	float n_sk = vfbm(g * 5.0 + seed, seed);
	float skirt_in = rw - 0.22 - n_sk * 0.1;
	if (gr < rw && gr > skirt_in && wave_a > 0.0) {
		float k = (gr - skirt_in) / max(rw - skirt_in, 0.001);
		vec3 sk = k > 0.7 ? vec3(0.9, 0.8, 0.62) : vec3(0.72, 0.6, 0.46);
		col = vec4(sk, wave_a * 0.9);
	}
	if (abs(gr - rw) < 0.018 + 0.02 * wave_a && wave_a > 0.0)
		col = vec4(1.0, 0.97, 0.85, wave_a);

	// --- tronco: del hoyo hacia el sombrero (se ve corto por estar casi encima)
	float rise = 0.34 * ease_out3(t * 1.4);
	vec2 c = vec2(0.0, -rise);
	float cool = smoothstep(0.15, 0.85, t);
	// el tronco se adelgaza y se deshace ANTES que el sombrero: si no, al comerse la nube quedaba
	// un rectángulo gris suelto
	float stem_fade = 1.0 - smoothstep(0.42, 0.6, t);
	float stem_w = mix(0.05, 0.1, ease_out3(t * 2.0)) * (0.85 + 0.3 * vnoise(vec2(q.y * 8.0 - t * 6.0, 0.0), seed)) * stem_fade;
	float stem_d = abs(q.x) - stem_w;
	bool stem_eaten = vfbm(q * 6.0 + seed * 1.7, seed + 5.0) < (1.0 - stem_fade) * 1.2;
	bool in_stem = q.y < 0.04 && q.y > c.y && rise > 0.02 && stem_w > 0.008 && !stem_eaten;
	if (in_stem && stem_d < px) {
		if (stem_d < 0.0) {
			float heat = (1.0 - abs(q.x) / max(stem_w, 0.001)) * 0.9 + 0.2 - cool * 0.75;
			col = vec4(fire_band(heat), 1.0);
		} else col = vec4(INK, 1.0);
	}

	// --- sombrero: nube redonda con borde de coliflor y un anillo que se enrolla
	float Rc = mix(0.1, 0.56, ease_out3(t * 1.35));
	vec2 cp = q - c;
	float r = length(cp);
	float ang = atan(cp.y, cp.x);
	float bumps = 0.5 + 0.5 * sin(ang * 11.0 + seed) * 0.5 + 0.5 * vnoise(vec2(ang * 3.0 + seed, t * 2.0), seed + 1.0);
	float edge = Rc * (0.86 + 0.16 * bumps);
	float eat = smoothstep(0.62, 1.0, t);
	float holes = vfbm(cp * 4.0 / max(Rc, 0.1) + seed, seed + 2.0);
	float cap_d = r - edge;
	bool gone = holes < eat * 1.1;
	if (cap_d < px && !gone && Rc > 0.0) {
		if (cap_d < 0.0) {
			float rr = r / max(edge, 0.001);
			// anillo que rueda: lo más caliente a 0.6 del radio, el centro (la punta del tronco) más tibio
			float roll = max(1.0 - abs(rr - 0.58) * 1.9, 0.95 - rr * 1.2);   // centro caliente (la punta del tronco), sin hueco
			float swirl = vnoise(vec2(ang * 4.0 - t * 5.0 * (rr - 0.5), rr * 5.0), seed + 3.0);
			float heat = roll * 0.75 + swirl * 0.35 + 0.15 - cool * 0.95;
			// luz de arriba a la izquierda, sombra abajo a la derecha (volumen)
			float lit = dot(normalize(cp + vec2(0.001)), vec2(-0.6, -0.8)) * rr;
			heat += lit * 0.18;
			vec3 cc = fire_band(heat);
			if (lit < -0.45) cc *= 0.82;
			// rizos: líneas de tinta delgadas dentro de la nube
			float curl = abs(fract(rr * 3.0 + swirl * 0.6) - 0.5);
			if (curl < 0.035 && rr > 0.25 && rr < 0.92) cc = mix(cc, INK, 0.55);
			col = vec4(cc, 1.0);
		} else col = vec4(INK, 1.0);
	}

	// --- anillo de condensación (nube blanca) alrededor del sombrero
	float cond_a = smoothstep(0.12, 0.2, t) * (1.0 - smoothstep(0.3, 0.48, t));
	float cr = Rc * 1.35;
	vec2 cq = cp / vec2(1.0, 0.7);
	if (cond_a > 0.0 && abs(length(cq) - cr) < 0.035 * (0.6 + vnoise(vec2(ang * 6.0, t), seed + 4.0)) && col.a < 0.5)
		col = vec4(1.0, 1.0, 1.0, cond_a * 0.85);

	// --- destello inicial
	float fl = 1.0 - smoothstep(0.0, 0.07, t);
	if (fl > 0.0 && length(q) < 0.3 * ease_out3(t * 20.0))
		col = vec4(1.0, 1.0, 0.95, 1.0);

	col.a *= 1.0 - smoothstep(0.85, 1.0, t);
	COLOR = col;
}
