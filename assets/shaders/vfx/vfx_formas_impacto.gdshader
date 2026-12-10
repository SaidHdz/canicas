shader_type canvas_item;
render_mode blend_mix, unshaded;
// IMPACTO DE FORMAS: contornos que brotan girando y se abren (cuadros, burbujas, rombos o triángulos).
// Para golpes entre canicas, rebotes y Tazos ligeros.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float pixels = 64.0;
uniform int shape = 0;            // 0 cuadro, 1 burbuja, 2 rombo, 3 triángulo
uniform vec3 main_color : source_color = vec3(1.0, 0.3, 0.35);
uniform vec3 light_color : source_color = vec3(1.0, 0.75, 0.75);

float shape_d(vec2 q, float s) {
	if (shape == 1) return length(q) - s;
	if (shape == 2) return (abs(q.x) * 1.7 + abs(q.y)) / 1.97 - s * 0.7;
	if (shape == 3) {
		q.y = -q.y;
		const float k = 1.7320508;
		q.x = abs(q.x) - s;
		q.y = q.y + s / k;
		if (q.x + k * q.y > 0.0) q = vec2(q.x - k * q.y, -k * q.x - q.y) / 2.0;
		q.x -= clamp(q.x, -2.0 * s, 0.0);
		return -length(q) * sign(q.y);
	}
	return max(abs(q.x), abs(q.y)) - s;
}

void fragment() {
	vec2 uv = pix_uv(UV, pixels);
	vec2 p = (uv - 0.5) * 2.0;
	float t = progress;
	float px = 2.0 / pixels;
	vec4 col = vec4(0.0);
	// destello inicial
	float fl = 1.0 - smoothstep(0.0, 0.12, t);
	if (shape_d(p, 0.22 * fl) < 0.0 && fl > 0.0) col = vec4(light_color, 1.0);
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float ti = (t - fi * 0.09) / 0.62;
		if (ti < 0.0 || ti > 1.0) continue;
		float k = ease_out3(ti);
		vec2 c = (vec2(vh(vec2(fi, 1.0), seed), vh(vec2(fi, 2.0), seed)) - 0.5) * (i == 0 ? 0.0 : 0.9);
		float sz = mix(0.05, mix(0.18, 0.42, vh(vec2(fi, 3.0), seed)) * (i == 0 ? 1.5 : 1.0), k);
		float w = mix(3.0, 0.6, ti) * px;
		float rot = vh(vec2(fi, 4.0), seed) * PI + k * (vh(vec2(fi, 5.0), seed) > 0.5 ? 1.5 : -1.5);
		vec2 q = rot2(p - c, rot);
		float d = shape_d(q, sz);
		if (abs(d) < w) col = vec4(d < -w * 0.2 && w > px * 1.2 ? light_color : main_color, 1.0);
	}
	// cuadritos sueltos
	for (int j = 0; j < 8; j++) {
		float fj = float(j);
		float a = vh(vec2(fj, 6.0), seed) * TAU;
		vec2 pos = vec2(cos(a), sin(a)) * ease_out3(t * 1.6) * mix(0.5, 0.95, vh(vec2(fj, 7.0), seed));
		vec2 q = abs(p - pos);
		float s = (1.0 - t) * 0.05;
		if (max(q.x, q.y) < s) col = vec4(j % 3 == 0 ? light_color : main_color, 1.0);
	}
	COLOR = col;
}
