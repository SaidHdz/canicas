shader_type canvas_item;
render_mode blend_mix, unshaded;
// PORTAL PIXEL: se abre con rebote, gira en espiral y se cierra. Para salidas, teletransporte, abducción.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float pixels = 44.0;
uniform vec3 pal_rim : source_color = vec3(1.0, 0.25, 0.95);
uniform vec3 pal_light : source_color = vec3(0.72, 0.18, 0.7);
uniform vec3 pal_mid : source_color = vec3(0.45, 0.1, 0.45);
uniform vec3 pal_dark : source_color = vec3(0.2, 0.03, 0.2);
uniform float arms = 3.0;
uniform float twist = 2.5;
uniform float squash = 0.55;      // 1 = redondo

void fragment() {
	vec2 uv = pix_uv(UV, pixels);
	float t = progress;
	float open = t < 0.25 ? ease_back(t / 0.25) : (1.0 - smoothstep(0.78, 0.98, t));
	vec2 p = (uv - 0.5) * 2.0;
	vec2 q = p / (vec2(squash, 1.0) * 0.68) / max(open, 0.001);
	float r = length(q);
	float a = atan(q.y, q.x);
	float T = t * 5.0;
	vec4 col = vec4(0.0);
	if (r < 1.0) {
		float sw = fract(a / TAU * arms + log(r + 0.08) * twist - T);
		float band = step(0.5, sw);
		float depth = r + (band - 0.5) * 0.2 + (vnoise(q * 3.0 + T, seed) - 0.5) * 0.12;
		vec3 c = depth < 0.3 ? pal_dark * 0.55 : depth < 0.55 ? pal_dark : depth < 0.8 ? pal_mid : pal_light;
		col = vec4(c, 1.0);
	}
	float rim = vnoise(vec2(a * 3.0 - T * 2.0, 0.0), seed + 1.0);
	if (r > 0.86 && r < 1.0 + 0.1 * rim && rim > 0.3) col = vec4(pal_rim, 1.0);
	float s = vnoise(vec2(a * 9.0 - T * 3.0, r * 2.0), seed + 2.0);
	if (r >= 1.0 && r < 1.0 + 0.35 * (s - 0.72) / 0.28 && s > 0.72) col = vec4(pal_rim, 1.0);
	// motas que flotan alrededor
	vec2 cell = floor(uv * pixels / 3.0);
	if (vh(cell, seed + floor(T * 2.0)) > 0.985 && r > 1.05 && r < 1.6 && open > 0.3) col = vec4(pal_rim, 1.0);
	COLOR = col;
}
