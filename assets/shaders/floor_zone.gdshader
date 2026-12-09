shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
// Zonas del piso en el estilo del juego: tinte semitransparente sobre el fieltro, trama de puntos
// y contorno de tinta punteado. 0 hielo, 1 aceite, 2 banda (empuja hacia +X local).
uniform int kind = 0;
uniform vec2 size = vec2(4.0, 2.0);
uniform vec4 ink_color : source_color = vec4(0.10, 0.06, 0.10, 1.0);
uniform float dot_px = 5.0;

float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float d = rbox(p, size * 0.5, 0.6);
	float aa = fwidth(d) * 1.2;
	if (d > 0.0) { discard; }
	vec2 g = fract(FRAGCOORD.xy / dot_px) - 0.5;
	float dots = 1.0 - smoothstep(0.22, 0.30, length(g));
	vec3 c;
	float a;
	if (kind == 0) {
		// hielo: azul pálido, puntos blancos y dos rayas de brillo duras
		c = vec3(0.72, 0.90, 1.0);
		a = 0.38 + dots * 0.18;
		float s = abs(fract((p.x * 0.7 + p.y) * 0.32) - 0.5);
		float streak = 1.0 - smoothstep(0.035 - aa, 0.035 + aa, s);
		c = mix(c, vec3(1.0), streak);
		a = max(a, streak * 0.75);
	} else if (kind == 1) {
		// aceite: charco ciruela con trama y un brillo blanco
		c = vec3(0.16, 0.10, 0.18);
		a = 0.50 + dots * 0.15;
		float hl = 1.0 - smoothstep(0.05 - aa, 0.05 + aa, abs(length((p - vec2(-size.x * 0.2, size.y * 0.15)) * vec2(0.6, 1.0)) - 0.45));
		hl *= step(p.y, size.y * 0.15);
		c = mix(c, vec3(1.0), hl);
		a = max(a, hl * 0.85);
	} else {
		// banda: franja oscura con flechas crema que corren
		c = vec3(0.16, 0.10, 0.18);
		a = 0.42 + dots * 0.12;
		float sx = p.x - TIME * 2.4;
		float chev = abs(fract((sx - abs(p.y) * 0.9) * 0.5) - 0.5);
		float on = (1.0 - smoothstep(0.10 - aa, 0.10 + aa, chev - 0.10)) * step(abs(p.y), size.y * 0.5 - 0.45);
		c = mix(c, vec3(0.94, 0.86, 0.74), on);
		a = max(a, on * 0.8);
	}
	// contorno de tinta punteado
	float along = atan(p.y, p.x) * 6.0;
	float border = 1.0 - smoothstep(0.06 - aa, 0.06 + aa, abs(d + 0.06));
	border *= step(0.35, fract((p.x + p.y) * 0.8));
	c = mix(c, ink_color.rgb, border);
	a = max(a, border * 0.8);
	ALBEDO = c;
	ALPHA = a;
}
