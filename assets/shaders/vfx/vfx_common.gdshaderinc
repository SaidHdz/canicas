// Utilidades compartidas de los VFX (ruido, distancias, pixelado y neón).
float vh(vec2 p, float s) { return fract(sin(dot(p, vec2(127.1, 311.7)) + s * 17.13) * 43758.5453); }
float vnoise(vec2 p, float s) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(vh(i, s), vh(i + vec2(1.0, 0.0), s), u.x), mix(vh(i + vec2(0.0, 1.0), s), vh(i + vec2(1.0, 1.0), s), u.x), u.y);
}
float vfbm(vec2 p, float s) {
	float v = 0.0, a = 0.5;
	for (int k = 0; k < 4; k++) { v += a * vnoise(p, s); p = p * 2.03 + 1.7; a *= 0.5; }
	return v;
}
vec2 rot2(vec2 p, float a) { float c = cos(a), s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }
vec2 pix_uv(vec2 uv, float n) { return (floor(uv * n) + 0.5) / n; }
float ease_out3(float x) { x = clamp(x, 0.0, 1.0); return 1.0 - pow(1.0 - x, 3.0); }
float ease_back(float x) { x = clamp(x, 0.0, 1.0) - 1.0; return 1.0 + 2.7 * x * x * x + 1.7 * x * x; }
// Trazo de neón: d < 0 adentro. Núcleo claro, borde de color y resplandor afuera.
vec4 neon(float d, float aa, float band, float glow_k, float glow_a, vec3 core, vec3 col, vec3 glow) {
	float edge = smoothstep(aa, -aa, d);
	float deep = smoothstep(-band + aa, -band - aa, d);
	vec3 inside = mix(col, core, deep);
	float g = exp(-max(d, 0.0) * glow_k) * glow_a;
	float a = edge + (1.0 - edge) * g;
	vec3 rgb = (inside * edge + glow * g * (1.0 - edge)) / max(a, 0.0001);
	return vec4(rgb, a);
}
