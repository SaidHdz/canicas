shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
// Zonas del piso en el estilo del juego: tinte semitransparente sobre el fieltro, trama de puntos
// y contorno de tinta punteado. 0 hielo, 1 aceite, 2 banda (empuja hacia +X local).
uniform int kind = 0;
uniform vec2 size = vec2(4.0, 2.0);
uniform vec4 ink_color : source_color = vec4(0.10, 0.06, 0.10, 1.0);
uniform float dot_px = 5.0;
uniform float seed = 0.0;

float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// charco con orilla ondulada (para hielo y aceite)
float blob(vec2 p, vec2 half_sz) {
	vec2 q = p / half_sz;
	float ang = atan(q.y, q.x);
	float wob = sin(ang * 3.0 + seed * 6.0) * 0.07 + sin(ang * 5.0 + seed * 11.0) * 0.05 + sin(ang * 8.0 + seed * 3.0) * 0.025;
	return (length(q) - 0.92 - wob) * min(half_sz.x, half_sz.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 g = fract(FRAGCOORD.xy / dot_px) - 0.5;
	float dots = 1.0 - smoothstep(0.22, 0.30, length(g));
	vec3 c;
	float a;
	if (kind != 2) {
		float d = blob(p, size * 0.5);
		float aa = fwidth(d) * 1.2;
		if (d > 0.05) { discard; }
		if (kind == 0) {
			// hielo: azul pálido con grietas blancas
			c = vec3(0.74, 0.91, 1.0);
			a = 0.40 + dots * 0.15;
			vec2 r = p * 0.9 + seed * 7.0;
			float cr = min(abs(r.x * 0.8 - r.y * 0.45 + sin(r.y * 1.7) * 0.3), abs(r.x * 0.3 + r.y - 0.8 + sin(r.x * 2.1) * 0.25));
			float crack = 1.0 - smoothstep(0.03 - aa, 0.03 + aa, cr);
			c = mix(c, vec3(1.0), crack * step(d, -0.25));
			a = max(a, crack * 0.7 * step(d, -0.25));
		} else {
			// aceite: charco ciruela de dos tonos con brillitos blancos
			c = vec3(0.20, 0.13, 0.22);
			a = 0.55;
			float inner = blob(p * 1.35 + vec2(0.3, -0.2), size * 0.5);
			c = mix(c, vec3(0.12, 0.07, 0.14), step(inner, 0.0));
			a += dots * 0.12 * step(0.0, inner);
			vec2 h = (p - size * vec2(-0.18, 0.14)) / (min(size.x, size.y) * 0.5);
			float hl = 1.0 - smoothstep(0.17 - aa, 0.17 + aa, length(h * vec2(0.65, 1.0)));
			hl = max(hl, 1.0 - smoothstep(0.07 - aa, 0.07 + aa, length(h - vec2(0.36, -0.12))));
			c = mix(c, vec3(1.0), hl);
			a = max(a, hl * 0.9);
		}
		float border = 1.0 - smoothstep(0.05 - aa, 0.05 + aa, abs(d + 0.04));
		c = mix(c, ink_color.rgb, border);
		a = max(a, border * 0.85);
		ALBEDO = c;
		ALPHA = a;
	} else {
		float d = rbox(p, size * 0.5, 0.6);
		float aa = fwidth(d) * 1.2;
		if (d > 0.0) { discard; }
		c = vec3(0.16, 0.10, 0.18);
		a = 0.42 + dots * 0.12;
		float sx = p.x - TIME * 2.4;
		// punta de la flecha hacia +x (hacia donde empuja y se mueve)
		float chev = abs(fract((sx + abs(p.y) * 0.9) * 0.5) - 0.5);
		float on = (1.0 - smoothstep(0.10 - aa, 0.10 + aa, chev - 0.10)) * step(abs(p.y), size.y * 0.5 - 0.45);
		c = mix(c, vec3(0.94, 0.86, 0.74), on);
		a = max(a, on * 0.8);
		float border = (1.0 - smoothstep(0.06 - aa, 0.06 + aa, abs(d + 0.06))) * step(0.35, fract((p.x + p.y) * 0.8));
		c = mix(c, ink_color.rgb, border);
		a = max(a, border * 0.8);
		ALBEDO = c;
		ALPHA = a;
	}
}
