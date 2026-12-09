shader_type canvas_item;
render_mode blend_mix, unshaded;
// Bola de fuego realista: núcleo blanco, bordes naranja/rojo que se inflan y terminan en humo.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int k = 0; k < 5; k++) { v += a * noise(p); p = p * 2.03 + 1.7; a *= 0.5; }
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float t = progress;
	float grow = 1.0 - pow(1.0 - min(t * 1.6, 1.0), 3.0);   // se infla rápido y frena
	float rad = mix(0.12, 0.92, grow);
	float d = length(p);
	// borde turbulento (nubes de fuego que hierven hacia afuera)
	vec2 q = p * 2.6 - vec2(0.0, t * 1.4);
	float n = fbm(q + fbm(q * 1.3 + t * 2.0) * 1.6);
	float edge = rad * (0.72 + 0.5 * n);
	float body = smoothstep(edge, edge - 0.22, d);
	if (body <= 0.001) discard;
	// temperatura: centro y zonas densas más calientes; se enfría con el tiempo
	float heat = clamp((1.0 - d / max(edge, 0.01)) * 1.3 + (n - 0.5) * 0.9, 0.0, 1.0);
	heat *= clamp(1.25 - t * 1.25, 0.0, 1.0);
	vec3 smoke = vec3(0.16, 0.13, 0.12);
	vec3 red = vec3(0.75, 0.16, 0.04);
	vec3 orange = vec3(1.0, 0.5, 0.08);
	vec3 yellow = vec3(1.0, 0.86, 0.45);
	vec3 white = vec3(1.0, 0.98, 0.92);
	vec3 col = mix(smoke, red, smoothstep(0.0, 0.25, heat));
	col = mix(col, orange, smoothstep(0.2, 0.5, heat));
	col = mix(col, yellow, smoothstep(0.45, 0.75, heat));
	col = mix(col, white, smoothstep(0.72, 0.95, heat));
	float fade = 1.0 - smoothstep(0.65, 1.0, t);
	COLOR = vec4(col, body * fade);
}
