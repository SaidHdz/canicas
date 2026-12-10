shader_type canvas_item;
render_mode blend_mix, unshaded;
// RAYO NEÓN: cae en zigzag, revienta en una corona de luz y deja brillo en el piso.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec3 core_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 main_color : source_color = vec3(0.6, 0.1, 1.0);
uniform vec3 glow_color : source_color = vec3(0.15, 0.1, 1.0);
uniform vec3 floor_color : source_color = vec3(1.0, 0.7, 0.5);
uniform float swing = 0.22;
uniform float width = 0.022;
uniform float star_spikes = 5.0;

void fragment() {
	vec2 uv = UV;
	float t = progress;
	float flick = floor(t * 16.0);
	vec2 hit = vec2(0.5, 0.8);
	float yg = mix(-0.08, hit.y, clamp(t / 0.14, 0.0, 1.0));
	float fade = 1.0 - smoothstep(0.3, 0.8, t);
	float d = 1000.0;
	vec2 prev = vec2(0.5 + (vh(vec2(0.0, 9.0), seed) - 0.5) * 0.5, -0.08);
	// 4 quiebres grandes y entre cada uno un quiebre chico (lo hace ver eléctrico y no de resorte)
	vec2 big_prev = prev;
	for (int i = 1; i <= 8; i++) {
		float fi = float(i);
		float bi = ceil(fi / 2.0);
		float k = (bi + (vh(vec2(bi, 4.0), seed) - 0.5) * 0.35) / 4.0;
		float side = mod(bi, 2.0) < 1.0 ? -1.0 : 1.0;
		vec2 big = vec2(0.5 + side * swing * sin(min(k, 1.0) * PI) * mix(0.3, 1.4, vh(vec2(bi, 3.0), seed)),
			mix(-0.08, hit.y, min(k, 1.0)));
		if (bi >= 4.0) big = hit;
		vec2 cur = big;
		if (mod(fi, 2.0) > 0.5) {
			vec2 dd = big - big_prev;
			vec2 nrm = normalize(vec2(-dd.y, dd.x));
			cur = mix(big_prev, big, mix(0.35, 0.65, vh(vec2(fi, 6.0), seed)))
				+ nrm * ((vh(vec2(fi, 7.0), seed) - 0.5) * 0.12 + (vh(vec2(fi, flick), seed) - 0.5) * 0.03);
		} else {
			big_prev = big;
		}
		vec2 pa = uv - prev, ba = cur - prev;
		float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
		float w = width * mix(0.5, 1.7, vh(vec2(fi, 5.0), seed)) * (0.55 + 0.7 * sin(h * PI)) * fade;
		d = min(d, length(pa - ba * h) - w);
		prev = cur;
	}
	d = max(d, uv.y - yg);
	if (fade <= 0.001) d = 1000.0;
	// corona de impacto
	float pop = smoothstep(0.12, 0.2, t) * (1.0 - smoothstep(0.3, 0.62, t));
	vec2 q = uv - hit;
	float a = atan(q.x, -q.y);
	float up = q.y < 0.0 ? 1.0 : 0.35;
	float rs = 0.19 * pop * (0.18 + 0.82 * pow(abs(cos(a * star_spikes * 0.5 + seed)), 14.0)) * up;
	d = min(d, length(q) - rs);
	float aa = fwidth(d) * 0.8;
	vec4 c = neon(d, aa, 0.012, 40.0, 0.9, core_color, main_color, glow_color);
	// brillo en el piso
	float fl = exp(-length(q * vec2(1.0, 3.2)) * 9.0) * smoothstep(0.12, 0.18, t) * (1.0 - smoothstep(0.35, 0.9, t));
	c.rgb = mix(c.rgb, floor_color, fl * (1.0 - c.a * 0.5));
	c.a = max(c.a, fl);
	COLOR = c;
}
