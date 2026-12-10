shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// AURA ELÉCTRICA (Tazo Rayo armado): chispazos que truenan alrededor de la canica, mismo color que el rayo
// (centro blanco, brillo cian, orilla amarilla). Plano acostado bajo la canica: se ve desde arriba.
#include "res://assets/shaders/vfx/vfx_common.gdshaderinc"
uniform float seed = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float T = TIME;
	vec3 col = vec3(0.0);
	// brillo suave alrededor
	col += vec3(0.1, 0.6, 1.0) * exp(-abs(r - 0.62) / 0.12) * 0.55;
	// 3 arcos que brincan de lugar
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float flick = floor(T * 14.0 + fi * 3.7);
		float start = vh(vec2(flick, fi), seed) * TAU;
		float len = 0.9 + vh(vec2(flick, fi + 9.0), seed) * 1.1;
		float da = mod(a - start + TAU, TAU);
		if (da < len) {
			float jag = (vnoise(vec2(a * 9.0, flick), seed + fi) - 0.5) * 0.22;
			float r0 = 0.6 + jag * sin(da / len * 3.14159);
			float d = abs(r - r0);
			if (d < 0.035) col = vec3(1.0);
			else if (d < 0.065) col = max(col, r < r0 ? vec3(1.0, 0.9, 0.35) : vec3(0.35, 0.75, 1.0));
			col += vec3(0.2, 0.8, 1.0) * exp(-d / 0.05) * 0.4;
		}
	}
	// chispitas sueltas
	vec2 g = vec2(a * 3.0, r * 6.0 - T * 3.0);
	float sp = step(0.93, vh(floor(g), seed + floor(T * 10.0)));
	if (sp > 0.5 && r > 0.55 && r < 0.95 && length(fract(g) - 0.5) < 0.12) col = vec3(0.9, 1.0, 1.0);
	col *= 1.0 - smoothstep(0.85, 1.0, r);
	ALBEDO = col;
}
