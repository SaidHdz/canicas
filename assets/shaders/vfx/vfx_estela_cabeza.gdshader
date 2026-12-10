shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
// CABEZA de la estela: lo que ENVUELVE a la canica mientras sale disparada (flamas, aro, destello…).
// Cuadro acostado sobre la canica: q en radios de la canica (la canica es el círculo de radio 1),
// q.y crece hacia ATRÁS (hacia la cola). El centro queda libre para que se vea la canica.
// style: 0 Cometa · 1 Plasma · 2 Chispa · 3 Nube · 4 Lava · 5 Estrella fugaz · 6 Tóxico
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform int style = 0;
uniform float life : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
uniform vec3 tint : source_color = vec3(0.3, 0.7, 1.0);
uniform float quad_r = 2.6;   // el cuadro mide 2*quad_r radios
const vec3 INK = vec3(0.1, 0.06, 0.12);

void fragment() {
	vec2 q = (UV - 0.5) * 2.0 * quad_r;
	float r = length(q);
	float ang = atan(q.x, q.y);           // 0 = hacia atrás
	float back = clamp(q.y / max(r, 1e-3), -1.0, 1.0);   // 1 atrás, -1 adelante
	float bk = max(back, 0.0);
	float T = TIME;
	vec4 c = vec4(0.0);
	if (style == 0) {
		// COMETA: la canica va metida en una bola de fuego; las flamas se jalan hacia atrás
		float n = vnoise(vec2(ang * 2.5, T * 7.0 - r * 2.0), seed);
		float rr = 1.12 + 0.18 * n + 1.1 * pow(bk, 2.0) * (0.7 + 0.5 * n);
		if (r < rr && r > 0.7) {
			float h = 1.0 - (r - 0.7) / max(rr - 0.7, 0.01) + (n - 0.5) * 0.3;
			vec3 col = h > 0.75 ? vec3(1.0, 0.98, 0.85) : (h > 0.5 ? vec3(1.0, 0.85, 0.3) : (h > 0.25 ? vec3(1.0, 0.5, 0.12) : vec3(0.85, 0.18, 0.12)));
			c = vec4(col, r < 0.95 ? smoothstep(0.7, 0.95, r) : 1.0);
		} else if (r >= rr && r < rr + 0.35) {
			c = vec4(1.0, 0.5, 0.15, 0.35 * (1.0 - (r - rr) / 0.35));
		}
	} else if (style == 1) {
		// PLASMA: corona de púas verdes que giran alrededor
		float sp = pow(abs(sin(ang * 4.5 + T * 6.0)), 6.0);
		float rr = 1.08 + 0.45 * sp + 0.5 * bk * bk;
		if (r > 0.9 && r < rr) {
			float k = (r - 0.9) / max(rr - 0.9, 0.01);
			c = vec4(k < 0.4 ? vec3(0.95, 1.0, 0.7) : (k < 0.75 ? vec3(0.6, 1.0, 0.3) : vec3(0.2, 0.75, 0.3)), 1.0);
		} else if (r > 0.75 && r < 1.6 + bk * 0.5) {
			c = vec4(0.45, 1.0, 0.4, 0.35 * (1.0 - smoothstep(0.9, 1.6 + bk * 0.5, abs(r - 0.9) + 0.9)));
		}
	} else if (style == 2) {
		// CHISPA: arcos eléctricos que truenan alrededor
		float st = floor(T * 16.0);
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float a0 = vh(vec2(st, fi), seed) * 6.2831;
			float da = abs(mod(atan(q.y, q.x) - a0 + 3.14159, 6.2831) - 3.14159);
			float jag = (vh(vec2(floor(da * 12.0), st + fi), seed) - 0.5) * 0.18;
			float d = abs(r - (1.12 + jag)) ;
			float on = step(da, 1.1);
			if (d < 0.05 && on > 0.5) c = vec4(1.0, 1.0, 1.0, 1.0);
			else if (d < 0.11 && on > 0.5 && c.a < 0.9) c = vec4(mix(tint, vec3(1.0), 0.3), 1.0);
		}
		if (c.a < 0.5 && r > 0.9 && r < 1.5) c = vec4(tint, 0.3 * (1.0 - (r - 0.9) / 0.6));
	} else if (style == 3) {
		// NUBE: bocanadas pegadas a la canica, sobre todo atrás
		for (int i = 0; i < 7; i++) {
			float fi = float(i);
			float a = (fi / 7.0 - 0.5) * 4.2 + sin(T * 3.0 + fi) * 0.15;
			float rad = 1.05 + 0.25 * vh(vec2(fi, 1.0), seed);
			vec2 cc = vec2(sin(a), cos(a)) * rad;
			float pr = 0.42 + 0.2 * cos(a) * 0.5 + 0.08 * sin(T * 5.0 + fi * 2.0);
			float l = length(q - cc);
			if (l < pr && r > 0.8) {
				vec3 col = mix(tint, vec3(1.0), 0.6);
				if (dot((q - cc) / max(l, 1e-3), vec2(0.6, 0.8)) > 0.35 && l > pr * 0.5) col = mix(tint, vec3(1.0), 0.25);
				c = vec4(col, 1.0);
			} else if (l < pr + 0.08 && c.a < 0.5 && r > 0.8) {
				c = vec4(INK, 1.0);
			}
		}
	} else if (style == 4) {
		// LAVA: la canica va forrada de magma: costra oscura con grietas que brillan y gotas que se jalan
		float n = vnoise(vec2(ang * 2.0, T * 2.0), seed);
		float rr = 1.1 + 0.12 * n + 0.75 * pow(bk, 3.0);
		if (r < rr && r > 0.78) {
			float k = (r - 0.78) / max(rr - 0.78, 0.01);
			vec2 g = vec2(ang * 3.0, r * 4.0 - T * 3.0);
			float cell = vnoise(g * 1.3, seed + 3.0);
			vec3 col = cell > 0.58 ? vec3(0.22, 0.09, 0.08) : (k < 0.45 ? vec3(1.0, 0.85, 0.35) : vec3(1.0, 0.45, 0.1));
			c = vec4(col, smoothstep(0.78, 0.92, r));
		} else if (r >= rr && r < rr + 0.08) {
			c = vec4(0.2, 0.08, 0.07, 1.0);   // orilla
		}
		if (c.a < 0.5 && r > 0.9 && r < 1.7) c = vec4(1.0, 0.5, 0.15, 0.25 * (1.0 - (r - 0.9) / 0.8));
	} else if (style == 5) {
		// ESTRELLA FUGAZ: la canica es una luz: aro blanco, destello de 4 picos y halo dorado
		float ring = 1.0 - smoothstep(0.05, 0.13, abs(r - 1.05));
		float flare = 0.0;
		vec2 fq = q - vec2(0.0, -0.15);
		float rot = T * 1.5;
		vec2 a1 = vec2(cos(rot), sin(rot));
		vec2 a2 = vec2(-a1.y, a1.x);
		float sx = abs(dot(fq, a1)), sy = abs(dot(fq, a2));
		flare = max(exp(-sy * 9.0) * exp(-sx * 0.9), exp(-sx * 9.0) * exp(-sy * 0.9));
		float pulse = 0.85 + 0.15 * sin(T * 20.0);
		float halo = exp(-max(r - 0.9, 0.0) * 2.2) * step(0.9, r);
		vec3 col = mix(vec3(1.0, 0.82, 0.35), vec3(1.0), clamp(ring + flare, 0.0, 1.0));
		float a = max(max(ring, flare * pulse), halo * 0.5);
		a *= r < 0.9 ? flare * 0.8 : 1.0;   // la canica se ve por dentro, con el destello encima
		c = vec4(col, clamp(a, 0.0, 1.0));
	} else {
		// TÓXICO: aro verde neón que palpita, con humo oscuro que sale hacia atrás
		float w = 0.14 + 0.03 * sin(T * 12.0);
		float ring = 1.0 - smoothstep(w * 0.5, w, abs(r - 1.08));
		float glow = exp(-abs(r - 1.08) * 5.0) * 0.6;
		vec3 neon = mix(vec3(0.35, 1.0, 0.45), vec3(0.6, 1.0, 0.95), 0.5 + 0.5 * sin(ang * 3.0 + T * 5.0));
		float smoke = 0.0;
		if (bk > 0.2 && r > 1.0) {
			float sn = vnoise(vec2(ang * 3.0, r * 2.5 - T * 4.0), seed);
			smoke = smoothstep(0.45, 0.65, sn) * smoothstep(2.4, 1.2, r) * bk;
		}
		c = vec4(INK * 1.4, smoke * 0.8);
		c = mix(c, vec4(neon, 1.0), max(ring, glow * step(0.95, r)));
		if (ring > 0.5 && abs(r - 1.08) < w * 0.25) c.rgb = mix(c.rgb, vec3(1.0), 0.6);
	}
	if (c.a < 0.02) discard;
	ALBEDO = c.rgb;
	ALPHA = c.a * life;
}
