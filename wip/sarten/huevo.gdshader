shader_type spatial;
// Prueba (wip): huevo estrellado pintado sobre un plano (zona blandita del mapa Sartén).
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform float seed = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = atan(p.y, p.x);
	float r = length(p);
	// clara: mancha chueca con orilla tostadita
	float edge = 0.78 + (noise(vec2(a * 2.2 + seed, seed)) - 0.5) * 0.28 + sin(a * 5.0 + seed) * 0.04;
	if (r > edge + 0.04) { discard; }
	vec3 white = vec3(0.98, 0.95, 0.86);
	vec3 c = mix(white, vec3(0.93, 0.86, 0.68), smoothstep(edge - 0.18, edge, r));
	c = mix(c, vec3(0.80, 0.56, 0.24), smoothstep(edge - 0.03, edge + 0.01, r));   // orilla dorada
	float burbu = step(0.86, noise(p * 9.0 + seed)) * smoothstep(edge - 0.3, edge - 0.05, r);
	c = mix(c, vec3(0.99, 0.98, 0.94), burbu * 0.8);
	// yema
	vec2 yc = vec2(-0.12, -0.08);
	float yr = 0.36;
	float dy = length(p - yc);
	if (dy < yr) {
		float k = dy / yr;
		vec3 y = mix(vec3(1.0, 0.70, 0.14), vec3(0.96, 0.52, 0.08), smoothstep(0.2, 1.0, k));
		y = mix(y, vec3(1.0, 0.86, 0.45), (1.0 - smoothstep(0.0, 0.28, length(p - yc - vec2(-0.1, -0.12)))) * 0.85);
		c = mix(y, vec3(0.78, 0.42, 0.06), smoothstep(0.9, 1.0, k));
	}
	// tinta de afuera
	c = mix(c, vec3(0.30, 0.16, 0.08), smoothstep(edge + 0.0, edge + 0.04, r));
	ALBEDO = c;
}
