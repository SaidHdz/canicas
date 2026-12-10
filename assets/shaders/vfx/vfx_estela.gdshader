shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// ESTELAS DE SALIDA (efecto de disparo): tira plana en la mesa detrás de la tiradora.
// UV.x de lado a lado, UV.y = 0 en la canica y 1 en la cola. style: 0 Cometa · 1 Plasma · 2 Chispa · 3 Nube · 4 Lava · 5 Estrella fugaz · 6 Tóxico
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform int style = 0;
uniform float life : hint_range(0.0, 1.0) = 1.0;   // se apaga
uniform float seed = 0.0;
uniform vec3 tint : source_color = vec3(0.3, 0.7, 1.0);
const vec3 INK = vec3(0.1, 0.06, 0.12);

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float y = UV.y;
	float ax = abs(x);
	float T = TIME;
	vec4 c = vec4(0.0);
	if (style == 0) {
		// COMETA: lengua de fuego con flamas que se jalan hacia atrás
		float w = pow(max(1.0 - y, 0.0), 0.7) * 0.85 + 0.12 * (1.0 - smoothstep(0.0, 0.12, y));
		float n = vnoise(vec2(x * 3.0, y * 7.0 - T * 9.0), seed);
		float e = w * (0.72 + 0.4 * n);
		float k = ax / max(e, 0.001);
		if (k < 1.0) {
			float h = (1.0 - k) * (1.0 - y * 0.8) + (n - 0.5) * 0.25;
			vec3 col = h > 0.62 ? vec3(1.0, 0.98, 0.85) : (h > 0.4 ? vec3(1.0, 0.85, 0.3) : (h > 0.2 ? vec3(1.0, 0.5, 0.12) : vec3(0.85, 0.18, 0.12)));
			c = vec4(col, 1.0);
		} else if (k < 1.35) {
			c = vec4(1.0, 0.45, 0.15, 0.35 * (1.0 - (k - 1.0) / 0.35));
		}
		// chispitas que se quedan atrás
		vec2 g = vec2(x * 4.0, y * 10.0 - T * 6.0);
		vec2 gi = floor(g);
		float sp = step(0.9, vh(gi, seed)) * (1.0 - smoothstep(0.08, 0.14, length(fract(g) - 0.5)));
		if (sp > 0.5 && c.a < 0.9) c = vec4(1.0, 0.85, 0.4, 1.0);
	} else if (style == 1) {
		// PLASMA: abanico de púas que se abre junto a la canica y se afila en la cola
		float w = mix(0.06, 1.0, pow(max(1.0 - y, 0.0), 2.2));
		float spikes = fract(y * 9.0 + vnoise(vec2(y * 3.0, T * 2.0), seed) * 0.6 - T * 4.0);
		float e = w * (0.55 + 0.45 * spikes);
		float k = ax / max(e, 0.001);
		if (k < 1.0) {
			vec3 col = k < 0.35 ? vec3(0.95, 1.0, 0.7) : (k < 0.7 ? vec3(0.65, 1.0, 0.3) : vec3(0.2, 0.75, 0.3));
			c = vec4(col, 1.0);
		} else if (k < 1.4) {
			c = vec4(0.4, 1.0, 0.4, 0.3 * (1.0 - (k - 1.0) / 0.4));
		}
	} else if (style == 2) {
		// CHISPA: dos rayos en zigzag que truenan detrás de la canica
		for (int i = 0; i < 2; i++) {
			float fi = float(i);
			float step_t = floor(T * 18.0 + fi * 7.0);
			float zz = (vh(vec2(floor(y * 9.0), step_t), seed + fi) - 0.5);
			float zz2 = (vh(vec2(floor(y * 9.0) + 1.0, step_t), seed + fi) - 0.5);
			float lx = mix(zz, zz2, fract(y * 9.0)) * 1.1 * smoothstep(0.0, 0.25, y);
			float d = abs(x - lx);
			float th = 0.09 * (1.0 - y * 0.7);
			if (d < th * 0.45) c = vec4(1.0, 1.0, 1.0, 1.0);
			else if (d < th && c.a < 0.9) c = vec4(mix(tint, vec3(1.0), 0.35), 1.0);
			else if (d < th * 3.0 && c.a < 0.5) c = max(c, vec4(tint, 0.35 * (1.0 - d / (th * 3.0))));
		}
		c.a *= 1.0 - smoothstep(0.7, 1.0, y);
	} else if (style == 4) {
		// LAVA: cola de magma gorda que se adelgaza, con costra oscura que se rompe y gotitas que se quedan
		float w = pow(max(1.0 - y, 0.0), 0.9) * 0.8;
		float n = vnoise(vec2(x * 2.0, y * 5.0 - T * 3.0), seed);
		float e = w * (0.8 + 0.35 * n);
		float k = ax / max(e, 0.001);
		if (k < 1.0) {
			float crust = vnoise(vec2(x * 3.5, y * 9.0 - T * 1.5), seed + 7.0);
			vec3 col = k < 0.35 ? vec3(1.0, 0.88, 0.4) : (k < 0.7 ? vec3(1.0, 0.55, 0.12) : vec3(0.85, 0.22, 0.08));
			if (crust > 0.6 + y * 0.1) col = vec3(0.22, 0.09, 0.08);
			if (y > 0.65 && crust > 0.45) col = vec3(0.3, 0.12, 0.09);   // se enfría al final
			c = vec4(col, 1.0);
		} else if (k < 1.18) {
			c = vec4(0.18, 0.07, 0.07, 1.0);
		}
		// gotas que se desprenden
		vec2 g = vec2(x * 3.0, y * 7.0 - T * 2.0);
		vec2 gi = floor(g);
		float dr = step(0.82, vh(gi, seed)) * (1.0 - smoothstep(0.16, 0.22, length(fract(g) - 0.5)));
		if (dr > 0.5 && c.a < 0.5 && y > 0.15) c = vec4(1.0, 0.55, 0.12, 1.0);
		c.a *= 1.0 - smoothstep(0.85, 1.0, y);
	} else if (style == 5) {
		// ESTRELLA FUGAZ: raya de luz finita (blanca en el centro, dorada alrededor) con chispitas
		float th = mix(0.22, 0.02, pow(y, 0.6));
		float core = 1.0 - smoothstep(th * 0.35, th * 0.5, ax);
		float glow = exp(-ax / max(th, 0.01) * 1.6) * (1.0 - y);
		vec3 col = mix(vec3(1.0, 0.72, 0.25), vec3(1.0, 1.0, 0.95), core);
		c = vec4(col, max(core, glow * 0.85));
		vec2 g = vec2(x * 5.0, y * 12.0 - T * 5.0);
		vec2 gi = floor(g);
		float sp = step(0.88, vh(gi, seed)) * (1.0 - smoothstep(0.05, 0.1, length(fract(g) - 0.5)));
		if (sp > 0.5 && ax > th) c = vec4(1.0, 0.92, 0.6, 1.0 - y);
	} else if (style == 6) {
		// TÓXICO: humo oscuro que se retuerce, con orilla verde neón cerca de la canica
		float w = mix(0.75, 0.25, y) + 0.15 * sin(y * 9.0 - T * 6.0);
		float n = vnoise(vec2(x * 2.5 + sin(y * 6.0 - T * 3.0), y * 4.0 - T * 2.5), seed);
		float e = w * (0.7 + 0.5 * n);
		float k = ax / max(e, 0.001);
		if (k < 1.0) {
			vec3 smoke = mix(vec3(0.16, 0.12, 0.2), vec3(0.3, 0.26, 0.34), n);
			c = vec4(smoke, 0.85 * (1.0 - y));
			if (k > 0.78 && y < 0.5) c = vec4(mix(vec3(0.35, 1.0, 0.45), vec3(0.6, 1.0, 0.95), n), 1.0 - y * 1.6);
		}
		c.a *= 1.0 - smoothstep(0.75, 1.0, y);
	} else {
		// NUBE: bocanadas de caricatura que salen de la canica y se quedan atrás
		for (int i = 0; i < 6; i++) {
			float fi = float(i);
			float yi = fract(fi / 6.0 + T * 1.6);
			float r = mix(0.5, 0.18, yi) * mix(0.8, 1.15, vh(vec2(fi, floor(fi / 6.0 + T * 1.6)), seed));
			vec2 cc = vec2((vh(vec2(fi, 3.0), seed) - 0.5) * 0.5, yi);
			vec2 d = vec2(x, (y - cc.y) * 3.2) - vec2(cc.x, 0.0);
			float l = length(d);
			if (l < r) {
				vec3 col = mix(tint, vec3(1.0), 0.6);
				if (dot(d / max(l, 0.001), vec2(0.6, 0.8)) > 0.35 && l > r * 0.55) col = mix(tint, vec3(1.0), 0.25);
				c = vec4(col, 1.0);
			} else if (l < r + 0.07 && c.a < 0.5) {
				c = vec4(INK, 1.0);
			}
		}
		c.a *= 1.0 - smoothstep(0.8, 1.0, y);
	}
	if (c.a < 0.02) discard;
	ALBEDO = c.rgb;
	ALPHA = c.a * life;
}
