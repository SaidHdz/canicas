shader_type canvas_item;
render_mode blend_mix, unshaded;
// EXPLOSIÓN PIXEL: bocanadas que se inflan, se enfrían a humo y se deshacen en pixeles; chispas de 4 puntas.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float pixels = 56.0;
uniform vec3 pal_hot : source_color = vec3(1.0, 0.98, 0.85);
uniform vec3 pal_light : source_color = vec3(1.0, 0.82, 0.25);
uniform vec3 pal_mid : source_color = vec3(1.0, 0.45, 0.1);
uniform vec3 pal_dark : source_color = vec3(0.7, 0.15, 0.08);
uniform vec3 smoke_color : source_color = vec3(0.25, 0.2, 0.25);

void fragment() {
	vec2 uv = pix_uv(UV, pixels);
	vec2 p = (uv - 0.5) * 2.0;
	float t = progress;
	float grow = ease_out3(t * 2.6);
	float f = -1.0;
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		float a = vh(vec2(fi, 1.0), seed) * TAU;
		float dist = (i == 0 ? 0.0 : mix(0.15, 0.42, vh(vec2(fi, 2.0), seed))) * grow;
		vec2 c = vec2(cos(a), sin(a)) * dist - vec2(0.0, t * mix(0.15, 0.45, vh(vec2(fi, 3.0), seed)));
		float rad = (i == 0 ? 0.42 : mix(0.16, 0.3, vh(vec2(fi, 4.0), seed))) * grow;
		f = max(f, 1.0 - length(p - c) / max(rad, 0.001));
	}
	f += (vfbm(p * 3.0 + vec2(0.0, t * 2.0), seed) - 0.5) * 0.5;
	float heat = clamp(f * 1.5 + 0.35 - t * 1.6, 0.0, 1.0);
	float eat = vfbm(p * 4.0, seed + 5.0);
	vec4 col = vec4(0.0);
	if (f > 0.0 && eat > smoothstep(0.45, 1.0, t) * 1.05) {
		vec3 c = heat > 0.8 ? pal_hot : heat > 0.58 ? pal_light : heat > 0.36 ? pal_mid : heat > 0.16 ? pal_dark : smoke_color;
		col = vec4(c, 1.0);
	}
	// chispas de 4 puntas (al principio)
	for (int j = 0; j < 4; j++) {
		float fj = float(j);
		vec2 sp = (vec2(vh(vec2(fj, 7.0), seed), vh(vec2(fj, 8.0), seed)) - 0.5) * 1.4;
		float life = clamp((t - fj * 0.06) / 0.3, 0.0, 1.0);
		float sz = sin(life * PI) * 0.16;
		vec2 q = abs(p - sp);
		if (sz > 0.0 && q.x * q.y < sz * 0.004 && max(q.x, q.y) < sz) col = vec4(pal_hot, 1.0);
	}
	// pedacitos que salen volando
	for (int k = 0; k < 10; k++) {
		float fk = float(k);
		float a = vh(vec2(fk, 9.0), seed) * TAU;
		vec2 pos = vec2(cos(a), sin(a)) * (0.3 + t * mix(0.8, 1.3, vh(vec2(fk, 10.0), seed))) + vec2(0.0, t * t * 0.6);
		if (length(p - pos) < 0.045 * (1.0 - t)) col = vec4(k % 2 == 0 ? pal_light : pal_mid, 1.0);
	}
	COLOR = col;
}
