shader_type canvas_item;
render_mode blend_mix, unshaded;
// GOLPE NEÓN: aro que se infla y púas de luz que salen disparadas. Para golpes fuertes o Tazos.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec3 core_color : source_color = vec3(1.0, 0.95, 1.0);
uniform vec3 main_color : source_color = vec3(0.9, 0.35, 1.0);
uniform vec3 glow_color : source_color = vec3(0.55, 0.2, 1.0);
uniform int spikes = 6;
uniform float ring = 1.0;          // 0 = sin aro
uniform float spike_len = 0.75;
uniform float thickness = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.6;   // margen para que el brillo no se corte en la orilla
	float t = progress;
	float shoot = ease_out3(t * 3.2);
	float thin = 1.0 - smoothstep(0.3, 1.0, t);
	float fly = smoothstep(0.25, 1.0, t);
	float d = 1000.0;
	float R = mix(0.1, 0.3, shoot);
	float r = length(p);
	float ang = atan(p.y, p.x);
	if (ring > 0.5) {
		float wob = (vnoise(vec2(ang * 2.5 + seed, t * 5.0), seed) - 0.5) * 0.06;
		d = min(d, abs(r - R - wob) - 0.022 * thickness * thin);
		// trazo interno curvo (le da volumen a la esfera)
		float arc = abs(r - R * 0.55) - 0.016 * thickness * thin;
		arc = max(arc, (0.35 - sin(ang + t * 6.0 + seed)) * R * 0.55);
		d = min(d, arc);
	}
	for (int i = 0; i < 16; i++) {
		if (i >= spikes) break;
		float fi = float(i);
		float a = fi / float(spikes) * TAU + (vh(vec2(fi, 1.0), seed) - 0.5) * 0.9 + seed;
		float L = spike_len * mix(0.4, 1.0, vh(vec2(fi, 2.0), seed)) * shoot * (1.0 - fly * 0.6);
		float r0 = R * 0.85 + fly * 0.55;
		vec2 dir = vec2(cos(a), sin(a));
		float tt = clamp(dot(p, dir), r0, r0 + L);
		float k = (tt - r0) / max(L, 0.001);
		float w = 0.075 * pow(max(1.0 - k, 0.0), 0.6) * smoothstep(0.0, 0.14, k) * thickness * thin;
		d = min(d, length(p - dir * tt) - w);
	}
	float aa = fwidth(d) * 0.8;
	vec4 c = neon(d, aa, 0.018 * thickness, 14.0, 0.85, core_color, main_color, glow_color);
	c.a *= 1.0 - smoothstep(0.8, 1.0, t);
	COLOR = c;
}
