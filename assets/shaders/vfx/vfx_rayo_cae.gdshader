shader_type canvas_item;
render_mode blend_add;
// RAYO que cae sobre la canica (Tazo Rayo): cinta curva con centro blanco, brillo cian, orillas
// amarillo/azul (como luz que se separa) y un hilito al lado. Baja rápido, tiembla y se apaga.
// UV.y = 0 arriba, 1 en la canica.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform vec2 size = vec2(240.0, 900.0);   // tamaño del recuadro en pixeles

float path_x(float y, float flick, float s) {
	float big = sin(y * 4.2 + s) * 0.16 + sin(y * 9.0 + s * 2.3) * 0.05;
	float small = (vnoise(vec2(y * 26.0, flick), s) - 0.5) * 0.07;
	float pin = 1.0 - smoothstep(0.82, 1.0, y);              // llega justo a la canica
	return 0.5 + (big + small) * pin;
}

void fragment() {
	float t = progress;
	float y = UV.y;
	float reveal = smoothstep(0.0, 0.06, t) * 1.05;           // baja de golpe
	float k = 1.0 - smoothstep(0.45, 1.0, t);                 // se apaga
	float flick = floor(t * 16.0);
	float on = (t > 0.18 && mod(flick, 5.0) == 3.0) ? 0.45 : 1.0;   // parpadeo
	vec3 col = vec3(0.0);
	if (y < reveal) {
		float cx = path_x(y, flick, seed);
		float d = (UV.x - cx) * size.x;                        // pixeles al centro (con signo)
		float ad = abs(d);
		float taper = smoothstep(0.0, 0.08, y) * (0.55 + 0.45 * smoothstep(1.0, 0.75, y));
		float w = (2.5 + 5.5 * vnoise(vec2(y * 5.0, 1.0), seed)) * taper + 1.2;
		// brillo cian alrededor
		col += vec3(0.12, 0.7, 1.0) * exp(-ad / 14.0) * 0.75;
		// orillas: amarillo de un lado, azul del otro
		if (ad < w * 1.45) col += d < 0.0 ? vec3(1.0, 0.95, 0.35) : vec3(0.35, 0.7, 1.0);
		// centro blanco
		if (ad < w) col = vec3(1.0);
		// hilito que va al lado (aparece y desaparece)
		float cx2 = cx + (vnoise(vec2(y * 14.0, flick + 7.0), seed) - 0.5) * 0.09 + 0.03;
		float d2 = abs(UV.x - cx2) * size.x;
		float strand = step(0.55, vnoise(vec2(y * 3.0, flick), seed + 3.0));
		if (d2 < 1.4 && strand > 0.5 && y > 0.1) col = max(col, vec3(0.85, 1.0, 1.0));
		col *= on;
	}
	// destello donde pega
	vec2 q = (UV - vec2(0.5, 1.0)) * size;
	float hit = smoothstep(0.04, 0.08, t) * (1.0 - smoothstep(0.08, 0.6, t));
	col += vec3(0.5, 0.9, 1.0) * exp(-length(q) / 32.0) * hit * 1.1;
	col += vec3(1.0) * step(length(q), 18.0 * hit) * hit;
	// sin orillas del recuadro: todo se apaga antes de llegar a los lados
	col *= smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	COLOR = vec4(col * k, 1.0);
}
