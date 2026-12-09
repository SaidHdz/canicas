shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
// Bomba de humo: nube espesa de borregos con contorno de tinta.
uniform vec2 size = vec2(20.0, 20.0);
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform vec4 ink_color : source_color = vec4(0.10, 0.06, 0.10, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// distancia a la orilla de un montón de círculos (borregos)
float puffs(vec2 p, float t) {
	float d = 1e9;
	vec2 cell = floor(p / 2.6);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float h = hash21(c);
			vec2 o = (c + 0.5 + vec2(sin(t * 0.7 + h * 6.0), cos(t * 0.5 + h * 4.0)) * 0.25) * 2.6;
			d = min(d, length(p - o) - (1.35 + h * 0.6));
		}
	}
	return d;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float t = TIME;
	float d = puffs(p, t);
	// la nube se adelgaza en la orilla del rectángulo
	vec2 q = abs(p) - size * 0.5 + 1.2;
	float edge = max(q.x, q.y);
	d = max(d, edge - (1.0 - amount) * 30.0);
	d += (1.0 - amount) * 3.0;
	float aa = fwidth(d) * 1.2;
	if (d > 0.08) { discard; }
	float sh = puffs(p + vec2(0.5, -0.6), t);
	vec3 c = mix(vec3(0.86, 0.85, 0.90), vec3(0.66, 0.64, 0.72), step(sh, -0.25) * 0.0 + step(-0.35, sh));
	c = mix(c, ink_color.rgb, 1.0 - smoothstep(0.0, aa + 0.06, abs(d)));
	ALBEDO = c;
	ALPHA = 0.97;
}
