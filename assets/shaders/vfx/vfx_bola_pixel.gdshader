shader_type canvas_item;
render_mode blend_mix, unshaded;
// BOLA DE ENERGÍA PIXEL: cabeza con núcleo oscuro y punto caliente, estela que se rompe en chispas.
// Para proyectiles (Bombocha, francotirador) o una canica "encendida". Va hacia la derecha.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float pixels = 64.0;
uniform vec3 pal_hot : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 pal_light : source_color = vec3(0.93, 0.35, 0.95);
uniform vec3 pal_mid : source_color = vec3(0.45, 0.15, 0.7);
uniform vec3 pal_dark : source_color = vec3(0.17, 0.03, 0.25);

void fragment() {
	vec2 uv = pix_uv(UV, pixels);
	vec2 p = (uv - 0.5) * 2.0;
	float T = progress * 4.0;
	vec2 c = vec2(0.32, 0.0);
	vec2 hp = p - c;
	float ang = atan(hp.y, hp.x);
	float hr = 0.42 * (1.0 + (vnoise(vec2(ang * 2.0 + T, T * 0.7), seed) - 0.5) * 0.28);
	float head = 1.0 - length(hp) / hr;
	float dx = c.x - p.x;
	float n = vfbm(vec2(p.x * 2.2 + T * 3.0, p.y * 2.6), seed);
	float w = 0.42 * exp(-max(dx, 0.0) * 0.85);
	float trail = dx > 0.0 ? (w - abs(p.y + (n - 0.5) * 0.4 * dx)) / w - (1.0 - n) * dx * 0.95 : -1.0;
	float f = max(head, trail);
	// chispas sueltas que se quedan atrás
	vec2 qc = p + vec2(T * 1.3, 0.0);
	vec2 cell = floor(qc / 0.16);
	vec2 lc = fract(qc / 0.16) - 0.5 - (vec2(vh(cell, seed + 4.0), vh(cell, seed + 5.0)) - 0.5) * 0.5;
	float part = 0.0;
	if (vh(cell, seed + 3.0) > 0.72 && dx > 0.45 && dx < 1.7 && abs(p.y) < 0.48)
		part = step(length(lc), 0.28 - dx * 0.1);
	vec4 col = vec4(0.0);
	if (f > 0.0) {
		col = vec4(pal_light, 1.0);
		if (dx > 0.5 + (vfbm(p * 3.0 + vec2(T * 2.5, 0.0), seed + 9.0) - 0.5) * 1.3) col.rgb = pal_mid;
		float spl = vfbm(p * 4.0 + vec2(T * 2.0, 0.0), seed + 7.0);
		if (spl > 0.62 && dx > -0.15 && dx < 0.7) col.rgb = pal_dark;
		// núcleo oscuro: media luna pegada al frente, con borde roto (no un ojo)
		vec2 cp = (p - c - vec2(0.1, 0.0)) / vec2(0.9, 1.15);
		float core = 0.28 + (vfbm(p * 5.0 + vec2(T * 3.0, 0.0), seed + 11.0) - 0.5) * 0.35;
		if (length(cp) < core && length(p - c - vec2(-0.12, 0.0)) > 0.16) col.rgb = pal_dark;
		vec2 hs = p - c - vec2(0.2, -0.04);
		float hot = 0.06 + 0.015 * sin(T * 6.0);
		if (max(abs(hs.x), abs(hs.y) * 0.7) < hot || length(hs - vec2(-0.05, 0.06)) < hot * 0.7) col.rgb = pal_hot;
	} else if (part > 0.5) {
		col = vec4(vh(cell, seed + 6.0) > 0.5 ? pal_light : pal_mid, 1.0);
	} else if (f > -0.14) {
		col = vec4(pal_light, 0.28 * (1.0 + f / 0.14));
	}
	COLOR = col;
}
